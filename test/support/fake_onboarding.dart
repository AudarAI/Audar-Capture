import 'dart:async';
import 'dart:typed_data';

import 'package:audar/platform/microphones.dart';
import 'package:audar/platform/platform_services.dart';

/// A fixed list of inputs; counts how often it was asked.
class FakeMicrophones implements MicrophoneDevices {
  FakeMicrophones([
    this.devices = const [
      (id: 'mbp', label: 'MacBook Pro Microphone'),
      (id: 'usb', label: 'USB Mic'),
    ],
  ]);
  List<MicrophoneDevice> devices;
  int lists = 0;

  @override
  Future<List<MicrophoneDevice>> list() async {
    lists++;
    return devices;
  }
}

/// Microphone whose frames the test pushes with [level]; records each start
/// with its device id.
class ScriptedCapture implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  final starts = <String?>[];
  int stops = 0;

  bool get running => ctl != null;

  @override
  String get codec => 'pcm';

  @override
  Stream<AudioFrame> start({String? deviceId}) {
    starts.add(deviceId);
    unawaited(ctl?.close());
    return (ctl = StreamController<AudioFrame>()).stream;
  }

  void level(double v) => ctl?.add(AudioFrame(Uint8List(4), level: v));

  @override
  Future<void> stop() async {
    stops++;
    final c = ctl;
    ctl = null;
    unawaited(c?.close());
  }
}

/// Records every insertion (there must be none from the practice field).
class RecordingInserter implements TextInserter {
  final inserted = <String>[];
  @override
  Future<InsertResult> insert(String text) async {
    inserted.add(text);
    return const InsertResult.ok();
  }
}
