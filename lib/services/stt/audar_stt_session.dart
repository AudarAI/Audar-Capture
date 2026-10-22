import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

import '../../core/audio/pcm_resampler.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../../core/text/segment_join.dart';
import 'recognition_session.dart';
import 'stt_session.dart' show RecognitionResult, SttError;

/// Audar realtime transcription over WebSocket, with the AI-polish extension
/// (docs/AUDAR_WS_POLISH.md). Layout:
///  1. message parsing (pure)        — [parseAudarMessage], [buildAudarStartFrame]
///  2. session state reduction (pure) — [reduceAudar]
///  3. session tokens                 — [AudarTokenProvider]
///  4. WebSocket adapter              — [AudarSocket]
///  5. assembly                       — [AudarSttSession]

/// The only audio format the server accepts: 16 kHz s16le mono.
const audarSampleRate = 16000;
const audarBytesPerSecond = audarSampleRate * 2;
const audarPolishTimeout = Duration(seconds: 10);
const audarFinishTimeout = Duration(seconds: 30);

// ============================================================== 1. parsing

sealed class AudarEvent {
  const AudarEvent();
}

final class AudarReady extends AudarEvent {
  const AudarReady({this.sessionId, this.language});
  final String? sessionId;
  final String? language;
}

/// Current sentence so far (replace, not append); [segment] matches the later
/// [AudarSegment.index].
final class AudarPartial extends AudarEvent {
  const AudarPartial(this.text, {this.segment, this.language});
  final String text;
  final int? segment;
  final String? language;
}

final class AudarSegment extends AudarEvent {
  const AudarSegment(this.text, {this.index, this.language});
  final String text;

  /// `segment_index`; null when the server omitted it (the reducer then
  /// appends after the highest index seen).
  final int? index;
  final String? language;
}

final class AudarFinal extends AudarEvent {
  const AudarFinal(this.text, {this.language, this.duration});
  final String text;
  final String? language;
  final double? duration;
}

final class AudarPolished extends AudarEvent {
  const AudarPolished(this.text, {this.model, this.latencyMs});
  final String text;
  final String? model;
  final int? latencyMs;
}

final class AudarPolishError extends AudarEvent {
  const AudarPolishError({this.code, this.message = ''});
  final int? code;
  final String message;
}

final class AudarServerError extends AudarEvent {
  const AudarServerError({this.code, this.message = ''});
  final int? code;
  final String message;
}

/// Frames the client does not act on: `polished_delta`, `refined`,
/// `speaker_turn`, unknown types, and malformed JSON (`type == 'malformed'`).
final class AudarIgnored extends AudarEvent {
  const AudarIgnored(this.type);
  final String type;
}

/// Parses one server text frame. Never throws.
AudarEvent parseAudarMessage(String frame) {
  final Object? decoded;
  try {
    decoded = jsonDecode(frame);
  } on FormatException {
    return const AudarIgnored('malformed');
  }
  if (decoded is! Map) return const AudarIgnored('malformed');
  final Map m = decoded;
  String text(String k) => m[k] is String ? m[k] as String : '';
  String? str(String k) => m[k] is String ? m[k] as String : null;
  int? integer(String k) => switch (m[k]) { num n => n.toInt(), String s => int.tryParse(s), _ => null };
  double? real(String k) => switch (m[k]) { num n => n.toDouble(), String s => double.tryParse(s), _ => null };

  return switch (m['type']) {
    'ready' => AudarReady(sessionId: str('session_id'), language: str('language')),
    'partial' => AudarPartial(text('text'), segment: integer('segment'), language: str('language')),
    'segment' => AudarSegment(text('text'), index: integer('segment_index'), language: str('language')),
    'final' => AudarFinal(text('text'), language: str('language'), duration: real('duration')),
    'polished' => AudarPolished(text('text'), model: str('model'), latencyMs: integer('latency_ms')),
    'polish_error' => AudarPolishError(code: integer('code'), message: text('message')),
    'error' => AudarServerError(code: integer('code'), message: text('message')),
    final String t => AudarIgnored(t),
    _ => const AudarIgnored('malformed'),
  };
}

