import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/audio/two_track_mixer.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../stt/audar_stt_session.dart';
import '../stt/recognition_session.dart' show SttError;
import 'meeting_models.dart' show SpeakerSide;

export 'meeting_models.dart' show SpeakerSide;

const _log = Logger('meeting-live');

/// A finished sentence of the live transcript. [startMs] is the recording
/// time when its first words appeared (on-device: when the turn started).
@immutable
class LiveSegment {
  const LiveSegment({
    required this.startMs,
    required this.text,
    this.endMs,
    this.speaker,
    this.track,
  });
  final int startMs;
  final String text;

  /// When the turn ended (on-device transcripts only).
  final int? endMs;

  /// Speaker label (`speaker_0`, `you`, `others`…); null when the transcript
  /// has no speakers (the cloud preview).
  final String? speaker;

  /// Recorded track the line came from (`mic` or `system`), on-device only.
  final String? track;
}

enum LiveStatus { connecting, live, reconnecting, unavailable, stopped }

/// Where speaker labels come from during an on-device meeting.
enum SpeakerLabels {
  /// No speakers (the cloud preview, or not decided yet).
  none,

  /// The speaker model is loading; lines get labels once it is ready.
  loading,

  /// Individual speakers from the speaker model.
  speakers,

  /// Only "You" and "Others", from which track the voice came on (the
  /// speaker model is not installed, or stopped working).
  youAndOthers,
}

@immutable
class LiveTranscript {
  const LiveTranscript({
    this.segments = const [],
    this.partial = '',
    this.partialStartMs,
    this.partialSpeaker,
    this.status = LiveStatus.connecting,
    this.errorCode,
    this.labels = SpeakerLabels.none,
    this.sides = const {},
    this.speakerModelFailed = false,
  });
  final List<LiveSegment> segments;

  /// Sentence still being recognised (replace, not append).
  final String partial;
  final int? partialStartMs;

  /// Who is saying [partial] (on-device).
  final String? partialSpeaker;
  final LiveStatus status;

  /// Why the live transcript is [LiveStatus.unavailable].
  final int? errorCode;

  /// How speakers are being told apart (on-device).
  final SpeakerLabels labels;

  /// Speaker label → where their voice came from, once known.
  final Map<String, SpeakerSide> sides;

  /// The speaker model is installed but could not be used for this meeting
  /// (labels fell back to "You" / "Others").
  final bool speakerModelFailed;

  bool get isEmpty => segments.isEmpty && partial.isEmpty;

  LiveTranscript copyWith({
    List<LiveSegment>? segments,
    String? partial,
    int? partialStartMs,
    bool clearPartialStart = false,
    String? partialSpeaker,
    bool clearPartialSpeaker = false,
    LiveStatus? status,
    int? errorCode,
    SpeakerLabels? labels,
    Map<String, SpeakerSide>? sides,
    bool? speakerModelFailed,
  }) => LiveTranscript(
    segments: segments ?? this.segments,
    partial: partial ?? this.partial,
    partialStartMs: clearPartialStart
        ? null
        : partialStartMs ?? this.partialStartMs,
    partialSpeaker: clearPartialSpeaker
        ? null
        : partialSpeaker ?? this.partialSpeaker,
    status: status ?? this.status,
    errorCode: errorCode ?? this.errorCode,
    labels: labels ?? this.labels,
    sides: sides ?? this.sides,
    speakerModelFailed: speakerModelFailed ?? this.speakerModelFailed,
  );
}

/// The live transcript shown while a meeting records: the Audar cloud
/// preview ([MeetingLiveTranscriber]) or the on-device transcript.
abstract interface class MeetingTranscriber
    implements ValueListenable<LiveTranscript> {
  void start();

  /// The next stretch of recorded audio (both tracks, 16 kHz).
  void addAudio(MeetingAudio audio);
  void pause();
  void resume();

  /// Finishes the last sentences; completes when the transcript is final.
  Future<void> stop();
  void dispose();
}

