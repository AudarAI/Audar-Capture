import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/ui/float_bar.dart' show isTooShort;
import 'package:audar/core/dictation/middle_result_gate.dart';
import 'package:audar/core/dictation/session_rules.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/dictation/dictation_controller.dart';
import 'package:audar/services/stt/recognition_session.dart';

class FakeCapture implements AudioCapture {
  StreamController<AudioFrame>? ctl;
  int starts = 0, stops = 0;
  @override
  String get codec => 'opus';
  @override
  Stream<AudioFrame> start({String? deviceId}) {
    starts++;
    ctl = StreamController<AudioFrame>();
    return ctl!.stream;
  }

  void frame([double level = 0.5]) =>
      ctl?.add(AudioFrame(Uint8List.fromList([1, 2]), level: level));

  @override
  Future<void> stop() async {
    stops++;
    unawaited(ctl?.close());
    ctl = null;
  }
}

class FakeInserter implements TextInserter {
  FakeInserter([this.result = const InsertResult.ok()]);
  InsertResult result;
  final inserted = <String>[];
  @override
  Future<InsertResult> insert(String text) async {
    inserted.add(text);
    return result;
  }
}

/// Scripted recogniser: records what the controller sends and answers
/// [commitAndWait] with [text] (null = nothing recognised).
class FakeSession implements RecognitionSession {
  FakeSession(this.sid, {this.text = 'hello world', this.partialOnStart});
  final String sid;
  final String? text;
  final String? partialOnStart;
  final _partials = StreamController<String>.broadcast();
  Map<String, Object?>? context;
  int frames = 0;
  bool cancelled = false;

  @override
  Stream<String> get partials => _partials.stream;

  @override
  Future<void> start(Map<String, Object?> context) async {
    this.context = context;
    if (partialOnStart != null) _partials.add(partialOnStart!);
  }

  @override
  void sendAudio(List<int> frame) => frames++;

  @override
  Future<RecognitionResult> commitAndWait() async => RecognitionResult(
    text: text,
    asr: text,
    hasVoice: text != null,
    language: 'en',
  );

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  Future<void> dispose() => _partials.close();
}

