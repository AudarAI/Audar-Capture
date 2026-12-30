import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/audio/pcm_resampler.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../meetings/live_transcriber.dart' show LiveStatus;
import '../stt/audar_stt_session.dart';
import '../stt/recognition_session.dart' show SttError;

export '../meetings/live_transcriber.dart' show LiveStatus;

const _log = Logger('live-translate');

// ============================================================== 1. parsing

/// One server frame of either Audar realtime endpoint:
///
/// - `/v1/speech/audio/translations/ws` (translation on): `ready`,
///   `stt_partial`, `stt_segment`, `translation_complete`, `segment_complete`,
///   `pipeline_complete`, `error` (with `stage` when only one segment's
///   translation or TTS failed), and the gateway's untyped
///   `{code, message}` auth / balance rejections;
/// - `/v1/speech/audio/transcriptions/ws` (translation off): `ready`,
///   `partial`, `segment`, `final`, `error`.
sealed class LtEvent {
  const LtEvent();
}

final class LtReady extends LtEvent {
  const LtReady();
}

/// The sentence being spoken so far (replace, not append).
final class LtPartial extends LtEvent {
  const LtPartial(this.text, {this.segment});
  final String text;
  final int? segment;
}

/// A finished sentence.
final class LtSegment extends LtEvent {
  const LtSegment(this.text, {this.index, this.language});
  final String text;
  final int? index;
  final String? language;
}

/// The translation of sentence [index].
final class LtTranslated extends LtEvent {
  const LtTranslated(this.text, {this.index});
  final String text;
  final int? index;
}

/// Sentence [index] is fully processed; [translated] is empty when its
/// translation failed.
final class LtSegmentDone extends LtEvent {
  const LtSegmentDone({this.index, this.translated = ''});
  final int? index;
  final String translated;
}

/// Everything after `stop` has been sent (`pipeline_complete` / `final`).
final class LtComplete extends LtEvent {
  const LtComplete();
}

final class LtError extends LtEvent {
  const LtError({this.code, this.message = '', this.stage, this.index});
  final int? code;
  final String message;

  /// `translation` / `tts`: only that sentence failed, the session goes on.
  final String? stage;
  final int? index;
}

final class LtIgnored extends LtEvent {
  const LtIgnored(this.type);
  final String type;
}

/// Parses one server text frame. Never throws.
LtEvent parseLtMessage(String frame) {
  final Object? decoded;
  try {
    decoded = jsonDecode(frame);
  } on FormatException {
    return const LtIgnored('malformed');
  }
  if (decoded is! Map) return const LtIgnored('malformed');
  final Map m = decoded;
  String text(String k) => m[k] is String ? m[k] as String : '';
  String? str(String k) =>
      m[k] is String && (m[k] as String).isNotEmpty ? m[k] as String : null;
  int? integer(String k) => switch (m[k]) {
    num n => n.toInt(),
    String s => int.tryParse(s),
    _ => null,
  };

  return switch (m['type']) {
    'ready' => const LtReady(),
    'stt_partial' ||
    'partial' => LtPartial(text('text'), segment: integer('segment')),
    'stt_segment' || 'segment' => LtSegment(
      text('text'),
      index: integer('segment_index'),
      language: str('language'),
    ),
    'translation_complete' => LtTranslated(
      text('text'),
      index: integer('segment_index'),
    ),
    'segment_complete' => LtSegmentDone(
      index: integer('segment_index'),
      translated: text('translated_text'),
    ),
    'pipeline_complete' || 'final' => const LtComplete(),
    'error' => LtError(
      code: integer('code'),
      message: text('message'),
      stage: str('stage'),
      index: integer('segment_index'),
    ),
    // The gateway rejects a bad token or an empty balance with an untyped frame.
    null when m['code'] != null => LtError(
      code: integer('code'),
      message: text('message'),
    ),
    final String t => LtIgnored(t),
    _ => const LtIgnored('malformed'),
  };
}

/// `wss://<host>/v1/speech/audio/translations/ws?token=…&target_lang=…`.
/// TTS is switched off: only the text is shown.
Uri buildAudarTranslationWsUrl(
  Uri wsBase, {
  required String token,
  required String targetLanguage,
  String? sourceLanguage,
}) => wsBase.replace(
  path:
      '${wsBase.path.replaceAll(RegExp(r'/+$'), '')}/v1/speech/audio/translations/ws',
  queryParameters: {
    'token': token,
    'target_lang': targetLanguage,
    if (sourceLanguage case final s? when s.isNotEmpty) 'source_lang': s,
    'tts_enabled': 'false',
  },
);

