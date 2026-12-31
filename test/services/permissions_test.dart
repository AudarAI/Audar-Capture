import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/services/permissions/permissions_controller.dart';

import '../support/fake_permissions.dart';

class _Opener implements UrlOpener {
  final opened = <Uri>[];
  @override
  Future<void> open(Uri url) async => opened.add(url);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('rules', () {
    test('kinds map to their ids and System Settings panes', () {
      expect(PermissionKind.values.map((k) => k.id), [
        'microphone',
        'accessibility',
        'system-audio',
        'screen-recording',
      ]);
      expect(
        PermissionKind.systemAudio.settingsUrl.toString(),
        'x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture',
      );
      expect(
        PermissionKind.screenRecording.pane,
        'com.apple.preference.security?Privacy_ScreenCapture',
      );
      expect(
        PermissionKind.fromId('accessibility'),
        PermissionKind.accessibility,
      );
      expect(PermissionKind.fromId('camera'), isNull);
    });

    test('toPermissionState accepts only the five known strings', () {
      expect(
        PermissionState.parse('not-determined'),
        PermissionState.notDetermined,
      );
      expect(PermissionState.parse('restricted'), PermissionState.restricted);
      expect(PermissionState.parse('Granted'), PermissionState.unknown);
      expect(PermissionState.parse(null), PermissionState.unknown);
    });

    test('panel action per kind and state (PM-3)', () {
      for (final k in PermissionKind.values) {
        expect(panelAction(k, PermissionState.granted), isNull);
      }
      expect(
        panelAction(
          PermissionKind.screenRecording,
          PermissionState.notDetermined,
        ),
        PermissionAction.openSettings,
      );
      expect(
        panelAction(PermissionKind.systemAudio, PermissionState.denied),
        PermissionAction.grant,
      );
      expect(
        panelAction(PermissionKind.microphone, PermissionState.notDetermined),
        PermissionAction.grant,
      );
      expect(
        panelAction(PermissionKind.microphone, PermissionState.denied),
        PermissionAction.openSettings,
      );
      expect(
        panelAction(PermissionKind.accessibility, PermissionState.unknown),
        PermissionAction.openSettings,
      );
    });

    test('banner lines and visibility (PM-4)', () {
      expect(micBannerLine(PermissionState.granted), isNull);
      expect(
        micBannerLine(PermissionState.notDetermined)!.buttonKey,
        'permissions.microphone.grant',
      );
      expect(
        micBannerLine(PermissionState.denied)!.severity,
        BannerSeverity.error,
      );
      expect(micBannerLine(PermissionState.restricted)!.buttonKey, isNull);
      expect(
        micBannerLine(PermissionState.unknown)!.messageKey,
        'error.system.native_module',
      );
      expect(bannerVisible(PermissionState.granted, true), isFalse);
      expect(bannerVisible(PermissionState.granted, false), isTrue);
      expect(bannerVisible(PermissionState.unknown, true), isTrue);
    });
  });

