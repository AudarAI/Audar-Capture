import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/dictation/middle_result_gate.dart';
import '../../core/dictation/session_rules.dart';
import '../../core/errors/error_code.dart';
import '../../platform/platform_services.dart';
import '../stt/recognition_session.dart';
import '../stt/stt_session.dart';

enum DictationPhase { idle, opening, recording, thinking, done, popup, cancelled, error }

@immutable
class DictationStatus {
  const DictationStatus({
    this.phase = DictationPhase.idle,
    this.mode = VoiceMode.dictation,
    this.level = 0,
    this.partial = '',
    this.text,
    this.error,
  });

  final DictationPhase phase;
  final String mode;
  final double level;
  final String partial;
  final String? text;
  final ErrorResponse? error;

  DictationStatus copyWith({DictationPhase? phase, double? level, String? partial}) => DictationStatus(
        phase: phase ?? this.phase,
        mode: mode,
        level: level ?? this.level,
        partial: partial ?? this.partial,
        text: text,
        error: error,
      );
}

/// Creates the recognition session for one utterance (Genspark flow or Audar).
typedef SessionFactory = RecognitionSession Function(String sessionId, String codec);

class DictationSettings {
  const DictationSettings({
    this.dictationEnabled = true,
    this.agentModeEnabled = true,
    this.showMiddleResult = true,
    this.voiceInputMode = 'polish',
  });
  final bool dictationEnabled;
  final bool agentModeEnabled;
  final bool showMiddleResult;
  final String voiceInputMode;
}

/// Hold-to-talk / toggle state machine (SPEC D-1..D-4).
class DictationController extends ValueNotifier<DictationStatus> {
  DictationController({
    required this.capture,
    required this.inserter,
    required this.createSession,
    required this.settings,
    required this.contextProvider,
    DateTime Function()? clock,
    String Function()? newSessionId,
  })  : _clock = clock ?? DateTime.now,
        _newSessionId = newSessionId ?? _defaultSessionId,
        super(const DictationStatus());

  final AudioCapture capture;
  final TextInserter inserter;
  final SessionFactory createSession;
  DictationSettings Function() settings;
  final Future<Map<String, Object?>> Function() contextProvider;
  final DateTime Function() _clock;
  final String Function() _newSessionId;

  final _askGenspark = StreamController<void>.broadcast();
  final List<({String text, DateTime at})> history = [];

  /// Fires when a double-press opens Ask Genspark.
  Stream<void> get askGenspark => _askGenspark.stream;

  Timer? _holdTimer, _stopTimer;
  DateTime? _lastPressAt;
  int _pressedAtMs = 0, _releasedAtMs = 0;
  DateTime? _sessionCreatedAt;
  bool _keyDown = false;
  bool get isProcessing => value.phase == DictationPhase.thinking;
  bool get isRecording => value.phase == DictationPhase.recording || value.phase == DictationPhase.opening;

  RecognitionSession? _session;
  StreamSubscription<AudioFrame>? _audioSub;
  StreamSubscription<String>? _partialSub;

  static int _seq = 0;
  static String _defaultSessionId() =>
      'speakly${DateTime.now().millisecondsSinceEpoch}${(_seq++).toRadixString(36).padLeft(5, '0')}';

  // ---------------------------------------------------------------- hotkeys
  /// Dictation key pressed (hold-to-talk).
  void dictationPressed() {
    if (isProcessing || !settings().dictationEnabled) return;
    final now = _clock();
    final last = _lastPressAt;
    _lastPressAt = now;
    if (last != null && now.difference(last) < DictationTiming.secondPress && settings().agentModeEnabled) {
      _holdTimer?.cancel();
      if (isRecording) unawaited(cancel());
      _askGenspark.add(null);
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
    value = DictationStatus(phase: DictationPhase.opening, mode: mode);
    final sid = _newSessionId();
    final session = _session = createSession(sid, capture.codec);
    _sessionCreatedAt = _clock();
    final s = settings();
    _partialSub = session.partials.listen((p) {
      if (shouldShowDictationMiddleResult(mode: mode, screenQueryActive: false, settingEnabled: s.showMiddleResult)) {
        value = value.copyWith(partial: p);
      }
    });
    _audioSub = capture.start().listen((f) {
      session.sendAudio(f.data);
      value = value.copyWith(level: f.level);
    });
    value = value.copyWith(phase: DictationPhase.recording);
    try {
      final ctx = await contextProvider();
      await session.start({
        ...ctx,
        'sessionId': sid,
        'mode': mode,
        'formatLevel': s.voiceInputMode == 'polish' ? 1 : 0,
        'wants_partial_results':
            wantsPartialResultsWireValue(mode: mode, screenQueryActive: false, settingEnabled: s.showMiddleResult),
      });
    } catch (e) {
      if (identical(_session, session)) await _finishWithError(e);
    }
  }

  /// Release → commit → wait for `finish` → insert (or show the result card).
  Future<void> stop() async {
    final session = _session;
    if (session == null || !isRecording) return;
    _stopCapture();
    final life = _clock().difference(_sessionCreatedAt ?? _clock()).inMilliseconds;
    if (isAccidentalKeyPress(pressedAtMs: _pressedAtMs, releasedAtMs: _releasedAtMs, sessionLifeMs: life)) {
      await session.cancel();
      _endSession(DictationStatus(
          phase: DictationPhase.cancelled, error: createErrorFromCode(ErrorCode.voiceCancelledBySystem)));
      return;
    }
    value = value.copyWith(phase: DictationPhase.thinking, level: 0);
    try {
      final r = await session.commitAndWait();
      final text = r.text;
      if (text == null || text.isEmpty) {
        _endSession(
            DictationStatus(phase: DictationPhase.error, error: createErrorFromCode(ErrorCode.voiceNoAudioDetected)));
        return;
      }
      history.insert(0, (text: text, at: _clock()));
      final ins = await inserter.insert(text);
      _endSession(DictationStatus(phase: ins.success ? DictationPhase.done : DictationPhase.popup, text: text));
    } catch (e) {
      await _finishWithError(e);
    }
  }

  Future<void> cancel() async {
    final session = _session;
    if (session == null) return;
    _stopCapture();
    await session.cancel();
    _endSession(
        DictationStatus(phase: DictationPhase.cancelled, error: createErrorFromCode(ErrorCode.voiceCancelledByUser)));
  }

  void _stopCapture() {
    _holdTimer?.cancel();
    _stopTimer?.cancel();
    // Subscription cancels and capture.stop() are fire-and-forget so a slow or
    // never-completing teardown future can't stall the recognition flow.
    unawaited(_audioSub?.cancel());
    _audioSub = null;
    unawaited(capture.stop());
  }

  Future<void> _finishWithError(Object e) async {
    _stopCapture();
    final err = switch (e) {
      SttError(:final code, :final message) => createErrorFromCode(code, message.isEmpty ? null : message),
      _ => createErrorResponse('$e'),
    };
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
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _stopTimer?.cancel();
    unawaited(_audioSub?.cancel());
    unawaited(_partialSub?.cancel());
    unawaited(_askGenspark.close());
    super.dispose();
  }
}