/// The `polish` object of the `start` frame. Only fields we have are sent.
@immutable
class AudarPolishConfig {
  const AudarPolishConfig({
    required this.enabled,
    this.mode,
    this.language,
    this.appName,
    this.appBundleId,
    this.cursorBefore,
    this.cursorAfter,
    this.selectedText,
    this.dictionary = const [],
    this.instruction,
  });

  static const maxCursorChars = 2048;
  static const maxDictionaryEntries = 200;
  static const maxInstructionChars = 2000;

  /// From the dictation context: polish iff `formatLevel == 1`. [language] is
  /// the desired output language (the context's `language` is the OS locale,
  /// not an output preference, so it is not used).
  factory AudarPolishConfig.fromContext(Map<String, Object?> context, {String? language}) {
    final dict = context['dictionary'];
    final instruction = context['instruction'];
    return AudarPolishConfig(
      enabled: context['formatLevel'] == 1,
      mode: switch (context['mode']) {
        VoiceMode.dictation => 'dictation',
        VoiceMode.handsFree || VoiceMode.handsFreeNoWake => 'hands-free',
        VoiceMode.customInstruction => 'custom-instruction',
        _ => null,
      },
      language: language,
      dictionary: dict is List ? dict.whereType<String>().toList(growable: false) : const [],
      instruction: instruction is String && instruction.isNotEmpty ? instruction : null,
    );
  }

  final bool enabled;
  final String? mode;
  final String? language;
  final String? appName;
  final String? appBundleId;
  final String? cursorBefore;
  final String? cursorAfter;
  final String? selectedText;
  final List<String> dictionary;
  final String? instruction;

  Map<String, Object?> toJson() {
    String head(String s, int n) => s.length <= n ? s : s.substring(0, n);
    String tail(String s, int n) => s.length <= n ? s : s.substring(s.length - n);
    final cursor = {
      // Keep the text nearest the cursor.
      if (cursorBefore case final s? when s.isNotEmpty) 'before_text': tail(s, maxCursorChars),
      if (cursorAfter case final s? when s.isNotEmpty) 'after_text': head(s, maxCursorChars),
      if (selectedText case final s? when s.isNotEmpty) 'selected_text': head(s, maxCursorChars),
    };
    final app = {
      if (appName case final s? when s.isNotEmpty) 'name': s,
      if (appBundleId case final s? when s.isNotEmpty) 'bundle_id': s,
    };
    return {
      'enabled': enabled,
      if (mode != null) 'mode': mode,
      if (language case final s? when s.isNotEmpty) 'language': s,
      if (app.isNotEmpty) 'app': app,
      if (cursor.isNotEmpty) 'cursor': cursor,
      if (dictionary.isNotEmpty) 'dictionary': dictionary.take(maxDictionaryEntries).toList(),
      if (instruction != null) 'instruction': head(instruction!, maxInstructionChars),
    };
  }
}

/// `start` frame; `polish` is omitted unless enabled (server default: no polish).
Map<String, Object?> buildAudarStartFrame(AudarPolishConfig? polish) => {
      'type': 'start',
      if (polish != null && polish.enabled) 'polish': polish.toJson(),
    };

/// `wss://<host>/v1/speech/audio/transcriptions/ws?token=…`
Uri buildAudarWsUrl(
  Uri wsBase, {
  required String token,
  String? language,
  String? provider,
  List<String> hotwords = const [],
}) =>
    wsBase.replace(
      path: '${_trimSlash(wsBase.path)}/v1/speech/audio/transcriptions/ws',
      queryParameters: {
        'token': token,
        if (language case final s? when s.isNotEmpty) 'language': s,
        if (provider case final s? when s.isNotEmpty) 'provider': s,
        if (hotwords.isNotEmpty) 'context': hotwords.join(' '),
      },
    );

