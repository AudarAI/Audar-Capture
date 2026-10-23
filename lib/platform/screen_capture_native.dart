import 'dart:io';

import 'package:flutter/services.dart';

/// How a capture call ended.
enum CaptureStatus {
  /// The capture is on the clipboard.
  done,
  cancelled,

  /// This call stopped the capture already running; that one's call
  /// reports how it ended.
  finishing,

  /// Another capture is in progress.
  busy,

  /// Screen Recording is not granted (the system prompt or System Settings
  /// was shown).
  permission,
  unsupported,
  failed;

  static CaptureStatus parse(Object? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => CaptureStatus.failed);
}

/// Strings on the capture overlays: `selectHint`, `hint`, `done`, `cancel`,
/// `stop`.
typedef CaptureTexts = Map<String, String>;

/// The clipboard manager's screen captures (original `ScreenshotOverlay` /
/// `CaptureEngineWindow`). Each puts its result on the clipboard, where the
/// monitor records it like any copy.
abstract interface class ScreenCapture {
  bool get supported;

  /// Interactive screenshot of a region or window.
  Future<CaptureStatus> screenshot();

  /// Select a region and scroll it; the frames are stitched into one image.
  /// While one runs, calling again finishes it.
  Future<CaptureStatus> scrollCapture(CaptureTexts texts);

  /// Record a region (or the screen) to a movie file. While one runs,
  /// calling again stops it.
  Future<CaptureStatus> recording(CaptureTexts texts);
}

/// `speakly/capture` (macos/Runner/ScreenCaptureChannel.swift).
class NativeScreenCapture implements ScreenCapture {
  NativeScreenCapture({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('speakly/capture');

  /// Only the macOS runner captures.
  static ScreenCapture forCurrentPlatform() => Platform.isMacOS ? NativeScreenCapture() : const NoScreenCapture();

  final MethodChannel _channel;

  Future<CaptureStatus> _call(String method, [Object? args]) async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>(method, args);
      return CaptureStatus.parse(m?['status']);
    } on MissingPluginException {
      return CaptureStatus.unsupported;
    } on PlatformException {
      return CaptureStatus.failed;
    }
  }

  @override
  bool get supported => true;

  @override
  Future<CaptureStatus> screenshot() => _call('screenshot');

  @override
  Future<CaptureStatus> scrollCapture(CaptureTexts texts) => _call('scrollCapture', {'texts': texts});

  @override
  Future<CaptureStatus> recording(CaptureTexts texts) => _call('recording', {'texts': texts});
}

class NoScreenCapture implements ScreenCapture {
  const NoScreenCapture();
  @override
  bool get supported => false;
  @override
  Future<CaptureStatus> screenshot() async => CaptureStatus.unsupported;
  @override
  Future<CaptureStatus> scrollCapture(CaptureTexts texts) async => CaptureStatus.unsupported;
  @override
  Future<CaptureStatus> recording(CaptureTexts texts) async => CaptureStatus.unsupported;
}
