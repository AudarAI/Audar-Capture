import 'dart:io';

import 'package:flutter/services.dart';

import '../core/clipboard/scroll_stitch_worker.dart';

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

/// The clipboard manager's screen captures. Each puts its result on the clipboard, where the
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

/// `audar/capture` (macos/Runner/ScreenCaptureChannel.swift).
///
/// A scroll capture's frames are stitched here, on a [ScrollStitchWorker]
/// isolate: the native side samples the region every 250 ms and calls
/// `scrollBegin`, `scrollFrame {width, height, data} → {height, stitched,
/// tooFast, autoStop}`, then `scrollFinish {path} → {width, height}?` (the raw
/// pixels written to path) or `scrollCancel`.
class NativeScreenCapture implements ScreenCapture {
  NativeScreenCapture({
    MethodChannel? channel,
    Future<ScrollStitchWorker> Function()? spawnWorker,
  }) : _channel = channel ?? const MethodChannel('audar/capture'),
       _spawnWorker = spawnWorker ?? ScrollStitchWorker.spawn {
    _channel.setMethodCallHandler(_onCall);
  }

  /// Only the macOS runner captures.
  static ScreenCapture forCurrentPlatform() =>
      Platform.isMacOS ? NativeScreenCapture() : const NoScreenCapture();

  final MethodChannel _channel;
  final Future<ScrollStitchWorker> Function() _spawnWorker;
  Future<ScrollStitchWorker>? _worker;

  Future<Object?> _onCall(MethodCall call) async {
    final m = (call.arguments as Map?)?.cast<String, Object?>() ?? const {};
    switch (call.method) {
      case 'scrollBegin':
        await _endWorker();
        _worker = _spawnWorker();
        await _worker;
        return null;
      case 'scrollFrame':
        final data = m['data'];
        if (data is! Uint8List) return null;
        final s = await (await (_worker ??= _spawnWorker())).submit(
          m['width'] as int,
          m['height'] as int,
          data,
        );
        if (s == null) return null;
        return {
          'height': s.height,
          'stitched': s.stitchedCount,
          'tooFast': s.tooFast,
          'autoStop': s.autoStop,
        };
      case 'scrollFinish':
        final worker = _worker;
        if (worker == null) return null;
        final out = await (await worker).finish(m['path'] as String);
        await _endWorker();
        return out == null ? null : {'width': out.width, 'height': out.height};
      case 'scrollCancel':
        await _endWorker();
        return null;
    }
    return null;
  }

  Future<void> _endWorker() async {
    final w = _worker;
    _worker = null;
    (await w)?.dispose();
  }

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
  Future<CaptureStatus> scrollCapture(CaptureTexts texts) =>
      _call('scrollCapture', {'texts': texts});

  @override
  Future<CaptureStatus> recording(CaptureTexts texts) =>
      _call('recording', {'texts': texts});
}

class NoScreenCapture implements ScreenCapture {
  const NoScreenCapture();
  @override
  bool get supported => false;
  @override
  Future<CaptureStatus> screenshot() async => CaptureStatus.unsupported;
  @override
  Future<CaptureStatus> scrollCapture(CaptureTexts texts) async =>
      CaptureStatus.unsupported;
  @override
  Future<CaptureStatus> recording(CaptureTexts texts) async =>
      CaptureStatus.unsupported;
}
