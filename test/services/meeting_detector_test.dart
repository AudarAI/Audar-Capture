import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/services/meetings/meeting_detector.dart';

import '../support/fake_meetings.dart';

const zoom = (bundleId: 'us.zoom.xos', name: 'zoom.us', pid: 100);
const chrome = (bundleId: 'com.google.Chrome', name: 'Google Chrome', pid: 200);
const voiceMemos = (
  bundleId: 'com.apple.VoiceMemos',
  name: 'Voice Memos',
  pid: 300,
);

void main() {
  late FakeDetectPlatform platform;
  late bool enabled, busy;

  MeetingDetector make() => MeetingDetector(
    platform: platform,
    enabled: () => enabled,
    micBusy: () => busy,
    texts: () => (
      title: 'Meeting Detected',
      startLabel: 'Start Recording',
      subtitle: '& open Audar',
      closeLabel: 'Close',
    ),
  );

  setUp(() {
    platform = FakeDetectPlatform();
    enabled = true;
    busy = false;
  });

  test(
    'whitelist: meeting clients, Zoom variants and browsers; not other apps',
    () {
      expect(isMeetingAppBundleId('us.zoom.xos'), isTrue);
      expect(isMeetingAppBundleId('us.zoom.xos.Zoom'), isTrue);
      expect(isMeetingAppBundleId('com.microsoft.teams2'), isTrue);
      expect(isMeetingAppBundleId('com.apple.FaceTime'), isTrue);
      expect(isMeetingAppBundleId('com.tencent.meeting'), isTrue);
      expect(isMeetingAppBundleId('com.google.Chrome'), isTrue);
      expect(isMeetingAppBundleId('com.apple.Safari'), isTrue);
      expect(isMeetingAppBundleId('com.apple.VoiceMemos'), isFalse);
      expect(isMeetingAppBundleId('com.googlecode.iterm2'), isFalse);
    },
  );

  test('a meeting app holding the mic for 5 s pops up once per session', () {
    fakeAsync((async) {
      final d = make();
      d.sync();
      async.flushMicrotasks();
      expect(platform.running, isTrue);
      platform.report([zoom, voiceMemos]);
      async.elapse(const Duration(seconds: 4));
      expect(platform.shown, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(platform.shown, ['zoom.us|us.zoom.xos|Meeting Detected']);
      // Same session: no second popup.
      platform.report([zoom]);
      async.elapse(const Duration(seconds: 10));
      expect(platform.shown, hasLength(1));
      // Release, then a new call: a new session pops up again.
      platform.report([]);
      platform.report([zoom]);
      async.elapse(const Duration(seconds: 5));
      expect(platform.shown, hasLength(2));
      d.dispose();
    });
  });

  test('short blips never pop up', () {
    fakeAsync((async) {
      final d = make()..sync();
      async.flushMicrotasks();
      platform.report([chrome]);
      async.elapse(const Duration(seconds: 2));
      platform.report([]);
      async.elapse(const Duration(seconds: 10));
      expect(platform.shown, isEmpty);
      d.dispose();
    });
  });

  test(
    'no popup while Audar records; it shows on the next change once free',
    () {
      fakeAsync((async) {
        busy = true;
        final d = make()..sync();
        async.flushMicrotasks();
        platform.report([zoom]);
        async.elapse(const Duration(seconds: 6));
        expect(platform.shown, isEmpty);
        busy = false;
        platform.report([zoom, chrome]);
        async.flushMicrotasks();
        expect(platform.shown, ['zoom.us|us.zoom.xos|Meeting Detected']);
        d.dispose();
      });
    },
  );

  test(
    'Start Recording reports the app; turning detection off stops monitoring',
    () {
      fakeAsync((async) {
        final d = make()..sync();
        final starts = <String>[];
        d.startRequests.listen((a) => starts.add(a.name));
        async.flushMicrotasks();
        platform.report([chrome]);
        async.elapse(const Duration(seconds: 5));
        platform.start_.add(null);
        async.flushMicrotasks();
        expect(starts, ['Google Chrome']);

        enabled = false;
        d.sync();
        async.flushMicrotasks();
        expect(platform.running, isFalse);
        platform.report([zoom]);
        async.elapse(const Duration(seconds: 10));
        expect(platform.shown, hasLength(1));
        d.dispose();
      });
    },
  );
}
