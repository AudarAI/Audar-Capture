import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/settings_repository.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_config.dart';
import '../../core/log/logger.dart';
import '../../core/permissions/permission_rules.dart';
import '../../platform/microphones.dart';
import '../../platform/platform_services.dart';
import '../../platform/system_permissions.dart';
import '../dictation/dictation_controller.dart';

const _log = Logger('first-run');

/// The pages of the setup guide, in order.
enum FirstRunStep { permissions, microphone, practice }

/// What the microphone check says in words (never colour alone).
enum LevelFeedback {
  /// The meter is not running (no microphone access yet).
  waiting,

  /// Running, no verdict yet.
  listening,

  /// Running for a while and nothing above speaking level arrived.
  noSound,

  /// Speech-level sound arrived from this input.
  detected,

  /// The input could not be opened.
  unavailable,
}

/// State behind the first-run guide (dictation): permissions for this task
/// only (microphone, and Accessibility for insertion and the shortcut; never
/// system audio), the input check with a level meter, and a practice field
/// that receives dictation instead of the frontmost app.
///
/// Opens by itself once, until the guide is finished or skipped
/// ([SettingsRepository.firstRunGuide]); [replay] opens it again any time.
/// Nothing here blocks the app: every step can be skipped.
class FirstRunController extends ChangeNotifier {
  FirstRunController({
    required this.settings,
    required this.permissions,
    required this.hotkeys,
    required this.dictation,
    this.microphones = const NoMicrophoneDevices(),
    bool Function()? onDevice,
    this.shortcutActive,
    DateTime Function()? clock,
    this.soundThreshold = 0.35,
    this.noSoundAfter = const Duration(seconds: 3),
  }) : _onDevice = onDevice ?? _cloud,
       _clock = clock ?? DateTime.now {
    settings.addListener(_onSettings);
    _microphoneId = settings.selectedMicrophone;
    _hotkeyChanges = hotkeys.changes.listen((id) {
      if (id == 'dictation' && _visible) notifyListeners();
    });
    shortcutActive?.addListener(_notifyIfVisible);
  }

  static bool _cloud() => false;

  final SettingsRepository settings;
  final SystemPermissions permissions;
  final HotkeyConfigService hotkeys;
  final DictationController dictation;
  final MicrophoneDevices microphones;

  /// Whether the global shortcut tap is running (needs Accessibility); null
  /// where there is no tap.
  final ValueListenable<bool>? shortcutActive;

  /// Level (0..1, see `pcm16Level`) from which input counts as speech.
  final double soundThreshold;

  /// How long the check listens before saying it hears nothing.
  final Duration noSoundAfter;

  final bool Function() _onDevice;
  final DateTime Function() _clock;

  late final void Function(String) _sink = _onDictated;
  StreamSubscription<String>? _hotkeyChanges;
  StreamSubscription<AudioFrame>? _meter;
  Timer? _meterTick;
  DateTime? _meterStartedAt;
  String _microphoneId = '';
  bool _visible = false, _disposed = false, _listeningToDictation = false;
  FirstRunStep _step = FirstRunStep.permissions;
  PermissionState? _microphone;
  bool? _accessibility;
  bool _requesting = false;
  List<MicrophoneDevice> _devices = const [];
  bool _loadingDevices = false;
  LevelFeedback _feedback = LevelFeedback.waiting;
  final ValueNotifier<double> _level = ValueNotifier(0);
  String _sample = '';
  final List<String> _attempts = [];

  // ------------------------------------------------------------------ state
  bool get visible => _visible;
  FirstRunStep get step => _step;
  int get stepNumber => _step.index + 1;
  static int get stepCount => FirstRunStep.values.length;

  /// Microphone permission; null while checking.
  PermissionState? get microphone => _microphone;

  /// Accessibility (insertion and the global shortcut); null while checking.
  bool? get accessibility => _accessibility;

