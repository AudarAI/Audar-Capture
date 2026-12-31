import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/dictation/middle_result_gate.dart';
import '../../core/dictation/session_rules.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../../platform/platform_services.dart';
import '../stt/recognition_session.dart';

const _log = Logger('dictation');

enum DictationPhase {
  idle,
  opening,
  recording,
  thinking,
  done,
  popup,
  cancelled,
  error,
}

@immutable
class DictationStatus {
  const DictationStatus({
    this.phase = DictationPhase.idle,
    this.mode = VoiceMode.dictation,
    this.level = 0,
    this.partial = '',
    this.text,
    this.error,
    this.cloudFallback = false,
  });

  final DictationPhase phase;
  final String mode;
  final double level;
  final String partial;
  final String? text;
  final ErrorResponse? error;

  /// "On this Mac" is chosen, but this utterance goes to Audar Cloud. Set
  /// while it is captured and recognised.
  final bool cloudFallback;

  DictationStatus copyWith({
    DictationPhase? phase,
    double? level,
    String? partial,
  }) => DictationStatus(
    phase: phase ?? this.phase,
    mode: mode,
    level: level ?? this.level,
    partial: partial ?? this.partial,
    text: text,
    error: error,
    cloudFallback: cloudFallback,
  );
}

/// Creates the (Audar) recognition session for one utterance.
typedef SessionFactory = RecognitionSession Function(
  String sessionId,
  String codec,
);

class DictationSettings {
  const DictationSettings({
    this.dictationEnabled = true,
    this.agentModeEnabled = true,
    this.showMiddleResult = true,
    this.microphoneId,
  });
  final bool dictationEnabled;
  final bool agentModeEnabled;
  final bool showMiddleResult;

  /// Input device to record from (`record` device id); null = system default.
  final String? microphoneId;
}

/// A recognised utterance: its text and how long the user was recording.
typedef DictationResult = ({String text, int durationMs});

/// Hold-to-talk / toggle state machine (SPEC D-1..D-4).
class DictationController extends ValueNotifier<DictationStatus> {
  DictationController({
    required this.capture,
    required this.inserter,
    required this.createSession,
    required this.settings,
    required this.contextProvider,
    this.cloudFallback,
    DateTime Function()? clock,
    String Function()? newSessionId,
    this.settleAfter = const Duration(milliseconds: 2500),
    this.errorSettleAfter = const Duration(seconds: 6),
  }) : _clock = clock ?? DateTime.now,
       _newSessionId = newSessionId ?? _defaultSessionId,
       super(const DictationStatus());

  final AudioCapture capture;
  final TextInserter inserter;
  final SessionFactory createSession;

  /// Whether [createSession] uses the cloud in place of the on-device engine.
  /// Read together with it, once per utterance.
  final bool Function()? cloudFallback;
  DictationSettings Function() settings;
  final Future<Map<String, Object?>> Function() contextProvider;
  final DateTime Function() _clock;
  final String Function() _newSessionId;

  final _askAudar = StreamController<void>.broadcast();
  final _results = StreamController<DictationResult>.broadcast();
  final List<({String text, DateTime at})> history = [];

  /// Fires when a double-press opens Ask Audar.
  Stream<void> get askAudar => _askAudar.stream;

  /// Every non-empty recognition result, before it is inserted (stats).
  Stream<DictationResult> get results => _results.stream;

  /// While set, a session started from now on hands its recognised text to
  /// this sink instead of [inserter]: nothing is inserted into another app,
  /// and the text is not added to [history] or [results] (setup practice).
  /// The sink is captured when a session starts, so changing it never
  /// re-routes a session already in progress.
  void Function(String text)? resultSink;
  void Function(String text)? _sessionSink;

  /// How long a finished, cancelled or too-short result stays on screen
  /// before the status returns to idle.
  final Duration settleAfter;

  /// The same for errors, which take longer to read.
  final Duration errorSettleAfter;

  Timer? _holdTimer, _stopTimer, _settleTimer;
  DateTime? _lastPressAt;
  int _pressedAtMs = 0, _releasedAtMs = 0;
  DateTime? _sessionCreatedAt;
  bool _keyDown = false;
  bool get isProcessing => value.phase == DictationPhase.thinking;
  bool get isRecording =>
      value.phase == DictationPhase.recording ||
      value.phase == DictationPhase.opening;

  RecognitionSession? _session;
  StreamSubscription<AudioFrame>? _audioSub;
  StreamSubscription<String>? _partialSub;
  Timer? _noAudioTimer;
  int _frames = 0, _audioBytes = 0;
  double _peakLevel = 0;

