import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/platform/screen_capture_native.dart';

import '../support/test_home.dart';

/// A page of blocky "text": each 8×1 cell is ink or paper by a hash of its
/// position.
Uint8List frame(int width, int height, int offset) {
  final data = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    final r = y + offset;
    for (var x = 0; x < width; x++) {
      final h = ((r * 0x9e3779b1) ^ ((x ~/ 8) * 0x85ebca77)).toUnsigned(32);
      final ink = r % 12 < 9 && (h >> 7) % 4 == 0;
      final i = (y * width + x) * 4;
      data[i] = data[i + 1] = data[i + 2] = ink ? 30 : 245;
      data[i + 3] = 255;
    }
  }
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('audar/capture');
  const codec = StandardMethodCodec();

  /// Calls Dart as the native side does.
  Future<Object?> native(String method, [Object? args]) async {
    final reply = await TestDefaultBinaryMessengerBinding
        .instance
        .defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
    return codec.decodeEnvelope(reply!);
  }

  test(
    'scroll frames are stitched off the UI isolate and the image written raw',
    () async {
      NativeScreenCapture(channel: channel);
      const w = 160, h = 200;
      final dir = Directory.systemTemp.createTempSync('audar-stitch-');
      addTearDown(() => deleteTempDir(dir));

      await native('scrollBegin');
      Map? last;
      for (final offset in [0, 40, 95, 150, 150, 230]) {
        last = await native('scrollFrame', {
          'width': w,
          'height': h,
          'data': frame(w, h, offset),
        }) as Map?;
      }
      expect(last, {
        'height': 430,
        'stitched': 5,
        'tooFast': false,
        'autoStop': false,
      });

      final path = '${dir.path}/raw';
      expect(await native('scrollFinish', {'path': path}), {
        'width': w,
        'height': 430,
      });
      final raw = File(path).readAsBytesSync();
      expect(raw, hasLength(w * 430 * 4));
      // The stitched image is the page from the top.
      expect(raw, frame(w, 430, 0));

      // The worker is gone; a new session starts empty.
      expect(await native('scrollFinish', {'path': path}), isNull);
    },
  );

  test('a cancelled session leaves nothing behind', () async {
    NativeScreenCapture(channel: channel);
    await native('scrollBegin');
    await native('scrollFrame', {
      'width': 64,
      'height': 64,
      'data': frame(64, 64, 0),
    });
    await native('scrollCancel');
    expect(await native('scrollFinish', {'path': '/nonexistent/raw'}), isNull);
  });
}