  /// A permission prompt or System Settings hand-off is in progress.
  bool get requesting => _requesting;

  /// Where dictation audio is transcribed: true = on this Mac.
  bool get processingOnDevice => _onDevice();

  List<MicrophoneDevice> get devices => _devices;
  bool get loadingDevices => _loadingDevices;

  /// The chosen input id (`''` = system default).
  String get selectedMicrophone => settings.selectedMicrophone;
  String get selectedMicrophoneLabel => settings.selectedMicrophoneLabel;

  /// Input level for the meter, 0..1 (live, separate from [notifyListeners]).
  ValueListenable<double> get level => _level;
  LevelFeedback get feedback => _feedback;

  /// The configured hold-to-talk binding (the first one), if any.
  HotkeyBinding? get dictationBinding =>
      hotkeys.getFeatureBindings('dictation').firstOrNull;

  /// Human label of [dictationBinding] (e.g. `Fn`), or null when unbound.
  String? shortcutLabel({String Function(int button)? mouseLabel}) {
    final b = dictationBinding;
    return b == null || b.isEmpty
        ? null
        : hotkeys.displayLabel(b, mouseLabel: mouseLabel);
  }

  /// Practice dictation state (the key lights up while this records).
  DictationStatus get practiceStatus => dictation.value;
  bool get practiceRecording => dictation.isRecording;

  /// The practice field's text; only ever shown inside the guide.
  String get sample => _sample;
  bool get hasAttempt => _attempts.isNotEmpty;

  // ------------------------------------------------------------- open/close
  /// Opens the guide if it was never finished or skipped.
  void showIfFirstRun() {
    if (settings.firstRunGuide.isNotEmpty) return;
    if (settings.hasDictatedBefore) {
      // An existing user who updated: don't walk them through first-time
      // setup. Help › Replay setup guide still opens it.
      _log.info('setup guide not shown: dictation used before');
      settings.firstRunGuide = SettingsRepository.firstRunSkipped;
      return;
    }
    _open();
  }

  /// Opens the guide again from the start (Help › Replay setup).
  void replay() => _open();

  void _open() {
    if (_visible || _disposed) return;
    _log.info('setup guide opened');
    _visible = true;
    _step = FirstRunStep.permissions;
    _sample = '';
    _attempts.clear();
    _feedback = LevelFeedback.waiting;
    // While the guide is open no dictation result goes to another app.
    dictation.resultSink = _sink;
    if (!_listeningToDictation) {
      dictation.addListener(_onDictation);
      _listeningToDictation = true;
    }
    notifyListeners();
    unawaited(refreshPermissions());
  }

  /// Leaves the guide; it does not open by itself again. A guide finished
  /// before stays "completed".
  void skip() {
    _log.info('setup guide skipped at step $stepNumber');
    if (settings.firstRunGuide != SettingsRepository.firstRunCompleted) {
      settings.firstRunGuide = SettingsRepository.firstRunSkipped;
    }
    _close();
  }

  /// The last step's Done.
  void finish() {
    _log.info('setup guide completed');
    settings.firstRunGuide = SettingsRepository.firstRunCompleted;
    _close();
  }

  void _close() {
    if (!_visible) return;
    _visible = false;
    _teardown();
    _sample = '';
    _attempts.clear();
    if (!_disposed) notifyListeners();
  }

  void _teardown() {
    _stopMeter();
    if (_listeningToDictation) {
      dictation.removeListener(_onDictation);
      _listeningToDictation = false;
    }
    // A practice still recording is dropped; one already being recognised
    // keeps the sink it started with and is discarded in [_onDictated].
    if (dictation.isRecording) unawaited(dictation.cancel());
    if (identical(dictation.resultSink, _sink)) dictation.resultSink = null;
  }

  // ------------------------------------------------------------- navigation
  void next() {
    if (_step.index < FirstRunStep.values.length - 1) {
      _goTo(FirstRunStep.values[_step.index + 1]);
    }
  }

