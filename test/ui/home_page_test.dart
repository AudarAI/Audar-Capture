import 'dart:async';

import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/hotkey_config.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/stt/recognition_session.dart';
import 'package:audar/ui/home/home_model.dart';
import 'package:audar/ui/pages/home_page.dart';
import 'package:audar/ui/theme/audar_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_meetings.dart' show FakeCapture;

/// One scripted utterance: returns [text], or throws [error].
class _Session implements RecognitionSession {
  _Session({this.text, this.error});
  final String? text;
  final SttError? error;

  @override
  Stream<String> get partials => const Stream.empty();
  @override
  Future<void> start(Map<String, Object?> context) async {}
  @override
  void sendAudio(List<int> frame) {}
  @override
  Future<RecognitionResult> commitAndWait() async {
    if (error != null) throw error!;
    return RecognitionResult(text: text, asr: text, hasVoice: true);
  }

  @override
  Future<void> cancel() async {}
  @override
  Future<void> dispose() async {}
}

class _Inserter implements TextInserter {
  bool ok = true;
  @override
  Future<InsertResult> insert(String text) async =>
      ok ? const InsertResult.ok() : const InsertResult.failed(1001);
}

/// Home's collaborators, with no hardware behind them.
class _Rig {
  _Rig(WidgetTester tester, {bool? shortcutActive}) {
    dictation = DictationController(
      capture: capture,
      inserter: inserter,
      createSession: (_, _) => nextSession(),
      settings: () => const DictationSettings(),
      contextProvider: () async => {},
      clock: () => tester.binding.clock.now(),
    );
    active = shortcutActive == null ? null : ValueNotifier(shortcutActive);
    model = HomeModel(
      dictation: dictation,
      hotkeys: hotkeys,
      settings: settings,
      shortcutActive: active,
    );
  }

  final settings = SettingsRepository(UserConfigStore(MemoryConfigBackend()));
  late final hotkeys = HotkeyConfigService(
    settings.store,
    platform: HotkeyPlatform.mac,
  );
  final capture = FakeCapture();
  final inserter = _Inserter();
  RecognitionSession Function() nextSession = () => _Session(text: 'hello');
  late final DictationController dictation;
  late final ValueNotifier<bool>? active;
  late final HomeModel model;

  final calls = <String>[];

  void addHistory(int n) {
    final start = DateTime(2026, 12, 30, 9);
    for (var i = 0; i < n; i++) {
      dictation.history.insert(0, (
        text: 'Dictation number $i',
        at: start.add(Duration(minutes: i)),
      ));
    }
  }

  Widget app({
    TextDirection? direction,
    double textScale = 1,
    Locale locale = const Locale('en'),
    Brightness brightness = Brightness.light,
  }) => MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: audarTheme(brightness),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: direction == null
          ? child!
          : Directionality(textDirection: direction, child: child!),
    ),
    home: Scaffold(
      body: HomePage(
        model: model,
        onNewMeeting: () => calls.add('new-meeting'),
        onImportFile: () => calls.add('import'),
        onPractice: () => calls.add('practice'),
        onOpenShortcuts: () => calls.add('shortcuts'),
        onFixShortcut: () => calls.add('fix'),
      ),
    ),
  );

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    model.dispose();
    dictation.dispose();
    settings.store.flush();
    await hotkeys.dispose();
  }
}

