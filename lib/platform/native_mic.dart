import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/log/logger.dart';
import 'mic_capture.dart';
import 'platform_services.dart';

const _log = Logger('native-mic');

/// The microphone through the macOS runner's own capture (`MicChannel.swift`):
/// s16le mono at [sampleRate], about 40 ms per frame.
///
/// The `record` plugin converts a multi-channel input straight to mono, and
/// for the 3-microphone array of recent MacBook Pros that conversion maps no
/// source channel: every sample is 0. The native capture takes the first
/// channel instead.
///
/// If the native capture cannot start, it falls back to [RecordMicCapture]
/// at the same rate.
class NativeMic implements AudioCapture {
  NativeMic({
    required this.channel,
    required this.sampleRate,
    required this.label,
    AudioCapture? fallback,
  }) : _events = EventChannel(channel),
       _fallback = fallback ?? RecordMicCapture(sampleRate: sampleRate);

  /// Meetings: macOS voice processing (echo cancellation), so a call playing
  /// through the speakers is not recorded again as your voice.
  static const meetingSampleRate = 16000;

  /// Dictation and Live Translation stream 24 kHz to the speech services.
  static const speechSampleRate = 24000;

  /// Echo-cancelled microphone for meetings; elsewhere the plain recorder.
  static AudioCapture meeting() => _forCurrentPlatform(
    'audar/meeting-mic/pcm',
    meetingSampleRate,
    'echo-cancelled microphone',
  );

  /// Plain microphone for dictation; elsewhere the plain recorder.
  static AudioCapture dictation() => _forCurrentPlatform(
    'audar/dictation-mic/pcm',
    speechSampleRate,
    'dictation microphone',
  );

  /// Plain microphone for Live Translation; elsewhere the plain recorder.
  static AudioCapture translation() => _forCurrentPlatform(
    'audar/translate-mic/pcm',
    speechSampleRate,
    'translation microphone',
  );

  static AudioCapture _forCurrentPlatform(
    String channel,
    int sampleRate,
    String label,
  ) => Platform.isMacOS
      ? NativeMic(channel: channel, sampleRate: sampleRate, label: label)
      : RecordMicCapture(sampleRate: sampleRate);

  /// Platform channel name; one per use, because a channel has one listener.
  final String channel;
  final int sampleRate;

  /// Names this microphone in the log.
  final String label;

  final EventChannel _events;
  final AudioCapture _fallback;
  StreamController<AudioFrame>? _ctl;
  StreamSubscription<Object?>? _sub;
  StreamSubscription<AudioFrame>? _fallbackSub;
  bool _usingFallback = false;

  @override
  String get codec => 'pcm';

  @override
  Stream<AudioFrame> start({String? deviceId}) {
    unawaited(stop());
    final ctl = _ctl = StreamController<AudioFrame>();
    var got = false;
    _sub = _events
        .receiveBroadcastStream({'device': deviceId, 'sampleRate': sampleRate})
        .listen(
          (e) {
            if (e is! Uint8List || ctl.isClosed) return;
            if (!got) _log.info('$label started ($sampleRate Hz)');
            got = true;
            // Platform buffers can start at an odd offset; Int16 views need an even one.
            final bytes = e.offsetInBytes.isEven ? e : Uint8List.fromList(e);
            ctl.add(AudioFrame(bytes, level: pcm16Level(bytes)));
          },
          onError: (Object e, StackTrace st) {
            if (ctl.isClosed) return;
            if (!got) {
              _log.warn('$label unavailable; using the plain recorder', e);
              _useFallback(ctl, deviceId);
            } else {
              ctl.addError(
                MicCaptureException('microphone failed while streaming', e),
                st,
              );
            }
          },
        );
    return ctl.stream;
  }

  void _useFallback(StreamController<AudioFrame> ctl, String? deviceId) {
    unawaited(_sub?.cancel());
    _sub = null;
    _usingFallback = true;
    _fallbackSub = _fallback
        .start(deviceId: deviceId)
        .listen(
          (f) => ctl.isClosed ? null : ctl.add(f),
          onError: (Object e, StackTrace st) =>
              ctl.isClosed ? null : ctl.addError(e, st),
        );
  }

  @override
  Future<void> stop() async {
    final ctl = _ctl;
    _ctl = null;
    unawaited(_sub?.cancel());
    _sub = null;
    unawaited(_fallbackSub?.cancel());
    _fallbackSub = null;
    if (_usingFallback) {
      _usingFallback = false;
      await _fallback.stop();
    }
    if (ctl != null && !ctl.isClosed) unawaited(ctl.close());
  }
}
