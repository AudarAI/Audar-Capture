import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/app/app_services.dart';
import 'package:speakly/core/config/user_config.dart';
import 'package:speakly/core/hotkeys/blacklist.dart';
import 'package:speakly/platform/platform_services.dart';
import 'package:speakly/ui/key_mapping.dart';
import 'package:speakly/ui/speakly_app.dart';

import '../support/fake_audar_server.dart';

class _Capture implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  @override
  String get codec => 'pcm';
  @override
  Stream<AudioFrame> start({String? deviceId}) => (ctl = StreamController<AudioFrame>()).stream;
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

void main() {
  late FakeAudarServer server;
  late FakeAudarHttp http;
  late _Inserter inserter;
  late _Capture capture;

  setUp(() {
    server = FakeAudarServer();
    http = signedInAudarHttp();
    inserter = _Inserter();
    capture = _Capture();
  });

  /// Builds the app inside the widget test's fake-time zone.
  Future<AppServices> pumpApp(WidgetTester tester) async {
    final services = AppServices.create(
      backend: MemoryConfigBackend({
        ...signedInAudarConfig(),
      }),
      audarHttp: http.request,
      audarConnector: server.connect,
      capture: capture,
      inserter: inserter,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SpeaklyApp(services: services));
    return services;
  }

  /// Settings writes are flushed after 1 s; flush now so no timer is pending.
  void finish(AppServices s) => s.settings.store.flush();

  testWidgets('home: hold-to-talk records, release inserts recognised text', (tester) async {
    scriptAudarRecognizer(server, text: 'hello from flutter');
    final services = await pumpApp(tester);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.textContaining('Hold Fn'), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('hold-to-talk'))));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text('Listening'), findsOneWidget);
    for (var i = 0; i < 15; i++) {
      capture.ctl?.add(AudioFrame(Uint8List(4), level: 0.6));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(inserter.inserted, ['hello from flutter']);
    expect(find.text('Inserted'), findsOneWidget);
    expect(find.text('hello from flutter'), findsOneWidget); // history row
    final socket = server.last;
    expect(socket.url.queryParameters['token'], 'stk_1');
    expect(http.calls.last.headers['Authorization'], 'Bearer at-1');
    expect(socket.texts.first, {
      'type': 'start',
      'polish': {'enabled': true, 'mode': 'dictation'},
    });
    expect(socket.audioBytes, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 1500)); // floating bar lingers, then hides
    finish(services);
  });

  testWidgets('shortcuts: recorder validates against blacklist and saves a new binding', (tester) async {
    final services = await pumpApp(tester);
    await tester.tap(find.text('Shortcuts'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('binding-dictation-0')), matching: find.text('Fn')),
        findsOneWidget);

    Future<void> chord(List<PhysicalKeyboardKey> keys, {bool release = true}) async {
      for (final k in keys) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA, physicalKey: k);
      }
      await tester.pump();
      if (!release) return;
      for (final k in keys.reversed) {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA, physicalKey: k);
      }
      await tester.pump();
    }

    await tester.tap(find.byKey(const Key('add-handsFree')));
    await tester.pumpAndSettle();
    await chord([PhysicalKeyboardKey.metaLeft, PhysicalKeyboardKey.keyC]);
    expect(find.text('LCmd + C'), findsOneWidget);
    expect(find.text('This shortcut conflicts with system shortcuts or is reserved'), findsOneWidget);
    await chord([PhysicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.metaLeft, PhysicalKeyboardKey.keyV]);
    expect(find.text('This shortcut conflicts with [Clipboard panel]'), findsOneWidget);
    await chord([PhysicalKeyboardKey.altRight]);
    expect(find.text('Available'), findsOneWidget);
    await tester.tap(find.byKey(const Key('save-shortcut')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('binding-handsFree-0')), matching: find.text('ROpt')),
        findsOneWidget);
    expect(services.hotkeys.getFeatureBindings('handsFree').single.keyCodes, [61]);
    finish(services);
  });

  testWidgets('settings: dictation mode and live transcript switches persist', (tester) async {
    final services = await pumpApp(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mode-faithful')));
    await tester.pump();
    expect(services.settings.voiceInputMode, 'faithful');
    expect(services.settings.store.get('voiceModes', 'voiceInputMode'), 'faithful');
    await tester.tap(find.byKey(const Key('middle-result')));
    await tester.pump();
    expect(services.settings.showDictationMiddleResult, isFalse);
    finish(services);
  });

  testWidgets('languages: system mode follows locale; manual choice is stored', (tester) async {
    final services = await pumpApp(tester);
    await tester.tap(find.text('Languages'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('variant-en')), matching: find.text('en-GB')), findsOneWidget);
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('variant-en')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('en-AU').last);
    await tester.pumpAndSettle();
    expect(services.settings.outputLanguageMap('en_GB')['en'], 'en-AU');
    await tester.ensureVisible(find.byKey(const Key('spoken-ja-JP')));
    await tester.tap(find.byKey(const Key('spoken-ja-JP')));
    await tester.pump();
    expect(services.settings.spokenLanguages, ['ja-JP']);
    finish(services);
  });

  test('key mapping covers letters, digits and F-keys without debug names', () {
    expect(platformKeyCode(PhysicalKeyboardKey.keyV, isMac: true), 9);
    expect(platformKeyCode(PhysicalKeyboardKey.keyV, isMac: false), 86);
    expect(platformKeyCode(PhysicalKeyboardKey.digit5, isMac: true), 23);
    expect(platformKeyCode(PhysicalKeyboardKey.digit5, isMac: false), 53);
    expect(platformKeyCode(PhysicalKeyboardKey.f4, isMac: false), 115);
    expect(platformKeyCode(PhysicalKeyboardKey.fn, isMac: false), isNull);
  });
}
