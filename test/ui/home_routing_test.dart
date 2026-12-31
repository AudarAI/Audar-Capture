import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/file_dialogs.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

/// A file picker the user always cancels.
class _CancelledDialogs implements FileDialogs {
  int opens = 0;
  @override
  Future<String?> openFile({
    required String label,
    required List<String> extensions,
  }) async {
    opens++;
    return null;
  }

  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? title,
  }) async => null;
}

/// Home's actions go through the existing flows of the shell and Meeting
/// Notes.
void main() {
  late Directory dir;
  late _CancelledDialogs dialogs;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-home-ui-');
    dialogs = _CancelledDialogs();
  });

  tearDown(() => deleteTempDir(dir));

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    FakeAudarServer? server,
    FakeCapture? capture,
    FakeCapture? meetingCapture,
    FakeUploader? uploader,
    void Function(AppServices s)? before,
  }) async {
    final services = AppServices.create(
      backend: MemoryConfigBackend({...signedInAudarConfig()}),
      audarHttp: meetingsHttp().request,
      audarConnector: (server ?? FakeAudarServer()).connect,
      capture: capture ?? FakeCapture(),
      meetingCapture: meetingCapture ?? FakeCapture(),
      meetingUploader: (uploader ?? FakeUploader()).call,
      meetingsDir: dir,
      fileDialogs: dialogs,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_US',
      clock: () => tester.binding.clock.now(),
    );
    before?.call(services);
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    await tester.pump();
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    s.settings.store.flush();
    await tester.pump(const Duration(seconds: 2));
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

  testWidgets(
    'Import file opens the Meeting Notes picker; cancelling it changes nothing',
    (tester) async {
      final uploader = FakeUploader();
      final s = await pumpApp(
        tester,
        uploader: uploader,
        before: (s) => s.dictation.history.addAll([
          (text: 'Second note', at: DateTime(2026, 12, 30, 10)),
          (text: 'First note', at: DateTime(2026, 12, 30, 9)),
        ]),
      );
      expect(find.text('Recent dictations'), findsOneWidget);
      expect(find.text('Second note'), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-import-file')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(dialogs.opens, 1, reason: "Meeting Notes' own import flow ran");
      expect(
        find.text('Record, transcribe and summarize your audio'),
        findsOneWidget,
        reason: 'Meeting Notes is open',
      );
      expect(find.byKey(const Key('meeting-import')), findsOneWidget);
      expect(uploader.uploads, isEmpty);

      // Back on Home the history is as it was.
      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(s.dictation.history.map((h) => h.text), [
        'Second note',
        'First note',
      ]);
      expect(find.text('Second note'), findsOneWidget);
      expect(find.text('First note'), findsOneWidget);
      expect(find.text('2'), findsOneWidget, reason: 'history count');
      await finish(tester, s);
    },
  );

  testWidgets('New meeting opens Meeting Notes and starts recording', (
    tester,
  ) async {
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

    await tester.tap(find.byKey(const Key('home-new-meeting')));
    await until(
      tester,
      () =>
          find.byKey(const Key('meeting-timer')).evaluate().isNotEmpty &&
          mic.ctl != null,
    );
    expect(s.meetingRecorder.isActive, isTrue);
    mic.feed(2000);
    server.last.segment(0, 'Welcome to the kickoff.');
    await tester.pump();

    await tester.tap(find.byKey(const Key('meeting-end')));
    await until(
      tester,
      () =>
          uploader.uploads.isNotEmpty &&
          find.byKey(const Key('meeting-new')).evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(seconds: 1));
    await finish(tester, s);
  });

  testWidgets('practice on an empty list starts a hands-free dictation', (
    tester,
  ) async {
    final capture = FakeCapture();
    final s = await pumpApp(tester, capture: capture);
    expect(find.text('No dictations yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-practice')));
    await tester.pump();
    expect(s.dictation.isRecording, isTrue);
    expect(capture.starts, 1);

    await s.dictation.cancel();
    await tester.pump(const Duration(seconds: 3));
    await finish(tester, s);
  });

  testWidgets('without a dictation shortcut, Set shortcut opens Shortcuts', (
    tester,
  ) async {
    final s = await pumpApp(
      tester,
      before: (s) => s.hotkeys.setFeatureBindings('dictation', const []),
    );
    expect(find.text('No dictation shortcut is set.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-set-shortcut')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-dictation')), findsOneWidget);
    await finish(tester, s);
  });
}