/// Size of the window the page is shown in.
void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Starts hands-free, lets it run past the accidental-press window, stops it
/// and lets recognition finish.
Future<void> _dictate(WidgetTester tester, _Rig rig) async {
  rig.dictation.togglePressed('hands-free');
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
  rig.dictation.togglePressed('hands-free');
  await tester.pump(const Duration(milliseconds: 250));
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

void main() {
  testWidgets('empty history shows the empty state and a practice action', (
    tester,
  ) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester);
    await tester.pumpWidget(rig.app());

    expect(find.text('Recent dictations'), findsOneWidget);
    expect(find.text('No dictations yet'), findsOneWidget);
    expect(find.text('Hold Fn to dictate'), findsOneWidget);
    expect(find.text('System default microphone'), findsOneWidget);
    expect(find.text('Dictation via Audar Cloud'), findsOneWidget);
    expect(find.byKey(const Key('hotkey-inactive')), findsNothing);

    await tester.tap(find.byKey(const Key('home-practice')));
    await tester.tap(find.byKey(const Key('home-new-meeting')));
    await tester.tap(find.byKey(const Key('home-import-file')));
    expect(rig.calls, ['practice', 'new-meeting', 'import']);
    await rig.dispose(tester);
  });

  testWidgets('input and engine follow the settings', (tester) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester);
    await tester.pumpWidget(rig.app());
    rig.settings
      ..selectMicrophone('usb-1', 'USB Mic')
      ..speechEngine = 'edge';
    await tester.pump();
    expect(find.text('USB Mic'), findsOneWidget);
    expect(find.text('Dictation on this Mac'), findsOneWidget);
    await rig.dispose(tester);
  });

  testWidgets('50 of 60 dictations are listed and scroll without overflow', (
    tester,
  ) async {
    _size(tester, const Size(1000, 800));
    final rig = _Rig(tester)..addHistory(60);
    await tester.pumpWidget(rig.app());

    expect(find.text('60'), findsOneWidget, reason: 'the count is the total');
    expect(find.text('Dictation number 59'), findsOneWidget);
    expect(find.byKey(const Key('home-empty')), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Dictation number 10'),
      400,
      scrollable: find.descendant(
        of: find.byKey(const Key('home-list')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dictation number 10'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('home-list')),
      const Offset(0, -4000),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Dictation number 9'),
      findsNothing,
      reason: 'only the newest ${HomePage.recentLimit} are listed',
    );
    expect(tester.takeException(), isNull);
    await rig.dispose(tester);
  });

  testWidgets('a remapped shortcut shows the new key; none offers Shortcuts', (
    tester,
  ) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester);
    await tester.pumpWidget(rig.app());
    expect(find.text('Hold Fn to dictate'), findsOneWidget);

    expect(
      rig.hotkeys.setFeatureBindings('dictation', [
        HotkeyBinding([61]),
      ]),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.text('Hold ROpt to dictate'), findsOneWidget);
    expect(find.text('Hold Fn to dictate'), findsNothing);

    expect(rig.hotkeys.setFeatureBindings('dictation', const []), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Hold to talk'), findsOneWidget);
    expect(find.text('No dictation shortcut is set.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-set-shortcut')));
    expect(rig.calls, ['shortcuts']);
    await rig.dispose(tester);
  });

  testWidgets('an inactive shortcut is explained with a fix action', (
    tester,
  ) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester, shortcutActive: false);
    await tester.pumpWidget(rig.app());
    expect(find.byKey(const Key('hotkey-inactive')), findsOneWidget);
    expect(find.text('Shortcut inactive'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hotkey-fix')));
    expect(rig.calls, ['fix']);

    rig.active!.value = true;
    await tester.pump();
    expect(find.byKey(const Key('hotkey-inactive')), findsNothing);
    await rig.dispose(tester);
  });

  testWidgets(
    'a failed capture offers retry and copy and keeps the last result',
    (tester) async {
      _size(tester, const Size(1000, 900));
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final rig = _Rig(tester);
      await tester.pumpWidget(rig.app());

      // Recognised, but it could not be typed: the result card keeps it.
      rig
        ..inserter.ok = false
        ..nextSession = () => _Session(text: 'First take');
      await _dictate(tester, rig);
      expect(find.byKey(const Key('result-card')), findsOneWidget);
      expect(find.text('First take'), findsNWidgets(2), reason: 'card + list');

      // The next capture fails.
      rig.nextSession = () => _Session(error: SttError(20002, ''));
      await _dictate(tester, rig);
      expect(rig.dictation.value.phase, DictationPhase.error);
      expect(find.text('Dictation failed'), findsOneWidget);
      expect(find.byKey(const Key('home-retry')), findsOneWidget);
      expect(find.byKey(const Key('home-copy-last')), findsOneWidget);
      expect(find.byKey(const Key('result-card')), findsOneWidget);

      // The controller settles back to idle; Home keeps both.
      await tester.pump(const Duration(seconds: 7));
      expect(rig.dictation.value.phase, DictationPhase.idle);
      expect(find.byKey(const Key('home-failure')), findsOneWidget);
      expect(find.byKey(const Key('result-card')), findsOneWidget);
      expect(rig.dictation.history.map((h) => h.text), ['First take']);

      await tester.tap(find.byKey(const Key('home-copy-last')));
      await tester.pump();
      expect(copied, ['First take']);
      expect(find.text('Copied'), findsOneWidget);

      // Retry starts a new capture and clears the failure.
      rig.nextSession = () => _Session(text: 'Second take');
      rig.inserter.ok = true;
      await tester.tap(find.byKey(const Key('home-retry')));
      await tester.pump();
      expect(rig.dictation.isRecording, isTrue);
      expect(find.byKey(const Key('home-failure')), findsNothing);
      await tester.pump(const Duration(milliseconds: 900));
      rig.dictation.togglePressed('hands-free');
      await tester.pump(const Duration(milliseconds: 250));
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(
        find.byKey(const Key('result-card')),
        findsNothing,
        reason: 'the newer result was typed',
      );
      await tester.pump(const Duration(seconds: 5));
      await rig.dispose(tester);
    },
  );

  testWidgets('dismissing the failure and the result card hides them', (
    tester,
  ) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester);
    await tester.pumpWidget(rig.app());
    rig.addHistory(1);
    rig.dictation.value = const DictationStatus(
      phase: DictationPhase.popup,
      text: 'Kept text',
    );
    await tester.pump();
    rig.dictation.value = const DictationStatus(phase: DictationPhase.error);
    await tester.pump();
    expect(find.byKey(const Key('home-failure')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-failure-dismiss')));
    await tester.pump();
    expect(find.byKey(const Key('home-failure')), findsNothing);
    await tester.tap(find.byKey(const Key('result-dismiss')));
    await tester.pump();
    expect(find.byKey(const Key('result-card')), findsNothing);
    expect(rig.dictation.history, hasLength(1));
    await rig.dispose(tester);
  });

  testWidgets('Tab moves through the actions in reading order', (tester) async {
    _size(tester, const Size(1100, 1400));
    final rig = _Rig(tester, shortcutActive: false)..addHistory(2);
    await tester.pumpWidget(rig.app());
    rig.dictation.value = const DictationStatus(
      phase: DictationPhase.popup,
      text: 'Kept text',
    );
    await tester.pump();
    rig.dictation.value = const DictationStatus(phase: DictationPhase.error);
    await tester.pump();

    const named = {
      'hotkey-fix',
      'hands-free',
      'home-new-meeting',
      'home-import-file',
      'home-retry',
      'home-copy-last',
      'home-failure-dismiss',
      'result-copy',
      'result-dismiss',
    };
    String focused() {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx == null) return 'none';
      var name = ctx.widget is EditableText ? 'selectable' : '?';
      if (name == '?') {
        ctx.visitAncestorElements((e) {
          final k = e.widget.key;
          if (k is ValueKey<String> && named.contains(k.value)) {
            name = k.value;
            return false;
          }
          if (e.widget is IconButton &&
              (e.widget as IconButton).tooltip == 'Copy') {
            name = 'row-copy';
            return false;
          }
          return true;
        });
      }
      return name;
    }

    final order = <String>[];
    for (var i = 0; i < 11; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      order.add(focused());
    }
    expect(order, [
      'hotkey-fix',
      'hands-free',
      'home-new-meeting',
      'home-import-file',
      'home-retry',
      'home-copy-last',
      'home-failure-dismiss',
      'result-copy',
      'result-dismiss',
      'row-copy',
      'row-copy',
    ]);
    // A focused row shows its copy action.
    final opacity = tester.widget<AnimatedOpacity>(
      find
          .ancestor(
            of: find.byTooltip('Copy').last,
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
    expect(opacity.opacity, 1);
    await rig.dispose(tester);
  });

  group('no overflow', () {
    Future<void> check(
      WidgetTester tester, {
      required Size size,
      double textScale = 1,
      TextDirection? direction,
      Brightness brightness = Brightness.light,
      Locale locale = const Locale('en'),
    }) async {
      _size(tester, size);
      final rig = _Rig(tester, shortcutActive: false)..addHistory(50);
      rig.settings.selectMicrophone(
        'usb',
        'A very long external USB microphone name',
      );
      await tester.pumpWidget(
        rig.app(
          textScale: textScale,
          direction: direction,
          brightness: brightness,
          locale: locale,
        ),
      );
      rig.dictation.value = const DictationStatus(
        phase: DictationPhase.popup,
        text: 'Kept text that could not be typed into the focused app',
      );
      await tester.pump();
      rig.dictation.value = const DictationStatus(phase: DictationPhase.error);
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Build every row on the way down.
      for (var i = 0; i < 40; i++) {
        await tester.drag(
          find.byKey(const Key('home-list')),
          const Offset(0, -300),
        );
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.text('Dictation number 0'), findsOneWidget);
      await rig.dispose(tester);
    }

    testWidgets('narrow window', (tester) async {
      await check(tester, size: const Size(320, 700));
    });

    testWidgets('2.0 text scale, wide', (tester) async {
      await check(tester, size: const Size(1000, 800), textScale: 2);
    });

    testWidgets('2.0 text scale, narrow', (tester) async {
      await check(tester, size: const Size(360, 800), textScale: 2);
    });

    testWidgets('right-to-left, narrow, 2.0 text scale, dark', (tester) async {
      await check(
        tester,
        size: const Size(360, 800),
        textScale: 2,
        direction: TextDirection.rtl,
        brightness: Brightness.dark,
      );
    });

    testWidgets('right-to-left, wide', (tester) async {
      await check(
        tester,
        size: const Size(1000, 800),
        direction: TextDirection.rtl,
      );
    });

    testWidgets('Traditional Chinese, 2.0 text scale', (tester) async {
      await check(
        tester,
        size: const Size(420, 800),
        textScale: 2,
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      );
    });
  });

  testWidgets('right-to-left mirrors the deck', (tester) async {
    _size(tester, const Size(1000, 900));
    final rig = _Rig(tester);
    await tester.pumpWidget(rig.app(direction: TextDirection.rtl));
    final orb = tester.getCenter(find.byKey(const Key('hold-to-talk')));
    final title = tester.getCenter(find.byKey(const Key('home-dictate-title')));
    expect(orb.dx, greaterThan(title.dx), reason: 'orb on the right in RTL');
    await rig.dispose(tester);
  });
}
