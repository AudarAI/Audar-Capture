import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/hotkeys/chord_matcher.dart';

/// One chord as registered with the native tap (`updateHotkeys`). Mouse
/// buttons are raw; the native side adds `0x10000`.
class NativeHotkey {
  const NativeHotkey(this.id, this.keyCodes, [this.mouseButtons = const []]);
  final String id;
  final List<int> keyCodes;
  final List<int> mouseButtons;

  Map<String, Object?> toJson() => {
    'id': id,
    'keyCodes': keyCodes,
    'mouseButtons': mouseButtons,
  };

  @override
  String toString() =>
      '$id$keyCodes${mouseButtons.isEmpty ? '' : '+mouse$mouseButtons'}';
}

/// The system-wide hotkey tap.
abstract interface class GlobalHotkeys {
  /// False when this runner has no tap at all (nothing to retry).
  bool get supported;

  /// Starts the tap. False when it cannot run (yet), e.g. without
  /// Accessibility; calling again later is fine.
  Future<bool> start();
  Future<void> stop();

  /// Replaces every registration.
  Future<void> update(List<NativeHotkey> hotkeys);

  /// Chord press/release edges.
  Stream<HotkeyTrigger> get triggers;
}

/// `audar/hotkeys` (macos/Runner/HotkeyChannel.swift).
class NativeGlobalHotkeys implements GlobalHotkeys {
  NativeGlobalHotkeys({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/hotkeys') {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'hotkeyTriggered') return;
      final m = (call.arguments as Map).cast<String, Object?>();
      final id = m['hotkeyId'];
      if (id is! String) return;
      final edge = m['eventType'] == 'released'
          ? HotkeyEdge.released
          : HotkeyEdge.pressed;
      _triggers.add(
        HotkeyTrigger(id, edge, (m['timestamp'] as num?)?.toInt() ?? 0),
      );
    });
  }

  /// The tap only exists in the macOS runner.
  static GlobalHotkeys forCurrentPlatform() =>
      Platform.isMacOS ? NativeGlobalHotkeys() : const NoGlobalHotkeys();

  final MethodChannel _channel;
  final _triggers = StreamController<HotkeyTrigger>.broadcast();

  @override
  bool get supported => true;

  Future<Map<String, Object?>?> _call(String method, [Object? args]) async {
    try {
      return await _channel.invokeMapMethod<String, Object?>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> start() async =>
      (await _call('startKeyMonitoring'))?['success'] == true;

  @override
  Future<void> stop() => _call('stopKeyMonitoring');

  @override
  Future<void> update(List<NativeHotkey> hotkeys) => _call('updateHotkeys', {
    'hotkeys': [for (final h in hotkeys) h.toJson()],
  });

  @override
  Stream<HotkeyTrigger> get triggers => _triggers.stream;
}

/// No global tap (non-macOS, tests).
class NoGlobalHotkeys implements GlobalHotkeys {
  const NoGlobalHotkeys();
  @override
  bool get supported => false;
  @override
  Future<bool> start() async => false;
  @override
  Future<void> stop() async {}
  @override
  Future<void> update(List<NativeHotkey> hotkeys) async {}
  @override
  Stream<HotkeyTrigger> get triggers => const Stream.empty();
}
