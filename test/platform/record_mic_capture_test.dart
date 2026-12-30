import 'dart:async';
import 'dart:typed_data';

import 'package:audar/platform/mic_capture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

/// Only the calls RecordMicCapture makes; anything else fails the test.
class _Recorder implements AudioRecorder {
  var listed = 0;
  RecordConfig? config;
  final devices = const [
    InputDevice(id: 'BuiltInMicrophoneDevice', label: 'MacBook Pro Microphone'),
    InputDevice(id: 'usb-1', label: 'USB Mic'),
  ];
  final audio = StreamController<Uint8List>();

  @override
  Future<bool> hasPermission({bool request = true}) async => true;
  @override
  Future<List<InputDevice>> listInputDevices() async {
    listed++;
    return devices;
  }

  @override
  Future<void> setOnConfigChanged(
    void Function(RecordConfig config)? onConfigChanged,
  ) async {}
  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    this.config = config;
    return audio.stream;
  }

  @override
  Future<String?> stop() async {
    unawaited(audio.close());
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('the default microphone starts without listing devices', () async {
    final rec = _Recorder();
    final mic = RecordMicCapture(recorder: () => rec);
    final frames = <Object>[];
    mic.start().listen(frames.add);
    await pumpEventQueue();
    expect(rec.listed, 0);
    expect(rec.config!.device, isNull);
    expect(rec.config!.sampleRate, 24000);

    rec.audio.add(Uint8List(480));
    await pumpEventQueue();
    expect(frames, hasLength(1));
    await mic.stop();
  });

  test('a chosen microphone is resolved from the device list', () async {
    final rec = _Recorder();
    final mic = RecordMicCapture(recorder: () => rec);
    mic.start(deviceId: 'usb-1').listen((_) {});
    await pumpEventQueue();
    expect(rec.listed, 1);
    expect(rec.config!.device?.label, 'USB Mic');
    await mic.stop();
  });

  test('a chosen microphone that is gone falls back to the default', () async {
    final rec = _Recorder();
    final mic = RecordMicCapture(recorder: () => rec);
    mic.start(deviceId: 'unplugged').listen((_) {});
    await pumpEventQueue();
    expect(rec.listed, 1);
    expect(rec.config!.device, isNull);
    await mic.stop();
  });
}
