import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/chord_matcher.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_config.dart';
import '../../core/hotkeys/hotkey_features.dart';
import '../../core/log/logger.dart';
import '../../platform/global_hotkeys.dart';
import '../dictation/dictation_controller.dart';

const _log = Logger('hotkeys');

/// Features the tap drives, with their toggle mode (null = hold-to-talk).
/// Hands-free (no wake) is folded into hands-free: without a confirm/undo
/// card the two behave the same (see AppServices).
const _voiceFeatures = <String, String?>{
  'dictation': null,
  'handsFree': VoiceMode.handsFree,
};

/// Registers the voice hotkeys (Fn by default on mac) with the native tap and
/// routes its triggers to [DictationController]. Native ids are
/// `<nativeIdPrefix>#<binding index>`.
///
/// The tap needs Accessibility; until it starts, [start] retries every
/// [retryInterval], so granting the permission takes effect without a restart.
class GlobalHotkeyService {
  GlobalHotkeyService({
    required this.native,
    required this.hotkeys,
    required this.dictation,
    this.enabled,
    this.retryInterval = const Duration(seconds: 3),
  });

  final GlobalHotkeys native;
  final HotkeyConfigService hotkeys;
  final DictationController dictation;

  /// Presses are ignored while this returns false (signed out). Releases still
  /// pass, so a hold that began before can end.
  final bool Function()? enabled;
  final Duration retryInterval;

  /// Whether the tap is running.
  final ValueNotifier<bool> active = ValueNotifier(false);

  /// Other features registered by their owners (e.g. the clipboard panel),
  /// fired on press.
  final _actions = <String, void Function()>{};

  StreamSubscription<HotkeyTrigger>? _triggers;
  StreamSubscription<String>? _changes;
  Timer? _retry;
  bool _started = false, _disposed = false, _loggedWaiting = false;

  /// The chords to register right now.
  List<NativeHotkey> registrations() => [
    for (final id in [..._voiceFeatures.keys, ..._actions.keys])
      for (final (i, b) in hotkeys.getFeatureBindings(id).indexed)
        if (bindingCodes(b).isNotEmpty)
          NativeHotkey(
            '${hotkeyFeature(id)!.nativeIdPrefix}#$i',
            b.keyCodes,
            b.mouseButtons,
          ),
  ];

  Future<void> start() async {
    if (_started || _disposed || !native.supported) return;
    _started = true;
    _triggers = native.triggers.listen(_onTrigger);
    _changes = hotkeys.changes.listen((id) {
      if (_voiceFeatures.containsKey(id) || _actions.containsKey(id)) {
        unawaited(_push());
      }
    });
    await _push();
    await _tryStart();
  }

  /// Registers [featureId]'s bindings and calls [onPressed] on each press;
  /// null removes them.
  void setAction(String featureId, void Function()? onPressed) {
    if (onPressed == null
        ? _actions.remove(featureId) == null
        : _actions[featureId] == onPressed) {
      return;
    }
    if (onPressed != null) _actions[featureId] = onPressed;
    if (_started && !_disposed) unawaited(_push());
  }

  Future<void> _push() async {
    final list = registrations();
    _log.info('registering ${list.length} hotkeys: ${list.join(', ')}');
    await native.update(list);
  }

  Future<void> _tryStart() async {
    if (_disposed) return;
    if (await native.start()) {
      if (_disposed) return;
      _log.info('global hotkey tap running');
      active.value = true;
      return;
    }
    if (!_loggedWaiting) {
      _log.warn(
        'global hotkey tap unavailable (Accessibility not granted?), '
        'retrying every ${retryInterval.inSeconds}s',
      );
      _loggedWaiting = true;
    }
    _retry = Timer(retryInterval, () => unawaited(_tryStart()));
  }

  void _onTrigger(HotkeyTrigger t) {
    final feature = featureByNativePrefix(hotkeyIdPrefix(t.hotkeyId));
    if (feature == null) return;
    if (t.edge == HotkeyEdge.pressed && !(enabled?.call() ?? true)) {
      _log.info('${t.hotkeyId} pressed while signed out; ignored');
      return;
    }
    final action = _actions[feature.id];
    if (action != null) {
      if (t.edge == HotkeyEdge.pressed) {
        _log.info('${t.hotkeyId} pressed');
        action();
      }
      return;
    }
    if (!_voiceFeatures.containsKey(feature.id)) return;
    _log.debug('${t.hotkeyId} ${t.edge.name}');
    final toggleMode = _voiceFeatures[feature.id];
    if (toggleMode == null) {
      t.edge == HotkeyEdge.pressed
          ? dictation.dictationPressed()
          : dictation.dictationReleased();
    } else if (t.edge == HotkeyEdge.pressed) {
      dictation.togglePressed(toggleMode);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _retry?.cancel();
    // [active] is left undisposed: the UI may still be listening to it.
    if (active.value) {
      active.value = false;
      await native.stop();
    }
    unawaited(_triggers?.cancel());
    unawaited(_changes?.cancel());
  }
}
