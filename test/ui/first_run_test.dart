import 'package:audar/app/app_services.dart';
import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/hotkey_config.dart';
import 'package:audar/core/hotkeys/keyboard.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/onboarding/first_run_controller.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:audar/ui/first_run/first_run_flow.dart';
import 'package:audar/ui/pages/settings_page.dart';
import 'package:audar/ui/theme/audar_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_onboarding.dart';
import '../support/fake_permissions.dart';

void main() {
  late FakeAudarServer server;
  late FakePermissions perms;
  late RecordingInserter inserter;
  late ScriptedCapture capture;
  late FakeMicrophones mics;

  setUp(() {
    server = FakeAudarServer();
    perms = FakePermissions();
    inserter = RecordingInserter();
    capture = ScriptedCapture();
    mics = FakeMicrophones();
  });

  /// The app for a signed-in user; [newUser] leaves the guide unfinished.
  Future<AppServices> pumpApp(
    WidgetTester tester, {
    bool newUser = true,
  }) async {
    final config = signedInAudarConfig();
    if (newUser) config.remove('onboarding');
    final services = AppServices.create(
      backend: MemoryConfigBackend(config),
      audarHttp: signedInAudarHttp().request,
      audarConnector: server.connect,
      capture: capture,
      inserter: inserter,
      permissions: perms,
      microphones: mics,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    await tester.pump();
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    s.settings.store.flush();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Finder guide() => find.byKey(const Key('first-run'));
  String progress(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('first-run-progress'))).data!;

  testWidgets(
    'a new user sees the guide once; skipping never blocks and is remembered',
    (tester) async {
      final s = await pumpApp(tester);
      expect(guide(), findsOneWidget);
      expect(progress(tester), '1 of 3 · Allow what dictation needs');
      expect(find.text('Processing in Audar Cloud'), findsOneWidget);

      await tester.tap(find.byKey(const Key('first-run-skip')));
      await tester.pumpAndSettle();
      expect(guide(), findsNothing);
      expect(
        find.byKey(const Key('sidebar-toggle')),
        findsOneWidget,
        reason: 'the app is usable at once',
      );
      expect(s.settings.firstRunGuide, SettingsRepository.firstRunSkipped);

      // A fresh window does not show it again.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(AudarApp(services: s));
      await tester.pump();
      expect(guide(), findsNothing);
      await finish(tester, s);
    },
  );

  testWidgets(
    'microphone denied, then allowed in System Settings; no system audio prompt',
    (tester) async {
      final s = await pumpApp(tester);
      await tester.pump();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('first-run-status-microphone')))
            .data,
        'Not granted',
      );
      await tester.tap(find.byKey(const Key('first-run-allow-microphone')));
      await tester.pumpAndSettle();
      // Declined prompt: System Settings opens and the page explains the way back.
      expect(perms.calls, ['requestMicrophone', 'open:microphone']);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('first-run-status-microphone')))
            .data,
        'Denied',
      );
      expect(
        find.textContaining('Privacy & Security › Microphone'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('first-run-allow-microphone')),
        findsOneWidget,
        reason: 'Open System Settings',
      );

      // The check page waits rather than opening the microphone.
      await tester.tap(find.byKey(const Key('first-run-next')));
      await tester.pumpAndSettle();
      expect(
        find.text('Allow microphone access to test your input.'),
        findsOneWidget,
      );
      expect(capture.starts, isEmpty);

      // Granted in System Settings; coming back re-checks.
      perms.microphone = PermissionState.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(find.text('Listening…'), findsOneWidget);
      expect(capture.starts, [null]);
      capture.level(0.8);
      await tester.pump();
      await tester.pump();
      expect(find.text('Sound detected'), findsOneWidget);

      // Another input restarts the check on it.
      await tester.tap(find.byKey(const Key('first-run-input')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USB Mic').last);
      await tester.pumpAndSettle();
      expect(s.settings.selectedMicrophone, 'usb');
      expect(capture.starts, [null, 'usb']);

      expect(perms.calls, isNot(contains('requestSystemAudio')));
      await tester.tap(find.byKey(const Key('first-run-skip')));
      await tester.pumpAndSettle();
      await finish(tester, s);
    },
  );

  testWidgets(
    'completing the guide: practice stays in the field, retry and discard work',
    (tester) async {
      perms
        ..microphone = PermissionState.granted
        ..accessibility = true;
      final s = await pumpApp(tester);
      await tester.tap(find.byKey(const Key('first-run-next')));
      await tester.pumpAndSettle();
      expect(progress(tester), '2 of 3 · Check your microphone');
      await tester.tap(find.byKey(const Key('first-run-next')));
      await tester.pumpAndSettle();
      expect(progress(tester), '3 of 3 · Try the shortcut');
      expect(find.text('Fn'), findsOneWidget, reason: 'the configured key');
      expect(find.textContaining('Hold Fn, say a sentence'), findsOneWidget);

      Future<void> practise(String text) async {
        scriptAudarRecognizer(server, text: text);
        final hold = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('first-run-hold'))),
        );
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump();
        expect(find.byKey(const Key('first-run-key-state')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('first-run-key-state')))
              .data,
          'Listening…',
        );
        for (var i = 0; i < 15; i++) {
          capture.level(0.6);
          await tester.pump(const Duration(milliseconds: 60));
        }
        await hold.up();
        await tester.pump(const Duration(milliseconds: 250));
        for (var i = 0; i < 5; i++) {
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 3));
      }

      TextField field() =>
          tester.widget<TextField>(find.byKey(const Key('first-run-sample')));

      await practise('first attempt');
      expect(field().controller!.text, 'first attempt');
      await practise('second attempt');
      expect(field().controller!.text, 'first attempt second attempt');
      expect(
        inserter.inserted,
        isEmpty,
        reason: 'practice never reaches the insertion service',
      );
      expect(s.dictation.history, isEmpty);

      await tester.tap(find.byKey(const Key('first-run-retry')));
      await tester.pump();
      expect(field().controller!.text, 'first attempt');

      // The field is editable.
      await tester.enterText(
        find.byKey(const Key('first-run-sample')),
        'my own words',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('first-run-discard')));
      await tester.pump();
      expect(field().controller!.text, '');

      await tester.tap(find.byKey(const Key('first-run-done')));
      await tester.pumpAndSettle();
      expect(guide(), findsNothing);
      expect(s.settings.firstRunGuide, SettingsRepository.firstRunCompleted);
      expect(s.dictation.resultSink, isNull);
      expect(inserter.inserted, isEmpty);
      await finish(tester, s);
    },
  );

  testWidgets('a remapped shortcut shows the new key in the practice step', (
    tester,
  ) async {
    perms
      ..microphone = PermissionState.granted
      ..accessibility = true;
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('first-run-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('first-run-next')));
    await tester.pumpAndSettle();
    expect(find.text('Fn'), findsOneWidget);
    expect(
      s.hotkeys.setFeatureBindings('dictation', [
        HotkeyBinding([MacKey.rightOption]),
      ]),
      isTrue,
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('ROpt'), findsOneWidget);
    expect(find.textContaining('Hold ROpt'), findsOneWidget);
    expect(find.text('Fn'), findsNothing);
    await tester.tap(find.byKey(const Key('first-run-skip')));
    await tester.pumpAndSettle();
    await finish(tester, s);
  });

  testWidgets(
    'returning users replay the guide from Settings › Help and the account menu',
    (tester) async {
      final s = await pumpApp(tester, newUser: false);
      expect(guide(), findsNothing);

      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('replay-setup')),
        300,
        scrollable: find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // scrollUntilVisible stops as soon as the row peeks in; bring it fully
      // into view so the tap lands on it whatever the page height.
      await tester.ensureVisible(find.byKey(const Key('replay-setup')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('replay-setup')));
      await tester.pumpAndSettle();
      expect(guide(), findsOneWidget);
      expect(progress(tester), startsWith('1 of 3'));
      await tester.tap(find.byKey(const Key('first-run-skip')));
      await tester.pumpAndSettle();
      expect(
        s.settings.firstRunGuide,
        SettingsRepository.firstRunCompleted,
        reason: 'replaying keeps completion',
      );

      await tester.tap(find.byKey(const Key('sidebar-account')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replay setup guide'));
      await tester.pumpAndSettle();
      expect(guide(), findsOneWidget);
      await tester.tap(find.byKey(const Key('first-run-skip')));
      await tester.pumpAndSettle();
      await finish(tester, s);
    },
  );

  group('layout', () {
    late FirstRunController controller;
    late DictationController dictation;

    Future<void> pumpFlow(
      WidgetTester tester, {
      required TextDirection direction,
      required Size size,
    }) async {
      final store = UserConfigStore(MemoryConfigBackend());
      final settings = SettingsRepository(store);
      final hotkeys = HotkeyConfigService(store, platform: HotkeyPlatform.mac);
      dictation = DictationController(
        capture: capture,
        inserter: inserter,
        createSession: (sid, codec) => throw UnimplementedError(),
        settings: () => const DictationSettings(),
        contextProvider: () async => {},
      );
      perms.microphone = PermissionState.denied;
      mics.devices = [
        (
          id: 'long',
          label: 'A very long external audio interface name, channel 1 and 2 (USB)',
        ),
      ];
      controller = FirstRunController(
        settings: settings,
        permissions: perms,
        hotkeys: hotkeys,
        dictation: dictation,
        microphones: mics,
        shortcutActive: ValueNotifier(false),
      )..showIfFirstRun();
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: audarTheme(Brightness.light),
          darkTheme: audarTheme(Brightness.dark),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => Directionality(
            textDirection: direction,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
          ),
          home: FirstRunFlow(controller: controller, onChangeShortcut: () {}),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> dispose(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      dictation.dispose();
    }

    for (final direction in TextDirection.values) {
      testWidgets(
        'every step renders at 200% text without overflow (${direction.name})',
        (tester) async {
          await pumpFlow(
            tester,
            direction: direction,
            size: const Size(900, 700),
          );
          for (var i = 0; i < FirstRunController.stepCount; i++) {
            expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
            // Every action is reachable by scrolling, none clipped away.
            for (final key in [
              'first-run-skip',
              i == 2 ? 'first-run-done' : 'first-run-next',
            ]) {
              final r = tester.getRect(find.byKey(Key(key)));
              expect(
                r.left >= 0 && r.right <= 900,
                isTrue,
                reason: '$key inside the window: $r',
              );
            }
            if (i < FirstRunController.stepCount - 1) {
              await tester.tap(find.byKey(const Key('first-run-next')));
              await tester.pumpAndSettle();
            }
          }
          expect(find.byKey(const Key('first-run-sample')), findsOneWidget);
          await dispose(tester);
        },
      );
    }

    testWidgets('RTL mirrors the header: Skip sits on the left of the title', (
      tester,
    ) async {
      await pumpFlow(
        tester,
        direction: TextDirection.rtl,
        size: const Size(1200, 800),
      );
      final skip = tester.getCenter(find.byKey(const Key('first-run-skip')));
      final title = tester.getCenter(find.text('Set up dictation'));
      expect(skip.dx, lessThan(title.dx));
      final back = find.byKey(const Key('first-run-back'));
      expect(back, findsNothing);
      await tester.tap(find.byKey(const Key('first-run-next')));
      await tester.pumpAndSettle();
      // Back is on the right (start) and the primary action on the left (end).
      expect(
        tester.getCenter(find.byKey(const Key('first-run-back'))).dx,
        greaterThan(
          tester.getCenter(find.byKey(const Key('first-run-next'))).dx,
        ),
      );
      await dispose(tester);
    });
  });
}
