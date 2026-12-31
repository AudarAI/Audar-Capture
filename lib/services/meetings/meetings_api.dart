import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../stt/audar_stt_session.dart'
    show
        AudarApiException,
        AudarHttp,
        AudarHttpResponse,
        ioHttp,
        unwrapAudarData;
import 'meeting_models.dart';

/// PUTs [file] to a presigned URL (raw bytes, no Authorization header) and
/// reports progress as `(sent, total)` bytes. Throws on a non-2xx reply.
typedef MeetingUploader = Future<void> Function(
  Uri url,
  File file, {
  String? contentType,
  void Function(int sent, int total)? onProgress,
});

Future<void> ioUpload(
  Uri url,
  File file, {
  String? contentType,
  void Function(int sent, int total)? onProgress,
}) async {
  final total = await file.length();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final req = await client.openUrl('PUT', url);
    req.contentLength = total;
    if (contentType != null) {
      req.headers.contentType = ContentType.parse(contentType);
    }
    var sent = 0;
    await req.addStream(
      file.openRead().map((chunk) {
        sent += chunk.length;
        onProgress?.call(sent, total);
        return chunk;
      }),
    );
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AudarApiException(
        res.statusCode,
        message:
            'upload failed: ${body.length > 200 ? body.substring(0, 200) : body}',
      );
    }
  } finally {
    client.close();
  }
}

/// `POST /meetings` reply: where to PUT the audio.
typedef MeetingUploadTicket = ({
  String meetingId,
  Uri uploadUrl,
  String method,
  int maxBytes,
});

/// Client for the Audar Meeting Notes API. Every call authenticates with the
/// signed-in user's Bearer token and retries once after a forced refresh when
/// the server answers 401/403. Failures throw [AudarApiException].
class MeetingsApi {
  MeetingsApi({
    required this.apiBase,
    required this.authHeaders,
    this.onUnauthorized,
    AudarHttp? http,
    MeetingUploader? uploader,
  }) : _http = http ?? ioHttp,
       _upload = uploader ?? ioUpload;

  /// Read on every request, so a settings change applies immediately.
  final Uri Function() apiBase;
  final Future<Map<String, String>> Function() authHeaders;
  final Future<void> Function()? onUnauthorized;
  final AudarHttp _http;
  final MeetingUploader _upload;