String _trimSlash(String path) => path.replaceAll(RegExp(r'/+$'), '');

/// Server error / close code → client error code (1008 auth, 402 quota).
int mapAudarErrorCode(int? code) => switch (code) {
      1008 => ErrorCode.authInvalidCredentials,
      402 => ErrorCode.quotaExceeded,
      _ => ErrorCode.voiceRecognitionFailed,
    };

// ============================================================ 2. reducer

enum AudarPhase { connecting, streaming, stopping, awaitingPolish, done, failed, cancelled }

enum AudarTimer { finish, polish }

sealed class AudarSignal {
  const AudarSignal();
}

final class ServerMessage extends AudarSignal {
  const ServerMessage(this.event);
  final AudarEvent event;
}

final class SocketClosed extends AudarSignal {
  const SocketClosed(this.code);
  final int? code;
}

final class CommitRequested extends AudarSignal {
  const CommitRequested();
}

final class CancelRequested extends AudarSignal {
  const CancelRequested();
}

final class TimerFired extends AudarSignal {
  const TimerFired(this.kind);
  final AudarTimer kind;
}

/// A client-side failure: token fetch, connect, dispose.
final class LocalFailure extends AudarSignal {
  const LocalFailure(this.code, [this.message = '']);
  final int code;
  final String message;
}

sealed class AudarAction {
  const AudarAction();
}

final class SendStart extends AudarAction {
  const SendStart();
}

/// Sends audio captured before `start` went out.
final class FlushBufferedAudio extends AudarAction {
  const FlushBufferedAudio();
}

final class SendStop extends AudarAction {
  const SendStop();
}

final class EmitPartial extends AudarAction {
  const EmitPartial(this.text);
  final String text;
  @override
  bool operator ==(Object other) => other is EmitPartial && other.text == text;
  @override
  int get hashCode => text.hashCode;
  @override
  String toString() => 'EmitPartial($text)';
}

final class ArmTimer extends AudarAction {
  const ArmTimer(this.kind);
  final AudarTimer kind;
  @override
  bool operator ==(Object other) => other is ArmTimer && other.kind == kind;
  @override
  int get hashCode => Object.hash(ArmTimer, kind);
  @override
  String toString() => 'ArmTimer(${kind.name})';
}

final class CancelTimer extends AudarAction {
  const CancelTimer(this.kind);
  final AudarTimer kind;
  @override
  bool operator ==(Object other) => other is CancelTimer && other.kind == kind;
  @override
  int get hashCode => Object.hash(CancelTimer, kind);
  @override
  String toString() => 'CancelTimer(${kind.name})';
}

/// Resolve with [text] to insert; [asr] is the raw (joined) transcript.
final class Complete extends AudarAction {
  const Complete(this.text, {required this.asr, this.language});
  final String text;
  final String asr;
  final String? language;
  @override
  bool operator ==(Object other) =>
      other is Complete && other.text == text && other.asr == asr && other.language == language;
  @override
  int get hashCode => Object.hash(text, asr, language);
  @override
  String toString() => 'Complete($text, asr: $asr, language: $language)';
}

final class Fail extends AudarAction {
  const Fail(this.code, [this.message = '']);
  final int code;
  final String message;
  @override
  bool operator ==(Object other) => other is Fail && other.code == code && other.message == message;
  @override
  int get hashCode => Object.hash(code, message);
  @override
  String toString() => 'Fail($code${message.isEmpty ? '' : ': $message'})';
}

final class CloseSocket extends AudarAction {
  const CloseSocket([this.code = 1000]);
  final int code;
  @override
  bool operator ==(Object other) => other is CloseSocket && other.code == code;
  @override
  int get hashCode => Object.hash(CloseSocket, code);
  @override
  String toString() => 'CloseSocket($code)';
}

@immutable
class AudarSessionState {
  const AudarSessionState({
    this.phase = AudarPhase.connecting,
    this.polishEnabled = false,
    this.commitPending = false,
    this.segments = const {},
    this.currentPartial = '',
    this.rawText,
    this.language,
  });