/// RMS level of s16le audio in dBFS (−120 for silence).
double pcmDbfs(Uint8List pcm) {
  final v = ByteData.sublistView(pcm);
  final n = pcm.length ~/ 2;
  if (n == 0) return -120;
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    final x = v.getInt16(i * 2, Endian.little) / 32768;
    sum += x * x;
  }
  final rms = math.sqrt(sum / n);
  return rms <= 0 ? -120 : math.max(-120, 20 * math.log(rms) / math.ln10);
}

/// A frame for the log with what was said replaced by its length.
String _shape(String frame) {
  try {
    final m = jsonDecode(frame);
    if (m is! Map) return 'non-object';
    return jsonEncode({
      for (final e in m.entries)
        e.key: switch (e.key) {
          'text' ||
          'source_text' ||
          'translated_text' ||
          'audio' => '<${'${e.value}'.length} chars>',
          _ => e.value,
        },
    });
  } on FormatException {
    return 'malformed (${frame.length} chars)';
  }
}

// ================================================================ 2. state

/// A finished sentence and, when translation is on, its translation.
@immutable
class LtRow {
  const LtRow({
    required this.id,
    required this.startMs,
    required this.text,
    this.translation,
    this.pending = false,
  });
  final int id;

  /// Session time when its first words appeared.
  final int startMs;
  final String text;
  final String? translation;

  /// A translation is still on its way.
  final bool pending;

  LtRow resolved(String? translation) => LtRow(
    id: id,
    startMs: startMs,
    text: text,
    translation: translation == null || translation.trim().isEmpty
        ? null
        : translation.trim(),
  );
}

@immutable
class LiveTranslation {
  const LiveTranslation({
    this.rows = const [],
    this.partial = '',
    this.partialStartMs,
    this.targetLanguage = '',
    this.status = LiveStatus.connecting,
    this.errorCode,
  });

  final List<LtRow> rows;

  /// Sentence still being recognised.
  final String partial;
  final int? partialStartMs;

  /// `''` = translation off (transcript only).
  final String targetLanguage;
  final LiveStatus status;
  final int? errorCode;

  bool get isEmpty => rows.isEmpty && partial.trim().isEmpty;
  bool get translating => rows.any((r) => r.pending);

  LiveTranslation copyWith({
    List<LtRow>? rows,
    String? partial,
    int? partialStartMs,
    bool clearPartialStart = false,
    String? targetLanguage,
    LiveStatus? status,
    int? errorCode,
  }) => LiveTranslation(
    rows: rows ?? this.rows,
    partial: partial ?? this.partial,
    partialStartMs: clearPartialStart
        ? null
        : partialStartMs ?? this.partialStartMs,
    targetLanguage: targetLanguage ?? this.targetLanguage,
    status: status ?? this.status,
    errorCode: errorCode ?? this.errorCode,
  );
}

// ============================================================= 3. session

/// One WebSocket. A connection being replaced (language switch) keeps
/// receiving until its last sentences are translated.
class _Conn {
  _Conn(this.socket, this.target);
  final AudarSocket socket;
  final String target;
  StreamSubscription<Object>? sub;
  bool ready = false;
  bool draining = false;
  String partial = '';
  int? partialStart;

  /// Server segment index → row id.
  final Map<int, int> rows = {};
  final Map<int, int> partialStarts = {};
  int nextIndex = 0;
  Completer<void>? done;
  Timer? drainTimer;

  /// Diagnostics: audio sent (and how much of it was louder than −40 dBFS,
  /// i.e. likely speech), its peak, and frames received by type.
  int audioBytes = 0;
  int loudBytes = 0;
  double peakDb = -120;
  final Map<String, int> frames = {};

  void sent(Uint8List pcm) {
    socket.sendBinary(pcm);
    audioBytes += pcm.length;
    final db = pcmDbfs(pcm);
    if (db > peakDb) peakDb = db;
    if (db >= -40) loudBytes += pcm.length;
  }

  String get summary =>
      '${target.isEmpty ? 'transcription' : 'translation→$target'}: '
      'sent ${(audioBytes / audarBytesPerSecond).toStringAsFixed(1)}s of audio '
      '(${(loudBytes / audarBytesPerSecond).toStringAsFixed(1)}s above −40 dBFS, peak ${peakDb.toStringAsFixed(0)} dBFS), '
      'received $frames';
}