  /// Warn when the microphone delivers nothing this long after starting.
  static const noAudioWarning = Duration(seconds: 2);

  static int _seq = 0;
  static String _defaultSessionId() =>
      'audar${DateTime.now().millisecondsSinceEpoch}${(_seq++).toRadixString(36).padLeft(5, '0')}';

  // ---------------------------------------------------------------- hotkeys
  /// Dictation key pressed (hold-to-talk).
  void dictationPressed() {
    if (isProcessing || !settings().dictationEnabled) return;
    final now = _clock();
    final last = _lastPressAt;
    _lastPressAt = now;
    if (last != null &&
        now.difference(last) < DictationTiming.secondPress &&
        settings().agentModeEnabled) {
      _holdTimer?.cancel();
      if (isRecording) unawaited(cancel());
      _askAudar.add(null);
      return;
    }
    _keyDown = true;
    _pressedAtMs = now.millisecondsSinceEpoch;
    _releasedAtMs = 0;
    if (isRecording) return;
    _holdTimer?.cancel();
    _holdTimer = Timer(DictationTiming.pressHold, () {
      if (_keyDown) unawaited(_startRecording(VoiceMode.dictation));
    });
  }

  void dictationReleased() {
    _keyDown = false;
    _releasedAtMs = _clock().millisecondsSinceEpoch;
    if (_holdTimer?.isActive ?? false) {
      _holdTimer!.cancel(); // short tap: ignored
      return;
    }
    if (isRecording && value.mode == VoiceMode.dictation) {
      _stopTimer?.cancel();
      _stopTimer = Timer(DictationTiming.stopDelay, () => unawaited(stop()));
    }
  }

  /// Toggle modes (hands-free): first press starts, second press stops.
  void togglePressed(String mode) {
    _log.debug('toggle pressed ($mode), phase=${value.phase.name}');
    if (isProcessing) return;
    if (isRecording) {
      _stopTimer?.cancel();
      _stopTimer = Timer(DictationTiming.stopDelay, () => unawaited(stop()));
      return;
    }
    _pressedAtMs = 0;
    _releasedAtMs = 0;
    unawaited(_startRecording(mode));
  }

  // ---------------------------------------------------------------- session
  Future<void> _startRecording(String mode) async {
    _settleTimer?.cancel();
    value = DictationStatus(
      phase: DictationPhase.opening,
      mode: mode,
      cloudFallback: cloudFallback?.call() ?? false,
    );
    final sid = _newSessionId();
    final session = _session = createSession(sid, capture.codec);
    _sessionSink = resultSink;
    _log.info(
      'start $mode session $sid (${session.runtimeType}, capture=${capture.runtimeType}/${capture.codec})',
    );
    _frames = 0;
    _audioBytes = 0;
    _peakLevel = 0;
    _sessionCreatedAt = _clock();
    final s = settings();
    _partialSub = session.partials.listen((p) {
      if (shouldShowDictationMiddleResult(
        mode: mode,
        screenQueryActive: false,
        settingEnabled: s.showMiddleResult,
      )) {
        value = value.copyWith(partial: p);
      }
    });
    _audioSub = capture
        .start(deviceId: s.microphoneId)
        .listen(
          (f) {
            _frames++;
            _audioBytes += f.data.length;
            if (f.level > _peakLevel) _peakLevel = f.level;
            session.sendAudio(f.data);
            value = value.copyWith(level: f.level);
          },
          onError: (Object e, StackTrace st) {
            _log.error('audio capture failed', e, st);
            if (identical(_session, session)) {
              unawaited(session.cancel());
              unawaited(_finishWithError(e));
            }
          },
        );
    _noAudioTimer?.cancel();
    _noAudioTimer = Timer(noAudioWarning, () {
      if (identical(_session, session) && _frames == 0) {
        _log.warn(
          'no audio frames from ${capture.runtimeType} after ${noAudioWarning.inSeconds}s',
        );
      }
    });
    value = value.copyWith(phase: DictationPhase.recording);
    try {
      final ctx = await contextProvider();
      await session.start({
        ...ctx,
        'sessionId': sid,
        'mode': mode,
        'wants_partial_results': wantsPartialResultsWireValue(
          mode: mode,
          screenQueryActive: false,
          settingEnabled: s.showMiddleResult,
        ),
      });
      _log.info('session $sid started');
    } catch (e, st) {
      _log.error('session $sid failed to start', e, st);
      if (identical(_session, session)) await _finishWithError(e);
    }
  }