  final AudarPhase phase;
  final bool polishEnabled;

  /// Commit requested before `ready`; `stop` goes out right after `start`.
  final bool commitPending;

  /// Finished sentences by `segment_index` (a repeated index replaces).
  final Map<int, String> segments;
  final String currentPartial;

  /// Raw transcript, fixed when `final` arrives.
  final String? rawText;
  final String? language;

  bool get isTerminal => phase.index >= AudarPhase.done.index;

  List<String> get orderedSegments => [for (final k in segments.keys.toList()..sort()) segments[k]!];

  /// Live transcript: finished sentences plus the one in progress.
  String get display => joinSegments([...orderedSegments, currentPartial]);

  AudarSessionState copyWith({
    AudarPhase? phase,
    bool? polishEnabled,
    bool? commitPending,
    Map<int, String>? segments,
    String? currentPartial,
    String? rawText,
    String? language,
  }) =>
      AudarSessionState(
        phase: phase ?? this.phase,
        polishEnabled: polishEnabled ?? this.polishEnabled,
        commitPending: commitPending ?? this.commitPending,
        segments: segments ?? this.segments,
        currentPartial: currentPartial ?? this.currentPartial,
        rawText: rawText ?? this.rawText,
        language: language ?? this.language,
      );
}

typedef AudarStep = ({AudarSessionState state, List<AudarAction> actions});

/// Pure session transition: current state + one signal → new state + actions.
AudarStep reduceAudar(AudarSessionState s, AudarSignal signal) {
  if (s.isTerminal) return (state: s, actions: const []);
  return switch (signal) {
    ServerMessage(:final event) => _onEvent(s, event),
    SocketClosed(:final code) => s.phase == AudarPhase.awaitingPolish
        ? _complete(s, s.rawText!)
        : _fail(s, mapAudarErrorCode(code), 'connection closed before final (${code ?? 'no code'})'),
    CommitRequested() => _onCommit(s),
    CancelRequested() => (
        state: s.copyWith(phase: AudarPhase.cancelled),
        actions: const [Fail(ErrorCode.voiceCancelledByUser), CloseSocket()],
      ),
    TimerFired(kind: AudarTimer.finish) =>
      s.phase == AudarPhase.awaitingPolish ? _noop(s) : _fail(s, ErrorCode.connectionTimeout, 'no final from server'),
    // Polish took too long: insert the original and hang up.
    TimerFired(kind: AudarTimer.polish) => s.phase == AudarPhase.awaitingPolish ? _complete(s, s.rawText!) : _noop(s),
    LocalFailure(:final code, :final message) => _fail(s, code, message),
  };
}

AudarStep _noop(AudarSessionState s) => (state: s, actions: const []);

AudarStep _fail(AudarSessionState s, int code, String message) =>
    (state: s.copyWith(phase: AudarPhase.failed), actions: [Fail(code, message), const CloseSocket()]);

AudarStep _complete(AudarSessionState s, String text) => (
      state: s.copyWith(phase: AudarPhase.done),
      actions: [Complete(text, asr: s.rawText ?? text, language: s.language), const CloseSocket()],
    );

AudarStep _onCommit(AudarSessionState s) => switch (s.phase) {
      AudarPhase.connecting when !s.commitPending =>
        (state: s.copyWith(commitPending: true), actions: const [ArmTimer(AudarTimer.finish)]),
      AudarPhase.streaming => (
          state: s.copyWith(phase: AudarPhase.stopping),
          actions: const [SendStop(), ArmTimer(AudarTimer.finish)],
        ),
      _ => _noop(s),
    };