  group('NativeSystemPermissions', () {
    const channel = MethodChannel('audar/permissions-test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('System Audio: granted, denied and not-determined from the runner are kept apart', () async {
      for (final (wire, state) in [
        ('granted', PermissionState.granted),
        ('denied', PermissionState.denied),
        // TCC preflight 2: a new build before its first request, even if an earlier build was granted.
        ('not-determined', PermissionState.notDetermined),
        ('unknown', PermissionState.unknown),
      ]) {
        messenger.setMockMethodCallHandler(
          channel,
          (call) async => {'status': wire},
        );
        expect(
          await NativeSystemPermissions(channel: channel).checkSystemAudio(),
          state,
          reason: wire,
        );
      }
      // Not-determined still offers the prompt, like denied.
      expect(
        panelAction(PermissionKind.systemAudio, PermissionState.notDetermined),
        PermissionAction.grant,
      );
    });

    test('maps native replies to permission states', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'checkMicrophonePermission' => {'status': 'restricted'},
          'checkAccessibilityPermission' => {'hasPermission': true},
          'checkSystemAudioRecordingPermission' => {'status': 'weird'},
          'checkScreenRecordingState' => {'status': 'granted'},
          'requestMicrophonePermission' => {'granted': 'yes'},
          'requestSystemAudioRecordingPermission' => throw PlatformException(
            code: 'x',
          ),
          _ => <String, Object?>{},
        };
      });
      final p = NativeSystemPermissions(channel: channel);
      expect(await p.checkMicrophone(), PermissionState.restricted);
      expect(await p.checkAccessibility(), isTrue);
      expect(await p.checkSystemAudio(), PermissionState.unknown);
      expect(await p.checkScreenRecording(), PermissionState.granted);
      expect(
        await p.requestMicrophone(),
        isFalse,
        reason: 'only a literal true counts',
      );
      expect(await p.requestSystemAudio(), PermissionState.unknown);
      await p.openSettings(PermissionKind.microphone);
      expect(calls.last.arguments, {
        'pane': 'com.apple.preference.security?Privacy_Microphone',
      });
    });

    test('a failed native call reads as denied for the microphone', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'e', message: 'boom'),
      );
      expect(
        await NativeSystemPermissions(channel: channel).checkMicrophone(),
        PermissionState.denied,
      );
    });

    test(
      'without the plugin: unknown / not trusted, and settings open by URL',
      () async {
        final opener = _Opener();
        final p = NativeSystemPermissions(channel: channel, opener: opener);
        expect(await p.checkMicrophone(), PermissionState.unknown);
        expect(await p.checkAccessibility(), isFalse);
        expect(await p.checkScreenRecording(), PermissionState.unknown);
        expect(await p.isSystemAudioCaptureSupported(), isFalse);
        await p.openSettings(PermissionKind.accessibility);
        expect(opener.opened.single, PermissionKind.accessibility.settingsUrl);
      },
    );

    test('ungated platforms report everything granted', () async {
      const p = UngatedPermissions();
      expect(p.gated, isFalse);
      expect(await p.checkMicrophone(), PermissionState.granted);
      expect(await p.checkAccessibility(), isTrue);
    });
  });

  group('PermissionsPanelModel', () {
    test('refresh loads every row, accessibility as granted/denied', () async {
      final fake = FakePermissions(
        microphone: PermissionState.granted,
        accessibility: true,
      );
      final m = PermissionsPanelModel(fake)..refresh();
      expect(m.anyLoading, isTrue);
      await pumpEventQueue();
      expect(m.anyLoading, isFalse);
      expect(m.state(PermissionKind.microphone), PermissionState.granted);
      expect(m.state(PermissionKind.accessibility), PermissionState.granted);
      expect(m.state(PermissionKind.screenRecording), PermissionState.denied);
    });

    Future<PermissionsPanelModel> loaded(FakePermissions f) async {
      final m = PermissionsPanelModel(f)..refresh();
      await pumpEventQueue();
      return m;
    }

    test(
      'microphone not-determined: prompt; declined → System Settings',
      () async {
        final fake = FakePermissions();
        final m = await loaded(fake);
        await m.grant(PermissionKind.microphone);
        expect(fake.calls, ['requestMicrophone', 'open:microphone']);
        await pumpEventQueue();
        expect(m.state(PermissionKind.microphone), PermissionState.denied);
        expect(m.busy, isNull);
      },
    );

    test('microphone not-determined: accepted prompt opens nothing', () async {
      final fake = FakePermissions()..micPromptAnswer = true;
      final m = await loaded(fake);
      await m.grant(PermissionKind.microphone);
      expect(fake.calls, ['requestMicrophone']);
      await pumpEventQueue();
      expect(m.state(PermissionKind.microphone), PermissionState.granted);
    });

    test('denied microphone and missing accessibility go straight to System Settings', () async {
      final fake = FakePermissions(microphone: PermissionState.denied);
      final m = await loaded(fake);
      await m.grant(PermissionKind.microphone);
      await m.grant(PermissionKind.accessibility);
      expect(fake.calls, ['open:microphone', 'open:accessibility']);
    });

    test(
      'system audio probes first and opens Settings only if still not granted',
      () async {
        final fake = FakePermissions();
        final m = await loaded(fake);
        await m.grant(PermissionKind.systemAudio);
        expect(fake.calls, ['requestSystemAudio', 'open:system-audio']);
        fake
          ..calls.clear()
          ..systemAudioAfterProbe = PermissionState.granted;
        await m.grant(PermissionKind.systemAudio);
        expect(fake.calls, ['requestSystemAudio']);
      },
    );

    test('screen recording has no prompt', () async {
      final fake = FakePermissions(
        screenRecording: PermissionState.notDetermined,
      );
      final m = await loaded(fake);
      await m.grant(PermissionKind.screenRecording);
      expect(fake.calls, ['open:screen-recording']);
    });
  });

  group('PermissionBannerModel', () {
    test('polls every 5 s only while something is missing', () {
      fakeAsync((async) {
        final fake = FakePermissions(
          microphone: PermissionState.granted,
          accessibility: false,
        );
        final m = PermissionBannerModel(fake)..check();
        async.flushMicrotasks();
        expect(m.visible, isTrue);
        expect(m.polling, isTrue);
        fake.accessibility = true;
        async.elapse(const Duration(seconds: 4));
        expect(m.visible, isTrue);
        async.elapse(const Duration(seconds: 1));
        expect(m.visible, isFalse);
        expect(m.polling, isFalse);
        m.dispose();
      });
    });

    test('mic not-determined: prompt, declined → Settings after 500 ms, re-check at 2 s', () {
      fakeAsync((async) {
        final fake = FakePermissions(accessibility: true);
        final m = PermissionBannerModel(
          fake,
          pollInterval: const Duration(hours: 1),
        )..check();
        async.flushMicrotasks();
        expect(m.microphone, PermissionState.notDetermined);
        m.requestMicrophone();
        async.flushMicrotasks();
        expect(fake.calls, ['requestMicrophone']);
        async.elapse(const Duration(milliseconds: 499));
        expect(fake.opened, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(fake.opened, [PermissionKind.microphone]);
        expect(m.microphone, PermissionState.notDetermined);
        async.elapse(const Duration(milliseconds: 1500));
        expect(m.microphone, PermissionState.denied);
        m.dispose();
      });
    });

    test('mic denied: request (registers with TCC) then open Settings', () {
      fakeAsync((async) {
        final fake = FakePermissions(
          microphone: PermissionState.denied,
          accessibility: true,
        );
        final m = PermissionBannerModel(fake)..check();
        async.flushMicrotasks();
        m.requestMicrophone();
        async.flushMicrotasks();
        expect(fake.calls, ['requestMicrophone', 'open:microphone']);
        m.dispose();
      });
    });

    test(
      'accessibility opens its pane; disposal cancels pending re-checks',
      () {
        fakeAsync((async) {
          final fake = FakePermissions(microphone: PermissionState.granted);
          final m = PermissionBannerModel(fake)..check();
          async.flushMicrotasks();
          m.requestAccessibility();
          async.flushMicrotasks();
          expect(fake.opened, [PermissionKind.accessibility]);
          m.dispose();
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('ungated platforms never show the banner', () async {
      final m = PermissionBannerModel(const UngatedPermissions());
      await m.check();
      expect(m.visible, isFalse);
      expect(m.polling, isFalse);
    });
  });
}
