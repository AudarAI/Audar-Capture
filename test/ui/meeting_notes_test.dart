import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/file_dialogs.dart';
import 'package:audar/services/auth/audar_auth.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

class _Dialogs implements FileDialogs {
  String? savePath;
  String? suggested;
  @override
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  }) async => null;
  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? title,
  }) async {
    suggested = suggestedName;
    return savePath;
  }
}

void main() {
  late Directory dir;
  late FakeAudarHttp http;
  late _Dialogs dialogs;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-mn-ui-');
    dialogs = _Dialogs();
    http = meetingsHttp(
      list: [
        meetingJson('mtg-1')..remove('segments'),
        meetingJson('mtg-2', title: 'Design review', status: 'transcribing')
          ..remove('segments'),
      ],
    );
    http.on(
      'GET /v1/speech/meetings/mtg-1',
      (_, _) => FakeAudarHttp.ok(
        meetingJson(
          'mtg-1',
          note: noteJson(),
          personalNotes: 'Remember the budget',
          speakers: [
            {'speaker_label': 'SPEAKER_00', 'display_name': 'Grace'},
          ],
        ),
      ),
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    bool signedIn = true,
    FakeAudarServer? server,
    FakeCapture? meetingCapture,
    FakeUploader? uploader,
    FakeDetectPlatform? detect,
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      backend: MemoryConfigBackend({if (signedIn) ...signedInAudarConfig()}),
      audarHttp: http.request,
      audarConnector: (server ?? FakeAudarServer()).connect,
      capture: FakeCapture(),
      meetingCapture: meetingCapture ?? FakeCapture(),
      meetingUploader: (uploader ?? FakeUploader()).call,
      meetingsDir: dir,
      meetingDetect: detect,
      fileDialogs: dialogs,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_US',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    return services;
  }

  /// Unmounts (cancels the page's polling) and flushes settings writes.
  Future<void> finish(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    s.settings.store.flush();
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> openMeetings(WidgetTester tester) async {
    await tester.tap(find.text('Meeting Notes').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('the list shows server notes with their processing state', (
    tester,
  ) async {
    final s = await pumpApp(tester);
    await openMeetings(tester);
    expect(
      find.text('Record, transcribe and summarize your audio'),
      findsOneWidget,
    );
    expect(find.text('Weekly sync'), findsOneWidget);
    expect(find.text('Design review'), findsOneWidget);
    expect(find.textContaining('Generating notes...'), findsOneWidget);
    expect(
      find.textContaining('12:34'),
      findsNWidgets(2),
      reason: 'duration of 754 s',
    );
    expect(
      http.calls
          .firstWhere((c) => c.url.path == '/v1/speech/meetings')
          .url
          .queryParameters['limit'],
      '30',
    );

    // A processing note is polled every 5 s.
    final before = http.routesCalled
        .where((r) => r == 'GET /v1/speech/meetings')
        .length;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(
      http.routesCalled.where((r) => r == 'GET /v1/speech/meetings').length,
      before + 1,
    );
    await finish(tester, s);
  });

  testWidgets('signed out, the login page replaces the app', (tester) async {
    final s = await pumpApp(tester, signedIn: false);
    await tester.pump();
    expect(find.byKey(const Key('login-browser')), findsOneWidget);
    expect(find.text('Meeting Notes'), findsNothing);
    expect(http.routesCalled.where((r) => r.contains('/meetings')), isEmpty);
    await finish(tester, s);
  });

  testWidgets(
    'a 403 on the list (account pending approval) stops loading instead of looping',
    (tester) async {
      // Seen against the real API: the token is valid, but /meetings answers 403
      // until the account is approved. MeetingsApi force-refreshes the token on a
      // 403; the token save notifies AudarAuth's listeners, and that must not
      // restart the list fetch, or the two feed each other forever.
      var refreshes = 0;
      http
        ..on(
          'GET /v1/speech/meetings',
          (_, _) => FakeAudarHttp.fail(403, 'Account pending approval'),
        )
        ..on('POST /v1/auth/refresh', (_, _) {
          // Bounded so the bug, if present, ends (by signing the user out)
          // rather than spinning the test forever.
          if (++refreshes > 20) {
            return FakeAudarHttp.fail(400, 'too many refreshes');
          }
          return FakeAudarHttp.ok({
            'access_token': 'at-${refreshes + 1}',
            'expires_in': 300,
            'refresh_token': 'rt-1',
          });
        });
      // Never the real ~/.audar.
      final home = TestHome();
      final services = AppServices.create(
        liveTranslateDir: home.liveTranslate,
        clipboardDir: home.clipboard,
        edge: home.edge(),
        backend: MemoryConfigBackend({
          'audarAuth': {
            'credentials': AudarCredentials(
              accessToken: 'at-1',
              refreshToken: 'rt-1',
              expiresAt: DateTime(2100),
            ).toJson(),
          },
          'onboarding': {'firstRun': 'completed'},
        }),
        audarHttp: http.request,
        audarConnector: FakeAudarServer().connect,
        capture: FakeCapture(),
        meetingCapture: FakeCapture(),
        meetingUploader: FakeUploader().call,
        meetingsDir: dir,
        fileDialogs: dialogs,
        platform: HotkeyPlatform.mac,
        systemLocale: 'en_US',
        clock: () => tester.binding.clock.now(),
      );
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AudarApp(services: services));
      await openMeetings(tester);
      await tester.pump(const Duration(seconds: 1));

      final listCalls = http.routesCalled
          .where((r) => r == 'GET /v1/speech/meetings')
          .length;
      expect(
        services.audarAuth.status,
        AudarAuthStatus.signedIn,
        reason: 'a 403 must not end the session',
      );
      expect(
        refreshes,
        1,
        reason: 'one forced refresh for the one list attempt, got $refreshes',
      );
      expect(
        listCalls,
        2,
        reason: 'the attempt and its retry after the refresh, got $listCalls',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('meetings-fetch-failed')), findsOneWidget);
      expect(find.byKey(const Key('meetings-empty')), findsOneWidget);
      await finish(tester, services);
    },
  );

  testWidgets(
    'a token refresh while the page is open does not reload the list',
    (tester) async {
      final s = await pumpApp(tester);
      await openMeetings(tester);
      final before = http.routesCalled
          .where((r) => r == 'GET /v1/speech/meetings')
          .length;
      expect(before, greaterThan(0));
      // Profile and balance arrive, the token is rotated: still the same session.
      await s.audarAuth.fetchAccount();
      await tester.pump();
      expect(
        http.routesCalled.where((r) => r == 'GET /v1/speech/meetings').length,
        before,
      );
      await finish(tester, s);
    },
  );

  testWidgets(
    'detail: notes, personal notes, transcript with speaker names, rename',
    (tester) async {
      http.on(
        'PUT /v1/speech/meetings/mtg-1/speakers/SPEAKER_01',
        (_, _) => FakeAudarHttp.ok({
          'speaker_label': 'SPEAKER_01',
          'display_name': 'Sara',
        }),
      );
      final s = await pumpApp(tester);
      await openMeetings(tester);
      await tester.tap(find.text('Weekly sync'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const Key('meeting-summary')), findsOneWidget);
      expect(find.text('Summary'), findsOneWidget);
      expect(find.textContaining('Ship on'), findsOneWidget);
      expect(find.text('Remember the budget'), findsOneWidget);

      await tester.tap(find.text('Transcript'));
      await tester.pump();
      expect(find.text('Grace'), findsOneWidget);
      expect(find.text('Speaker 2'), findsOneWidget);
      expect(find.text('Let us ship on Friday.'), findsOneWidget);

      await tester.tap(find.text('Speaker 2'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('speaker-name')), 'Sara');
      await tester.pump();
      await tester.tap(find.byKey(const Key('speaker-save')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        http.routesCalled,
        contains('PUT /v1/speech/meetings/mtg-1/speakers/SPEAKER_01'),
      );
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Speaker name updated successfully'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await finish(tester, s);
    },
  );

  testWidgets(
    'detail: the title saves after a second; transcript exports as SRT',
    (tester) async {
      http.on(
        'PATCH /v1/speech/meetings/mtg-1',
        (_, _) => FakeAudarHttp.ok(meetingJson('mtg-1', title: 'Q4 sync')),
      );
      dialogs.savePath = '${dir.path}/out.srt';
      final s = await pumpApp(tester);
      await openMeetings(tester);
      await tester.tap(find.text('Weekly sync'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(
        find.byKey(const Key('meeting-detail-title')),
        'Q4 sync',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(http.routesCalled.where((r) => r.startsWith('PATCH')), isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      expect(http.calls.lastWhere((c) => c.method == 'PATCH').body, {
        'title': 'Q4 sync',
      });
      await tester.pump();
      expect(find.text('Saved'), findsOneWidget);

      await tester.tap(find.byKey(const Key('meeting-export')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-transcript')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-transcript-srt')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-go')));
      // The file write is real I/O: give it real time. Wait for the message
      // shown once the write has finished, so the file is closed again
      // (Windows cannot delete the folder while it is open).
      for (
        var i = 0;
        i < 50 && find.text('Export successful').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.text('Export successful'), findsOneWidget);
      expect(dialogs.suggested, 'Q4 sync-transcript.srt');
      expect(
        File(dialogs.savePath!).readAsStringSync(),
        '1\n00:00:00,000 --> 00:00:02,500\nGrace: Morning everyone.\n\n2\n00:00:02,600 --> 00:00:06,100\nSpeaker 2: Let us ship on Friday.',
      );
      await tester.pump(const Duration(seconds: 5));
      await finish(tester, s);
    },
  );

  testWidgets('deleting a note asks first and removes the row', (tester) async {
    final s = await pumpApp(tester);
    await openMeetings(tester);
    // A processing row's spinner never settles: pump fixed steps.
    Future<void> step() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('meeting-row-mtg-1')),
        matching: find.byTooltip('More'),
      ),
    );
    await step();
    await tester.tap(find.text('Delete').last);
    await step();
    await step();
    expect(find.text('Delete Confirmation'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(http.routesCalled, contains('DELETE /v1/speech/meetings/mtg-1'));
    expect(find.text('Weekly sync'), findsNothing);
    await finish(tester, s);
  });

  testWidgets('a draft whose upload failed is listed with Retry', (
    tester,
  ) async {
    final f = File('${dir.path}/m9.wav')
      ..writeAsBytesSync(wavHeader(dataBytes: 0, sampleRate: 16000));
    MeetingDraftStore(dir).put(
      MeetingDraft(
        id: 'm9',
        path: f.path,
        createdAt: DateTime(2026, 10, 1, 10),
        title: 'Offsite',
        durationMs: 5 * 60000,
        error: 'upload failed',
      ),
    );
    final s = await pumpApp(tester);
    await openMeetings(tester);
    expect(find.text('Offsite'), findsOneWidget);
    expect(find.textContaining('Upload failed'), findsOneWidget);
    expect(find.textContaining('≈ 5 min'), findsOneWidget);
    expect(find.byKey(const Key('meeting-draft-retry-m9')), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets(
    'when the server answers with an error, the banner gives its reason',
    (tester) async {
      http.on(
        'GET /v1/speech/meetings',
        (_, _) =>
            FakeAudarHttp.fail(503, 'Meetings are temporarily unavailable'),
      );
      final s = await pumpApp(tester);
      await openMeetings(tester);
      expect(find.byKey(const Key('meetings-fetch-failed')), findsOneWidget);
      expect(
        find.text(
          "Couldn't load your notes: Meetings are temporarily unavailable",
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining("Couldn't reach the server"),
        findsNothing,
        reason: 'the server was reached',
      );
      await finish(tester, s);
    },
  );

  testWidgets('a long server reason fits the banner and keeps Retry', (
    tester,
  ) async {
    http.on(
      'GET /v1/speech/meetings',
      (_, _) => FakeAudarHttp.fail(500, 'Internal error: ${'x' * 400}'),
    );
    final s = await pumpApp(tester);
    await openMeetings(tester);
    expect(tester.takeException(), isNull, reason: 'no layout overflow');
    expect(
      find.descendant(
        of: find.byKey(const Key('meetings-fetch-failed')),
        matching: find.text('Retry'),
      ),
      findsOneWidget,
    );
    await finish(tester, s);
  });

  testWidgets('when the server cannot be reached, the banner says so', (
    tester,
  ) async {
    http.networkError = const SocketException('Connection refused');
    final s = await pumpApp(tester);
    await openMeetings(tester);
    expect(find.byKey(const Key('meetings-fetch-failed')), findsOneWidget);
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets(
    'recording: live transcript, pause, end, upload, back to the list',
    (tester) async {
      final server = FakeAudarServer();
      scriptLiveServer(server);
      final mic = FakeCapture();
      final uploader = FakeUploader();
      final s = await pumpApp(
        tester,
        server: server,
        meetingCapture: mic,
        uploader: uploader,
      );
      await openMeetings(tester);

      /// Real time for the file I/O, fake time for the widgets.
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(done(), isTrue);
      }

      await tester.tap(find.byKey(const Key('meeting-new')));
      await until(
        () =>
            find.byKey(const Key('meeting-timer')).evaluate().isNotEmpty &&
            mic.ctl != null,
      );
      expect(find.text('Transcript will appear here...'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('meeting-title')), 'Kickoff');
      mic.feed(2000);
      server.last.segment(0, 'Welcome to the kickoff.');
      server.last.partial('Agenda first', segment: 1);
      await tester.pump();
      expect(find.text('Welcome to the kickoff.'), findsOneWidget);
      expect(find.byKey(const Key('live-partial')), findsOneWidget);
      expect(
        find.byKey(const Key('nav-recording')),
        findsOneWidget,
        reason: 'sidebar shows the recording',
      );

      await tester.tap(find.byKey(const Key('meeting-pause')));
      await tester.pump();
      expect(find.text('Resume'), findsOneWidget);
      await tester.tap(find.byKey(const Key('meeting-pause')));
      await tester.pump();
      mic.feed(500);

      await tester.tap(find.byKey(const Key('meeting-end')));
      await until(
        () =>
            uploader.uploads.isNotEmpty &&
            find.byKey(const Key('meeting-new')).evaluate().isNotEmpty,
      );
      final create =
          http.calls
                  .firstWhere(
                    (c) =>
                        c.method == 'POST' &&
                        c.url.path == '/v1/speech/meetings',
                  )
                  .body
              as Map;
      expect(create['title'], 'Kickoff');
      expect(uploader.uploads.single.bytes.length, 44 + 2500 * 32);
      expect(
        http.routesCalled,
        contains('POST /v1/speech/meetings/mtg-1/start'),
      );
      expect(find.byKey(const Key('nav-recording')), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await finish(tester, s);
    },
  );

  testWidgets(
    'a detected meeting pops up; Start Recording opens Meeting Notes and records',
    (tester) async {
      final detect = FakeDetectPlatform();
      final mic = FakeCapture();
      final server = FakeAudarServer();
      scriptLiveServer(server);
      final s = await pumpApp(
        tester,
        detect: detect,
        meetingCapture: mic,
        server: server,
      );
      await tester.pump();
      expect(detect.running, isTrue);
      expect(
        find.text('Record, transcribe and summarize your audio'),
        findsNothing,
        reason: 'on Home',
      );

      detect.report([(bundleId: 'us.zoom.xos', name: 'zoom.us', pid: 42)]);
      await tester.pump(const Duration(seconds: 5));
      expect(detect.shown, ['zoom.us|us.zoom.xos|Meeting Detected']);

      detect.start_.add(null);
      for (
        var i = 0;
        i < 100 &&
            (mic.ctl == null ||
                find.byKey(const Key('meeting-timer')).evaluate().isEmpty);
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.byKey(const Key('meeting-timer')), findsOneWidget);
      expect(s.meetingRecorder.isActive, isTrue);

      await tester.runAsync(() => s.meetingRecorder.discard());
      await tester.pump(const Duration(seconds: 1));
      await finish(tester, s);
    },
  );
}
