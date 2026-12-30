import 'dart:async';

import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/dictation/middle_result_gate.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/hotkey_config.dart';
import 'package:audar/core/hotkeys/keyboard.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/onboarding/first_run_controller.dart';
import 'package:audar/services/stt/recognition_session.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_onboarding.dart';
import '../support/fake_permissions.dart';

class _Session implements RecognitionSession {
  _Session(this.text);
  final String text;
  final _partials = StreamController<String>.broadcast();
  @override
  Stream<String> get partials => _partials.stream;
  @override
  Future<void> start(Map<String, Object?> context) async {}
  @override
  void sendAudio(List<int> frame) {}
  @override
  Future<RecognitionResult> commitAndWait() async =>
      RecognitionResult(text: text, asr: text, hasVoice: true, language: 'en');
  @override
  Future<void> cancel() async {}
  @override
  Future<void> dispose() => _partials.close();
}

void main() {
  late SettingsRepository settings;
  late FakePermissions perms;
  late HotkeyConfigService hotkeys;
  late ScriptedCapture capture;
  late RecordingInserter inserter;
  late FakeMicrophones mics;
  late List<String> said;

  setUp(() {
    final store = UserConfigStore(MemoryConfigBackend());
    settings = SettingsRepository(store);
    perms = FakePermissions();
    hotkeys = HotkeyConfigService(store, platform: HotkeyPlatform.mac);
    capture = ScriptedCapture();
    inserter = RecordingInserter();
    mics = FakeMicrophones();
    said = ['first try', 'second try'];
  });

  (FirstRunController, DictationController) make(
    FakeAsync async, {
    bool onDevice = false,
  }) {
    final dictation = DictationController(
      capture: capture,
      inserter: inserter,
      createSession: (sid, codec) => _Session(said.removeAt(0)),
      settings: () => DictationSettings(
        microphoneId: settings.selectedMicrophone.isEmpty
            ? null
            : settings.selectedMicrophone,
      ),
      contextProvider: () async => {},
      clock: () => DateTime(2026).add(async.elapsed),
    );
    final c = FirstRunController(
      settings: settings,
      permissions: perms,
      hotkeys: hotkeys,
      dictation: dictation,
      microphones: mics,
      onDevice: () => onDevice,
      clock: () => DateTime(2026).add(async.elapsed),
    );
    return (c, dictation);
  }

  /// One hands-free practice utterance of about a second.
  void speak(FakeAsync async, DictationController d) {
    d.togglePressed(VoiceMode.handsFree);
    async.elapse(const Duration(seconds: 1));
    d.togglePressed(VoiceMode.handsFree);
    async.elapse(const Duration(milliseconds: 250));
    async.flushMicrotasks();
  }

  test('opens once for a new user; skip and finish are remembered', () {
    fakeAsync((async) {
      final (c, _) = make(async);
      c.showIfFirstRun();
      expect(c.visible, isTrue);
      expect(c.step, FirstRunStep.permissions);
      c.skip();
      expect(c.visible, isFalse);
      expect(settings.firstRunGuide, SettingsRepository.firstRunSkipped);
      c.showIfFirstRun();
      expect(
        c.visible,
        isFalse,
        reason: 'a skipped guide does not open by itself again',
      );

      c.replay();
      expect(c.visible, isTrue);
      c
        ..next()
        ..next();
      expect(c.step, FirstRunStep.practice);
      c.finish();
      expect(settings.firstRunGuide, SettingsRepository.firstRunCompleted);

      // Replaying and skipping later keeps "completed".
      c
        ..replay()
        ..skip();
      expect(settings.firstRunGuide, SettingsRepository.firstRunCompleted);
      c.dispose();
    });
  });

  test('does not open by itself for someone who has dictated before', () {
    fakeAsync((async) {
      final (c, _) = make(async);
      settings.store.set('stats', 'sessionCount', 3);
      c.showIfFirstRun();
      expect(c.visible, isFalse);
      expect(settings.firstRunGuide, SettingsRepository.firstRunSkipped);
      c.replay();
      expect(c.visible, isTrue, reason: 'Help can still replay it');
      c.dispose();
    });
  });

  test('asks only for the microphone and Accessibility; a denial recovers on return', () {
    fakeAsync((async) {
      final (c, _) = make(async);
      c.showIfFirstRun();
      async.flushMicrotasks();
      expect(c.microphone, PermissionState.notDetermined);
      expect(c.accessibility, isFalse);

      unawaited(c.allowMicrophone());
      async.flushMicrotasks();
      // The prompt was declined: macOS never asks twice, so System Settings opens.
      expect(perms.calls, ['requestMicrophone', 'open:microphone']);
      expect(c.microphone, PermissionState.denied);

      // Granted in System Settings, then the app comes back to the front.
      perms.microphone = PermissionState.granted;
      c.appResumed();
      async.flushMicrotasks();
      expect(c.microphone, PermissionState.granted);

      unawaited(c.allowAccessibility());
      async.flushMicrotasks();
      expect(perms.opened, [
        PermissionKind.microphone,
        PermissionKind.accessibility,
      ]);
      expect(
        perms.calls,
        isNot(contains('requestSystemAudio')),
        reason: 'dictation never needs system audio',
      );
      c.dispose();
    });
  });

  test('the input check meters the chosen input and says what it hears', () {
    fakeAsync((async) {
      perms.microphone = PermissionState.granted;
      final (c, _) = make(async);
      c.showIfFirstRun();
      async.flushMicrotasks();
      expect(
        capture.running,
        isFalse,
        reason: 'the microphone is only opened on the check page',
      );
      c.next();
      async.flushMicrotasks();
      expect(mics.lists, 1);
      expect(c.devices.map((d) => d.id), ['mbp', 'usb']);
      expect(capture.starts, [null]);
      expect(c.feedback, LevelFeedback.listening);

      capture.level(0.1);
      async.elapse(const Duration(seconds: 3));
      expect(c.feedback, LevelFeedback.noSound);

      // Switching input restarts the check on that device.
      c.selectMicrophone('usb', 'USB Mic');
      async.flushMicrotasks();
      expect(capture.starts, [null, 'usb']);
      expect(c.feedback, LevelFeedback.listening);
      capture.level(0.7);
      async.flushMicrotasks();
      expect(c.level.value, 0.7);
      expect(c.feedback, LevelFeedback.detected);

      // Leaving the page releases the microphone.
      c.next();
      async.flushMicrotasks();
      expect(capture.running, isFalse);
      c.dispose();
    });
  });

  test(
    'without microphone access the check waits instead of opening the input',
    () {
      fakeAsync((async) {
        perms.microphone = PermissionState.denied;
        final (c, _) = make(async);
        c.showIfFirstRun();
        async.flushMicrotasks();
        c.next();
        async.flushMicrotasks();
        expect(capture.starts, isEmpty);
        expect(c.feedback, LevelFeedback.waiting);
        c.dispose();
      });
    },
  );

  test(
    'practice text lands in the field, never in another app; retry and discard',
    () {
      fakeAsync((async) {
        perms.microphone = PermissionState.granted;
        final (c, d) = make(async);
        c.showIfFirstRun();
        async.flushMicrotasks();
        c
          ..next()
          ..next();
        async.flushMicrotasks();
        expect(d.resultSink, isNotNull);

        speak(async, d);
        expect(c.sample, 'first try');
        expect(inserter.inserted, isEmpty);
        expect(d.history, isEmpty);
        async.elapse(const Duration(seconds: 3));

        speak(async, d);
        expect(c.sample, 'first try second try');
        c.retry();
        expect(c.sample, 'first try');
        c.editSample('first try, edited');
        c.discard();
        expect(c.sample, '');
        expect(c.hasAttempt, isFalse);

        c.finish();
        expect(
          d.resultSink,
          isNull,
          reason: 'normal dictation inserts again after the guide',
        );
        expect(inserter.inserted, isEmpty);
        c.dispose();
      });
    },
  );

  test('dictation on another page of the guide is dropped, not inserted', () {
    fakeAsync((async) {
      final (c, d) = make(async);
      c.showIfFirstRun();
      async.flushMicrotasks();
      speak(async, d);
      expect(c.sample, '');
      expect(inserter.inserted, isEmpty);
      c.dispose();
    });
  });

  test('shows the configured key and follows a remap; processing location', () {
    fakeAsync((async) {
      final (c, _) = make(async, onDevice: true);
      var notified = 0;
      c
        ..addListener(() => notified++)
        ..showIfFirstRun();
      expect(
        c.shortcutLabel(),
        hotkeys.displayLabel(HotkeyBinding([MacKey.fn])),
      );
      expect(c.processingOnDevice, isTrue);
      final before = notified;
      hotkeys.setFeatureBindings('dictation', [
        HotkeyBinding([MacKey.rightOption]),
      ]);
      async.flushMicrotasks();
      expect(notified, greaterThan(before));
      expect(
        c.shortcutLabel(),
        hotkeys.displayLabel(HotkeyBinding([MacKey.rightOption])),
      );
      c.dispose();
    });
  });

  test('shortcut tap state is followed while the guide is open', () {
    fakeAsync((async) {
      final active = ValueNotifier(false);
      final dictation = DictationController(
        capture: capture,
        inserter: inserter,
        createSession: (sid, codec) => _Session('x'),
        settings: () => const DictationSettings(),
        contextProvider: () async => {},
      );
      final c = FirstRunController(
        settings: settings,
        permissions: perms,
        hotkeys: hotkeys,
        dictation: dictation,
        shortcutActive: active,
      )..showIfFirstRun();
      var notified = 0;
      c.addListener(() => notified++);
      active.value = true;
      expect(notified, 1);
      c.dispose();
    });
  });
}