AudarStep _onEvent(AudarSessionState s, AudarEvent e) {
  final polishing = s.phase == AudarPhase.awaitingPolish;
  switch (e) {
    case AudarReady(:final language):
      if (s.phase != AudarPhase.connecting) return _noop(s);
      final next = s.copyWith(
          phase: s.commitPending ? AudarPhase.stopping : AudarPhase.streaming, language: language);
      return (
        state: next,
        actions: [const SendStart(), const FlushBufferedAudio(), if (s.commitPending) const SendStop()],
      );
    case AudarPartial(:final text, :final language):
      if (polishing) return _noop(s);
      final next = s.copyWith(currentPartial: text, language: language);
      return (state: next, actions: [EmitPartial(next.display)]);
    case AudarSegment(:final text, :final index, :final language):
      if (polishing) return _noop(s);
      final i = index ?? (s.segments.isEmpty ? 0 : s.segments.keys.reduce((a, b) => a > b ? a : b) + 1);
      final next = s.copyWith(segments: Map.unmodifiable({...s.segments, i: text}), currentPartial: '', language: language);
      return (state: next, actions: [EmitPartial(next.display)]);
    case AudarFinal(:final text, :final language):
      if (polishing) return _noop(s);
      // Our own CJK-aware join beats `final.text` (space-joined everywhere).
      final raw = s.segments.isNotEmpty ? joinSegments(s.orderedSegments) : text.trim();
      final next = s.copyWith(rawText: raw, language: language);
      if (!s.polishEnabled || raw.isEmpty) return _complete(next, raw);
      return (
        state: next.copyWith(phase: AudarPhase.awaitingPolish),
        actions: const [CancelTimer(AudarTimer.finish), ArmTimer(AudarTimer.polish)],
      );
    case AudarPolished(:final text):
      if (!polishing) return _noop(s);
      return _complete(s, text.trim().isEmpty ? s.rawText! : text);
    case AudarPolishError():
      return polishing ? _complete(s, s.rawText!) : _noop(s);
    case AudarServerError(:final code, :final message):
      // Recognition already succeeded once `final` is in; keep the original.
      return polishing ? _complete(s, s.rawText!) : _fail(s, mapAudarErrorCode(code), message);
    case AudarIgnored():
      return _noop(s);
  }
}

// ============================================================ 3. tokens

typedef AudarHttpResponse = ({int status, String body});

/// One HTTP round trip; injectable so tests can fake the Audar API.
typedef AudarHttp = Future<AudarHttpResponse> Function(String method, Uri url, Map<String, String> headers,
    [String? body]);

Future<AudarHttpResponse> ioHttp(String method, Uri url, Map<String, String> headers, [String? body]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.openUrl(method, url);
    headers.forEach(req.headers.set);
    if (body != null) req.add(utf8.encode(body));
    final res = await req.close();
    return (status: res.statusCode, body: await res.transform(utf8.decoder).join());
  } finally {
    client.close();
  }
}

/// A failed Audar API call: non-2xx status, `code != 0`, or a malformed body.
class AudarApiException implements Exception {
  AudarApiException(this.status, {this.code, this.message = ''});
  final int status;
  final int? code;
  final String message;

  bool get isUnauthorized => status == 401 || status == 403;

  @override
  String toString() =>
      'AudarApiException(HTTP $status${code == null ? '' : ', code $code'}${message.isEmpty ? '' : ': $message'})';
}

/// The `data` object of an Audar `{code, message, data}` reply.
Map<String, Object?> unwrapAudarData(AudarHttpResponse res) {
  Object? json;
  try {
    json = jsonDecode(res.body);
  } on FormatException {
    json = null;
  }
  final code = json is Map && json['code'] is num ? (json['code'] as num).toInt() : null;
  final message = json is Map && json['message'] is String ? json['message'] as String : '';
  if (res.status < 200 || res.status >= 300 || (code != null && code != 0)) {
    throw AudarApiException(res.status, code: code, message: message);
  }
  final data = json is Map ? json['data'] : null;
  if (data is! Map) throw AudarApiException(res.status, code: code, message: 'malformed response');
  return data.cast<String, Object?>();
}

