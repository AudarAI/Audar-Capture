import 'dart:io';

import 'package:flutter/services.dart';

/// Keeps the native macOS title bar in step with the app theme: its
/// appearance (light/dark/system) and its colour, so it reads as part of the
/// sidebar. A no-op elsewhere and when the native side is missing (tests).
abstract final class WindowChrome {
  static const _channel = MethodChannel('audar/window');
  static (String, int)? _last;

  static Future<void> sync({required String mode, required Color color}) async {
    if (!Platform.isMacOS) return;
    final next = (mode, color.toARGB32());
    if (next == _last) return;
    _last = next;
    try {
      await _channel.invokeMethod<void>('setChrome', {
        'mode': mode,
        'color': next.$2,
      });
    } on MissingPluginException {
      // No native side (widget tests): nothing to tint.
    } on PlatformException {
      // Purely cosmetic: never let a tinting failure surface.
    }
  }
}
