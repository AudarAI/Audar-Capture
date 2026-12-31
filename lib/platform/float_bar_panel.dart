import 'dart:io';

import 'package:flutter/services.dart';

/// The recording capsule drawn over other apps.
/// The native side keeps it off screen while Audar's window is in front.
abstract interface class FloatBarPanel {
  /// [phase] is a `DictationPhase` name; [label] is already localised.
  /// [text] is the live transcript while recording (shown instead of [label]).
  Future<void> update({
    required String phase,
    required String label,
    String text = '',
    double level = 0,
  });
  Future<void> hide();
}

/// `audar/floatbar` (macos/Runner/FloatBarPanel.swift).
class NativeFloatBarPanel implements FloatBarPanel {
  NativeFloatBarPanel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('audar/floatbar');

  static FloatBarPanel forCurrentPlatform() =>
      Platform.isMacOS ? NativeFloatBarPanel() : const NoFloatBarPanel();

  final MethodChannel _channel;

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // No panel in this runner.
    } on PlatformException {
      // Drawing is best effort.
    }
  }

  @override
  Future<void> update({
    required String phase,
    required String label,
    String text = '',
    double level = 0,
  }) => _call('update', {
    'phase': phase,
    'label': label,
    'text': text,
    'level': level,
  });

  @override
  Future<void> hide() => _call('hide');
}

class NoFloatBarPanel implements FloatBarPanel {
  const NoFloatBarPanel();
  @override
  Future<void> update({
    required String phase,
    required String label,
    String text = '',
    double level = 0,
  }) async {}
  @override
  Future<void> hide() async {}
}