void main() {
  late FakeCapture capture;
  late FakeInserter inserter;
  late List<FakeSession> sessions;
  String? text;
  String? partialOnStart;

  DictationController make(
    FakeAsync async, {
    DictationSettings settings = const DictationSettings(),
  }) {
    var n = 0;
    return DictationController(
      capture: capture,
      inserter: inserter,
      createSession: (sid, codec) {
        final session = FakeSession(
          sid,
          text: text,
          partialOnStart: partialOnStart,
        );
        sessions.add(session);
        return session;
      },
      settings: () => settings,
      contextProvider: () async => {'appName': 'Notes'},
      clock: () =>
          DateTime.fromMillisecondsSinceEpoch(1000000).add(async.elapsed),
      newSessionId: () => 'sid${n++}',
    );
  }

  setUp(() {
    capture = FakeCapture();
    inserter = FakeInserter();
    sessions = [];
    text = 'hello world';
    partialOnStart = null;
  });

  test(
    'microphone failure surfaces as an error instead of silently recording',
    () {
      fakeAsync((async) {
        final c = make(async);
        c.togglePressed(VoiceMode.handsFree);
        async.flushMicrotasks();
        expect(c.value.phase, DictationPhase.recording);
        capture.ctl!.addError(Exception('microphone permission denied'));
        async.flushMicrotasks();
        expect(c.value.phase, DictationPhase.error);
        expect(c.value.error!.errorCode, ErrorCode.voicePermissionDenied);
        expect(capture.stops, 1);
      });
    },
  );

  test('D-1: hold ≥10 ms records; release + 200 ms stops; text inserted', () {
    fakeAsync((async) {
      text = 'ship it';
      final c = make(async);
      c.dictationPressed();
      async.elapse(const Duration(milliseconds: 9));
      expect(capture.starts, 0);
      async.elapse(const Duration(milliseconds: 2));
      expect(c.value.phase, DictationPhase.recording);
      for (var i = 0; i < 15; i++) {
        capture.frame();
        async.elapse(const Duration(milliseconds: 60));
      }
      c.dictationReleased();
      async.elapse(const Duration(milliseconds: 199));
      expect(c.value.phase, DictationPhase.recording);
      async.elapse(const Duration(milliseconds: 2));
      async.flushMicrotasks();
      expect(inserter.inserted, ['ship it']);
      expect(c.value.phase, DictationPhase.done);
      expect(c.history.first.text, 'ship it');
      expect(capture.stops, 1);
      final start = sessions.single.context!;
      expect(sessions.single.sid, 'sid0');
      expect(start.containsKey('formatLevel'), isFalse);
      expect(start['wants_partial_results'], 1);
      expect(start['appName'], 'Notes');
      expect(sessions.single.frames, 15);
    });
  });

  test('D-1: a short tap (<10 ms) is ignored', () {
    fakeAsync((async) {
      final c = make(async);
      c.dictationPressed();
      async.elapse(const Duration(milliseconds: 5));
      c.dictationReleased();
      async.elapse(const Duration(seconds: 1));
      expect(capture.starts, 0);
      expect(c.value.phase, DictationPhase.idle);
    });
  });

  test('D-1: double press within 300 ms opens Ask Audar (agent mode only)', () {
    fakeAsync((async) {
      final c = make(async);
      var asks = 0;
      c.askAudar.listen((_) => asks++);
      c.dictationPressed();
      async.elapse(const Duration(milliseconds: 5));
      c.dictationReleased();
      async.elapse(const Duration(milliseconds: 100));
      c.dictationPressed();
      async.flushMicrotasks();
      expect(asks, 1);

      final off = make(
        async,
        settings: const DictationSettings(agentModeEnabled: false),
      );
      var asks2 = 0;
      off.askAudar.listen((_) => asks2++);
      off.dictationPressed();
      async.elapse(const Duration(milliseconds: 5));
      off.dictationReleased();
      async.elapse(const Duration(milliseconds: 100));
      off.dictationPressed();
      async.flushMicrotasks();
      expect(asks2, 0);
    });
  });

  test('D-2: recordings shorter than 700 ms are cancelled as accidental', () {
    expect(
      isAccidentalKeyPress(
        pressedAtMs: 1000,
        releasedAtMs: 1500,
        sessionLifeMs: 5000,
      ),
      isTrue,
    );
    expect(
      isAccidentalKeyPress(
        pressedAtMs: 1000,
        releasedAtMs: 1700,
        sessionLifeMs: 5000,
      ),
      isFalse,
    );
    expect(
      isAccidentalKeyPress(
        pressedAtMs: 0,
        releasedAtMs: 1500,
        sessionLifeMs: 699,
      ),
      isTrue,
    );
    expect(
      isAccidentalKeyPress(pressedAtMs: 0, releasedAtMs: 0, sessionLifeMs: 700),
      isFalse,
    );
    fakeAsync((async) {
      final c = make(async);
      c.dictationPressed();
      async.elapse(const Duration(milliseconds: 300));
      c.dictationReleased();
      async.elapse(const Duration(milliseconds: 300));
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.cancelled);
      expect(c.value.error!.errorCode, ErrorCode.voiceCancelledBySystem);
      expect(inserter.inserted, isEmpty);
      expect(sessions.single.cancelled, isTrue);
    });
  });

  test('a click or tap too short to be speech shows a hint, then clears', () {
    fakeAsync((async) {
      final c = make(async);
      c.dictationPressed();
      async.elapse(const Duration(milliseconds: 150));
      c.dictationReleased();
      async.elapse(const Duration(milliseconds: 300));
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.cancelled);
      expect(
        isTooShort(c.value),
        isTrue,
        reason: 'shown as "Hold while you speak", not "Cancelled"',
      );
      async.elapse(const Duration(milliseconds: 2500));
      expect(c.value.phase, DictationPhase.idle);
    });
  });

  test('a real cancel says Cancelled, and finished states return to idle', () {
    fakeAsync((async) {
      final c = make(async);
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 1));
      unawaited(c.cancel());
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.cancelled);
      expect(isTooShort(c.value), isFalse);
      async.elapse(const Duration(milliseconds: 2500));
      expect(c.value.phase, DictationPhase.idle);

      // Done clears too.
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 2));
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 250));
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.done);
      async.elapse(const Duration(milliseconds: 2500));
      expect(c.value.phase, DictationPhase.idle);
    });
  });

  test(
    'errors stay longer; a new dictation is not cleared by an old timer',
    () {
      fakeAsync((async) {
        text = null;
        final c = make(async);
        c.togglePressed(VoiceMode.handsFree);
        async.elapse(const Duration(seconds: 2));
        c.togglePressed(VoiceMode.handsFree);
        async.elapse(const Duration(milliseconds: 250));
        async.flushMicrotasks();
        expect(c.value.phase, DictationPhase.error);
        async.elapse(const Duration(seconds: 3));
        expect(
          c.value.phase,
          DictationPhase.error,
          reason: 'still readable after 3 s',
        );
        // Start again before the error's timer fires.
        c.togglePressed(VoiceMode.handsFree);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 4));
        expect(c.value.phase, DictationPhase.recording);
      });
    },
  );

  test('the result card stays until the next dictation', () {
    fakeAsync((async) {
      text = 'keep me';
      inserter.result = const InsertResult.failed(1001, 'focus changed');
      final c = make(async);
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 2));
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 30));
      expect(c.value.phase, DictationPhase.popup);
    });
  });

  test('insert failure shows the result popup (like focus-changed 1001)', () {
    fakeAsync((async) {
      text = 'keep me';
      inserter.result = const InsertResult.failed(1001, 'focus changed');
      final c = make(async);
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 2));
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 250));
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.popup);
      expect(c.value.text, 'keep me');
      // D-4: toggle modes revert to dictation afterwards.
      expect(c.value.mode, VoiceMode.dictation);
    });
  });

  test('D-3: partial results shown only when the setting allows', () {
    fakeAsync((async) {
      partialOnStart = 'live text';
      final on = make(async);
      on.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 50));
      expect(on.value.partial, 'live text');
      on.cancel();
      async.elapse(const Duration(seconds: 1));

      final off = make(
        async,
        settings: const DictationSettings(showMiddleResult: false),
      );
      off.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 50));
      expect(off.value.partial, '');
      expect(sessions.last.context!['wants_partial_results'], 0);
    });
  });

  test('no recognised text → "no audio" error, nothing inserted', () {
    fakeAsync((async) {
      text = null;
      final c = make(async);
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 1));
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 250));
      async.flushMicrotasks();
      expect(c.value.phase, DictationPhase.error);
      expect(c.value.error!.errorCode, ErrorCode.voiceNoAudioDetected);
      expect(inserter.inserted, isEmpty);
    });
  });

  test('a result sink takes the text instead of the inserter, per session', () {
    fakeAsync((async) {
      text = 'practice line';
      final c = make(async);
      final results = <DictationResult>[];
      c.results.listen(results.add);
      final routed = <String>[];
      c.resultSink = routed.add;
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 1));
      // Clearing the sink mid-session does not re-route the running session.
      c.resultSink = null;
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 250));
      async.flushMicrotasks();
      expect(routed, ['practice line']);
      expect(inserter.inserted, isEmpty);
      expect(c.history, isEmpty, reason: 'practice is not dictation history');
      expect(results, isEmpty, reason: 'practice does not count towards stats');
      expect(c.value.phase, DictationPhase.done);

      // The next session, without a sink, inserts as usual.
      async.elapse(const Duration(seconds: 3));
      text = 'real line';
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(seconds: 1));
      c.togglePressed(VoiceMode.handsFree);
      async.elapse(const Duration(milliseconds: 250));
      async.flushMicrotasks();
      expect(routed, ['practice line']);
      expect(inserter.inserted, ['real line']);
    });
  });
}
