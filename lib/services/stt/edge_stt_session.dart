import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/audio/wav_encoder.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import 'recognition_session.dart';

const _log = Logger('edge-stt');

/// Recognition options for the on-device model.
class EdgeSttOptions {
  const EdgeSttOptions({this.mode = 'auto', this.beams = 4});

  /// `auto` (Arabic or English), `ar`, `en` or `emirati`.
  final String mode;

  /// 4 = best accuracy, 1 = fastest.
  final int beams;
}

/// One utterance transcribed by the on-device model.
///
/// Audio is kept in memory while the key is held. Live text comes from quick
/// one-beam passes over what has been said so far; the inserted text comes
/// from one full-accuracy pass after release. Nothing leaves the Mac: the
/// model answers on 127.0.0.1.
class EdgeSttSession implements RecognitionSession {
  EdgeSttSession({
    required this.endpoint,
    required this.readyEndpoint,
    required this.sampleRate,
    this.options = const EdgeSttOptions(),
    HttpClient Function()? client,
    this.partialEvery = const Duration(milliseconds: 900),
  }) : _client = (client ?? HttpClient.new)();

  /// Resolves with the model's URL, loading it if needed.
  final Future<Uri> Function() endpoint;

  /// The model's URL if it is loaded right now (for live text), else null.
  final Uri? Function() readyEndpoint;

  /// Capture rate of the 16-bit mono PCM passed to [sendAudio].
  final int sampleRate;
  final EdgeSttOptions options;
  final Duration partialEvery;
  final HttpClient _client;

  final _partials = StreamController<String>.broadcast();
  final _audio = BytesBuilder(copy: true);
  bool _wantPartials = false, _committed = false, _cancelled = false;
  Future<void>? _partial;
  int _partialAtBytes = 0;
  DateTime _partialAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<Uri>? _warm;

  /// Live text stops past this, so a long dictation doesn't queue work.
  static const _partialMaxSeconds = 40;

  /// The server takes at most five minutes per request.
  static const _chunkSeconds = 280;

  @override
  Stream<String> get partials => _partials.stream;

  int get _bytesPerSecond => sampleRate * 2;

  @override
  Future<void> start(Map<String, Object?> context) async {
    _wantPartials = context['wants_partial_results'] == true;
    // Start loading now so the model is warm when the key is released.
    _warm = endpoint()..ignore();
  }

  @override
  void sendAudio(List<int> frame) {
    if (_committed || _cancelled) return;
    _audio.add(frame);
    _maybePartial();
  }

  void _maybePartial() {
    if (!_wantPartials || _partial != null) return;
    final base = readyEndpoint();
    if (base == null) return;
    final n = _audio.length;
    if (n > _partialMaxSeconds * _bytesPerSecond) return;
    if (n - _partialAtBytes < _bytesPerSecond ~/ 2 ||
        n < _bytesPerSecond * 0.6) {
      return;
    }
    if (DateTime.now().difference(_partialAt) < partialEvery) return;
    _partialAtBytes = n;
    _partialAt = DateTime.now();
    final pcm = _audio.toBytes();
    _partial = () async {
      try {
        final r = await _transcribe(base, pcm, fast: true);
        final text = (r['text'] as String? ?? '').trim();
        if (!_committed && !_cancelled && text.isNotEmpty) _partials.add(text);
      } catch (e) {
        _log.debug('live text skipped: $e');
      } finally {
        _partial = null;
      }
    }();
  }

  @override
  Future<RecognitionResult> commitAndWait() async {
    _committed = true;
    final pcm = _audio.takeBytes();
    if (pcm.length < _bytesPerSecond ~/ 4) {
      return const RecognitionResult(text: null, asr: null, hasVoice: false);
    }
    final Uri base;
    try {
      base = await (_warm ?? endpoint());
    } catch (e) {
      throw SttError(
        ErrorCode.notConnected,
        'The on-device model isn\'t available. Open Settings › Speech engine.',
      );
    }
    // Let a live-text pass finish first; the model runs one request at a time.
    await _partial?.catchError((_) {});
    if (_cancelled) throw SttError(ErrorCode.voiceCancelledByUser);
    final texts = <String>[], raws = <String>[];
    String? lang;
    final chunk = _chunkSeconds * _bytesPerSecond;
    for (var off = 0; off < pcm.length; off += chunk) {
      final part = Uint8List.sublistView(
        pcm,
        off,
        math.min(pcm.length, off + chunk),
      );
      if (part.length < _bytesPerSecond ~/ 4) break;
      final r = await _transcribe(base, part, fast: false);
      final t = (r['text'] as String? ?? '').trim();
      if (t.isNotEmpty) texts.add(t);
      final raw = (r['raw_text'] as String? ?? '').trim();
      if (raw.isNotEmpty) raws.add(raw);
      lang ??= r['lang'] as String?;
    }
    final text = texts.join(' ').trim();
    _log.info(
      'on-device result: ${text.length} chars (${options.mode}, beam ${options.beams})',
    );
    return RecognitionResult(
      text: text.isEmpty ? null : text,
      asr: raws.isEmpty ? null : raws.join(' '),
      hasVoice: text.isNotEmpty,
      language: lang,
    );
  }

