import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/services/live_translate/live_translate_session.dart';
import 'package:audar/services/live_translate/live_translator.dart';
import 'package:audar/services/live_translate/lt_models.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:audar/ui/live_translate/working_view.dart';
import 'package:audar/ui/theme/audar_theme.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_meetings.dart';
import '../support/test_home.dart';

void main() {
  late Directory dir;
  late FakeAudarServer server;
  late LiveTranslateSession session;
  var segments = 0;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('audar-lt-ui-');
    server = FakeAudarServer()..onConnect = ((s) => s.ready());
    segments = 0;
    final tokens = AudarTokenProvider.apiKey(
      apiBase: Uri.parse('https://api.example.com'),
      apiKey: 'k',
      http: FakeTokenEndpoint().request,
    );
    session = LiveTranslateSession(
      capture: FakeCapture(),
      history: LtHistoryStore(Directory('${dir.path}/history')),
      audioDir: Directory('${dir.path}/audio'),
      translator: (target, elapsedMs) => LiveTranslator(
        tokens: tokens,
        connector: server.connect,
        wsBase: Uri.parse('wss://api.example.com'),
        targetLanguage: target,
        elapsedMs: elapsedMs,
      ),
    );
  });

  tearDown(() async {
    session.dispose();
    await deleteTempDir(dir);
  });

  Widget view({LtFontSize fontSize = LtFontSize.standard}) => MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: audarTheme(Brightness.light),
    home: Scaffold(
      body: LtWorkingView(
        session: session,
        fontSize: fontSize,
        onFontSize: (_) {},
        onTargetChanged: (_) {},
        subtitlesSupported: false,
        showEndCard: false,
      ),
    ),
  );

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await session.start(targetLanguage: 'en-US');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
  }

  /// [n] more finished sentences, each long enough to wrap.
  Future<void> say(WidgetTester tester, int n) async {
    await tester.runAsync(() async {
      for (var k = 0; k < n; k++) {
        final i = segments++;
        server.last.push({
          'type': 'stt_segment',
          'text': 'Sentence $i ${'words ' * 30}',
          'segment_index': i,
        });
        server.last.push({
          'type': 'translation_complete',
          'text': 'Translation $i',
          'segment_index': i,
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    await tester.pump();
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('lt-transcript')),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  bool visible(WidgetTester tester, String text) {
    final f = find.textContaining(text, findRichText: true);
    if (f.evaluate().isEmpty) return false;
    final r = tester.getRect(f.first);
    return r.top >= 0 && r.bottom <= 700;
  }

  testWidgets('follows the newest sentence as the transcript grows', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpWidget(view());
    await say(tester, 3);
    for (var round = 0; round < 5; round++) {
      await say(tester, 4);
      expect(position(tester).pixels, 0);
      expect(
        visible(tester, 'Sentence ${segments - 1} '),
        isTrue,
        reason: 'round $round',
      );
    }
    expect(find.byKey(const Key('lt-back-to-live')), findsNothing);
  });

  testWidgets('opens at the newest sentence when the page is shown again', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpWidget(view());
    await say(tester, 20);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(view());
    await tester.pump();
    expect(visible(tester, 'Sentence 19 '), isTrue);
  });

  testWidgets('stays at the newest sentence when the font size changes', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpWidget(view());
    await say(tester, 20);
    await tester.pumpWidget(view(fontSize: LtFontSize.values.last));
    await tester.pump();
    await tester.pump();
    expect(visible(tester, 'Sentence 19 '), isTrue);
    session.setDisplay(translation: false);
    await tester.pump();
    await tester.pump();
    expect(visible(tester, 'Sentence 19 '), isTrue);
  });

  testWidgets('scrolled back, new sentences do not move what is being read', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpWidget(view());
    await say(tester, 20);
    await tester.drag(
      find.byKey(const Key('lt-transcript')),
      const Offset(0, 1200),
    );
    await tester.pump();
    expect(find.byKey(const Key('lt-back-to-live')), findsOneWidget);
    final reading = find.textContaining('Sentence 12 ', findRichText: true);
    final before = tester.getTopLeft(reading.first);

    await say(tester, 3);
    expect(tester.getTopLeft(reading.first), before);

    await tester.tap(find.byKey(const Key('lt-back-to-live')));
    await tester.pump();
    await tester.pump();
    expect(visible(tester, 'Sentence 22 '), isTrue);
    expect(find.byKey(const Key('lt-back-to-live')), findsNothing);
  });

  testWidgets('back to live from far back lands on the newest sentence', (
    tester,
  ) async {
    await start(tester);
    await tester.pumpWidget(view());
    await say(tester, 80);
    for (var k = 0; k < 6; k++) {
      await tester.fling(
        find.byKey(const Key('lt-transcript')),
        const Offset(0, 3000),
        8000,
      );
      await tester.pump(const Duration(seconds: 3));
    }
    expect(position(tester).pixels, greaterThan(8000));
    await say(tester, 2);
    await tester.tap(find.byKey(const Key('lt-back-to-live')));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(position(tester).pixels, 0);
    expect(visible(tester, 'Sentence 81 '), isTrue);
  });
}