  void back() {
    if (_step.index > 0) _goTo(FirstRunStep.values[_step.index - 1]);
  }

  void _goTo(FirstRunStep step) {
    if (!_visible || step == _step) return;
    if (dictation.isRecording) unawaited(dictation.cancel());
    _step = step;
    if (step == FirstRunStep.microphone && _devices.isEmpty) {
      unawaited(loadDevices());
    }
    notifyListeners();
    _syncMeter();
  }

  // ------------------------------------------------------------ permissions
  /// Re-checks the two permissions dictation needs. System audio is never
  /// asked for here: dictation does not use it.
  Future<void> refreshPermissions() async {
    if (!_visible) return;
    if (!permissions.gated) {
      _microphone = PermissionState.granted;
      _accessibility = true;
    } else {
      try {
        final (mic, ax) = await (
          permissions.checkMicrophone(),
          permissions.checkAccessibility(),
        ).wait;
        _microphone = mic;
        _accessibility = ax;
      } catch (e) {
        _log.warn('permission check failed', e);
        _microphone ??= PermissionState.unknown;
        _accessibility ??= false;
      }
    }
    if (!_visible || _disposed) return;
    notifyListeners();
    _syncMeter();
  }

  /// Microphone row action: the OS prompt while it can still ask, otherwise
  /// System Settings (a declined prompt is never shown again). Coming back
  /// to the app re-checks ([appResumed]).
  Future<void> allowMicrophone() async {
    if (_requesting) return;
    _requesting = true;
    notifyListeners();
    try {
      switch (_microphone) {
        case PermissionState.notDetermined:
          if (!await permissions.requestMicrophone()) {
            await permissions.openSettings(PermissionKind.microphone);
          }
        case PermissionState.granted || PermissionState.restricted:
          break;
        case _:
          // Registers the app with the privacy list first (PM-5).
          await permissions.requestMicrophone();
          await permissions.openSettings(PermissionKind.microphone);
      }
    } catch (e) {
      _log.warn('microphone request failed', e);
    } finally {
      _requesting = false;
      await refreshPermissions();
    }
  }

  /// Accessibility row action: opens its System Settings pane.
  Future<void> allowAccessibility() async {
    try {
      await permissions.openSettings(PermissionKind.accessibility);
    } catch (e) {
      _log.warn('accessibility request failed', e);
    }
    await refreshPermissions();
  }

  /// The app came back to the front (typically from System Settings).
  void appResumed() {
    if (!_visible) return;
    unawaited(refreshPermissions());
    if (_step == FirstRunStep.microphone) unawaited(loadDevices());
  }

