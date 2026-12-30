import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/chord_matcher.dart';
import 'package:audar/platform/app_tray.dart';
import 'package:audar/platform/float_bar_panel.dart';
import 'package:audar/platform/global_hotkeys.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/test_home.dart';

class _Capture implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  final devices = <String?>[];
  @override
  String get codec => 'pcm';
  @override
  Stream<AudioFrame> start({String? deviceId}) {
    devices.add(deviceId);
    return (ctl = StreamController<AudioFrame>()).stream;
  }

  @override
  Future<void> stop() async => unawaited(ctl?.close());
}

class _Inserter implements TextInserter {
  final inserted = <String>[];
  @override
  Future<InsertResult> insert(String text) async {
    inserted.add(text);
    return const InsertResult.ok();
  }
}

class _Tray implements AppTray {
  final menus = <TrayMenu>[];
  final recording = <bool>[];
  final autoHide = <bool>[];
  final hints = <TrayHint>[];
  final settings = StreamController<void>.broadcast();
  final mics = StreamController<TrayMicrophone>.broadcast();
  final hidden = StreamController<void>.broadcast();
  @override
  Future<void> setMenu(TrayMenu m) async => menus.add(m);
  @override
  Future<void> setRecording(bool r) async => recording.add(r);
  @override
  Future<void> setAutoHideDockIcon(bool h) async => autoHide.add(h);
  @override
  Future<void> showHint(TrayHint h) async => hints.add(h);
  int shown = 0;
  @override
  Future<void> showWindow() async => shown++;
  @override
  Stream<void> get settingsRequests => settings.stream;
  @override
  Stream<TrayMicrophone> get microphoneSelections => mics.stream;
  @override
  Stream<void> get hiddenToTray => hidden.stream;
}

class _FloatBar implements FloatBarPanel {
  final log = <String>[];
  final texts = <String>[];
  @override
  Future<void> update({
    required String phase,
    required String label,
    String text = '',
    double level = 0,
  }) async {
    log.add('$phase:$label');
    texts.add(text);
  }

  @override
  Future<void> hide() async => log.add('hide');
}

class _Tap implements GlobalHotkeys {
  bool trusted = true;
  final triggers$ = StreamController<HotkeyTrigger>.broadcast();
  void fire(HotkeyEdge edge) =>
      triggers$.add(HotkeyTrigger('voicemode:dictation#0', edge, 0));
  @override
  bool get supported => true;
  @override
  Future<bool> start() async => trusted;
  @override
  Future<void> stop() async {}
  @override
  Future<void> update(List<NativeHotkey> hotkeys) async {}
  @override
  Stream<HotkeyTrigger> get triggers => triggers$.stream;
}

