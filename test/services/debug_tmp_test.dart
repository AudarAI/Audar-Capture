// Regression: AudioCapture.stop() must complete even after the listener has
// cancelled (awaiting StreamController.close() would hang forever).
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/platform/platform_services.dart';

void main() {
  test('SyntheticPcmCapture emits 2048-sample PCM16 chunks and stop() completes after cancel', () {
    fakeAsync((async) {
      final cap = SyntheticPcmCapture();
      final frames = <AudioFrame>[];
      final sub = cap.start().listen(frames.add);
      async.elapse(const Duration(milliseconds: 300));
      expect(frames, isNotEmpty);
      expect(frames.first.data.length, 4096);
      var stopped = false;
      sub.cancel();
      cap.stop().then((_) => stopped = true);
      async.flushMicrotasks();
      expect(stopped, isTrue);
    });
  });
}
