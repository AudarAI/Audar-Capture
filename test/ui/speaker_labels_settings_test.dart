import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/global_hotkeys.dart';
import 'package:audar/platform/platform_services.dart' show DeepLinks;
import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:audar/services/edge/speaker_model_manager.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_edge.dart';
import '../support/fake_permissions.dart';
import '../support/test_home.dart';

class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('speaker-ui'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  /// Lets real file I/O run between frames until [done].
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  testWidgets(
    'speaker labels are offered with the on-device model, install and remove',
    (tester) async {
      final runtime = FakeSpeakerRuntime(Directory('${root.path}/runtime'));
      final edge = EdgeModelManager(
        root: root,
        hub: FakeEdgeHub(fakeSnap('a' * 40)),
        runtime: runtime,
        serverFactory: (r, d, l) => FakeEdgeServer(r, d, l),
        probe: const FakeEdgeProbe(),
      );
      final speakers = SpeakerModelManager(
        edge: edge,
        hub: FakeEdgeHub(speakerSnap()),
        assets: (key) async => key.endsWith('.txt') ? 'pins' : 'service',
      );
      await tester.runAsync(() async {
        await edge.init();
        await File(runtime.python).create(recursive: true);
        await edge.install();
        await speakers.init();
      });
      // Never the real ~/.audar.
      final home = TestHome();
      final s = AppServices.create(
        liveTranslateDir: home.liveTranslate,
        clipboardDir: home.clipboard,
        backend: MemoryConfigBackend({...signedInAudarConfig()}),
        audarHttp: signedInAudarHttp().request,
        audarConnector: FakeAudarServer().connect,
        platform: HotkeyPlatform.mac,
        systemLocale: 'en_GB',
        clock: () => tester.binding.clock.now(),
        edge: edge,
        speakers: speakers,
        // Never the real ~/.audar/meetings.
        meetingsDir: Directory('${root.path}/meetings'),
        deepLinks: _NoLinks(),
        nativeHotkeys: const NoGlobalHotkeys(),
        permissions: FakePermissions(
          microphone: PermissionState.granted,
          accessibility: true,
        ),
      );
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AudarApp(services: s));
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('speaker-model')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump();

      expect(find.text('Speaker labels'), findsOneWidget);
      expect(find.textContaining('1.1 GB to download'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('speaker-install')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('speaker-install')));
      await until(tester, () => speakers.phase == SpeakerPhase.ready);
      await tester.pump();
      expect(
        find.text('Ready. Meetings recorded on this Mac show who spoke.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('speaker-remove')));
      await tester.pumpAndSettle();
      expect(find.text('Remove speaker labels?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('speaker-remove-confirm')));
      await until(tester, () => speakers.phase == SpeakerPhase.notInstalled);
      await tester.pump();
      expect(find.byKey(const Key('speaker-install')), findsOneWidget);
      expect(edge.isInstalled, isTrue, reason: 'the speech model stays');

      s.settings.store.flush();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
