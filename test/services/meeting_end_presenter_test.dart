import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/platform/meeting_detect_native.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/services/meetings/meeting_end_presenter.dart';
import 'package:audar/services/meetings/meeting_recorder.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';

void main() {
  test(
    'mirrors the end reminder to the floating card and routes its buttons',
    () async {
      final dir = await Directory.systemTemp.createTemp('audar-end-');
      addTearDown(() => dir.delete(recursive: true));
      final server = FakeAudarServer();
      scriptLiveServer(server);
      final http = meetingsHttp();
      var now = DateTime(2026, 10, 23, 10);
      DateTime? snoozed;
      final recorder = MeetingRecorder(
        capture: FakeCapture(),
        api: MeetingsApi(
          apiBase: () => Uri.parse('https://x'),
          authHeaders: () async => {},
          http: http.request,
        ),
        drafts: MeetingDraftStore(dir),
        liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
          tokens: AudarTokenProvider.apiKey(
            apiBase: Uri.parse('https://x'),
            apiKey: 'k',
            http: http.request,
          ),
          connector: server.connect,
          wsBase: Uri.parse('wss://x'),
          elapsedMs: elapsedMs,
        ),
        autoEndEnabled: () => true,
        snoozedUntil: () => snoozed,
        setSnoozedUntil: (t) => snoozed = t,
        tickEvery: const Duration(milliseconds: 5),
        clock: () => now,
      );
      final platform = FakeDetectPlatform();
      final presenter = MeetingEndPresenter(
        platform: platform,
        recorder: recorder,
        texts: () => (
          title: 'Recording will stop automatically',
          subtitle: 'Idle for too long',
          stopLabel: 'Stop now',
          keepLabel: 'Keep recording',
          snoozeTitle: 'Mute meeting-end reminders for',
          snoozeOptions: [(label: '15 minutes', minutes: 15)],
        ),
      );
      addTearDown(() {
        presenter.dispose();
        recorder.dispose();
      });

      await recorder.start();
      await settle();
      now = now.add(const Duration(seconds: 61));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(platform.endShown, [60]);
      now = now.add(const Duration(seconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(platform.endShown, [60, 50], reason: 'updated once per second');

      // Hover freezes the countdown.
      platform.end.add(const EndHover(true));
      now = now.add(const Duration(seconds: 30));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(recorder.autoEndRemaining, const Duration(seconds: 50));
      platform.end.add(const EndHover(false));

      platform.end.add(const EndKeepRecording());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(platform.endShown.last, isNull, reason: 'hidden');

      now = now.add(const Duration(seconds: 61));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      platform.end.add(const EndSnooze(15));
      expect(snoozed, now.add(const Duration(minutes: 15)));

      snoozed = null;
      now = now.add(const Duration(seconds: 61));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(platform.endShown.last, isNotNull);
      platform.end.add(const EndStopNow());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await settle();
      expect(platform.mainWindowShown, 1);
      expect(recorder.isActive, isFalse);
      expect(platform.endShown.last, isNull);
      // "Stop now" runs the stop and upload in the background; let it finish
      // before teardown disposes the recorder.
      await _eventually(() => !recorder.isBusy);
    },
  );
}

/// Polls [done] every 10 ms for up to 5 s.
Future<void> _eventually(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