  // ------------------------------------------------------------------ input
  Future<void> loadDevices() async {
    if (_loadingDevices) return;
    _loadingDevices = true;
    notifyListeners();
    try {
      _devices = await microphones.list();
    } finally {
      _loadingDevices = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Switches the dictation input (shared with the tray menu) and restarts
  /// the check on it.
  void selectMicrophone(String id, String label) =>
      settings.selectMicrophone(id, label);

  void _onSettings() {
    if (settings.selectedMicrophone != _microphoneId) {
      _microphoneId = settings.selectedMicrophone;
      if (_meter != null) {
        _stopMeter();
        _syncMeter();
      }
    }
    _notifyIfVisible();
  }

  void _syncMeter() {
    final want =
        _visible &&
        !_disposed &&
        _step == FirstRunStep.microphone &&
        _microphone == PermissionState.granted &&
        !dictation.isRecording &&
        !dictation.isProcessing;
    if (want && _meter == null) {
      _startMeter();
    } else if (!want && _meter != null) {
      _stopMeter();
    }
  }

  /// Level only: frames are measured and dropped, nothing is recorded or sent.
  void _startMeter() {
    _meterStartedAt = _clock();
    _feedback = LevelFeedback.listening;
    _level.value = 0;
    final id = settings.selectedMicrophone;
    _meter = dictation.capture
        .start(deviceId: id.isEmpty ? null : id)
        .listen(
          (f) => _onLevel(f.level),
          onError: (Object e) {
            _log.warn('input check could not open the microphone', e);
            _stopMeter();
            _feedback = LevelFeedback.unavailable;
            _notifyIfVisible();
          },
          onDone: () {
            // The capture was taken over (a dictation started) or stopped.
            _meterTick?.cancel();
            _meter = null;
          },
        );
    _meterTick?.cancel();
    _meterTick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _evaluate(),
    );
    notifyListeners();
  }

  void _stopMeter() {
    _meterTick?.cancel();
    _meterTick = null;
    final sub = _meter;
    if (sub == null) return;
    _meter = null;
    unawaited(sub.cancel());
    unawaited(dictation.capture.stop());
    _level.value = 0;
  }

  void _onLevel(double v) {
    _level.value = v;
    if (v >= soundThreshold && _feedback != LevelFeedback.detected) {
      _feedback = LevelFeedback.detected;
      notifyListeners();
    }
  }

  void _evaluate() {
    final started = _meterStartedAt;
    if (_feedback != LevelFeedback.listening || started == null) return;
    if (_clock().difference(started) >= noSoundAfter) {
      _feedback = LevelFeedback.noSound;
      notifyListeners();
    }
  }

  // --------------------------------------------------------------- practice
  void _onDictation() {
    final s = dictation.value;
    // The meter yields the microphone to a dictation and resumes after it.
    // Stop before the dictation opens the capture (its status changes first).
    _syncMeter();
    if (dictation.isRecording) {
      _level.value = s.level;
      if (_step == FirstRunStep.microphone) _onLevel(s.level);
    } else if (_step == FirstRunStep.practice) {
      _level.value = 0;
    }
    _notifyIfVisible();
  }

  /// Recognised practice text: kept in the guide's own field. Results that
  /// arrive on another page, or after the guide closed, are dropped.
  void _onDictated(String text) {
    if (!_visible || _disposed || _step != FirstRunStep.practice) {
      _log.info('practice result outside the practice step dropped');
      return;
    }
    final t = text.trim();
    if (t.isEmpty) return;
    _attempts.add(t);
    _sample = _sample.trim().isEmpty ? t : '${_sample.trimRight()} $t';
    notifyListeners();
  }

  /// The user typed in the practice field.
  void editSample(String text) {
    if (text == _sample) return;
    _sample = text;
    notifyListeners();
  }

  /// Removes the last dictated attempt (when it is still at the end of the
  /// field) so it can be said again.
  void retry() {
    if (dictation.isRecording) unawaited(dictation.cancel());
    if (_attempts.isEmpty) return;
    final last = _attempts.removeLast();
    final trimmed = _sample.trimRight();
    if (trimmed.endsWith(last)) {
      _sample = trimmed.substring(0, trimmed.length - last.length).trimRight();
    }
    notifyListeners();
  }

  /// Empties the practice field.
  void discard() {
    if (dictation.isRecording) unawaited(dictation.cancel());
    _attempts.clear();
    _sample = '';
    notifyListeners();
  }

  /// The on-screen "hold to practise" control, for when the global shortcut
  /// is not active yet. Same hold-to-talk rules as the key.
  void holdStart() {
    if (_visible && _step == FirstRunStep.practice) {
      dictation.dictationPressed();
    }
  }

  void holdEnd() {
    if (_visible) dictation.dictationReleased();
  }

  void _notifyIfVisible() {
    if (_visible && !_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _teardown();
    _visible = false;
    _disposed = true;
    settings.removeListener(_onSettings);
    shortcutActive?.removeListener(_notifyIfVisible);
    unawaited(_hotkeyChanges?.cancel());
    _level.dispose();
    super.dispose();
  }
}
