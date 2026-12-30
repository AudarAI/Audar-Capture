import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/platform_services.dart' show DeepLinks;
import 'package:audar/platform/subtitle_panel.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

class FakeSubtitlePanel implements SubtitlePanel {
  final List<SubtitleState> shown = [];
  int hides = 0;
  final actions_ = StreamController<SubtitleAction>.broadcast();

  @override
  bool get supported => true;
  @override
  Future<void> show(SubtitleState state) async => shown.add(state);
  @override
  Future<void> hide() async => hides++;
  @override
  Stream<SubtitleAction> get actions => actions_.stream;
}

class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

void main() {
  late Directory dir;
  late FakeAudarServer server;
  late FakeCapture mic;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-lt-ui-');
    server = FakeAudarServer()
      ..onConnect = ((s) => s.ready())
      ..onText = (s, m) {
        if (m['type'] == 'stop') s.push({'type': 'pipeline_complete'});
      };
    mic = FakeCapture();
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    SubtitlePanel? panel,
    String target = 'en-US',
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      clipboardDir: home.clipboard,
      edge: home.edge(),
      backend: MemoryConfigBackend({...signedInAudarConfig()}),
      audarHttp: meetingsHttp().request,
      audarConnector: server.connect,
      deepLinks: _NoLinks(),
      capture: FakeCapture(),
      meetingCapture: mic,
      meetingsDir: Directory('${dir.path}/meetings'),
      liveTranslateDir: Directory('${dir.path}/lt'),
      subtitlePanel: panel ?? const NoSubtitlePanel(),
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_US',
      clock: () => tester.binding.clock.now(),
    );
    services.settings.liveTranslateTarget = target;
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    await tester.tap(find.text('Live Translation').first);
    await tester.pump();
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    await tester.pumpWidget(const SizedBox());
    s.settings.store.flush();
    await tester.pump(const Duration(seconds: 2));
  }

  /// The live dot and the caret animate forever, so pumpAndSettle would not return.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Real time for the file I/O, fake time for the widgets.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  testWidgets(
    'start, see sentences with their translations, end, open the saved session',
    (tester) async {
      final s = await pumpApp(tester);
      expect(
        find.text('Real-time speech, transcribed and translated as you talk.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('lt-history-empty')), findsOneWidget);
      expect(find.text('English'), findsOneWidget, reason: 'the stored target');

      await tester.tap(find.byKey(const Key('lt-start')));
      await until(
        tester,
        () =>
            mic.ctl != null &&
            server.sockets.isNotEmpty &&
            find.byKey(const Key('lt-timer')).evaluate().isNotEmpty,
      );
      expect(server.last.url.queryParameters['target_lang'], 'en-US');
      expect(find.byKey(const Key('lt-empty-hint')), findsOneWidget);
      expect(find.byKey(const Key('nav-live-translate')), findsOneWidget);

      mic.feed(2000);
      server.last
        ..push({'type': 'stt_segment', 'text': '大家好。', 'segment_index': 0})
        ..push({
          'type': 'translation_complete',
          'text': 'Hello, everyone.',
          'segment_index': 0,
        })
        ..push({'type': 'stt_partial', 'text': '今天', 'segment': 1});
      await tester.pump();
      expect(find.text('大家好。'), findsOneWidget);
      expect(find.text('Hello, everyone.', findRichText: true), findsOneWidget);
      expect(
        find.text('今天'),
        findsOneWidget,
        reason: 'the sentence being spoken, on the gray line',
      );
      expect(find.text('Translating…'), findsOneWidget);

      // Hide the original.
      await tester.tap(find.byKey(const Key('lt-display')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('lt-show-original')));
      await settle(tester);
      expect(find.text('大家好。'), findsNothing);
      expect(s.liveTranslate.showOriginal, isFalse);

      await tester.tap(find.byKey(const Key('lt-end')));
      await settle(tester);
      expect(find.text('Generate AI notes'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lt-end-notes')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('lt-end-confirm')));
      await until(
        tester,
        () => find.byKey(const Key('lt-detail-back')).evaluate().isNotEmpty,
      );
      expect(mic.ctl, isNull);
      expect(find.text('Hello, everyone.', findRichText: true), findsOneWidget);
      expect(
        find.text('今天', findRichText: true),
        findsOneWidget,
        reason: 'the unfinished sentence is kept',
      );
      expect(find.byKey(const Key('lt-open-notes')), findsNothing);

      await tester.tap(find.byKey(const Key('lt-detail-back')));
      await tester.pump();
      final id = s.liveTranslateHistory.records.single.id;
      expect(find.byKey(Key('lt-history-$id')), findsOneWidget);
      expect(find.textContaining('Microphone → English'), findsOneWidget);
      await finish(tester, s);
    },
  );

  testWidgets('switching language mid-session reconnects and is remembered', (
    tester,
  ) async {
    final s = await pumpApp(tester, target: '');
    await tester.tap(find.byKey(const Key('lt-start')));
    await until(
      tester,
      () =>
          server.sockets.isNotEmpty &&
          find.byKey(const Key('lt-language-chip')).evaluate().isNotEmpty,
    );
    expect(server.last.url.path, '/v1/speech/audio/transcriptions/ws');
    expect(find.text('Auto → Off'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lt-language-chip')));
    await settle(tester);
    await tester.tap(find.text('日本語').last);
    await until(tester, () => server.sockets.length == 2);
    await settle(tester);
    expect(server.last.url.queryParameters['target_lang'], 'ja-JP');
    expect(s.settings.liveTranslateTarget, 'ja-JP');

    // Nothing heard: End asks, then discards.
    await tester.tap(find.byKey(const Key('lt-end')));
    await settle(tester);
    expect(find.textContaining('No speech was captured'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lt-confirm-end')));
    await until(
      tester,
      () => find.byKey(const Key('lt-start')).evaluate().isNotEmpty,
    );
    expect(s.liveTranslateHistory.records, isEmpty);
    await finish(tester, s);
  });

  testWidgets(
    'subtitle mode floats the sentences; End on the strip asks in the window',
    (tester) async {
      final panel = FakeSubtitlePanel();
      final s = await pumpApp(tester, panel: panel);
      await tester.tap(find.byKey(const Key('lt-mode-subtitle')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('lt-start')));
      await until(
        tester,
        () => server.sockets.isNotEmpty && panel.shown.isNotEmpty,
      );
      expect(
        panel.shown.last.emptyHint,
        'Start speaking — the translation will appear here…',
      );

      server.last
        ..push({'type': 'stt_segment', 'text': 'Bonjour.', 'segment_index': 0})
        ..push({
          'type': 'translation_complete',
          'text': 'Hello.',
          'segment_index': 0,
        });
      await tester.pump();
      expect(panel.shown.last.lines.single, (
        original: 'Bonjour.',
        translation: 'Hello.',
      ));

      panel.actions_.add(SubtitleAction.pause);
      await tester.pump();
      expect(s.liveTranslate.isPaused, isTrue);
      expect(panel.shown.last.paused, isTrue);

      panel.actions_.add(SubtitleAction.end);
      await settle(tester);
      expect(panel.hides, 1);
      expect(find.text('Generate AI notes'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await settle(tester);
      expect(s.liveTranslate.isActive, isTrue);

      await tester.tap(find.byKey(const Key('lt-subtitles')));
      await tester.pump();
      expect(s.liveTranslate.subtitleMode, isTrue);
      unawaited(s.liveTranslate.end());
      await until(tester, () => !s.liveTranslate.isActive);
      expect(panel.hides, 2);
      await finish(tester, s);
    },
  );
}