/// Live Translation on the Audar realtime endpoints: microphone audio in,
/// finished sentences with their translations out.
///
/// - translation on → `translations/ws` (`target_lang`, TTS off);
///   translation off → `transcriptions/ws`;
/// - [setTargetLanguage] opens a new connection for the new language right
///   away; the old one gets `stop` and keeps translating what it already heard;
/// - a dropped connection is re-opened (1 s, 2 s, … up to 30 s); only
///   auth/quota errors give up;
/// - while paused a short silence frame goes out every [keepAliveEvery] so
///   the server does not end the session.
class LiveTranslator extends ValueNotifier<LiveTranslation> {
  LiveTranslator({
    required this.tokens,
    required this.connector,
    required this.wsBase,
    required this.elapsedMs,
    String targetLanguage = '',
    this.sourceLanguage,
    this.inputSampleRate = 24000,
    this.keepAliveEvery = const Duration(seconds: 15),
    this.finishTimeout = const Duration(seconds: 12),
  }) : super(LiveTranslation(targetLanguage: targetLanguage));

  final AudarTokenProvider tokens;
  final AudarSocketConnector connector;
  final Uri wsBase;
  final int Function() elapsedMs;
  final String? sourceLanguage;
  final int inputSampleRate;
  final Duration keepAliveEvery;

  /// How long [stop] waits for the last translations.
  final Duration finishTimeout;

  _Conn? _active;
  final Set<_Conn> _draining = {};
  late final PcmResampler _resampler = PcmResampler(
    inputSampleRate,
    audarSampleRate,
  );

  /// 16 kHz audio heard while no connection is ready (connecting, switching
  /// language, reconnecting); sent as soon as one is, so the first words are
  /// not lost. Capped at [maxBufferedAudio], oldest dropped.
  final Queue<Uint8List> _pending = Queue();
  int _pendingBytes = 0;

  /// The most audio kept while no connection is ready.
  static const maxBufferedAudio = Duration(seconds: 30);
  bool _started = false, _stopping = false, _closed = false, _paused = false;
  int _attempt = 0;
  int _connectSeq = 0;
  int _nextRowId = 0;
  Timer? _retryTimer, _keepAlive;

  String get targetLanguage => value.targetLanguage;

  void start() {
    if (_started) return;
    _started = true;
    unawaited(_connect());
  }

  /// Switches the translation language; `''` turns translation off.
  void setTargetLanguage(String lang) {
    if (lang == value.targetLanguage) return;
    value = value.copyWith(targetLanguage: lang);
    if (!_started ||
        _stopping ||
        _closed ||
        value.status == LiveStatus.unavailable) {
      return;
    }
    _log.info('target language → ${lang.isEmpty ? 'off' : lang}');
    final old = _active;
    _active = null;
    if (old != null) _drain(old);
    _retryTimer?.cancel();
    _attempt = 0;
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (_closed || _stopping) return;
    final seq = ++_connectSeq;
    final target = value.targetLanguage;
    try {
      final t0 = DateTime.now();
      final token = await tokens.token();
      final tokenMs = DateTime.now().difference(t0).inMilliseconds;
      if (_closed || _stopping || seq != _connectSeq) return;
      final url = target.isEmpty
          ? buildAudarWsUrl(wsBase, token: token, language: sourceLanguage)
          : buildAudarTranslationWsUrl(
              wsBase,
              token: token,
              targetLanguage: target,
              sourceLanguage: sourceLanguage,
            );
      final socket = await connector(url);
      if (_closed || _stopping || seq != _connectSeq) {
        unawaited(socket.close(1000));
        return;
      }
      final conn = _active = _Conn(socket, target);
      _log.info(
        'connected to ${url.path} (target ${target.isEmpty ? 'off' : target}; '
        'token ${tokenMs}ms, connect ${DateTime.now().difference(t0).inMilliseconds - tokenMs}ms)',
      );
      conn.sub = socket.messages.listen(
        (m) {
          if (m is! String) return;
          final e = parseLtMessage(m);
          final type = switch (e) {
            LtIgnored(:final type) => type,
            _ => e.runtimeType.toString(),
          };
          conn.frames.update(type, (n) => n + 1, ifAbsent: () => 1);
          // The first of each kind is enough to see what the server speaks.
          if (conn.frames[type] == 1) {
            _log.info('first $type frame: ${_shape(m)}');
          }
          _onMessage(conn, e);
        },
        onError: (Object e, StackTrace st) =>
            _log.warn('websocket error', e, st),
        onDone: () => _onClosed(conn),
      );
    } catch (e, st) {
      if (seq != _connectSeq) return;
      _log.warn('connect failed', e, st);
      if (e is SttError &&
          (e.code == ErrorCode.authInvalidCredentials ||
              e.code == ErrorCode.authExpired)) {
        _giveUp(e.code);
      } else {
        _scheduleRetry();
      }
    }
  }

