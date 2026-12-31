import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/file_dialogs.dart';
import 'package:audar/services/live_translate/lt_models.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

class _PickFile implements FileDialogs {
  _PickFile(this.path);
  final String path;
  @override
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  }) async => path;
  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? title,
  }) async => null;
}

/// The app says so before, or while, audio goes to Audar Cloud in a place
/// where people would expect it to stay on their Mac.
void main() {
  const listening = 'Listening · Audar Cloud';
  const unavailable = 'Dictation via Audar Cloud (model not ready)';

  late TestHome home;
  late File recording;
  late FakeAudarHttp http;
  late FakeAudarServer server;
  late FakeCapture mic;

  setUp(() {
    home = TestHome();
    // The separator a real file dialog returns, so Windows shows the name too.
    recording = File('${home.root.path}${Platform.pathSeparator}standup.wav')
      ..writeAsBytesSync(List.filled(2048, 0));
    http = meetingsHttp();
    server = FakeAudarServer();
    scriptLiveServer(server);
    mic = FakeCapture();
  });

  /// [engine] is the choice in Settings. No model is installed.
  Future<AppServices> pumpApp(
    WidgetTester tester, {
    required String engine,
    bool fallback = false,
  }) async {
    final s = AppServices.create(
      backend: MemoryConfigBackend({...signedInAudarConfig()}),
      audarHttp: http.request,
      audarConnector: server.connect,
      capture: FakeCapture(),
      meetingCapture: mic,
      meetingUploader: FakeUploader().call,
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      fileDialogs: _PickFile(recording.path),
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_US',
      clock: () => tester.binding.clock.now(),
    );
    s.settings
      ..speechEngine = engine
      ..edgeCloudFallback = fallback;
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: s));
    await tester.pump();
    return s;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    s.settings.store.flush();
    // Lets notices and finished dictations time out.
    await tester.pump(const Duration(seconds: 10));
  }

  /// Real time for the file I/O, fake time for the widgets.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 1000 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  bool shows(Key key) => find.byKey(key).evaluate().isNotEmpty;
  bool uploaded() => http.routesCalled.contains('POST /v1/speech/meetings');

  group('cloud fallback', () {
    testWidgets('Home and the dictation bar name Audar Cloud', (tester) async {
      final s = await pumpApp(tester, engine: 'edge', fallback: true);
      expect(find.text(unavailable), findsOneWidget);

      s.dictation.togglePressed('handsFree');
      await tester.pump();
      expect(s.dictation.isRecording, isTrue);
      expect(find.text(listening), findsOneWidget);
      await s.dictation.cancel();
      await tester.pump();
      expect(find.textContaining('· Audar Cloud'), findsNothing);
      await finish(tester, s);
    });

    testWidgets('fits a narrow window with 200% text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final s = await pumpApp(tester, engine: 'edge', fallback: true);
      // Tall, so the dictation bar is on screen and laid out.
      tester.view.physicalSize = const Size(820, 1800);
      await tester.pump();
      s.dictation.togglePressed('handsFree');
      await tester.pump();
      // An overflow would fail the test here.
      expect(find.text(listening), findsOneWidget);
      await s.dictation.cancel();
      await finish(tester, s);
    });

    testWidgets('choosing Audar Cloud is not reported as a fallback', (
      tester,
    ) async {
      final s = await pumpApp(tester, engine: 'cloud', fallback: true);
      expect(find.text('Dictation via Audar Cloud'), findsOneWidget);
      s.dictation.togglePressed('handsFree');
      await tester.pump();
      expect(find.text('Listening'), findsOneWidget);
      await s.dictation.cancel();
      await finish(tester, s);
    });

    testWidgets('with the fallback off, Home says On this Mac', (tester) async {
      final s = await pumpApp(tester, engine: 'edge');
      expect(find.text('Dictation on this Mac'), findsOneWidget);
      expect(s.cloudFallback(), isFalse);
      await finish(tester, s);
    });

    for (final (engine, notice) in [('edge', true), ('cloud', false)]) {
      testWidgets('a meeting with the engine set to $engine '
          '${notice ? 'says' : 'does not say'} it fell back', (tester) async {
        final s = await pumpApp(tester, engine: engine, fallback: true);
        await tester.tap(find.byKey(const Key('home-new-meeting')));
        await until(
          tester,
          () => shows(const Key('meeting-timer')) && mic.ctl != null,
        );
        expect(shows(const Key('cloud-fallback-notice')), notice);
        await tester.runAsync(() => s.meetingRecorder.discard());
        await finish(tester, s);
      });
    }
  });

  group('importing a file', () {
    testWidgets('On this Mac: asks first, and Cancel uploads nothing', (
      tester,
    ) async {
      final s = await pumpApp(tester, engine: 'edge');
      await tester.tap(find.byKey(const Key('home-import-file')));
      await until(tester, () => shows(const Key('import-cloud-confirm')));
      expect(find.textContaining('“standup.wav” will be uploaded'), findsOne);
      expect(uploaded(), isFalse);

      await tester.tap(find.byKey(const Key('import-cloud-cancel')));
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(shows(const Key('import-cloud-confirm')), isFalse);
      expect(uploaded(), isFalse);
      await finish(tester, s);
    });

    testWidgets('On this Mac: Upload carries on', (tester) async {
      final s = await pumpApp(tester, engine: 'edge');
      await tester.tap(find.byKey(const Key('home-import-file')));
      await until(tester, () => shows(const Key('import-cloud-confirm')));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('import-cloud-confirm')));
      await until(tester, uploaded);
      await finish(tester, s);
    });

    testWidgets('Audar Cloud: uploads without asking', (tester) async {
      final s = await pumpApp(tester, engine: 'cloud');
      await tester.tap(find.byKey(const Key('home-import-file')));
      await until(tester, uploaded);
      expect(shows(const Key('import-cloud-confirm')), isFalse);
      await finish(tester, s);
    });
  });

  group('Live Translation', () {
    testWidgets('the End dialog says AI notes upload the recording', (
      tester,
    ) async {
      server.onText = (socket, m) {
        if (m['type'] == 'stop') socket.push({'type': 'pipeline_complete'});
      };
      final s = await pumpApp(tester, engine: 'cloud');
      await tester.tap(find.text('Live Translation').first);
      await tester.pump();
      await tester.tap(find.byKey(const Key('lt-start')));
      await until(
        tester,
        () => server.sockets.isNotEmpty && shows(const Key('lt-timer')),
      );
      server.last.push({
        'type': 'stt_segment',
        'text': 'Seven blue boats.',
        'segment_index': 0,
      });
      await until(tester, () => s.liveTranslate.hasContent);
      await tester.tap(find.byKey(const Key('lt-end')));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.textContaining("Uploads this session's recording to Audar Cloud"),
        findsOne,
      );
      await tester.tap(find.byKey(const Key('lt-end-notes')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('lt-end-confirm')));
      await until(tester, () => !s.liveTranslate.isActive);
      expect(uploaded(), isFalse, reason: 'AI notes were turned off');
      await finish(tester, s);
    });

    for (final meeting in ['mtg-1', null]) {
      testWidgets('deleting a session ${meeting == null ? 'without' : 'with'} '
          'AI notes ${meeting == null ? 'mentions no' : 'says the'} '
          'meeting is kept', (tester) async {
        final s = await pumpApp(tester, engine: 'cloud');
        s.liveTranslateHistory.put(
          LtRecord(
            id: 'lt1',
            createdAt: DateTime(2026, 12, 31, 10),
            durationMs: 5000,
            targetLanguage: 'en-US',
            meetingId: meeting,
            rows: const [(startMs: 0, text: 'مرحبا', translation: 'Hello')],
          ),
        );
        await tester.tap(find.text('Live Translation').first);
        await tester.pump();
        await tester.tap(find.byKey(const Key('lt-history-lt1')));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.byKey(const Key('lt-delete')));
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Delete this session'), findsOne);
        expect(
          find.textContaining('kept until you delete them there'),
          meeting == null ? findsNothing : findsOne,
        );
        await finish(tester, s);
      });
    }
  });
}
