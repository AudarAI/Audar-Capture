import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/log/logger.dart';

const _log = Logger('system-audio');

/// What the Mac plays: the other people on a call. Delivered as s16le
/// 16 kHz mono PCM chunks.
///
/// macOS delivers silence (not an error) when the System Audio Recording
/// permission is missing; check it through `SystemPermissions` first.
abstract interface class SystemAudioCapture {
  /// Whether this Mac can capture system audio at all (macOS 14.4+).
  bool get supported;

  /// Starts capturing. The stream errors if the capture cannot start or
  /// breaks; cancel it (or call [stop]) to stop.
  Stream<Uint8List> start();
  Future<void> stop();
}

/// Platforms (and tests) without system audio.
class NoSystemAudio implements SystemAudioCapture {
  const NoSystemAudio();

  @override
  bool get supported => false;

  @override
  Stream<Uint8List> start() =>
      Stream.error(UnsupportedError('system audio capture is not available'));

  @override
  Future<void> stop() async {}
}

/// The `audar/system-audio/pcm` channel (macos/Runner/SystemAudioChannel.swift).
class NativeSystemAudioCapture implements SystemAudioCapture {
  NativeSystemAudioCapture._(this._supported);

  static const _events = EventChannel('audar/system-audio/pcm');

  /// macOS 14.4 or later; elsewhere [NoSystemAudio].
  static SystemAudioCapture forCurrentPlatform() {
    if (!Platform.isMacOS) return const NoSystemAudio();
    final v = RegExp(r'(\d+)\.(\d+)')
        .firstMatch(Platform.operatingSystemVersion);
    final major = int.tryParse(v?.group(1) ?? '') ?? 0,
        minor = int.tryParse(v?.group(2) ?? '') ?? 0;
    return NativeSystemAudioCapture._(
      major > 14 || (major == 14 && minor >= 4),
    );
  }

  final bool _supported;
  StreamSubscription<Object?>? _sub;
  StreamController<Uint8List>? _ctl;

  @override
  bool get supported => _supported;

  @override
  Stream<Uint8List> start() {
    unawaited(stop());
    final ctl = _ctl = StreamController<Uint8List>(onCancel: stop);
    if (!_supported) {
      ctl.addError(
        UnsupportedError('system audio capture needs macOS 14.4 or later'),
      );
      return ctl.stream;
    }
    var chunks = 0;
    _sub = _events.receiveBroadcastStream().listen(
      (e) {
        if (e is Uint8List && !ctl.isClosed) {
          if (++chunks == 1) {
            _log.info('first system audio chunk: ${e.length} bytes');
          }
          // The codec hands out a view into the message, possibly at an odd
          // offset; give listeners bytes they can read as 16-bit samples.
          ctl.add(e.offsetInBytes.isEven ? e : Uint8List.fromList(e));
        }
      },
      onError: (Object e, StackTrace st) {
        _log.warn('system audio failed', e, st);
        if (!ctl.isClosed) ctl.addError(e, st);
      },
    );
    _log.info('system audio capture started');
    return ctl.stream;
  }

  @override
  Future<void> stop() async {
    final sub = _sub, ctl = _ctl;
    _sub = null;
    _ctl = null;
    await sub?.cancel();
    if (ctl != null && !ctl.isClosed) unawaited(ctl.close());
  }
}
