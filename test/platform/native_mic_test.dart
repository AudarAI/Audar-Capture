import 'dart:async';
import 'dart:typed_data';

import 'package:audar/platform/mic_capture.dart';
import 'package:audar/platform/native_mic.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fallback implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  String? startedWith;
  var starts = 0;
  var stops = 0;
  @override
  String get codec => 'pcm';
  @override
  Stream<AudioFrame> start({String? deviceId}) {
    starts++;
    startedWith = deviceId;
    return (ctl = StreamController<AudioFrame>()).stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    unawaited(ctl?.close());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const name = 'audar/dictation-mic/pcm';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Object? listenArgs;
  late MockStreamHandlerEventSink sink;
  var cancelled = 0;

  void mockChannel({String? listenError}) {
    cancelled = 0;
    messenger.setMockStreamHandler(
      const EventChannel(name),
      MockStreamHandler.inline(
        onListen: (args, events) {
          listenArgs = args;
          sink = events;
          if (listenError != null) {
            events.error(code: 'failed', message: listenError);
          }
        },
        onCancel: (_) => cancelled++,
      ),
    );
  }

  tearDown(
    () => messenger.setMockStreamHandler(const EventChannel(name), null),
  );

  NativeMic mic(_Fallback fallback) => NativeMic(
    channel: name,
    sampleRate: NativeMic.speechSampleRate,
    label: 'dictation microphone',
    fallback: fallback,
  );

  test(
    'asks the runner for the device and sample rate and streams frames',
    () async {
      mockChannel();
      final m = mic(_Fallback());
      final frames = <AudioFrame>[];
      final sub = m
          .start(deviceId: 'BuiltInMicrophoneDevice')
          .listen(frames.add);
      await pumpEventQueue();
      expect(listenArgs, {
        'device': 'BuiltInMicrophoneDevice',
        'sampleRate': 24000,
      });

      // 960 samples of a loud square wave = 40 ms at 24 kHz.
      final pcm = Int16List(960);
      for (var i = 0; i < pcm.length; i++) {
        pcm[i] = i.isEven ? 16000 : -16000;
      }
      sink.success(pcm.buffer.asUint8List());
      await pumpEventQueue();
      expect(frames, hasLength(1));
      expect(frames.single.data.length, 1920);
      expect(
        frames.single.level,
        greaterThan(0.5),
        reason: 'the level reflects real audio, not silence',
      );

      await m.stop();
      await sub.cancel();
      await pumpEventQueue();
      expect(cancelled, 1);
    },
  );

  test('copies a frame that starts at an odd byte offset', () async {
    mockChannel();
    final m = mic(_Fallback());
    final frames = <AudioFrame>[];
    m.start().listen(frames.add);
    await pumpEventQueue();
    final backing = Uint8List(9)..setAll(1, [1, 0, 2, 0, 3, 0, 4, 0]);
    sink.success(Uint8List.sublistView(backing, 1));
    await pumpEventQueue();
    expect(frames.single.data.offsetInBytes.isEven, isTrue);
    expect(frames.single.data, [1, 0, 2, 0, 3, 0, 4, 0]);
    await m.stop();
  });

  test(
    'falls back to the plain recorder when the runner cannot start',
    () async {
      mockChannel(listenError: 'no usable input format');
      final fallback = _Fallback();
      final m = mic(fallback);
      final frames = <AudioFrame>[];
      m.start(deviceId: 'dev').listen(frames.add);
      await pumpEventQueue();
      expect(fallback.starts, 1);
      expect(fallback.startedWith, 'dev');

      fallback.ctl!.add(AudioFrame(Uint8List(4), level: 0.3));
      await pumpEventQueue();
      expect(frames.single.level, 0.3);

      await m.stop();
      expect(fallback.stops, 1);
    },
  );

  test(
    'an error after audio started is reported, not swallowed by a fallback',
    () async {
      mockChannel();
      final fallback = _Fallback();
      final m = mic(fallback);
      final errors = <Object>[];
      m.start().listen((_) {}, onError: errors.add);
      await pumpEventQueue();
      sink.success(Uint8List(4));
      sink.error(
        code: 'failed',
        message: 'the microphone is no longer available',
      );
      await pumpEventQueue();
      expect(fallback.starts, 0);
      expect(errors.single, isA<MicCaptureException>());
      await m.stop();
    },
  );

  test('each use has its own channel and rate', () {
    expect(NativeMic.speechSampleRate, 24000);
    expect(NativeMic.meetingSampleRate, 16000);
  });
}
