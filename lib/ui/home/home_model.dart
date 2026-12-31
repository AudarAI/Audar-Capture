import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/settings_repository.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/errors/error_code.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_config.dart';
import '../../services/dictation/dictation_controller.dart';

/// A recognised dictation and whether it reached the focused app.
typedef HomeResult = ({String text, bool inserted});

/// What Home shows besides the live capture: the bound shortcut and whether
/// the global tap runs, the input and engine dictation will use, the recent
/// dictations, the last recoverable result and the last failure.
///
/// The dictation controller settles back to idle a few seconds after an
/// error; this keeps the failure (and the text recognised before it) until
/// the user acts on it or starts another capture, so Home always has one next
/// action. It notifies on phase and history changes only, not on every level
/// tick, so the list does not rebuild while someone speaks.
class HomeModel extends ChangeNotifier {
  HomeModel({
    required this.dictation,
    required this.hotkeys,
    required this.settings,
    this.shortcutActive,
    this.cloudFallback,
    this.engine,
  }) {
    _fallback = usesCloudFallback;
    engine?.addListener(_onEngine);
    _phase = dictation.value.phase;
    _historyLength = dictation.history.length;
    dictation.addListener(_onDictation);
    settings.addListener(notifyListeners);
    shortcutActive?.addListener(notifyListeners);
    _changes = hotkeys.changes.listen((id) {
      if (id == dictationFeatureId) notifyListeners();
    });
  }

  final DictationController dictation;
  final HotkeyConfigService hotkeys;
  final SettingsRepository settings;

  /// Whether the global hotkey tap is running; null where there is no tap.
  final ValueListenable<bool>? shortcutActive;

  /// Whether dictation goes to Audar Cloud although "On this Mac" is chosen.
  final bool Function()? cloudFallback;

  /// Notifies when the on-device model's state changes.
  final Listenable? engine;
  bool _fallback = false;

  static const dictationFeatureId = 'dictation';

  /// Most recent dictations listed on Home.
  static const recentLimit = 50;

  StreamSubscription<String>? _changes;
  late DictationPhase _phase;
  late int _historyLength;
  ErrorResponse? _failure;
  HomeResult? _lastResult;

  /// The first dictation binding, or null when none is set.
  HotkeyBinding? get dictationBinding => hotkeys
      .getFeatureBindings(dictationFeatureId)
      .where((b) => !b.isEmpty)
      .firstOrNull;

  /// The tap exists but is not running (Accessibility not granted yet).
  bool get shortcutInactive => shortcutActive != null && !shortcutActive!.value;

  /// The chosen input's name, or null for the system default.
  String? get microphoneLabel {
    final id = settings.selectedMicrophone;
    if (id.isEmpty) return null;
    final label = settings.selectedMicrophoneLabel;
    return label.isEmpty ? id : label;
  }

  bool get usesCloudFallback => cloudFallback?.call() ?? false;

  /// Whether dictation runs on this Mac rather than Audar Cloud.
  bool get onDevice => settings.speechEngine == 'edge' && !usesCloudFallback;

  List<({String text, DateTime at})> get recent =>
      dictation.history.take(recentLimit).toList(growable: false);
  int get historyCount => dictation.history.length;

  /// The last capture's error, kept until dismissed or a new capture starts.
  ErrorResponse? get failure => _failure;

  /// The newest recognised text, kept through later failures.
  HomeResult? get lastResult => _lastResult;

  /// Text the user can still take with them after a failure.
  String? get recoverableText =>
      _lastResult?.text ?? dictation.history.firstOrNull?.text;

  bool get busy => dictation.isRecording || dictation.isProcessing;

  /// Starts a hands-free capture: the retry after a failure (the failed
  /// audio is gone) and, until first-run practice exists, the practice action.
  void startCapture() {
    if (busy) return;
    dictation.togglePressed(VoiceMode.handsFree);
  }

  void dismissFailure() {
    if (_failure == null) return;
    _failure = null;
    notifyListeners();
  }

  /// Hides the "could not type it" card once its text has been dealt with.
  void dismissResult() {
    if (_lastResult == null || _lastResult!.inserted) return;
    _lastResult = (text: _lastResult!.text, inserted: true);
    notifyListeners();
  }

  /// The model also notifies on every download step; only a change of engine
  /// matters here.
  void _onEngine() {
    if (usesCloudFallback == _fallback) return;
    _fallback = usesCloudFallback;
    notifyListeners();
  }

  void _onDictation() {
    final s = dictation.value;
    final history = dictation.history.length;
    if (s.phase == _phase && history == _historyLength) return;
    _phase = s.phase;
    _historyLength = history;
    switch (s.phase) {
      case DictationPhase.opening:
        _failure = null;
      case DictationPhase.done || DictationPhase.popup:
        _failure = null;
        if (s.text case final text?) {
          _lastResult = (text: text, inserted: s.phase == DictationPhase.done);
        }
      case DictationPhase.error:
        _failure = s.error ?? createErrorResponse('');
      case _:
    }
    notifyListeners();
  }

  @override
  void dispose() {
    engine?.removeListener(_onEngine);
    dictation.removeListener(_onDictation);
    settings.removeListener(notifyListeners);
    shortcutActive?.removeListener(notifyListeners);
    unawaited(_changes?.cancel());
    super.dispose();
  }
}
