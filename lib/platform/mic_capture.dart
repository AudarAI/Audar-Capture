import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:record/record.dart';

import '../core/log/logger.dart';
import 'platform_services.dart';

const _log = Logger('mic');

/// Thrown into the capture stream when the microphone can't be opened.
class MicCaptureException implements Exception {
  MicCaptureException(this.message, [this.cause]);
  final String message;
  final Object? cause;
  @override
  String toString() => cause == null ? message : '$message: $cause';
}

/// Real microphone via the `record` plugin: 24 kHz mono s16le PCM, the
/// format the speech pipeline expects. On Linux this shells out to
/// `parecord` (pulseaudio-utils / pipewire-pulse).
class RecordMicCapture implements AudioCapture {
  RecordMicCapture({
    this.sampleRate = 24000,
    AudioRecorder Function()? recorder,
  }) : _newRecorder = recorder ?? AudioRecorder.new;
  final int sampleRate;
  final AudioRecorder Function() _newRecorder;

  AudioRecorder? _recorder;
  StreamController<AudioFrame>? _ctl;
  StreamSubscription<Uint8List>? _sub;

  @override
  String get codec => 'pcm';

  @override
  Stream<AudioFrame> start({String? deviceId}) {
    final ctl = _ctl = StreamController<AudioFrame>();
    unawaited(_open(ctl, deviceId));
    return ctl.stream;
  }

  Future<void> _open(StreamController<AudioFrame> ctl, String? deviceId) async {
    final rec = _recorder ??= _newRecorder();
    try {
      if (!await rec.hasPermission()) {
        throw MicCaptureException('microphone permission denied');
      }
      // Listing devices wakes every audio driver (virtual ones included) and
      // took up to 2.6 s on a cold start, delaying the first audio. It is
      // only needed to resolve a chosen microphone; null means the default.
      InputDevice? device;
      if (deviceId != null) {
        final devices = await rec.listInputDevices();
        device = devices.where((d) => d.id == deviceId).firstOrNull;
        if (device == null) {
          _log.warn(
            'microphone $deviceId not found among ${devices.map((d) => '${d.label}(${d.id})').join(', ')}; '
            'using the system default',
          );
        }
      }
      final config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        device: device,
      );
      await rec.setOnConfigChanged(
        (c) => _log.warn(
          'recorder adjusted config: ${c.sampleRate} Hz, ${c.numChannels} ch',
        ),
      );
      final stream = await rec.startStream(config);
      if (!identical(_ctl, ctl)) {
        // stop() raced the open.
        await rec.stop();
        return;
      }
      _log.info(
        'recording started (${device?.label ?? 'default device'}, $sampleRate Hz mono pcm16)',
      );
      Uint8List? pending; // odd trailing byte carried to keep samples aligned
      var chunks = 0;
      _sub = stream.listen(
        (data) {
          var bytes = data;
          if (pending != null) {
            bytes = Uint8List.fromList([...pending!, ...data]);
          }
          pending = null;
          if (bytes.length.isOdd) {
            pending = Uint8List.fromList([bytes.last]);
            bytes = Uint8List.sublistView(bytes, 0, bytes.length - 1);
          }
          if (bytes.isEmpty || ctl.isClosed) return;
          if (++chunks == 1) {
            _log.info('first audio chunk: ${bytes.length} bytes');
          }
          ctl.add(AudioFrame(bytes, level: pcm16Level(bytes)));
        },
        onError: (Object e, StackTrace st) {
          _log.error('recorder stream error', e, st);
          if (!ctl.isClosed) {
            ctl.addError(
              MicCaptureException('microphone failed while streaming', e),
              st,
            );
          }
        },
        onDone: () => _log.info('recorder stream ended after $chunks chunks'),
      );
    } catch (e, st) {
      _log.error('failed to open microphone', e, st);
      if (!ctl.isClosed) {
        ctl.addError(
          e is MicCaptureException
              ? e
              : MicCaptureException('microphone failed to open', e),
          st,
        );
      }
    }
  }

  @override
  Future<void> stop() async {
    final ctl = _ctl;
    _ctl = null;
    unawaited(_sub?.cancel());
    _sub = null;
    try {
      await _recorder?.stop();
    } catch (e, st) {
      _log.warn('recorder stop failed', e, st);
    }
    unawaited(ctl?.close());
  }
}

/// 0..1 loudness of an s16le chunk (RMS mapped onto a -60..0 dBFS scale).
double pcm16Level(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final n = bytes.length ~/ 2;
  if (n == 0) return 0;
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    final s = view.getInt16(i * 2, Endian.little) / 32768;
    sum += s * s;
  }
  final rms = math.sqrt(sum / n);
  if (rms <= 0) return 0;
  final db = 20 * math.log(rms) / math.ln10;
  return ((db + 60) / 60).clamp(0.0, 1.0);
}
