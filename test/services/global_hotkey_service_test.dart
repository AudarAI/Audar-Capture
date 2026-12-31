import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/dictation/middle_result_gate.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/chord_matcher.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/hotkey_config.dart';
import 'package:audar/core/hotkeys/keyboard.dart';
import 'package:audar/platform/global_hotkeys.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/hotkeys/global_hotkey_service.dart';

class _FakeTap implements GlobalHotkeys {
  bool trusted = false;
  int starts = 0, stops = 0;
  final updates = <List<NativeHotkey>>[];
  final _triggers = StreamController<HotkeyTrigger>.broadcast(sync: true);

  void fire(String id, HotkeyEdge edge) =>
      _triggers.add(HotkeyTrigger(id, edge, 0));

  @override
  bool get supported => true;
  @override
  Future<bool> start() async {
    starts++;
    return trusted;
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> update(List<NativeHotkey> hotkeys) async => updates.add(hotkeys);
  @override
  Stream<HotkeyTrigger> get triggers => _triggers.stream;
}

class _NoCapture implements AudioCapture {
  @override
  String get codec => 'pcm';
  @override
  Stream<AudioFrame> start({String? deviceId}) => const Stream.empty();
  @override
  Future<void> stop() async {}
}

/// Records which controller entry points the hotkeys hit.
class _Dictation extends DictationController {
  _Dictation()
    : super(
        capture: _NoCapture(),
        inserter: ClipboardInserter(),
        createSession: (_, _) => throw UnimplementedError(),
        settings: () => const DictationSettings(),
        contextProvider: () async => {},
      );
  final calls = <String>[];
  @override
  void dictationPressed() => calls.add('pressed');
  @override
  void dictationReleased() => calls.add('released');
  @override
  void togglePressed(String mode) => calls.add('toggle:$mode');
}

void main() {
  late _FakeTap tap;
  late HotkeyConfigService hotkeys;
  late _Dictation dictation;

  GlobalHotkeyService make() => GlobalHotkeyService(
    native: tap,
    hotkeys: hotkeys,
    dictation: dictation,
    retryInterval: const Duration(seconds: 3),
  );

  setUp(() {
    tap = _FakeTap()..trusted = true;
    hotkeys = HotkeyConfigService(
      UserConfigStore(MemoryConfigBackend()),
      platform: HotkeyPlatform.mac,
    );
    dictation = _Dictation();
  });

  test(
    'registers Fn hold-to-talk by default on mac and starts the tap',
    () async {
      final s = make();
      await s.start();
      expect(tap.updates.single.map((h) => h.toJson()), [
        {
          'id': 'voicemode:dictation#0',
          'keyCodes': [MacKey.fn],
          'mouseButtons': <int>[],
        },
      ]);
      expect(tap.starts, 1);
      expect(s.active.value, isTrue);
    },
  );

  test(
    'Fn press/release drive hold-to-talk; toggle features start/stop on press',
    () async {
      hotkeys.setFeatureBindings('handsFree', [
        HotkeyBinding([MacKey.leftOption, MacKey.space]),
      ]);
      await make().start();
      tap
        ..fire('voicemode:dictation#0', HotkeyEdge.pressed)
        ..fire('voicemode:dictation#0', HotkeyEdge.released)
        ..fire('voicemode:hands-free#0', HotkeyEdge.pressed)
        ..fire('voicemode:hands-free#0', HotkeyEdge.released)
        // Merged into hands-free; a stale registration does nothing.
        ..fire('voicemode:hands-free-no-wake#0', HotkeyEdge.pressed)
        ..fire('clipboardManager:togglePanel#0', HotkeyEdge.pressed)
        ..fire('bogus', HotkeyEdge.pressed);
      expect(dictation.calls, [
        'pressed',
        'released',
        'toggle:${VoiceMode.handsFree}',
      ]);
    },
  );

  test(
    'signed out, presses are ignored but a hold that began before can end',
    () async {
      var signedIn = true;
      var panel = 0;
      final svc = GlobalHotkeyService(
        native: tap,
        hotkeys: hotkeys,
        dictation: dictation,
        enabled: () => signedIn,
      )..setAction('clipboardPanel', () => panel++);
      await svc.start();
      tap.fire('voicemode:dictation#0', HotkeyEdge.pressed);
      signedIn = false;
      tap
        ..fire('voicemode:dictation#0', HotkeyEdge.released)
        ..fire('voicemode:dictation#0', HotkeyEdge.pressed)
        ..fire('voicemode:hands-free#0', HotkeyEdge.pressed)
        ..fire('clipboardManager:togglePanel#0', HotkeyEdge.pressed);
      expect(dictation.calls, ['pressed', 'released']);
      expect(panel, 0);
      await svc.dispose();
    },
  );

  test(
    're-registers when voice bindings change, not for other features',
    () async {
      await make().start();
      hotkeys.setFeatureBindings('dictation', [
        HotkeyBinding([MacKey.fn]),
        HotkeyBinding([MacKey.rightOption]),
      ]);
      hotkeys.setFeatureBindings('clipboardPanel', [
        HotkeyBinding([MacKey.leftCommand, MacKey.leftShift, MacKey.p]),
      ]);
      await pumpEventQueue();
      expect(tap.updates, hasLength(2));
      expect(tap.updates.last.map((h) => h.id), [
        'voicemode:dictation#0',
        'voicemode:dictation#1',
      ]);
      expect(tap.updates.last.last.keyCodes, [MacKey.rightOption]);
    },
  );

  test('retries until Accessibility is granted, then stops retrying', () {
    fakeAsync((async) {
      tap.trusted = false;
      final s = make();
      unawaited(s.start());
      async.flushMicrotasks();
      expect(tap.starts, 1);
      expect(s.active.value, isFalse);
      async.elapse(const Duration(seconds: 6));
      expect(tap.starts, 3);
      tap.trusted = true;
      async.elapse(const Duration(seconds: 3));
      expect(tap.starts, 4);
      expect(s.active.value, isTrue);
      async.elapse(const Duration(seconds: 30));
      expect(tap.starts, 4);
      unawaited(s.dispose());
      async.flushMicrotasks();
      expect(tap.stops, 1);
    });
  });

  test('dispose cancels a pending retry', () {
    fakeAsync((async) {
      tap.trusted = false;
      final s = make();
      unawaited(s.start());
      async.flushMicrotasks();
      unawaited(s.dispose());
      async.elapse(const Duration(seconds: 10));
      expect(tap.starts, 1);
      expect(tap.stops, 0);
    });
  });

  group('NativeGlobalHotkeys', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('audar/hotkeys');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('sends registrations and maps the start ack', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'startKeyMonitoring'
            ? {'success': false, 'error': 'accessibility'}
            : {'success': true};
      });
      final n = NativeGlobalHotkeys(channel: channel);
      await n.update([
        const NativeHotkey('voicemode:dictation#0', [63]),
      ]);
      expect(await n.start(), isFalse);
      expect(calls.first.method, 'updateHotkeys');
      expect(calls.first.arguments, {
        'hotkeys': [
          {
            'id': 'voicemode:dictation#0',
            'keyCodes': [63],
            'mouseButtons': <int>[],
          },
        ],
      });
    });

    test('decodes hotkeyTriggered events', () async {
      final n = NativeGlobalHotkeys(channel: channel);
      final got = <String>[];
      n.triggers.listen((t) => got.add('$t@${t.timestampMs}'));
      Future<void> send(Map<String, Object?> args) =>
          messenger.handlePlatformMessage(
            channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall('hotkeyTriggered', args),
            ),
            (_) {},
          );
      await send({
        'hotkeyId': 'voicemode:dictation#0',
        'eventType': 'pressed',
        'timestamp': 5,
      });
      await send({
        'hotkeyId': 'voicemode:dictation#0',
        'eventType': 'released',
        'timestamp': 9,
      });
      await pumpEventQueue();
      expect(got, [
        'voicemode:dictation#0:pressed@5',
        'voicemode:dictation#0:released@9',
      ]);
    });

    test('a missing plugin reads as not started', () async {
      expect(
        await NativeGlobalHotkeys(
          channel: const MethodChannel('audar/hotkeys/none'),
        ).start(),
        isFalse,
      );
    });
  });

  test('owners can add a feature: the clipboard panel registers ⇧⌘V and fires on press', () async {
    final svc = make();
    await svc.start();
    var pressed = 0;
    svc.setAction('clipboardPanel', () => pressed++);
    await pumpEventQueue();
    expect(
      tap.updates.last.map((h) => h.id),
      contains('clipboardManager:togglePanel#0'),
    );
    final panel = tap.updates.last.firstWhere(
      (h) => h.id == 'clipboardManager:togglePanel#0',
    );
    expect(panel.keyCodes, [MacKey.leftShift, MacKey.leftCommand, MacKey.v]);
    tap.fire('clipboardManager:togglePanel#0', HotkeyEdge.pressed);
    tap.fire('clipboardManager:togglePanel#0', HotkeyEdge.released);
    expect(pressed, 1);
    expect(dictation.calls, isEmpty);

    // Rebinding re-registers; removing the action unregisters.
    hotkeys.setFeatureBindings('clipboardPanel', [
      HotkeyBinding([MacKey.leftOption, MacKey.v]),
    ]);
    await pumpEventQueue();
    expect(
      tap.updates.last
          .firstWhere((h) => h.id == 'clipboardManager:togglePanel#0')
          .keyCodes,
      [MacKey.leftOption, MacKey.v],
    );
    svc.setAction('clipboardPanel', null);
    await pumpEventQueue();
    expect(
      tap.updates.last.map((h) => h.id),
      isNot(contains('clipboardManager:togglePanel#0')),
    );
    tap.fire('clipboardManager:togglePanel#0', HotkeyEdge.pressed);
    expect(pressed, 1);
    await svc.dispose();
  });
}
