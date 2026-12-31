import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:audar/services/stt/edge_stt_session.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_edge.dart';
import '../support/fake_permissions.dart';
import '../support/test_home.dart';

/// Settings › Speech engine: choosing the on-device model asks first, with
/// the licence to accept, then installs it; dictation follows the choice.
class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('edge-ui'));
  tearDown(() async {
    if (root.existsSync()) await deleteTempDir(root);
  });

  Future<AppServices> pumpSettings(
    WidgetTester tester,
    EdgeModelManager edge,
  ) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      backend: MemoryConfigBackend({...signedInAudarConfig()}),
      audarHttp: signedInAudarHttp().request,
      audarConnector: FakeAudarServer().connect,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
      edge: edge,
      deepLinks: _NoLinks(),
      // Never the real ~/.audar/meetings.
      meetingsDir: Directory('${root.path}/meetings'),
      // Settled permissions: the native ones keep a spinner going in tests.
      permissions: FakePermissions(
        microphone: PermissionState.granted,
        accessibility: true,
      ),
    );
    // Read what is installed with real I/O (create() also starts this).
    await tester.runAsync(edge.init);
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('engine-local')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump();
    return services;
  }

  Future<void> finish(WidgetTester tester, AppServices s) async {
    s.settings.store.flush();
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('choosing On this Mac asks first; cancelling keeps Audar Cloud', (
    tester,
  ) async {
    final edge = fakeEdgeManager(root);
    final s = await pumpSettings(tester, edge);
    expect(find.text('Not installed'), findsOneWidget);
    expect(s.dictation.createSession('sid', 'pcm'), isA<AudarSttSession>());

    await tester.ensureVisible(find.byKey(const Key('engine-local')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('engine-local')));
    await tester.pumpAndSettle();
    expect(find.text('Download the on-device model?'), findsOneWidget);
    final download = find.byKey(const Key('edge-install-confirm'));
    expect(
      tester.widget<FilledButton>(download).onPressed,
      isNull,
      reason: 'licence not accepted yet',
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(s.settings.speechEngine, 'cloud');
    expect(edge.phase, EdgePhase.notInstalled);
    await finish(tester, s);
  });

  testWidgets(
    'accepting the licence installs the model and dictation uses it',
    (tester) async {
      final edge = fakeEdgeManager(root);
      final s = await pumpSettings(tester, edge);
      await tester.ensureVisible(find.byKey(const Key('edge-download')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edge-download')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edge-license-agree')));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('edge-install-confirm')))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byKey(const Key('edge-install-confirm')));
      // The install does real file I/O: let it run between frames.
      for (var i = 0; i < 1000 && edge.phase != EdgePhase.ready; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      expect(s.settings.speechEngine, 'edge');
      expect(edge.phase, EdgePhase.ready);
      expect(find.text('Ready'), findsOneWidget);
      expect(
        find.text('Ready. Dictation and meetings are transcribed on this Mac.'),
        findsOneWidget,
      );
      // The on-device language now comes from Settings › Spoken languages.
      expect(find.byKey(const Key('edge-mode')), findsNothing);
      expect(s.dictation.createSession('sid', 'pcm'), isA<EdgeSttSession>());

      // Back to the cloud: the model is unloaded to free its memory.
      await tester.ensureVisible(find.byKey(const Key('engine-cloud')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('engine-cloud')));
      for (var i = 0; i < 1000 && edge.phase != EdgePhase.stopped; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(edge.phase, EdgePhase.stopped);
      expect(s.dictation.createSession('sid', 'pcm'), isA<AudarSttSession>());
      await finish(tester, s);
      await tester.pump(const Duration(minutes: 5));
    },
  );

  testWidgets('with cloud fallback on, a missing model means Audar Cloud', (
    tester,
  ) async {
    final edge = fakeEdgeManager(root);
    final s = await pumpSettings(tester, edge);
    s.settings
      ..speechEngine = 'edge'
      ..edgeCloudFallback = false;
    expect(
      s.dictation.createSession('sid', 'pcm'),
      isA<EdgeSttSession>(),
      reason: 'no fallback: a clear error instead',
    );
    s.settings.edgeCloudFallback = true;
    expect(s.dictation.createSession('sid', 'pcm'), isA<AudarSttSession>());
    await finish(tester, s);
  });

  testWidgets('the fallback switch shows while the model is missing', (
    tester,
  ) async {
    final s = await pumpSettings(tester, fakeEdgeManager(root));
    final fallback = find.byKey(const Key('edge-fallback'));
    expect(fallback, findsNothing, reason: 'no effect with Audar Cloud');

    s.settings
      ..speechEngine = 'edge'
      ..edgeCloudFallback = true;
    await tester.pumpAndSettle();
    await tester.ensureVisible(fallback);
    await tester.pumpAndSettle();
    await tester.tap(fallback);
    await tester.pumpAndSettle();
    expect(s.settings.edgeCloudFallback, isFalse);
    await finish(tester, s);
  });

  testWidgets('an Intel Mac sees why On this Mac is unavailable', (
    tester,
  ) async {
    final edge = fakeEdgeManager(root, supported: false);
    final s = await pumpSettings(tester, edge);
    expect(
      find.text('Needs a Mac with Apple silicon and macOS 14 or later.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const Key('engine-local')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('engine-local')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('Download the on-device model?'), findsNothing);
    expect(s.settings.speechEngine, 'cloud');
    await finish(tester, s);
  });
}