/// Exchanges the caller's credential (Bearer JWT or API key) for a short-lived
/// `stk_` session token (`POST /v1/speech/session-tokens`) and caches it until
/// shortly before expiry.
class AudarTokenProvider {
  AudarTokenProvider({
    required this.apiBase,
    required this.authHeaders,
    this.onUnauthorized,
    this.ttl = const Duration(seconds: 300),
    this.refreshMargin = const Duration(seconds: 30),
    DateTime Function()? clock,
    AudarHttp? http,
  })  : _clock = clock ?? DateTime.now,
        _http = http ?? ioHttp;

  /// Authenticates with a fixed API key (`X-API-Key`), for development.
  factory AudarTokenProvider.apiKey({
    required Uri apiBase,
    required String apiKey,
    DateTime Function()? clock,
    AudarHttp? http,
  }) =>
      AudarTokenProvider(
          apiBase: () => apiBase, authHeaders: () async => {'X-API-Key': apiKey}, clock: clock, http: http);

  /// Read on every request, so a settings change applies immediately.
  final Uri Function() apiBase;

  /// Credential headers; may throw [SttError] (e.g. not signed in).
  final Future<Map<String, String>> Function() authHeaders;

  /// Called once on a 401/403 (e.g. to force a JWT refresh) before retrying.
  final Future<void> Function()? onUnauthorized;
  final Duration ttl;
  final Duration refreshMargin;
  final DateTime Function() _clock;
  final AudarHttp _http;

  ({String token, DateTime expiresAt, Uri base})? _cached;
  Future<String>? _pending;

  Uri get endpoint {
    final base = apiBase();
    return base.replace(path: '${_trimSlash(base.path)}/v1/speech/session-tokens');
  }

  /// A valid token; concurrent callers share one request. Throws [SttError].
  Future<String> token() {
    final c = _cached;
    if (c != null && c.base == apiBase() && _clock().isBefore(c.expiresAt.subtract(refreshMargin))) {
      return Future.value(c.token);
    }
    return _pending ??= _fetch().whenComplete(() => _pending = null);
  }

  /// Drops the cached token (e.g. after the server rejected it with 1008).
  void invalidate() => _cached = null;

  Future<String> _fetch() async {
    final base = apiBase();
    var res = await _send();
    if ((res.status == 401 || res.status == 403) && onUnauthorized != null) {
      await onUnauthorized!();
      res = await _send();
    }
    final Map<String, Object?> data;
    try {
      data = unwrapAudarData(res);
    } on AudarApiException catch (e) {
      throw SttError(e.isUnauthorized ? ErrorCode.authInvalidCredentials : ErrorCode.httpStatusError,
          'session token: $e');
    }
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw SttError(ErrorCode.httpStatusError, 'session token: bad response');
    }
    final now = _clock();
    // Prefer the relative lifetime: immune to clock skew with the server.
    final expiresAt = switch ((data['expires_in'], data['expires_at'])) {
      (num secs, _) => now.add(Duration(seconds: secs.toInt())),
      (_, num epoch) => DateTime.fromMillisecondsSinceEpoch(epoch.toInt() * 1000),
      _ => now.add(ttl),
    };
    _cached = (token: token, expiresAt: expiresAt, base: base);
    return token;
  }

  Future<AudarHttpResponse> _send() async {
    final auth = await authHeaders();
    try {
      return await _http('POST', endpoint, {...auth, 'Content-Type': 'application/json; charset=utf-8'},
          jsonEncode({'ttl': ttl.inSeconds}));
    } catch (e) {
      throw SttError(ErrorCode.networkError, 'session token: $e');
    }
  }
}

// ============================================================ 4. socket

/// Minimal duplex socket the session needs; lets tests plug in a fake.
abstract interface class AudarSocket {
  /// Text frames as [String]; binary frames as [Uint8List]. Done on close.
  Stream<Object> get messages;

  /// Close code once the connection has closed.
  int? get closeCode;
  void sendText(String text);
  void sendBinary(Uint8List data);
  Future<void> close([int? code, String? reason]);
}

typedef AudarSocketConnector = Future<AudarSocket> Function(Uri url);