  Future<Map<String, Object?>> _transcribe(
    Uri base,
    Uint8List pcm, {
    required bool fast,
  }) => edgeTranscribePcm(
    _client,
    base,
    pcm,
    sampleRate: sampleRate,
    mode: options.mode,
    beams: fast ? 1 : options.beams,
    fast: fast,
    cancelled: () => _cancelled,
  );

  @override
  Future<void> cancel() async {
    _cancelled = true;
    _client.close(force: true);
  }

  @override
  Future<void> dispose() async {
    _client.close(force: true);
    await _partials.close();
  }
}

/// Transcribes 16-bit mono [pcm] with the model at [base] and returns its
/// JSON answer (`text`, `raw_text`, `lang`). Waits while the model is still
/// loading (503), up to two minutes; [cancelled] stops it early.
Future<Map<String, Object?>> edgeTranscribePcm(
  HttpClient client,
  Uri base,
  Uint8List pcm, {
  required int sampleRate,
  required String mode,
  required int beams,
  required bool fast,
  bool Function()? cancelled,
}) async {
  bool stop() => cancelled?.call() ?? false;
  final samples = Int16List.sublistView(pcm, 0, pcm.length ~/ 2 * 2);
  final wav = encodeWav([samples], sampleRate: sampleRate, channels: 1);
  final boundary = 'audar${DateTime.now().microsecondsSinceEpoch}';
  final body = BytesBuilder(copy: false);
  void field(String name, String value) => body.add(
    utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n',
    ),
  );
  field('mode', mode);
  field('beam', '$beams');
  field('fast', fast ? 'true' : 'false');
  field('timestamps', 'false');
  field('itn', 'true');
  body.add(
    utf8.encode(
      '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="audio.wav"\r\n'
      'Content-Type: audio/wav\r\n\r\n',
    ),
  );
  body.add(wav);
  body.add(utf8.encode('\r\n--$boundary--\r\n'));
  final bytes = body.takeBytes();

  final deadline = DateTime.now().add(const Duration(seconds: 120));
  while (true) {
    if (stop()) throw SttError(ErrorCode.voiceCancelledByUser);
    final HttpClientResponse res;
    final String text;
    try {
      final req = await client.postUrl(
        base.resolve('/v1/audio/transcriptions'),
      );
      req.headers.contentType = ContentType(
        'multipart',
        'form-data',
        parameters: {'boundary': boundary},
      );
      req.contentLength = bytes.length;
      req.add(bytes);
      res = await req.close().timeout(const Duration(seconds: 120));
      text = await utf8.decodeStream(res);
    } catch (e) {
      if (stop()) throw SttError(ErrorCode.voiceCancelledByUser);
      throw SttError(
        ErrorCode.connectionFailed,
        'The on-device model stopped responding.',
      );
    }
    if (res.statusCode == 503 && DateTime.now().isBefore(deadline)) {
      // Still loading.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      continue;
    }
    if (res.statusCode == 422) {
      throw SttError(
        ErrorCode.voiceInvalidFormat,
        'The recording could not be read.',
      );
    }
    if (res.statusCode != 200) {
      throw SttError(
        ErrorCode.voiceRecognitionFailed,
        'On-device recognition failed (HTTP ${res.statusCode}).',
      );
    }
    return (jsonDecode(text) as Map).cast<String, Object?>();
  }
}

/// Transcribes an audio file with the loaded model (Settings › Try it).
Future<String> edgeTranscribeFile(
  Uri base,
  File file,
  EdgeSttOptions options, {
  HttpClient Function()? client,
}) async {
  final bytes = await file.readAsBytes();
  if (bytes.length > 32 * 1024 * 1024) {
    throw SttError(ErrorCode.voiceAudioTooLong);
  }
  final http = (client ?? HttpClient.new)();
  try {
    final boundary = 'audar${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);
    void field(String name, String value) => body.add(
      utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n',
      ),
    );
    field('mode', options.mode);
    field('beam', '${options.beams}');
    field('timestamps', 'false');
    final ext = file.path.split('.').last.toLowerCase();
    body.add(
      utf8.encode(
        '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="audio.$ext"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n',
      ),
    );
    body.add(bytes);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));
    final data = body.takeBytes();
    final req = await http.postUrl(base.resolve('/v1/audio/transcriptions'));
    req.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: {'boundary': boundary},
    );
    req.contentLength = data.length;
    req.add(data);
    final res = await req.close().timeout(const Duration(minutes: 3));
    final text = await utf8.decodeStream(res);
    if (res.statusCode != 200) {
      throw SttError(
        ErrorCode.voiceRecognitionFailed,
        'HTTP ${res.statusCode}',
      );
    }
    return ((jsonDecode(text) as Map)['text'] as String? ?? '').trim();
  } finally {
    http.close(force: true);
  }
}
