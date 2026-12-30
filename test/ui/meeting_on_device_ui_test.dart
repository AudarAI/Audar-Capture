import 'dart:convert';
import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/audio/two_track_mixer.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/platform/global_hotkeys.dart';
import 'package:audar/platform/platform_services.dart' show DeepLinks;
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/meetings/local_meetings.dart';
import 'package:audar/services/meetings/meeting_drafts.dart';
import 'package:audar/services/meetings/meeting_recorder.dart';
import 'package:audar/services/meetings/meetings_api.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:audar/ui/meetings/recording_view.dart';
import 'package:audar/ui/theme/audar_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

/// No deep links (the plugin has no test implementation).
class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

/// A transcript the test sets by hand.
class ScriptedTranscriber extends ValueNotifier<LiveTranscript>
    implements MeetingTranscriber {
  ScriptedTranscriber()
    : super(
        const LiveTranscript(
          status: LiveStatus.live,
          labels: SpeakerLabels.speakers,
        ),
      );

  @override
  void start() {}

  @override
  void addAudio(MeetingAudio audio) {}

  @override
  void pause() {}

  @override
  void resume() {}

  @override
  Future<void> stop() async {}
}

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('audar-on-device-ui-'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('recording on this Mac', () {
    late MeetingRecorder recorder;
    late ScriptedTranscriber live;
    var allowed = false;
    var openedSettings = 0;

    Future<void> pumpRecording(WidgetTester tester) async {
      final http = meetingsHttp();
      live = ScriptedTranscriber();
      recorder = MeetingRecorder(
        capture: FakeCapture(),
        api: MeetingsApi(
          apiBase: () => Uri.parse('https://api.example.com'),
          authHeaders: () async => const {},
          http: http.request,
        ),
        drafts: MeetingDraftStore(dir),
        liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
          tokens: AudarTokenProvider.apiKey(
            apiBase: Uri.parse('https://api.example.com'),
            apiKey: 'k',
            http: http.request,
          ),
          connector: FakeAudarServer().connect,
          wsBase: Uri.parse('wss://api.example.com'),
          elapsedMs: elapsedMs,
        ),
        systemAudio: FakeSystemAudio(),
        recordSystemAudio: () => true,
        systemAudioAllowed: () async => allowed,
        onDevice: () => true,
        local: LocalMeetingStore(Directory('${dir.path}/local')),
        onDeviceTranscriber: (_, _) => live,
      );
      tester.view.physicalSize = const Size(1300, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => recorder.start());
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          theme: audarTheme(Brightness.light),
          home: Scaffold(
            body: MeetingRecordingView(
              recorder: recorder,
              onExit: () {},
              onOpenSystemAudioSettings: () => openedSettings++,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    /// Discards the recording (real file I/O) and unmounts.
    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => recorder.discard());
      recorder.dispose();
    }

    testWidgets('lines show who spoke; the voice from the room is You', (
      tester,
    ) async {
      allowed = true;
      await pumpRecording(tester);
      live.value = live.value.copyWith(
        segments: const [
          LiveSegment(
            startMs: 0,
            endMs: 900,
            text: 'Can everyone hear me?',
            speaker: 'speaker_0',
          ),
          LiveSegment(
            startMs: 1000,
            endMs: 2000,
            text: 'نعم، نسمعك جيدًا.',
            speaker: 'speaker_1',
          ),
          LiveSegment(
            startMs: 2100,
            endMs: 3000,
            text: 'Loud and clear.',
            speaker: 'speaker_1',
          ),
        ],
        sides: {'speaker_0': SpeakerSide.room, 'speaker_1': SpeakerSide.call},
        partial: 'Let us start',
        partialSpeaker: 'speaker_2',
      );
      await tester.pump();
      expect(find.byKey(const Key('on-device-chip')), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(
        find.text('Speaker 1'),
        findsOneWidget,
        reason: 'one name for consecutive lines',
      );
      expect(find.text('نعم، نسمعك جيدًا.'), findsOneWidget);
      expect(
        find.text('Speaker 2'),
        findsOneWidget,
        reason: 'the partial line has its speaker',
      );
      expect(find.textContaining('Let us start'), findsOneWidget);
      expect(find.byKey(const Key('system-audio-notice')), findsNothing);
      expect(recorder.systemAudioState, SystemAudioState.capturing);
      await done(tester);
    });

    testWidgets(
      'without System Audio Recording the screen says so and opens Settings',
      (tester) async {
        allowed = false;
        openedSettings = 0;
        await pumpRecording(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(recorder.systemAudioState, SystemAudioState.notAllowed);
        expect(
          find.text(
            lookupAppLocalizations(const Locale('en')).mnSystemAudioNotAllowed,
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('system-audio-settings')));
        expect(openedSettings, 1);
        await done(tester);
      },
    );

    testWidgets('speaker label notices: loading, not installed, failed', (
      tester,
    ) async {
      allowed = true;
      await pumpRecording(tester);
      final l = lookupAppLocalizations(const Locale('en'));
      live.value = live.value.copyWith(labels: SpeakerLabels.loading);
      await tester.pump();
      expect(find.text(l.mnSpeakersLoading), findsOneWidget);
      live.value = live.value.copyWith(labels: SpeakerLabels.youAndOthers);
      await tester.pump();
      expect(find.text(l.mnSpeakersNotInstalled), findsOneWidget);
      live.value = live.value.copyWith(speakerModelFailed: true);
      await tester.pump();
      expect(find.text(l.mnSpeakersFallback), findsOneWidget);
      await done(tester);
    });
  });

  group('saved meetings', () {
    late FakeAudarHttp http;

    /// Writes a finished on-device meeting where AppServices will find it.
    void seedLocalMeeting() {
      final d = Directory('${dir.path}/local/m1766480000000')
        ..createSync(recursive: true);
      File('${d.path}/meeting.json').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'created_at': DateTime.now()
              .subtract(const Duration(hours: 1))
              .toUtc()
              .toIso8601String(),
          'title': 'Sprint planning',
          'duration_ms': 95000,
          'status': 'done',
          'segments': [
            {
              'start_ms': 0,
              'end_ms': 1500,
              'text': 'Morning, everyone.',
              'speaker': 'speaker_0',
              'polished': true,
            },
            {
              'start_ms': 1600,
              'end_ms': 3000,
              'text': 'صباح الخير.',
              'speaker': 'speaker_1',
              'polished': true,
            },
          ],
          'names': {},
          'sides': {'speaker_0': 'room', 'speaker_1': 'call'},
          'personal_notes': '',
        }),
      );
      File('${d.path}/audio.wav')
          .writeAsBytesSync(wavHeader(dataBytes: 0, sampleRate: 16000));
    }

    Future<AppServices> pumpApp(WidgetTester tester) async {
      http = meetingsHttp(list: [meetingJson('mtg-1')..remove('segments')]);
      // Never the real ~/.audar.
      final home = TestHome();
      final services = AppServices.create(
        liveTranslateDir: home.liveTranslate,
        clipboardDir: home.clipboard,
        edge: home.edge(),
        backend: MemoryConfigBackend({...signedInAudarConfig()}),
        audarHttp: http.request,
        audarConnector: FakeAudarServer().connect,
        deepLinks: _NoLinks(),
        nativeHotkeys: const NoGlobalHotkeys(),
        capture: FakeCapture(),
        meetingCapture: FakeCapture(),
        meetingsDir: dir,
        systemAudio: FakeSystemAudio(),
        platform: HotkeyPlatform.mac,
        systemLocale: 'en_US',
        clock: () => tester.binding.clock.now(),
      );
      // The store reads its folder with real file I/O.
      for (var i = 0; i < 200 && !services.localMeetings.loaded; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      expect(services.localMeetings.loaded, isTrue);
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AudarApp(services: services));
      return services;
    }

    Future<void> finish(WidgetTester tester, AppServices s) async {
      await tester.pumpWidget(const SizedBox());
      s.settings.store.flush();
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets(
      'appear in the list beside cloud notes and open on their transcript',
      (tester) async {
        seedLocalMeeting();
        final s = await pumpApp(tester);
        await tester.tap(find.text('Meeting Notes').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Sprint planning'), findsOneWidget);
        expect(
          find.text('Weekly sync'),
          findsOneWidget,
          reason: 'cloud notes still listed',
        );
        expect(find.textContaining('On this Mac'), findsOneWidget);

        await tester.tap(find.text('Sprint planning'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.text('Morning, everyone.'),
          findsOneWidget,
          reason: 'opens on the transcript',
        );
        expect(
          find.textContaining('(You)'),
          findsOneWidget,
          reason: "the signed-in person's name, marked as you",
        );
        expect(
          find.text('2 SPEAKERS  ·  01:35'),
          findsOneWidget,
          reason: 'speakers and how long the meeting lasted',
        );
        expect(find.text('Speaker 1'), findsOneWidget);

        await tester.tap(find.text('Notes'));
        await tester.pump();
        expect(
          find.byKey(const Key('meeting-on-device-notes')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('meeting-generate-notes')),
          findsNothing,
          reason: 'AI notes need Audar Cloud',
        );
        await finish(tester, s);
      },
    );

    testWidgets('renaming a speaker is saved on this Mac', (tester) async {
      seedLocalMeeting();
      final s = await pumpApp(tester);
      await tester.tap(find.text('Meeting Notes').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Sprint planning'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Speaker 1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('speaker-name')), 'Hector');
      await tester.pump(); // Save is enabled once the name differs
      await tester.tap(find.byKey(const Key('speaker-save')));
      await tester.pumpAndSettle();
      expect(find.text('Hector'), findsOneWidget);
      expect(s.localMeetings.byId('m1766480000000')!.names, {
        'speaker_1': 'Hector',
      });
      expect(
        http.routesCalled.where((r) => r.contains('/speakers/')),
        isEmpty,
        reason: 'nothing sent to the cloud',
      );
      await finish(tester, s);
    });
  });
}