  void _onMessage(_Conn c, LtEvent e) {
    switch (e) {
      case LtReady():
        _log.info('ready; streaming audio');
        // Only the transcription endpoint waits for `start`.
        if (c.target.isEmpty) c.socket.sendText(jsonEncode({'type': 'start'}));
        c.ready = true;
        if (identical(c, _active)) {
          if (_pending.isNotEmpty) {
            _log.info(
              'sending ${(_pendingBytes / audarBytesPerSecond).toStringAsFixed(1)}s of audio heard while connecting',
            );
            while (_pending.isNotEmpty) {
              c.sent(_pending.removeFirst());
            }
            _pendingBytes = 0;
          }
          _attempt = 0;
          value = value.copyWith(status: LiveStatus.live);
          if (_paused) _armKeepAlive();
        }
      case LtPartial(:final text, :final segment):
        final start = c.partialStarts.putIfAbsent(
          segment ?? c.nextIndex,
          elapsedMs,
        );
        c.partial = text;
        c.partialStart = start;
        _publishPartial();
      case LtSegment(:final text, :final index):
        final i = index ?? c.nextIndex;
        c.nextIndex = i + 1;
        final start =
            c.partialStarts.remove(i) ?? c.partialStart ?? elapsedMs();
        c.partial = '';
        c.partialStart = null;
        final t = text.trim();
        if (t.isNotEmpty) {
          final id = _nextRowId++;
          c.rows[i] = id;
          value = value.copyWith(
            rows: [
              ...value.rows,
              LtRow(
                id: id,
                startMs: start,
                text: t,
                pending: c.target.isNotEmpty,
              ),
            ],
          );
        }
        _publishPartial();
      case LtTranslated(:final text, :final index):
        _resolve(c, index, text);
      case LtSegmentDone(:final index, :final translated):
        final id = c.rows[index];
        if (id != null && value.rows.any((r) => r.id == id && r.pending)) {
          _resolve(c, index, translated);
        }
      case LtComplete():
        _settleConn(c);
        c.done?.complete();
        c.done = null;
        if (c.draining) unawaited(_closeConn(c));
      case LtError(:final code, :final message, :final stage, :final index):
        _log.warn('server error ${code ?? ''} ${stage ?? ''} $message');
        if (stage == 'translation') {
          _resolve(c, index, null);
        } else if (stage == null &&
            (code == 1008 || code == 402) &&
            identical(c, _active)) {
          if (code == 1008) tokens.invalidate();
          _giveUp(mapAudarErrorCode(code));
        }
      case LtIgnored():
        break;
    }
  }

  void _resolve(_Conn c, int? index, String? translation) {
    final id = c.rows[index];
    if (id == null) return;
    value = value.copyWith(
      rows: [
        for (final r in value.rows) r.id == id ? r.resolved(translation) : r,
      ],
    );
  }

  /// Shows the active connection's partial, or a draining one's.
  void _publishPartial() {
    final c = [
      ?_active,
      ..._draining,
    ].where((c) => c.partial.trim().isNotEmpty).firstOrNull;
    value = c == null
        ? value.copyWith(partial: '', clearPartialStart: true)
        : value.copyWith(partial: c.partial, partialStartMs: c.partialStart);
  }

  /// Keeps what a finished connection still owed: its half-said sentence and
  /// rows whose translation will not come any more.
  void _settleConn(_Conn c) {
    final ids = c.rows.values.toSet();
    var rows = [
      for (final r in value.rows)
        ids.contains(r.id) && r.pending ? r.resolved(null) : r,
    ];
    if (c.partial.trim().isNotEmpty) {
      rows = [
        ...rows,
        LtRow(
          id: _nextRowId++,
          startMs: c.partialStart ?? elapsedMs(),
          text: c.partial.trim(),
        ),
      ];
    }
    c.partial = '';
    c.partialStart = null;
    c.rows.clear();
    value = value.copyWith(rows: rows);
    _publishPartial();
  }

  void _drain(_Conn c) {
    c.draining = true;
    _draining.add(c);
    if (c.ready) {
      try {
        c.socket.sendText(jsonEncode({'type': 'stop'}));
      } catch (_) {}
      // Give it a while to translate what it already heard.
      c.drainTimer = Timer(finishTimeout, () {
        if (!_closed && _draining.contains(c)) unawaited(_closeConn(c));
      });
    } else {
      unawaited(_closeConn(c));
    }
  }

