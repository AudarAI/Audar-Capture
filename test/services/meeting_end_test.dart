import 'package:flutter_test/flutter_test.dart';
import 'package:audar/services/meetings/meeting_end.dart';

void main() {
  final t0 = DateTime(2026, 10, 23, 10);
  DateTime at(int s) => t0.add(Duration(seconds: s));
  MeetingEndAction tick(
    MeetingEndWatcher w,
    int s, {
    bool listening = true,
    bool snoozed = false,
    bool recording = true,
  }) => w.tick(
    at(s),
    recording: recording,
    listening: listening,
    snoozed: snoozed,
  );

  test('no content: 60 s of silence reminds, 60 s more stops', () {
    final w = MeetingEndWatcher()
      ..start(t0, enabled: true, hasMeetingApp: false);
    expect(tick(w, 59), MeetingEndAction.none);
    expect(tick(w, 60), MeetingEndAction.remind);
    expect(w.reason, MeetingEndReason.noContent);
    expect(w.remaining(at(75)), const Duration(seconds: 45));
    expect(tick(w, 119), MeetingEndAction.none);
    expect(tick(w, 120), MeetingEndAction.stop);
  });

  test(
    'silence is not judged while the live transcript is down or when disabled',
    () {
      final w = MeetingEndWatcher()
        ..start(t0, enabled: true, hasMeetingApp: false);
      expect(tick(w, 300, listening: false), MeetingEndAction.none);
      final off = MeetingEndWatcher()
        ..start(t0, enabled: false, hasMeetingApp: true);
      off.meetingApps(at(1), false);
      expect(tick(off, 600), MeetingEndAction.none);
    },
  );

  test('speech or Keep recording dismisses; it asks again after another idle minute', () {
    final w = MeetingEndWatcher()
      ..start(t0, enabled: true, hasMeetingApp: false);
    tick(w, 60);
    w.activity(at(70));
    expect(w.showing, isFalse);
    expect(tick(w, 129), MeetingEndAction.none);
    expect(tick(w, 130), MeetingEndAction.remind);
    w.keepRecording(at(140));
    expect(tick(w, 199), MeetingEndAction.none);
    expect(tick(w, 200), MeetingEndAction.remind);
  });

  test(
    'app release: only after a meeting app was seen; 5 s; once per release',
    () {
      final manual = MeetingEndWatcher()
        ..start(t0, enabled: true, hasMeetingApp: false);
      manual.meetingApps(at(1), false);
      expect(
        tick(manual, 10, listening: false),
        MeetingEndAction.none,
        reason: 'never saw an app',
      );

      final w = MeetingEndWatcher()
        ..start(t0, enabled: true, hasMeetingApp: true);
      w.meetingApps(at(10), false);
      expect(tick(w, 14, listening: false), MeetingEndAction.none);
      expect(tick(w, 15, listening: false), MeetingEndAction.remind);
      expect(w.reason, MeetingEndReason.appRelease);
      // Keep recording: quiet until the app comes back.
      w.keepRecording(at(16));
      w.meetingApps(at(17), false);
      expect(tick(w, 40, listening: false), MeetingEndAction.none);
      // Back on the mic, then released again: fires again.
      w.meetingApps(at(50), true);
      w.meetingApps(at(60), false);
      expect(tick(w, 65, listening: false), MeetingEndAction.remind);
      // The app reacquiring the mic dismisses an app-release reminder.
      w.meetingApps(at(66), true);
      expect(w.showing, isFalse);
    },
  );

  test('keep recording on a no-content reminder does not mute app release', () {
    final w = MeetingEndWatcher()
      ..start(t0, enabled: true, hasMeetingApp: true);
    expect(tick(w, 60), MeetingEndAction.remind);
    expect(w.reason, MeetingEndReason.noContent);
    w.keepRecording(at(61));
    w.meetingApps(at(62), false);
    expect(tick(w, 67, listening: false), MeetingEndAction.remind);
    expect(w.reason, MeetingEndReason.appRelease);
  });

  test('hovering freezes the countdown; snooze settles without showing; pause hides', () {
    final w = MeetingEndWatcher()
      ..start(t0, enabled: true, hasMeetingApp: false);
    tick(w, 60);
    w.hovered(at(70), true);
    expect(tick(w, 500), MeetingEndAction.none);
    expect(w.remaining(at(500)), const Duration(seconds: 50));
    w.hovered(at(500), false);
    expect(tick(w, 549), MeetingEndAction.none);
    expect(tick(w, 550), MeetingEndAction.stop);

    final s = MeetingEndWatcher()
      ..start(t0, enabled: true, hasMeetingApp: false);
    expect(tick(s, 60, snoozed: true), MeetingEndAction.none);
    expect(s.showing, isFalse);
    expect(tick(s, 119, snoozed: false), MeetingEndAction.none);
    expect(tick(s, 120, snoozed: false), MeetingEndAction.remind);
    s.paused(at(121));
    expect(s.showing, isFalse);
  });
}