  Uri _url(String path, [Map<String, String>? query]) {
    final base = apiBase();
    return base.replace(
      path:
          '${base.path.replaceAll(RegExp(r'/+$'), '')}/v1/speech/meetings$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    );
  }

  Future<AudarHttpResponse> _send(
    String method,
    Uri url, [
    Object? body,
  ]) async {
    Future<AudarHttpResponse> once() async {
      final headers = {
        ...await authHeaders(),
        if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      };
      try {
        return await _http(
          method,
          url,
          headers,
          body == null ? null : jsonEncode(body),
        );
      } on AudarApiException {
        rethrow;
      } catch (e) {
        throw AudarApiException(0, message: '$e');
      }
    }

    var res = await once();
    if ((res.status == 401 || res.status == 403) && onUnauthorized != null) {
      await onUnauthorized!();
      res = await once();
    }
    return res;
  }

  Future<Map<String, Object?>> _data(
    String method,
    Uri url, [
    Object? body,
  ]) async => unwrapAudarData(await _send(method, url, body));

  /// Like [_data] for endpoints whose `data` is null (delete).
  Future<void> _ok(String method, Uri url) async {
    final res = await _send(method, url);
    Object? json;
    try {
      json = jsonDecode(res.body);
    } on FormatException {
      json = null;
    }
    final code = json is Map && json['code'] is num
        ? (json['code'] as num).toInt()
        : null;
    if (res.status < 200 || res.status >= 300 || (code != null && code != 0)) {
      throw AudarApiException(
        res.status,
        code: code,
        message: json is Map && json['message'] is String
            ? json['message'] as String
            : '',
      );
    }
  }

  Future<({List<MeetingSummary> meetings, int total})> list({
    String? query,
    int limit = 50,
    int offset = 0,
  }) async {
    final d = await _data(
      'GET',
      _url('', {
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        'limit': '$limit',
        'offset': '$offset',
      }),
    );
    final rows = d['meetings'] is List ? d['meetings'] as List : const [];
    final meetings = [
      for (final r in rows)
        if (r is Map) MeetingSummary.fromJson(r.cast()),
    ];
    return (
      meetings: meetings,
      total: d['total'] is num ? (d['total'] as num).toInt() : meetings.length,
    );
  }

  Future<MeetingUploadTicket> create({
    required String filename,
    String? contentType,
    String sourceType = 'recording',
    String notesLanguage = 'auto',
    String? title,
    String? personalNotes,
  }) async {
    final d = await _data('POST', _url(''), {
      'filename': filename,
      'content_type': ?contentType,
      'source_type': sourceType,
      'notes_language': notesLanguage,
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      if (personalNotes != null && personalNotes.trim().isNotEmpty)
        'personal_notes': personalNotes,
    });
    final id = d['meeting_id'], url = d['upload_url'];
    if (id is! String || id.isEmpty || url is! String || url.isEmpty) {
      throw AudarApiException(200, message: 'malformed create response');
    }
    return (
      meetingId: id,
      uploadUrl: Uri.parse(url),
      method: d['method'] is String ? d['method'] as String : 'PUT',
      maxBytes: d['max_bytes'] is num ? (d['max_bytes'] as num).toInt() : 0,
    );
  }

  Future<void> upload(
    MeetingUploadTicket ticket,
    File file, {
    String? contentType,
    void Function(int sent, int total)? onProgress,
  }) => _upload(
    ticket.uploadUrl,
    file,
    contentType: contentType,
    onProgress: onProgress,
  );

  /// Starts transcription + notes; also the retry path for a failed meeting.
  Future<MeetingSummary> start(String id) async =>
      MeetingSummary.fromJson(await _data('POST', _url('/$id/start')));

  Future<MeetingDetail> get(String id) async =>
      MeetingDetail.fromJson(await _data('GET', _url('/$id')));

  Future<MeetingSummary> patch(
    String id, {
    String? title,
    String? notesLanguage,
    String? personalNotes,
  }) async => MeetingSummary.fromJson(
    await _data('PATCH', _url('/$id'), {
      'title': ?title,
      'notes_language': ?notesLanguage,
      'personal_notes': ?personalNotes,
    }),
  );

  Future<void> delete(String id) => _ok('DELETE', _url('/$id'));

  /// Summarises the stored transcript again as a new note version.
  Future<MeetingNote> regenerateNotes(
    String id, {
    String? notesLanguage,
  }) async => MeetingNote.fromJson(
    await _data('POST', _url('/$id/notes'), {'notes_language': ?notesLanguage}),
  );

  Future<MeetingNote> editNote(
    String id,
    int version, {
    required String summaryMd,
  }) async => MeetingNote.fromJson(
    await _data('PATCH', _url('/$id/notes/$version'), {
      'summary_md': summaryMd,
    }),
  );

  Future<void> renameSpeaker(
    String id,
    String label,
    String displayName,
  ) async => _data('PUT', _url('/$id/speakers/${Uri.encodeComponent(label)}'), {
    'display_name': displayName,
  });

  /// Notes exported by the server as Markdown (`md`) or plain text (`txt`).
  Future<String> export(String id, {String format = 'md'}) async {
    final res = await _send('GET', _url('/$id/export', {'format': format}));
    Object? json;
    try {
      json = jsonDecode(res.body);
    } on FormatException {
      json = null;
    }
    if (json is Map && json.containsKey('code')) {
      // Enveloped: `data` is the text or an object holding it.
      return unwrapEnvelope(res);
    }
    if (res.status < 200 || res.status >= 300) {
      throw AudarApiException(res.status, message: 'export failed');
    }
    return json is String ? json : res.body;
  }

  static String unwrapEnvelope(AudarHttpResponse res) {
    final json = jsonDecode(res.body) as Map;
    final code = json['code'] is num ? (json['code'] as num).toInt() : 0;
    if (res.status < 200 || res.status >= 300 || code != 0) {
      throw AudarApiException(
        res.status,
        code: code,
        message: json['message'] is String ? json['message'] as String : '',
      );
    }
    final data = json['data'];
    if (data is String) return data;
    if (data is Map) {
      for (final k in ['content', 'text', 'markdown', 'body']) {
        if (data[k] is String) return data[k] as String;
      }
    }
    throw AudarApiException(res.status, message: 'malformed export response');
  }
}
