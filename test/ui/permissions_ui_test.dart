import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/permission_helper_panel.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_permissions.dart';
import '../support/test_home.dart';

void main() {
  Future<AppServices> pumpApp(
    WidgetTester tester,
    SystemPermissions permissions, {
    String language = '',
    FakeDragHelperPanel? helper,
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      backend: MemoryConfigBackend({
        ...signedInAudarConfig(),
        'preferences': {'language': language},
      }),
      audarHttp: signedInAudarHttp().request,
      capture: SyntheticPcmCapture(),
      permissions: permissions,
      dragHelperPanel: helper,
      launchDiagnostics: helper,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    await tester.pump();
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    s.settings.store.flush();
    // Dispose the widgets so the banner's poll timer is cancelled.
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets(
    'banner lists missing microphone and accessibility; grant prompts',
    (tester) async {
      final fake = FakePermissions();
      final s = await pumpApp(tester, fake);
      expect(find.byKey(const Key('permission-banner')), findsOneWidget);
      expect(
        find.text('Microphone access is needed for voice input'),
        findsOneWidget,
      );
      expect(find.text('Accessibility Access'), findsOneWidget);

      await tester.tap(find.byKey(const Key('banner-mic-action')));
      await tester.pump();
      expect(fake.calls, ['requestMicrophone']);
      await tester.pump(const Duration(milliseconds: 500));
      expect(fake.opened, [PermissionKind.microphone]);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(
        find.text(
          'Microphone access was denied. Please enable it in System Settings',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('banner-accessibility-action')));
      await tester.pump();
      expect(fake.opened.last, PermissionKind.accessibility);

      // Granted in System Settings: the next poll hides the banner.
      fake
        ..microphone = PermissionState.granted
        ..accessibility = true;
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('permission-banner')), findsNothing);
      await finish(tester, s);
    },
  );

  testWidgets('restricted microphone shows no button', (tester) async {
    final s = await pumpApp(
      tester,
      FakePermissions(
        microphone: PermissionState.restricted,
        accessibility: true,
      ),
    );
    expect(find.textContaining('restricted'), findsOneWidget);
    expect(find.byKey(const Key('banner-mic-action')), findsNothing);
    expect(find.byKey(const Key('banner-accessibility-action')), findsNothing);
    await finish(tester, s);
  });

  testWidgets('settings panel shows each status and the matching action', (
    tester,
  ) async {
    final fake = FakePermissions(
      microphone: PermissionState.granted,
      accessibility: false,
      screenRecording: PermissionState.notDetermined,
    );
    final s = await pumpApp(tester, fake);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Permissions'), findsOneWidget);
    String status(String id) =>
        tester.widget<Text>(find.byKey(Key('permission-status-$id'))).data!;
    expect(status('microphone'), 'Granted');
    expect(status('accessibility'), 'Denied');
    expect(status('screen-recording'), 'Not granted');
    expect(find.byKey(const Key('permission-action-microphone')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('permission-action-system-audio')),
        matching: find.text('Grant Access'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('permission-action-screen-recording')),
        matching: find.text('Open System Settings'),
      ),
      findsOneWidget,
    );

    // The roomier Settings layout puts this row below a 1400 px window.
    await tester.ensureVisible(
      find.byKey(const Key('permission-action-screen-recording')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('permission-action-screen-recording')),
    );
    await tester.pumpAndSettle();
    expect(fake.calls, ['open:screen-recording']);

    // Returning to the app re-checks every row.
    fake.accessibility = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(status('accessibility'), 'Granted');
    await finish(tester, s);
  });

  testWidgets('panel and banner are localised', (tester) async {
    final s = await pumpApp(tester, FakePermissions(), language: 'zh-CN');
    expect(find.text('需要麦克风权限以进行语音输入'), findsOneWidget);
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('辅助功能'), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets('ungated platforms show neither banner nor panel', (
    tester,
  ) async {
    final s = await pumpApp(tester, const UngatedPermissions());
    expect(find.byKey(const Key('permission-banner')), findsNothing);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('permissions-refresh')), findsNothing);
    await finish(tester, s);
  });

  testWidgets(
    'opening System Settings shows the drag helper for that permission',
    (tester) async {
      final fake = FakePermissions(microphone: PermissionState.granted);
      final helper = FakeDragHelperPanel();
      final s = await pumpApp(tester, fake, helper: helper, language: 'zh-CN');
      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('permission-action-accessibility')),
      );
      await tester.pumpAndSettle();
      expect(fake.opened, [PermissionKind.accessibility]);
      final (content, frame) = helper.shown.single;
      expect(content.kind, PermissionKind.accessibility);
      expect(content.instruction, '将 Audar Capture 拖到上方列表中即可允许辅助功能');
      expect(content.dragLabel, '拖动');
      expect(frame.width, 460);

      // Granted in System Settings: the helper's own poll closes it.
      fake.accessibility = true;
      await tester.pump(const Duration(milliseconds: 1500));
      expect(s.dragHelper!.visible, isFalse);
      await finish(tester, s);
    },
  );

  testWidgets('debug-run diagnostics explain why grants do not stick', (
    tester,
  ) async {
    final helper = FakeDragHelperPanel()
      ..launch = const LaunchDiagnostics(
        bundlePath: '/build/macos/Build/Products/Debug/audar.app',
        responsibleApp: 'Code',
        adHocSigned: true,
      );
    final s = await pumpApp(tester, FakePermissions(), helper: helper);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('permission-diagnostics')), findsOneWidget);
    expect(
      find.textContaining("macOS checks Code's permissions"),
      findsOneWidget,
    );
    expect(find.textContaining('Ad-hoc signed'), findsOneWidget);
    expect(find.textContaining('App Sandbox'), findsNothing);
    expect(find.textContaining('Debug/audar.app'), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets('a clean launch shows no diagnostics', (tester) async {
    final helper = FakeDragHelperPanel()
      ..launch = const LaunchDiagnostics(
        bundlePath: '/Applications/Audar Capture.app',
      );
    final s = await pumpApp(tester, FakePermissions(), helper: helper);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('permission-diagnostics')), findsNothing);
    await finish(tester, s);
  });
}