/// Live transcript while a meeting records, on the Audar realtime WS.
///
/// It is a preview only — the notes are made from the uploaded recording — so
/// it never fails the meeting: a dropped connection is re-opened (1 s, 2 s, …
/// up to 30 s) and only auth/quota errors give up. The server ends a session
/// after 60 s without input, so while paused a short silence frame goes out
/// every [keepAliveEvery].
class MeetingLiveTranscriber extends ValueNotifier<LiveTranscript>
    implements MeetingTranscriber {
  MeetingLiveTranscriber({
    required this.tokens,
    required this.connector,
    required this.wsBase,
    required this.elapsedMs,
    this.language,
    this.keepAliveEvery = const Duration(seconds: 15),
    this.finalTimeout = const Duration(seconds: 8),
  }) : super(const LiveTranscript());

  final AudarTokenProvider tokens;
  final AudarSocketConnector connector;
  final Uri wsBase;

  /// Current recording position, used to time-stamp sentences.
  final int Function() elapsedMs;
  final String? language;
  final Duration keepAliveEvery;
  final Duration finalTimeout;

  AudarSocket? _socket;
  StreamSubscription<Object>? _sub;
  bool _started = false, _stopping = false, _closed = false, _paused = false;
  int _attempt = 0;
  Timer? _retryTimer, _keepAlive;
  Completer<void>? _finalSeen;

  /// Server segment index → our sentence (per connection).
  final Map<int, int> _partialStart = {};

  @override
  void start() {
    if (_started) return;
    _started = true;
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (_closed || _stopping) return;
    _startSent = false;
    _partialStart.clear();
    try {
      final token = await tokens.token();
      if (_closed || _stopping) return;
      final socket = await connector(
        buildAudarWsUrl(wsBase, token: token, language: language),
      );
      if (_closed || _stopping) {
        unawaited(socket.close(1000));
        return;
      }
      _socket = socket;
      _sub = socket.messages.listen(
        (m) {
          if (m is String) _onMessage(socket, parseAudarMessage(m));
        },
        onError: (Object e, StackTrace st) =>
            _log.warn('websocket error', e, st),
        onDone: () => _onClosed(socket),
      );
    } catch (e, st) {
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

  bool _startSent = false;

  void _onMessage(AudarSocket socket, AudarEvent e) {
    if (!identical(socket, _socket)) return;
    switch (e) {
      case AudarReady():
        socket.sendText(jsonEncode({'type': 'start'}));
        _startSent = true;
        _attempt = 0;
        value = value.copyWith(status: LiveStatus.live);
        if (_paused) _armKeepAlive();
        if (_stopping) socket.sendText(jsonEncode({'type': 'stop'}));
      case AudarPartial(:final text, :final segment):
        final key = segment ?? -1;
        final start = _partialStart.putIfAbsent(key, elapsedMs);
        value = value.copyWith(partial: text, partialStartMs: start);
      case AudarSegment(:final text, :final index):
        final start =
            _partialStart.remove(index ?? -1) ??
            value.partialStartMs ??
            elapsedMs();
        final t = text.trim();
        value = value.copyWith(
          segments: t.isEmpty
              ? null
              : [...value.segments, LiveSegment(startMs: start, text: t)],
          partial: '',
          clearPartialStart: true,
        );
      case AudarFinal():
        // Promote whatever was still partial.
        if (value.partial.trim().isNotEmpty) {
          value = value.copyWith(
            segments: [
              ...value.segments,
              LiveSegment(
                startMs: value.partialStartMs ?? elapsedMs(),
                text: value.partial.trim(),
              ),
            ],
            partial: '',
            clearPartialStart: true,
          );
        }
        _finalSeen?.complete();
        _finalSeen = null;
      case AudarServerError(:final code, :final message):
        _log.warn('server error $code $message');
        if (code == 1008 || code == 402) {
          if (code == 1008) tokens.invalidate();
          _giveUp(mapAudarErrorCode(code));
        }
      case AudarIgnored():
        break;
    }
  }

  void _onClosed(AudarSocket socket) {
    if (!identical(socket, _socket)) return;
    _log.info('websocket closed (code ${socket.closeCode})');
    _socket = null;
    _startSent = false;
    _keepAlive?.cancel();
    unawaited(_sub?.cancel());
    _sub = null;
    _finalSeen?.complete();
    _finalSeen = null;
    if (value.status == LiveStatus.unavailable) return;
    if (socket.closeCode == 1008) {
      _giveUp(ErrorCode.authInvalidCredentials);
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed || _stopping || value.status == LiveStatus.unavailable) return;
    // Keep the half-said sentence: it would otherwise vanish on reconnect.
    if (value.partial.trim().isNotEmpty) {
      value = value.copyWith(
        segments: [
          ...value.segments,
          LiveSegment(
            startMs: value.partialStartMs ?? elapsedMs(),
            text: value.partial.trim(),
          ),
        ],
        partial: '',
        clearPartialStart: true,
      );
    }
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
    value = value.copyWith(status: LiveStatus.unavailable, errorCode: code);
    final s = _socket;
    _socket = null;
    unawaited(_sub?.cancel());
    unawaited(s?.close(1000));
  }

  /// The mix of both tracks, already at the 16 kHz the service takes.
  @override
  void addAudio(MeetingAudio audio) {
    if (_paused || _stopping || _closed) return;
    if (audio.mix.isEmpty || !_startSent) return;
    _socket?.sendBinary(audio.mix);
  }

  /// Audio stops: keep the connection open with silence frames.
  @override
  void pause() {
    _paused = true;
    _armKeepAlive();
  }

  @override
  void resume() {
    _paused = false;
    _keepAlive?.cancel();
  }

  void _armKeepAlive() {
    _keepAlive?.cancel();
    _keepAlive = Timer.periodic(keepAliveEvery, (_) {
      // 100 ms of silence.
      if (_startSent) _socket?.sendBinary(Uint8List(audarBytesPerSecond ~/ 10));
    });
  }

  /// Sends `stop` and waits (at most [finalTimeout]) for the last sentence.
  @override
  Future<void> stop() async {
    if (_stopping || _closed) return;
    _stopping = true;
    _retryTimer?.cancel();
    _keepAlive?.cancel();
    final socket = _socket;
    if (socket != null && _startSent) {
      final seen = _finalSeen = Completer<void>();
      socket.sendText(jsonEncode({'type': 'stop'}));
      await seen.future.timeout(finalTimeout, onTimeout: () {});
    }
    if (value.partial.trim().isNotEmpty) {
      value = value.copyWith(
        segments: [
          ...value.segments,
          LiveSegment(
            startMs: value.partialStartMs ?? elapsedMs(),
            text: value.partial.trim(),
          ),
        ],
        partial: '',
        clearPartialStart: true,
      );
    }
    if (value.status != LiveStatus.unavailable) {
      value = value.copyWith(status: LiveStatus.stopped);
    }
    await _shut();
  }

  Future<void> _shut() async {
    final s = _socket;
    _socket = null;
    // Fire-and-forget: a cancel future may never complete on a closed socket.
    unawaited(_sub?.cancel());
    _sub = null;
    unawaited(s?.close(1000));
  }

  @override
  void dispose() {
    _closed = true;
    _retryTimer?.cancel();
    _keepAlive?.cancel();
    unawaited(_shut());
    super.dispose();
  }
}
