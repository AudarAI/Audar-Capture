import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Plays a stretch of a recording (one transcript line). [playing] is the
/// key of what is playing now, so a list can show which line has a stop
/// button.
abstract class ClipPlayer {
  ValueListenable<Object?> get playing;
  Future<bool> play(Object key, File file, {required int startMs, int? endMs});
  Future<void> stop();
}

/// Nothing plays (tests, other platforms).
class NoClipPlayer implements ClipPlayer {
  NoClipPlayer();
  final _playing = ValueNotifier<Object?>(null);
  @override
  ValueListenable<Object?> get playing => _playing;
  @override
  Future<bool> play(
    Object key,
    File file, {
    required int startMs,
    int? endMs,
  }) async => false;
  @override
  Future<void> stop() async {}
}

/// `audar/player` (macos/Runner/AudioPlayerChannel.swift).
class NativeClipPlayer implements ClipPlayer {
  NativeClipPlayer._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'finished') _playing.value = null;
    });
  }

  static ClipPlayer forCurrentPlatform() =>
      Platform.isMacOS ? NativeClipPlayer._() : NoClipPlayer();

  static const _channel = MethodChannel('audar/player');
  final _playing = ValueNotifier<Object?>(null);

  @override
  ValueListenable<Object?> get playing => _playing;

  @override
  Future<bool> play(
    Object key,
    File file, {
    required int startMs,
    int? endMs,
  }) async {
    final ok =
        await _channel.invokeMethod<bool>('play', {
          'path': file.path,
          'startMs': startMs,
          'endMs': endMs,
        }) ??
        false;
    _playing.value = ok ? key : null;
    return ok;
  }

  @override
  Future<void> stop() async {
    _playing.value = null;
    await _channel.invokeMethod<void>('stop');
  }
}