void main() {
  late FakeAudarServer server;
  late FakeAudarHttp http;
  late _Inserter inserter;
  late _Capture capture;
  late _Tray tray;
  late _Tap tap;
  late _FloatBar floatBar;

  setUp(() {
    server = FakeAudarServer();
    http = signedInAudarHttp();
    inserter = _Inserter();
    capture = _Capture();
    tray = _Tray();
    tap = _Tap();
    floatBar = _FloatBar();
  });

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    String language = '',
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      permissions: const UngatedPermissions(),
      appVersion: '9.8.7',
      backend: MemoryConfigBackend({
        ...signedInAudarConfig(),
        if (language.isNotEmpty) 'preferences': {'language': language},
      }),
      audarHttp: http.request,
      audarConnector: server.connect,
      capture: capture,
      inserter: inserter,
      nativeHotkeys: tap,
      tray: tray,
      floatBarPanel: floatBar,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    return services;
  }

  Future<void> finish(AppServices s) async {
    await s.globalHotkeys?.dispose();
    s.settings.store.flush();
  }

  testWidgets('holding Fn dictates and inserts; the tray icon follows', (
    tester,
  ) async {
    scriptAudarRecognizer(server, text: 'typed by fn');
    final services = await pumpApp(tester);
    await tester.pump();
    expect(find.byKey(const Key('hotkey-inactive')), findsNothing);

    tap.fire(HotkeyEdge.pressed);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    expect(tray.recording, [true]);
    for (var i = 0; i < 15; i++) {
      capture.ctl?.add(AudioFrame(Uint8List(4), level: 0.6));
      await tester.pump(const Duration(milliseconds: 60));
    }
    tap.fire(HotkeyEdge.released);
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(inserter.inserted, ['typed by fn']);
    expect(tray.recording, [true, false]);
    // Stats: 3 words in ~0.9 s of speech.
    expect(services.stats.totalWords, 3);
    expect(services.stats.sessionCount, 1);
    expect(tray.menus.last.wordCount, 'Word Count: 3 words');
    expect(tray.menus.last.timeSaved, 'Time Saved: 0 min');
    // The capsule followed the session, levels throttled, then hides.
    expect(floatBar.log.toSet(), {
      'opening:Opening…',
      'recording:Listening',
      'thinking:Thinking…',
      'done:Inserted',
    });
    expect(
      floatBar.log.where((e) => e.startsWith('recording')).length,
      lessThan(5),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    expect(floatBar.log.last, 'hide');
    // Let the finished status return to idle.
    await tester.pump(const Duration(seconds: 3));
    await finish(services);
  });

  testWidgets('holding Fn shows the live transcript on the capsule', (
    tester,
  ) async {
    scriptAudarRecognizer(server, text: 'hello world');
    final services = await pumpApp(tester);
    await tester.pump();

    tap.fire(HotkeyEdge.pressed);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    capture.ctl?.add(AudioFrame(Uint8List(4), level: 0.6));
    await tester.pump(const Duration(milliseconds: 60));
    server.last.partial('hel');
    await tester.pump();
    server.last.partial('hello wor');
    await tester.pump();
    expect(floatBar.log.last, 'recording:Listening');
    expect(floatBar.texts.where((t) => t.isNotEmpty), ['hel', 'hello wor']);
    for (var i = 0; i < 15; i++) {
      capture.ctl?.add(AudioFrame(Uint8List(4), level: 0.6));
      await tester.pump(const Duration(milliseconds: 60));
    }

    tap.fire(HotkeyEdge.released);
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(inserter.inserted, ['hello world']);
    // Thinking and the final state carry no transcript.
    expect(floatBar.log.last, 'done:Inserted');
    expect(floatBar.texts.last, '');
    await tester.pump(const Duration(milliseconds: 1500));
    // Let the finished status return to idle.
    await tester.pump(const Duration(seconds: 3));
    await finish(services);
  });

  testWidgets('the tray shows the version the app was started with', (
    tester,
  ) async {
    final services = await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(tray.menus.last.version, contains('9.8.7'));
    await finish(services);
  });

  testWidgets('tray gets localised labels and "Open Settings" switches page', (
    tester,
  ) async {
    final services = await pumpApp(tester, language: 'zh-CN');
    await tester.pumpAndSettle();
    expect(tray.menus.last.openSettings, '打开设置');
    expect(tray.menus.last.quit, '退出 Audar Capture');
    expect(tray.menus.last.microphone, '选择麦克风');
    expect(tray.menus.last.wordCount, '字数统计: 0 字');
    expect(
      tray.menus.last.version,
      '版本 9.8.7',
      reason: 'the version passed in at startup, not a constant',
    );
    expect(find.byKey(const Key('ui-language')), findsNothing);
    tray.settings.add(null);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ui-language')), findsOneWidget);
    await finish(services);
  });

  testWidgets(
    'home explains an inactive shortcut until Accessibility is granted',
    (tester) async {
      tap.trusted = false;
      final services = await pumpApp(tester);
      await tester.pump();
      expect(find.byKey(const Key('hotkey-inactive')), findsOneWidget);
      tap.trusted = true;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byKey(const Key('hotkey-inactive')), findsNothing);
      await finish(services);
    },
  );

  testWidgets(
    'a microphone picked in the tray is stored and used for the next recording',
    (tester) async {
      final services = await pumpApp(tester);
      tray.mics.add((id: 'usb-mic-1', label: 'USB Mic'));
      await tester.pump();
      expect(services.settings.selectedMicrophone, 'usb-mic-1');
      expect(services.settings.selectedMicrophoneLabel, 'USB Mic');
      expect(tray.menus.last.selectedMicrophone, 'usb-mic-1');
      tap.fire(HotkeyEdge.pressed);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(capture.devices, ['usb-mic-1']);
      tap.fire(HotkeyEdge.released); // short press: cancelled as accidental
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      tray.mics.add((id: '', label: ''));
      await tester.pump();
      expect(services.settings.selectedMicrophone, '');
      expect(services.settings.selectedMicrophoneLabel, '');
      await tester.pump(const Duration(seconds: 2));
      // Let the finished status return to idle.
      await tester.pump(const Duration(seconds: 3));
      await finish(services);
    },
  );

  testWidgets('the first trip to the tray shows the hint once', (tester) async {
    final services = await pumpApp(tester, language: 'zh-CN');
    tray.hidden.add(null);
    await tester.pump();
    tray.hidden.add(null);
    await tester.pump();
    expect(tray.hints, hasLength(1));
    expect(tray.hints.single.title, '应用已在后台运行');
    expect(tray.hints.single.dismiss, '知道了');
    expect(services.settings.hasSeenTrayHint, isTrue);
    await finish(services);
  });

  testWidgets('settings toggles hiding the Dock icon', (tester) async {
    final services = await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(tray.autoHide, [true]);
    await tester.tap(find.byKey(const Key('auto-hide-dock')));
    await tester.pumpAndSettle();
    expect(tray.autoHide, [true, false]);
    expect(services.settings.autoHideDockIcon, isFalse);
    await finish(services);
  });
}