  /// Release → commit → wait for `finish` → insert (or show the result card).
  Future<void> stop() async {
    final session = _session;
    if (session == null || !isRecording) return;
    final sink = _sessionSink;
    _stopCapture();
    final life = _clock()
        .difference(_sessionCreatedAt ?? _clock())
        .inMilliseconds;
    _log.info(
      'stop after ${life}ms: $_frames frames, $_audioBytes bytes, peak level ${_peakLevel.toStringAsFixed(2)}',
    );
    if (_frames == 0) _log.warn('no audio was captured during this session');
    if (isAccidentalKeyPress(
      pressedAtMs: _pressedAtMs,
      releasedAtMs: _releasedAtMs,
      sessionLifeMs: life,
    )) {
      _log.info('treated as accidental key press, cancelling');
      await session.cancel();
      _endSession(
        DictationStatus(
          phase: DictationPhase.cancelled,
          error: createErrorFromCode(ErrorCode.voiceCancelledBySystem),
        ),
      );
      return;
    }
    value = value.copyWith(phase: DictationPhase.thinking, level: 0);
    try {
      final r = await session.commitAndWait();
      final text = r.text;
      _log.info(
        'result: text=${text?.length ?? 0} chars, asr=${r.asr?.length ?? 0} chars, hasVoice=${r.hasVoice}',
      );
      if (text == null || text.isEmpty) {
        _endSession(
          DictationStatus(
            phase: DictationPhase.error,
            error: createErrorFromCode(ErrorCode.voiceNoAudioDetected),
          ),
        );
        return;
      }
      if (sink != null) {
        _log.info('result routed to the practice field, not inserted');
        sink(text);
        _endSession(DictationStatus(phase: DictationPhase.done, text: text));
        return;
      }
      history.insert(0, (text: text, at: _clock()));
      _results.add((text: text, durationMs: life));
      final ins = await inserter.insert(text);
      if (!ins.success) {
        _log.info(
          'insert failed (${ins.errorCode} ${ins.reason ?? ''}), showing result card',
        );
      }
      _endSession(
        DictationStatus(
          phase: ins.success ? DictationPhase.done : DictationPhase.popup,
          text: text,
        ),
      );
    } catch (e, st) {
      _log.error('recognition failed', e, st);
      await _finishWithError(e);
    }
  }

  Future<void> cancel() async {
    final session = _session;
    if (session == null) return;
    _log.info('cancelled by user');
    _stopCapture();
    await session.cancel();
    _endSession(
      DictationStatus(
        phase: DictationPhase.cancelled,
        error: createErrorFromCode(ErrorCode.voiceCancelledByUser),
      ),
    );
  }

  void _stopCapture() {
    _holdTimer?.cancel();
    _stopTimer?.cancel();
    _noAudioTimer?.cancel();
    // Subscription cancels and capture.stop() are fire-and-forget so a slow or
    // never-completing teardown future can't stall the recognition flow.
    unawaited(_audioSub?.cancel());
    _audioSub = null;
    unawaited(capture.stop());
  }

  Future<void> _finishWithError(Object e) async {
    _stopCapture();
    final err = switch (e) {
      SttError(:final code, :final message) => createErrorFromCode(
        code,
        message.isEmpty ? null : message,
      ),
      _ => createErrorResponse('$e'),
    };
    _log.warn('session ended with error ${err.errorCode}: ${err.rawMsg}');
    _endSession(DictationStatus(phase: DictationPhase.error, error: err));
  }

  /// Toggle / instruction modes always fall back to dictation (SPEC D-4).
  void _endSession(DictationStatus status) {
    unawaited(_partialSub?.cancel());
    _partialSub = null;
    final s = _session;
    _session = null;
    unawaited(s?.dispose());
    value = status;
    // Results go back to idle by themselves, so Home doesn't keep showing an
    // old "Cancelled" or error. A result card (paste failed) stays: its text
    // may still be needed.
    _settleTimer?.cancel();
    final linger = switch (status.phase) {
      DictationPhase.done || DictationPhase.cancelled => settleAfter,
      DictationPhase.error => errorSettleAfter,
      _ => null,
    };
    if (linger != null) {
      _settleTimer = Timer(linger, () {
        if (identical(value, status)) value = const DictationStatus();
      });
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _noAudioTimer?.cancel();
    _stopTimer?.cancel();
    _settleTimer?.cancel();
    unawaited(_audioSub?.cancel());
    unawaited(_partialSub?.cancel());
    unawaited(_askAudar.close());
    unawaited(_results.close());
    super.dispose();
  }
}
