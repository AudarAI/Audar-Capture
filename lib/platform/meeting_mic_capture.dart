import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/log/logger.dart';
import 'mic_capture.dart';
import 'platform_services.dart';

const _log = Logger('meeting-mic');

/// The microphone for meetings, with macOS voice processing (echo
/// cancellation) so a call coming out of the speakers is not recorded again
/// as your voice. s16le at [sampleRate].
///
/// If the native capture cannot start it falls back to [RecordMicCapture]
/// (no echo cancellation) at the same rate.
class NativeMeetingMic implements AudioCapture {
  NativeMeetingMic({AudioCapture? fallback}) : _fallback = fallback ?? RecordMicCapture(sampleRate: sampleRate);

  static const sampleRate = 16000;
  static const _events = EventChannel('audar/meeting-mic/pcm');

  /// macOS runner only; elsewhere the plain recorder.
  static AudioCapture forCurrentPlatform() => Platform.isMacOS ? NativeMeetingMic() : RecordMicCapture(sampleRate: sampleRate);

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
    _sub = _events.receiveBroadcastStream({'device': deviceId}).listen(
      (e) {
        if (e is! Uint8List || ctl.isClosed) return;
        if (!got) _log.info('echo-cancelled microphone started');
        got = true;
        final bytes = e.offsetInBytes.isEven ? e : Uint8List.fromList(e);
        ctl.add(AudioFrame(bytes, level: pcm16Level(bytes)));
      },
      onError: (Object e, StackTrace st) {
        if (ctl.isClosed) return;
        if (!got) {
          _log.warn('echo-cancelled microphone unavailable; recording without it', e);
          _useFallback(ctl, deviceId);
        } else {
          ctl.addError(MicCaptureException('microphone failed while streaming', e), st);
        }
      },
    );
    return ctl.stream;
  }

  void _useFallback(StreamController<AudioFrame> ctl, String? deviceId) {
    unawaited(_sub?.cancel());
    _sub = null;
    _usingFallback = true;
    _fallbackSub = _fallback.start(deviceId: deviceId).listen(
      (f) => ctl.isClosed ? null : ctl.add(f),
      onError: (Object e, StackTrace st) => ctl.isClosed ? null : ctl.addError(e, st),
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