  Future<void> _closeConn(_Conn c) async {
    _log.info('closing connection — ${c.summary}');
    c.drainTimer?.cancel();
    _draining.remove(c);
    _settleConn(c);
    c.done?.complete();
    c.done = null;
    unawaited(c.sub?.cancel());
    unawaited(c.socket.close(1000));
  }

  void _onClosed(_Conn c) {
    _log.info('websocket closed (code ${c.socket.closeCode}) — ${c.summary}');
    unawaited(c.sub?.cancel());
    c.done?.complete();
    c.done = null;
    if (!identical(c, _active)) {
      _draining.remove(c);
      _settleConn(c);
      return;
    }
    _active = null;
    _keepAlive?.cancel();
    _settleConn(c);
    if (value.status == LiveStatus.unavailable || _stopping || _closed) return;
    if (c.socket.closeCode == 1008) {
      _giveUp(ErrorCode.authInvalidCredentials);
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed || _stopping || value.status == LiveStatus.unavailable) return;
    _attempt++;
    final delay = Duration(
      seconds: _attempt <= 1 ? 1 : (1 << (_attempt - 1)).clamp(1, 30),
    );
    value = value.copyWith(status: LiveStatus.reconnecting);
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => unawaited(_connect()));
  }

  void _giveUp(int code) {
    _retryTimer?.cancel();
    _keepAlive?.cancel();
    final c = _active;
    _active = null;
    if (c != null) unawaited(_closeConn(c));
    value = value.copyWith(status: LiveStatus.unavailable, errorCode: code);
  }

  /// Audio in the capture format (s16le at [inputSampleRate]).
  void addAudio(Uint8List pcm) {
    if (_paused || _stopping || _closed) return;
    final out = _resampler.convert(pcm);
    if (out.isEmpty || value.status == LiveStatus.unavailable) return;
    final c = _active;
    if (c != null && c.ready) {
      c.sent(out);
      return;
    }
    _pending.addLast(out);
    _pendingBytes += out.length;
    final cap = maxBufferedAudio.inSeconds * audarBytesPerSecond;
    while (_pendingBytes > cap && _pending.isNotEmpty) {
      _pendingBytes -= _pending.removeFirst().length;
    }
  }

  void pause() {
    _paused = true;
    _armKeepAlive();
  }

  void resume() {
    _paused = false;
    _keepAlive?.cancel();
  }

  void _armKeepAlive() {
    _keepAlive?.cancel();
    _keepAlive = Timer.periodic(keepAliveEvery, (_) {
      final c = _active;
      // 100 ms of silence.
      if (c != null && c.ready) {
        c.socket.sendBinary(Uint8List(audarBytesPerSecond ~/ 10));
      }
    });
  }

  /// Sends `stop` and waits (at most [finishTimeout]) for the last sentences
  /// and their translations.
  Future<void> stop() async {
    if (_stopping || _closed) return;
    _stopping = true;
    if (_pendingBytes > 0) {
      _log.warn(
        'stopped before any connection was ready: '
        '${(_pendingBytes / audarBytesPerSecond).toStringAsFixed(1)}s of audio never sent',
      );
      _pending.clear();
      _pendingBytes = 0;
    }
    _retryTimer?.cancel();
    _keepAlive?.cancel();
    final waits = <Future<void>>[];
    for (final c in [?_active, ..._draining]) {
      final done = c.done ??= Completer<void>();
      waits.add(done.future);
      if (identical(c, _active)) {
        if (c.ready) {
          try {
            c.socket.sendText(jsonEncode({'type': 'stop'}));
          } catch (_) {
            done.complete();
          }
        } else {
          done.complete();
        }
      }
    }
    await Future.wait(waits).timeout(finishTimeout, onTimeout: () => const []);
    for (final c in [?_active, ..._draining]) {
      await _closeConn(c);
    }
    _active = null;
    if (value.status != LiveStatus.unavailable) {
      value = value.copyWith(status: LiveStatus.stopped);
    }
  }

  @override
  void dispose() {
    _closed = true;
    _retryTimer?.cancel();
    _keepAlive?.cancel();
    for (final c in [?_active, ..._draining]) {
      c.drainTimer?.cancel();
      unawaited(c.sub?.cancel());
      unawaited(c.socket.close(1000));
    }
    _active = null;
    _draining.clear();
    super.dispose();
  }
}