class IoAudarSocket implements AudarSocket {
  IoAudarSocket(this._ws);
  final WebSocket _ws;

  static Future<AudarSocket> connect(Uri url) async => IoAudarSocket(await WebSocket.connect(url.toString()));

  @override
  Stream<Object> get messages =>
      _ws.map<Object>((m) => m is String ? m : (m is Uint8List ? m : Uint8List.fromList(m as List<int>)));

  @override
  int? get closeCode => _ws.closeCode;

  @override
  void sendText(String text) => _ws.add(text);

  @override
  void sendBinary(Uint8List data) => _ws.add(data);

  @override
  Future<void> close([int? code, String? reason]) => _ws.close(code, reason);
}

// ============================================================ 5. assembly

const _log = Logger('audar');

/// One utterance on the Audar realtime WS. Audio is resampled to 16 kHz
/// locally and buffered until `start` has gone out.
class AudarSttSession implements RecognitionSession {
  AudarSttSession({
    required this.tokens,
    required this.connector,
    required this.wsBase,
    this.codec = 'pcm',
    this.inputSampleRate = 24000,
    this.language,
    this.provider,
    this.hotwords = const [],
    this.polishTimeout = audarPolishTimeout,
    this.finishTimeout = audarFinishTimeout,
  }) : _resampler = PcmResampler(inputSampleRate, audarSampleRate);

  final AudarTokenProvider tokens;
  final AudarSocketConnector connector;
  final Uri wsBase;

  /// Capture codec; anything but `pcm` fails at [start].
  final String codec;
  final int inputSampleRate;

  /// Recognition language (e.g. `zh`); null lets the server auto-detect.
  final String? language;
  final String? provider;
  final List<String> hotwords;
  final Duration polishTimeout;
  final Duration finishTimeout;

  /// Audio kept while waiting for `ready`: 45 s, like the flow session.
  static const maxBufferedBytes = 45 * audarBytesPerSecond;

  final PcmResampler _resampler;
  final _partialCtl = StreamController<String>.broadcast();
  final Queue<Uint8List> _buffer = Queue();
  final Map<AudarTimer, Timer> _timers = {};
  AudarSessionState _state = const AudarSessionState();
  AudarPolishConfig? _polish;
  AudarSocket? _socket;
  StreamSubscription<Object>? _sub;
  int _bufferedBytes = 0;
  bool _started = false, _startSent = false, _committed = false, _disposed = false;
  Completer<RecognitionResult>? _finish;
  RecognitionResult? _result;
  SttError? _error;

  AudarSessionState get state => _state;

  @override
  Stream<String> get partials => _partialCtl.stream;

  @override
  Future<void> start(Map<String, Object?> context) async {
    if (_started) throw StateError('start() called twice');
    _started = true;
    // Audar accepts raw 16-bit PCM only.
    if (codec != 'pcm') throw _failLocally(SttError(ErrorCode.voiceInvalidFormat, 'Audar needs PCM, got $codec'));
    _polish = AudarPolishConfig.fromContext(context, language: language);
    _state = _state.copyWith(polishEnabled: _polish!.enabled);
    final String token;
    try {
      token = await tokens.token();
    } catch (e, st) {
      _log.error('failed to get realtime token', e, st);
      if (_state.isTerminal) return;
      throw _failLocally(e);
    }
    if (_state.isTerminal) return;
    final AudarSocket socket;
    try {
      _log.info('connecting to $wsBase (language=${language ?? 'auto'}, polish=${_polish!.enabled})');
      socket = await connector(
          buildAudarWsUrl(wsBase, token: token, language: language, provider: provider, hotwords: hotwords));
    } catch (e, st) {
      _log.error('websocket connect failed', e, st);
      if (_state.isTerminal) return;
      throw _failLocally(e);
    }
    if (_state.isTerminal) {
      unawaited(socket.close(1000));
      return;
    }
    _socket = socket;
    _log.info('websocket connected');
    _sub = socket.messages.listen(
      (m) {
        if (m is String) {
          final msg = parseAudarMessage(m);
          _log.debug('<- ${msg.runtimeType}');
          _dispatch(ServerMessage(msg));
        }
      },
      // The close that follows decides the outcome.
      onError: (Object e, StackTrace st) => _log.warn('websocket error', e, st),
      onDone: () {
        _log.info('websocket closed (code ${socket.closeCode})');
        _dispatch(SocketClosed(socket.closeCode));
      },
    );
  }

