import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:audar/ui/theme/audar_theme.dart';
import 'package:audar/ui/widgets/spoken_language_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_edge.dart';
import '../support/fake_permissions.dart';

class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

/// Settings › Spoken languages: a searchable picker kept apart from the
/// interface language, limited to what the selected engine accepts.
void main() {
  late MemoryConfigBackend backend;
  late SettingsRepository settings;

  setUp(() {
    backend = MemoryConfigBackend();
    settings = SettingsRepository(UserConfigStore(backend));
  });

  Future<void> pumpRow(
    WidgetTester tester, {
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
    Size size = const Size(1000, 800),
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        theme: audarTheme(Brightness.light),
        // Wraps the navigator, so the dialog gets the same scale and direction.
        builder: (context, child) => Directionality(
          textDirection: direction,
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: SpokenLanguagesSettingsRow(settings: settings),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls [key] into view, then taps it.
  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('spoken-languages-edit')));
    await tester.pumpAndSettle();
    expect(find.byType(SpokenLanguagePickerDialog), findsOneWidget);
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(
      find.byKey(const Key('spoken-language-search')),
      text,
    );
    await tester.pump();
  }

  /// Presses Enter in the search field (adds the first match).
  Future<void> submit(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  /// Tabs until something inside [target] has focus.
  Future<void> tabTo(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 40; i++) {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused != null &&
          find
              .descendant(
                of: target,
                matching: find.byWidget(focused.widget),
                matchRoot: true,
              )
              .evaluate()
              .isNotEmpty) {
        return;
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    fail('could not reach $target with Tab');
  }

  testWidgets('search with no results says so and offers nothing to add', (
    tester,
  ) async {
    await pumpRow(tester);
    await openPicker(tester);
    expect(find.byKey(const Key('spoken-language-option-ar')), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);
    expect(
      find.text('Arabic'),
      findsOneWidget,
      reason: 'secondary label in the interface language',
    );

    await search(tester, 'klingon');
    expect(find.byKey(const Key('spoken-language-no-results')), findsOneWidget);
    expect(find.text('No languages match “klingon”.'), findsOneWidget);
    expect(
      find.text('Audar Cloud supports only the languages listed here.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('spoken-language-option-ar')), findsNothing);

    await submit(tester);
    expect(find.byKey(const Key('spoken-language-automatic')), findsOneWidget);
    await tapKey(tester, 'spoken-languages-save');
    expect(
      settings.speechLanguages,
      isEmpty,
      reason: 'Enter with no match adds nothing',
    );
    settings.store.flush();
  });

  testWidgets(
    'keyboard: search and Enter add, Escape cancels, Tab reaches remove and save',
    (tester) async {
      settings.speechEngine = 'edge';
      await pumpRow(tester);
      await openPicker(tester);
      expect(
        find.text(
          'Showing what On this Mac supports. The speech engine is chosen in Settings › Speech engine.',
        ),
        findsOneWidget,
      );
      // Only what the model takes is offered.
      expect(find.byKey(const Key('spoken-language-option-zh')), findsNothing);

      // The search field has focus when the picker opens.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await search(tester, 'arab');
      await submit(tester);
      expect(
        find.byKey(const Key('spoken-language-selected-ar')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('spoken-language-search')))
            .controller!
            .text,
        isEmpty,
        reason: 'the query clears after adding',
      );

      // Escape discards the draft.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(SpokenLanguagePickerDialog), findsNothing);
      expect(settings.speechLanguages, isEmpty);

      await openPicker(tester);
      await search(tester, 'العر');
      await submit(tester);
      await search(tester, 'eng');
      await submit(tester);
      expect(
        find.byKey(const Key('spoken-language-selected-ar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('spoken-language-selected-en')),
        findsOneWidget,
      );
      expect(
        find.text(
          'With both selected, each recording is detected as Arabic or English. English words inside Arabic speech may be missed.',
        ),
        findsOneWidget,
      );

      // Remove English from the keyboard, add it back, then save.
      await tabTo(tester, find.byKey(const Key('spoken-language-remove-en')));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('spoken-language-selected-en')),
        findsNothing,
      );
      await search(tester, 'english');
      await submit(tester);
      await tabTo(tester, find.byKey(const Key('spoken-languages-save')));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.byType(SpokenLanguagePickerDialog), findsNothing);
      expect(settings.speechLanguages, ['ar', 'en']);
      expect(settings.edgeSpeechMode, 'auto');
      expect(find.text('العربية · English'), findsOneWidget);
      settings.store.flush();
    },
  );

  testWidgets('the choice survives a relaunch (settings store round trip)', (
    tester,
  ) async {
    settings.speechEngine = 'edge';
    await pumpRow(tester);
    await openPicker(tester);
    await tapKey(tester, 'spoken-language-option-ar');
    await tapKey(tester, 'spoken-language-variant-ar-gulf');
    await tapKey(tester, 'spoken-languages-save');
    settings.store.flush();

    // A new store over the same saved data, as after quitting and reopening.
    settings = SettingsRepository(
      UserConfigStore(MemoryConfigBackend(backend.load())),
    );
    expect(settings.speechLanguages, ['ar-gulf']);
    expect(settings.edgeSpeechMode, 'emirati');
    await pumpRow(tester);
    expect(find.text('العربية – Gulf Arabic (conversational)'), findsOneWidget);
    await openPicker(tester);
    expect(
      find.byKey(const Key('spoken-language-selected-ar-gulf')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ChoiceChip>(
            find.byKey(const Key('spoken-language-variant-ar-gulf')),
          )
          .selected,
      isTrue,
    );
    // Gulf Arabic has no mixed mode, so English can't be added next to it.
    expect(find.text("Can't be combined on On this Mac"), findsOneWidget);
    await tapKey(tester, 'spoken-language-option-en');
    expect(find.byKey(const Key('spoken-language-selected-en')), findsNothing);
    settings.store.flush();
  });

  testWidgets(
    'switching engines explains an unsupported choice and keeps the engine',
    (tester) async {
      settings
        ..speechEngine = 'edge'
        ..speechLanguages = const ['ar', 'en'];
      await pumpRow(tester);
      expect(
        find.byKey(const Key('spoken-languages-row-issue')),
        findsOneWidget,
      );
      expect(find.textContaining("Spoken languages don't match"), findsNothing);

      settings.speechEngine = 'cloud';
      await tester.pumpAndSettle();
      expect(
        find.text("Spoken languages don't match Audar Cloud"),
        findsOneWidget,
      );
      expect(
        find.textContaining('Audar Cloud takes one spoken language at a time.'),
        findsOneWidget,
      );
      expect(settings.speechEngine, 'cloud');
      expect(settings.speechLanguages, [
        'ar',
        'en',
      ], reason: 'nothing changes until the user decides');
      expect(settings.cloudSpeechLanguage, isNull);

      // Recovery 1: choose again. The picker blocks saving until it fits.
      await tapKey(tester, 'spoken-languages-issue-choose');
      expect(find.byKey(const Key('spoken-languages-issue')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('spoken-languages-save')),
            )
            .onPressed,
        isNull,
      );
      await tapKey(tester, 'spoken-language-option-ar');
      expect(find.byKey(const Key('spoken-languages-issue')), findsNothing);
      await tapKey(tester, 'spoken-languages-save');
      expect(settings.speechLanguages, ['ar']);
      expect(settings.cloudSpeechLanguage, 'ar');
      expect(settings.speechEngine, 'cloud');

      // Recovery 2: automatic.
      settings.speechLanguages = const ['ar-gulf'];
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          "Audar Cloud can't use العربية – Gulf Arabic (conversational).",
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'spoken-languages-issue-automatic');
      expect(settings.speechLanguages, isEmpty);
      expect(settings.speechEngine, 'cloud');
      expect(
        find.byKey(const Key('spoken-languages-issue-choose')),
        findsNothing,
      );
      settings.store.flush();
    },
  );

  testWidgets('cancel keeps the saved choice', (tester) async {
    settings.speechLanguages = const ['en'];
    await pumpRow(tester);
    await openPicker(tester);
    await tapKey(tester, 'spoken-language-option-ar');
    expect(
      find.byKey(const Key('spoken-language-selected-ar')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('spoken-language-selected-en')),
      findsNothing,
      reason: 'the cloud takes one',
    );
    await tapKey(tester, 'spoken-languages-cancel');
    expect(settings.speechLanguages, ['en']);
    settings.store.flush();
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      '200% text, ${direction.name}: nothing overflows and actions stay reachable',
      (tester) async {
        settings
          ..speechEngine = 'cloud'
          ..speechLanguages = const ['ar-gulf', 'en'];
        await pumpRow(
          tester,
          textScale: 2,
          direction: direction,
          size: const Size(900, 760),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('spoken-languages-row-issue')),
          findsOneWidget,
        );

        await openPicker(tester);
        expect(tester.takeException(), isNull);
        // Fix the carry-over, then build the A8 choice on the engine that takes it.
        await tapKey(tester, 'spoken-languages-keep-supported');
        await tapKey(tester, 'spoken-languages-cancel');

        settings
          ..speechEngine = 'edge'
          ..speechLanguages = const ['ar', 'en'];
        await tester.pumpAndSettle();
        await openPicker(tester);
        expect(tester.takeException(), isNull);
        await search(tester, 'zzz');
        expect(tester.takeException(), isNull);
        await search(tester, '');

        // The Arabic name reads right to left whatever the interface direction.
        final arabic = find.descendant(
          of: find.byKey(const Key('spoken-language-selected-ar')),
          matching: find.text('العربية'),
        );
        expect(tester.widget<Text>(arabic).textDirection, TextDirection.rtl);
        final english = find.descendant(
          of: find.byKey(const Key('spoken-language-selected-en')),
          matching: find.text('English'),
        );
        expect(tester.widget<Text>(english).textDirection, TextDirection.ltr);
        // Main language first, in reading order.
        final arTop = tester
            .getTopLeft(find.byKey(const Key('spoken-language-selected-ar')))
            .dy;
        final enTop = tester
            .getTopLeft(find.byKey(const Key('spoken-language-selected-en')))
            .dy;
        expect(arTop, lessThan(enTop));
        // The remove button sits at the row's end for the interface direction.
        final row = tester.getRect(
          find.byKey(const Key('spoken-language-selected-ar')),
        );
        final remove = tester.getRect(
          find.byKey(const Key('spoken-language-remove-ar')),
        );
        expect(
          direction == TextDirection.ltr
              ? remove.center.dx > row.center.dx
              : remove.center.dx < row.center.dx,
          isTrue,
        );

        // Cancel and Save are fully on screen and not clipped.
        final screen = Offset.zero & tester.view.physicalSize;
        for (final key in [
          'spoken-languages-cancel',
          'spoken-languages-save',
        ]) {
          final rect = tester.getRect(find.byKey(Key(key)));
          expect(
            screen.contains(rect.topLeft) && screen.contains(rect.bottomRight),
            isTrue,
            reason: key,
          );
          final text = find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Text),
          );
          expect(tester.getSize(text).width, greaterThan(0));
        }
        await tapKey(tester, 'spoken-languages-save');
        expect(settings.speechLanguages, ['ar', 'en']);
        expect(tester.takeException(), isNull);
        settings.store.flush();
      },
    );
  }

  testWidgets(
    'Chinese interface: native names stay, secondary labels are localised',
    (tester) async {
      await pumpRow(tester, locale: const Locale('zh'));
      expect(find.text('说话语言'), findsOneWidget);
      await openPicker(tester);
      expect(find.text('العربية'), findsOneWidget);
      expect(find.text('阿拉伯语'), findsOneWidget);
      await search(tester, '阿拉伯');
      expect(
        find.byKey(const Key('spoken-language-option-ar')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('spoken-language-option-en')), findsNothing);
      settings.store.flush();
    },
  );

  group('in the app', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('spoken-ui'));
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    testWidgets(
      'Settings shows the row apart from the interface language; engine switch warns in place',
      (tester) async {
        final edge = fakeEdgeManager(Directory('${root.path}/edge'));
        final services = AppServices.create(
          backend: MemoryConfigBackend({
            ...signedInAudarConfig(),
            'speech': {'engine': 'edge', 'edgeMode': 'emirati'},
          }),
          audarHttp: signedInAudarHttp().request,
          audarConnector: FakeAudarServer().connect,
          platform: HotkeyPlatform.mac,
          systemLocale: 'en_GB',
          clock: () => tester.binding.clock.now(),
          edge: edge,
          deepLinks: _NoLinks(),
          meetingsDir: Directory('${root.path}/meetings'),
          liveTranslateDir: Directory('${root.path}/lt'),
          clipboardDir: Directory('${root.path}/clipboard'),
          permissions: FakePermissions(
            microphone: PermissionState.granted,
            accessibility: true,
          ),
        );
        await tester.runAsync(edge.init);
        tester.view.physicalSize = const Size(1400, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(AudarApp(services: services));
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        // Migrated from the old on-device setting.
        expect(services.settings.speechLanguages, ['ar-gulf']);
        expect(find.byKey(const Key('ui-language')), findsOneWidget);
        expect(find.byKey(const Key('spoken-languages')), findsOneWidget);
        expect(find.byKey(const Key('audar-language')), findsNothing);

        await tester.scrollUntilVisible(
          find.byKey(const Key('engine-cloud')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('engine-language-issue')), findsOneWidget);
        expect(
          find.text("Spoken languages don't match Audar Cloud"),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('engine-cloud')));
        await tester.pumpAndSettle();
        expect(services.settings.speechEngine, 'cloud');
        // Next to the engine choice, and on the languages row further up.
        expect(
          find.descendant(
            of: find.byKey(const Key('engine-language-issue')),
            matching: find.text("Spoken languages don't match Audar Cloud"),
          ),
          findsOneWidget,
        );
        final page = tester.state<ScrollableState>(
          find
              .ancestor(
                of: find.byKey(const Key('engine-language-issue')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        page.position.jumpTo(0);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('spoken-languages')),
            matching: find.text("Spoken languages don't match Audar Cloud"),
          ),
          findsOneWidget,
        );
        expect(services.settings.speechLanguages, ['ar-gulf']);

        services.settings.store.flush();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 5));
      },
    );
  });
}
