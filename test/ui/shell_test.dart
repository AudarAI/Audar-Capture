import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_permissions.dart';
import '../support/test_home.dart';

/// The window shell: collapsible sidebar, the top bar's theme switch and
/// account menu, and the setup card at the foot of the sidebar.
void main() {
  Future<AppServices> pumpApp(
    WidgetTester tester, {
    SystemPermissions? permissions,
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      backend: MemoryConfigBackend({...signedInAudarConfig()}),
      audarHttp: signedInAudarHttp().request,
      audarConnector: FakeAudarServer().connect,
      permissions: permissions,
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
  }

  Finder menuItem(String label) => find.widgetWithText(MenuItemButton, label);

  testWidgets('the sidebar collapses to an icon rail and back', (tester) async {
    final s = await pumpApp(tester);
    expect(find.text('Shortcuts'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.text('Shortcuts'),
      findsNothing,
      reason: 'the rail shows icons only',
    );

    // The rail still navigates.
    await tester.tap(find.byTooltip('Shortcuts'));
    await tester.pumpAndSettle();
    expect(
      find.text('Shortcuts'),
      findsOneWidget,
      reason: 'the Shortcuts page is open',
    );

    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.text('Meeting Notes'),
      findsOneWidget,
      reason: 'labels are back',
    );
    await finish(tester, s);
  });

  testWidgets('the account menu opens Logs and Settings', (tester) async {
    final s = await pumpApp(tester);
    expect(
      find.text('Logs'),
      findsNothing,
      reason: 'Logs are not in the main navigation',
    );

    await tester.tap(find.byKey(const Key('sidebar-account')));
    await tester.pumpAndSettle();
    await tester.tap(menuItem('Logs'));
    // The menu runs its action once it has closed (one frame), then the page
    // rebuilds; Logs follow new records live, so it never "settles".
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('Recent diagnostic records, newest first.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('sidebar-account')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(menuItem('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const Key('ui-language')),
      findsOneWidget,
      reason: 'the Settings page is open',
    );
    await finish(tester, s);
  });

  testWidgets('signing out from the account menu returns to the login page', (
    tester,
  ) async {
    final s = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('sidebar-account')));
    await tester.pumpAndSettle();
    await tester.tap(menuItem('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-browser')), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets('the theme switch cycles system, light and dark', (tester) async {
    final s = await pumpApp(tester);
    expect(s.settings.theme, 'system');
    for (final next in ['light', 'dark', 'system']) {
      await tester.tap(find.byKey(const Key('theme-toggle')));
      await tester.pumpAndSettle();
      expect(s.settings.theme, next);
    }
    await finish(tester, s);
  });

  testWidgets(
    'on the rail the setup card is one alert that opens the sidebar',
    (tester) async {
      final s = await pumpApp(tester, permissions: FakePermissions());
      expect(
        find.text('Microphone access is needed for voice input'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pumpAndSettle();
      expect(
        find.text('Microphone access is needed for voice input'),
        findsNothing,
      );
      expect(find.byKey(const Key('permission-banner')), findsOneWidget);

      await tester.tap(find.byKey(const Key('permission-banner')));
      await tester.pumpAndSettle();
      expect(
        find.text('Microphone access is needed for voice input'),
        findsOneWidget,
      );
      await finish(tester, s);
    },
  );
}