  SttError _failLocally(Object e) {
    final err = e is SttError ? e : SttError(ErrorCode.connectionFailed, '$e');
    _dispatch(LocalFailure(err.code, err.message));
    return err;
  }

  @override
  void sendAudio(List<int> frame) {
    if (_state.isTerminal || _committed) return;
    final pcm = _resampler.convert(frame);
    if (pcm.isEmpty) return;
    if (_startSent) {
      _socket!.sendBinary(pcm);
      return;
    }
    _buffer.add(pcm);
    _bufferedBytes += pcm.length;
    while (_bufferedBytes > maxBufferedBytes && _buffer.length > 1) {
      _bufferedBytes -= _buffer.removeFirst().length;
    }
  }

  /// Sends `stop` and resolves after `final` (and `polished`, when enabled).
  @override
  Future<RecognitionResult> commitAndWait() {
    if (_result case final r?) return Future.value(r);
    if (_error case final e?) return Future.error(e);
    if (_finish case final f?) return f.future;
    final f = _finish = Completer<RecognitionResult>();
    _committed = true;
    _dispatch(const CommitRequested());
    return f.future;
  }

  @override
  Future<void> cancel() async => _dispatch(const CancelRequested());

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _dispatch(const LocalFailure(ErrorCode.sessionTerminated));
    _cancelTimers();
    await _sub?.cancel();
    unawaited(_socket?.close(1000));
    await _partialCtl.close();
  }

  void _dispatch(AudarSignal signal) {
    final step = reduceAudar(_state, signal);
    _state = step.state;
    for (final a in step.actions) {
      _run(a);
    }
    if (_state.isTerminal) _cancelTimers();
  }

  void _run(AudarAction a) {
    switch (a) {
      case SendStart():
        _log.debug('-> start (flushing ${_buffer.length} buffered chunks, $_bufferedBytes bytes)');
        _socket?.sendText(jsonEncode(buildAudarStartFrame(_polish)));
        _startSent = true;
      case FlushBufferedAudio():
        while (_buffer.isNotEmpty) {
          _socket?.sendBinary(_buffer.removeFirst());
        }
        _bufferedBytes = 0;
      case SendStop():
        _log.debug('-> stop');
        _socket?.sendText(jsonEncode({'type': 'stop'}));
      case EmitPartial(:final text):
        if (!_partialCtl.isClosed) _partialCtl.add(text);
      case ArmTimer(:final kind):
        _timers.remove(kind)?.cancel();
        _timers[kind] = Timer(kind == AudarTimer.polish ? polishTimeout : finishTimeout, () {
          _timers.remove(kind);
          _dispatch(TimerFired(kind));
        });
      case CancelTimer(:final kind):
        _timers.remove(kind)?.cancel();
      case Complete(:final text, :final asr, :final language):
        _settle(result: RecognitionResult(text: text, asr: asr, hasVoice: asr.isNotEmpty, language: language));
      case Fail(:final code, :final message):
        _log.warn('session failed: $code $message');
        if (code == ErrorCode.authInvalidCredentials) tokens.invalidate();
        _settle(error: SttError(code, message));
      case CloseSocket(:final code):
        unawaited(_socket?.close(code));
    }
  }

  void _settle({RecognitionResult? result, SttError? error}) {
    if (_result != null || _error != null) return;
    _result = result;
    _error = error;
    final f = _finish;
    if (f == null || f.isCompleted) return;
    if (result != null) {
      f.complete(result);
    } else {
      f.completeError(error!);
    }
  }

  void _cancelTimers() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }
}
