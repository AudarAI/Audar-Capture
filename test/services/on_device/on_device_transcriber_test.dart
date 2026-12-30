import 'dart:async';
import 'dart:typed_data';

import 'package:audar/core/audio/two_track_mixer.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/meetings/on_device/diarizer_client.dart';
import 'package:audar/services/meetings/on_device/on_device_transcriber.dart';
import 'package:audar/services/meetings/on_device/turn_segmenter.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeDiarizer implements DiarizerSession {
  final _frames = StreamController<DiarizerFrames>();
  int receivedBytes = 0;
  bool closed = false;

  /// Frames to send when the session is finished.
  List<List<double>> onFinish = const [];
  int finishStart = 0;

  @override
  Stream<DiarizerFrames> get frames => _frames.stream;

  @override
  void add(Uint8List pcm) => receivedBytes += pcm.length;

  void emit(int start, List<List<double>> rows) =>
      _frames.add(DiarizerFrames(start, rows));

  void fail() => _frames.addError(StateError('service crashed'));

  @override
  Future<void> finish() async {
    if (onFinish.isNotEmpty) emit(finishStart, onFinish);
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<void> close() async {
    closed = true;
    unawaited(_frames.close());
  }
}

/// [n] frames where slot [slot] speaks (or silence when null).
List<List<double>> rows(int n, int? slot) => [
  for (var i = 0; i < n; i++)
    [for (var s = 0; s < 8; s++) s == slot ? 0.9 : 0.05],
];

/// [frames] of 80 ms; the microphone and/or system track carry a loud tone.
MeetingAudio audio(
  int frames, {
  bool mic = false,
  bool system = false,
  bool withSystem = true,
}) {
  Uint8List track(bool on) {
    final s = Int16List(frames * frameSamples);
    if (on) {
      for (var i = 0; i < s.length; i++) {
        s[i] = i.isEven ? 8000 : -8000;
      }
    }
    return s.buffer.asUint8List();
  }

  final m = track(mic), sys = track(system);
  final mix = Int16List(frames * frameSamples);
  final a = Int16List.sublistView(m), b = Int16List.sublistView(sys);
  for (var i = 0; i < mix.length; i++) {
    mix[i] = (a[i] + b[i]).clamp(-32768, 32767);
  }
  return MeetingAudio(
    mix: mix.buffer.asUint8List(),
    mic: m,
    system: withSystem ? sys : null,
  );
}

void main() {
  late List<int> asrCalls; // audio lengths in frames
  late List<String> replies;
  late Object? asrError;
  late List<LiveSegment> saved;

  Future<String> asr(Uint8List pcm, {required bool fast}) async {
    asrCalls.add(pcm.length ~/ 2 ~/ frameSamples);
    if (asrError != null) throw asrError!;
    return replies.isEmpty ? 'words' : replies.removeAt(0);
  }

  setUp(() {
    asrCalls = [];
    replies = [];
    asrError = null;
    saved = [];
  });

  OnDeviceMeetingTranscriber make({
    DiarizerConnector? diarizer,
    bool Function()? systemAudioPending,
  }) => OnDeviceMeetingTranscriber(
    asr: asr,
    diarizer: diarizer,
    onSegment: saved.add,
    systemAudioPending: systemAudioPending,
    partialEvery: const Duration(days: 365 * 200), // partials tested separately
  );

  test(
    'your microphone is You; the speaker model labels the people on the call',
    () {
      fakeAsync((async) {
        final d = FakeDiarizer();
        final t = make(diarizer: () async => d)..start();
        async.flushMicrotasks();
        expect(t.value.labels, SpeakerLabels.speakers);

        replies = ['Hello from the room.', 'Hello from the call.'];
        t.addAudio(audio(20, mic: true));
        t.addAudio(audio(20, system: true));
        t.addAudio(audio(10));
        d.emit(0, [...rows(20, null), ...rows(14, 3), ...rows(16, null)]);
        async.flushMicrotasks();

        expect(t.value.segments.map((s) => (s.speaker, s.text, s.track)), [
          ('you', 'Hello from the room.', micTrack),
          ('speaker_3', 'Hello from the call.', systemTrack),
        ]);
        expect(t.value.segments.first.startMs, 0);
        expect(t.value.sides, {
          'you': SpeakerSide.room,
          'speaker_3': SpeakerSide.call,
        });
        expect(
          d.receivedBytes,
          50 * frameSamples * 2,
          reason: 'only the call audio goes to the speaker model',
        );
        expect(saved, hasLength(2));
        t.dispose();
      });
    },
  );

  test('both talking at once: two lines, in the order they started', () {
    fakeAsync((async) {
      final t = make()..start();
      replies = ['first', 'second'];
      t.addAudio(audio(5));
      t.addAudio(audio(10, system: true));
      t.addAudio(audio(10, mic: true, system: true));
      t.addAudio(audio(10));
      async.flushMicrotasks();
      expect(t.value.segments.map((s) => s.speaker), ['others', 'you']);
      expect(
        t.value.segments.first.startMs < t.value.segments.last.startMs,
        isTrue,
      );
      t.dispose();
    });
  });

  test(
    'without echo cancellation, the microphone\'s copy of the call is dropped',
    () {
      fakeAsync((async) {
        final t = make()..start();
        replies = ['we ship on friday', 'we ship on friday'];
        t.addAudio(audio(5));
        t.addAudio(audio(12, system: true));
        t.addAudio(audio(10, mic: true));
        t.addAudio(audio(10));
        async.flushMicrotasks();
        expect(t.value.segments.map((s) => s.speaker), ['others']);
        t.dispose();
      });
    },
  );

  test(
    'leftover echo or room noise on the microphone is not taken for you',
    () {
      fakeAsync((async) {
        MeetingAudio murmur(int frames) {
          final m = Int16List(frames * frameSamples);
          for (var i = 0; i < m.length; i++) {
            m[i] = i.isEven
                ? 300
                : -300; // about -41 dBFS: what echo leaves behind
          }
          final b = m.buffer.asUint8List();
          return MeetingAudio(mix: b, mic: b, system: Uint8List(b.length));
        }

        final t = make()..start();
        t.addAudio(audio(10));
        t.addAudio(murmur(15));
        t.addAudio(audio(10));
        async.flushMicrotasks();
        expect(t.value.segments, isEmpty);
        expect(asrCalls, isEmpty, reason: 'not even sent to the model');
        t.dispose();
      });
    },
  );

  test('in person (no call audio), the speaker model labels the voices in the room', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      final t = make(diarizer: () async => d)..start();
      async.flushMicrotasks();
      t.addAudio(audio(20, mic: true, withSystem: false));
      d.emit(0, [...rows(14, 1), ...rows(6, null)]);
      async.flushMicrotasks();
      expect(t.value.segments.single.speaker, 'speaker_1');
      expect(t.value.sides, {'speaker_1': SpeakerSide.room});
      t.dispose();
    });
  });

  test('call audio that starts late still goes to the speaker model', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      var pending = true;
      final t = make(diarizer: () async => d, systemAudioPending: () => pending)
        ..start();
      async.flushMicrotasks();

      // System capture takes 2.4 s to start; the lane must not be decided meanwhile.
      t.addAudio(audio(30, withSystem: false));
      expect(
        d.receivedBytes,
        0,
        reason: 'nothing is sent while call audio is still starting',
      );

      pending = false;
      replies = ['Hello from the call.'];
      t.addAudio(audio(20, system: true));
      t.addAudio(audio(10));
      d.emit(0, [...rows(30, null), ...rows(20, 2), ...rows(10, null)]);
      async.flushMicrotasks();

      expect(t.value.segments.map((s) => (s.speaker, s.track)), [
        ('speaker_2', systemTrack),
      ]);
      expect(
        d.receivedBytes,
        60 * frameSamples * 2,
        reason: 'the speaker model got the call track, held audio included',
      );
      t.dispose();
    });
  });

  test('system audio that never arrives stops holding the lane decision after 10 s', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      final t = make(diarizer: () async => d, systemAudioPending: () => true)
        ..start();
      async.flushMicrotasks();
      t.addAudio(audio(100, withSystem: false));
      expect(d.receivedBytes, 0);
      t.addAudio(audio(30, mic: true, withSystem: false));
      expect(
        d.receivedBytes,
        greaterThan(0),
        reason: 'decided on the microphone after 125 frames',
      );
      t.dispose();
    });
  });

  test(
    'system audio arriving at an odd byte offset still marks the call side',
    () {
      fakeAsync((async) {
        Uint8List odd(Uint8List b) => Uint8List.sublistView(
          Uint8List(b.length + 1)..setRange(1, b.length + 1, b),
          1,
        );
        final d = FakeDiarizer();
        final t = make(diarizer: () async => d)..start();
        async.flushMicrotasks();
        final a = audio(20, system: true);
        t.addAudio(
          MeetingAudio(
            mix: odd(a.mix),
            mic: odd(a.mic),
            system: odd(a.system!),
          ),
        );
        d.emit(0, [...rows(14, 5), ...rows(6, null)]);
        async.flushMicrotasks();
        expect(t.value.sides, {'speaker_5': SpeakerSide.call});
        t.dispose();
      });
    },
  );

  test('a quiet voice on the call still counts as the call (the level is relative)', () {
    fakeAsync((async) {
      MeetingAudio quietCall(int frames) {
        final sys = Int16List(frames * frameSamples);
        for (var i = 0; i < sys.length; i++) {
          sys[i] = i.isEven ? 8 : -8; // about -72 dBFS
        }
        final b = sys.buffer.asUint8List();
        return MeetingAudio(mix: b, mic: Uint8List(b.length), system: b);
      }

      final d = FakeDiarizer();
      final t = make(diarizer: () async => d)..start();
      async.flushMicrotasks();
      t.addAudio(audio(10)); // digital silence first
      t.addAudio(quietCall(20));
      d.emit(0, [...rows(10, null), ...rows(14, 4), ...rows(6, null)]);
      async.flushMicrotasks();
      expect(t.value.sides, {'speaker_4': SpeakerSide.call});
      t.dispose();
    });
  });

  test(
    'speech the model cannot attribute with confidence is still transcribed',
    () {
      fakeAsync((async) {
        // An unfamiliar voice: no slot above 0.5, but together they say speech.
        List<List<double>> unsure(int n) => [
          for (var i = 0; i < n; i++)
            [0.05, 0.3, 0.25, 0.2, 0.1, 0.05, 0.05, 0.05],
        ];
        final d = FakeDiarizer();
        final t = make(diarizer: () async => d)..start();
        async.flushMicrotasks();
        t.addAudio(audio(20, system: true));
        d.emit(0, [...unsure(14), ...rows(6, null)]);
        async.flushMicrotasks();
        expect(
          t.value.segments.single.speaker,
          'speaker_1',
          reason: 'the likeliest slot',
        );
        t.dispose();
      });
    },
  );

  test('a line with no words (the model\'s answer for noise) is dropped', () {
    expect(wordsOrEmpty(' . '), '');
    expect(wordsOrEmpty('…?!'), '');
    expect(wordsOrEmpty(' نعم. '), 'نعم.');
    expect(wordsOrEmpty('6'), '6');
  });

  test('audio is held while the speaker model loads, then caught up', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      final ready = Completer<DiarizerSession>();
      final t = make(diarizer: () => ready.future)..start();
      expect(t.value.labels, SpeakerLabels.loading);
      t.addAudio(audio(30, mic: true));
      async.flushMicrotasks();
      expect(
        asrCalls,
        isEmpty,
        reason: 'no turns until the speaker model has labelled them',
      );
      ready.complete(d);
      async.flushMicrotasks();
      expect(d.receivedBytes, 30 * frameSamples * 2);
      expect(t.value.labels, SpeakerLabels.speakers);
      t.dispose();
    });
  });

  test('when the speaker model fails, lines fall back to You and Others from the tracks', () {
    fakeAsync((async) {
      final t = make(diarizer: () async => throw StateError('no service'))
        ..start();
      async.flushMicrotasks();
      expect(t.value.labels, SpeakerLabels.youAndOthers);
      expect(t.value.speakerModelFailed, isTrue);
      t.addAudio(audio(10)); // quiet start for the noise floor
      t.addAudio(audio(15, mic: true));
      t.addAudio(audio(10));
      t.addAudio(audio(15, system: true));
      t.addAudio(audio(10));
      async.flushMicrotasks();
      expect(t.value.segments.map((s) => s.speaker), ['you', 'others']);
      expect(t.value.sides, {
        'you': SpeakerSide.room,
        'others': SpeakerSide.call,
      });
      t.dispose();
    });
  });

  test(
    'a speaker model that stops mid-meeting hands over without losing frames',
    () {
      fakeAsync((async) {
        final d = FakeDiarizer();
        final t = make(diarizer: () async => d)..start();
        async.flushMicrotasks();
        t.addAudio(audio(10));
        d.emit(0, rows(10, null));
        async.flushMicrotasks();
        t.addAudio(audio(15, mic: true));
        t.addAudio(audio(10));
        d.fail();
        async.flushMicrotasks();
        expect(t.value.labels, SpeakerLabels.youAndOthers);
        expect(
          t.value.segments.single.speaker,
          'you',
          reason: 'frames 10+ were labelled by level instead',
        );
        expect(d.closed, isTrue);
        t.dispose();
      });
    },
  );

  test('without the speaker model or call audio, the microphone is You', () {
    fakeAsync((async) {
      final t = make()..start();
      t.addAudio(audio(10, withSystem: false));
      t.addAudio(audio(15, mic: true, withSystem: false));
      t.addAudio(audio(10, withSystem: false));
      async.flushMicrotasks();
      expect(t.value.segments.single.speaker, 'you');
      t.dispose();
    });
  });

  test('stop finishes the last turn and waits for its text', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      final t = make(diarizer: () async => d)..start();
      async.flushMicrotasks();
      t.addAudio(audio(12, mic: true, withSystem: false)); // in person
      d
        ..onFinish = rows(12, 1)
        ..finishStart = 0;
      var done = false;
      unawaited(t.stop().then((_) => done = true));
      async.elapse(const Duration(milliseconds: 1));
      expect(done, isTrue);
      expect(t.value.segments.single.speaker, 'speaker_1');
      expect(t.value.status, LiveStatus.stopped);
      expect(d.closed, isTrue);
      t.dispose();
    });
  });

  test('if the speech model is unavailable the turn waits and retries', () {
    fakeAsync((async) {
      final d = FakeDiarizer();
      final t = make(diarizer: () async => d)..start();
      async.flushMicrotasks();
      asrError = StateError('model loading');
      t.addAudio(audio(20, mic: true));
      d.emit(0, [...rows(14, 0), ...rows(6, null)]);
      async.flushMicrotasks();
      expect(t.value.status, LiveStatus.reconnecting);
      expect(t.value.segments, isEmpty);
      asrError = null;
      async.elapse(const Duration(seconds: 2));
      expect(t.value.status, LiveStatus.live);
      expect(t.value.segments.single.text, 'words');
      t.dispose();
    });
  });

  test(
    'turns still failing at stop are kept empty for the full-quality pass',
    () {
      fakeAsync((async) {
        final d = FakeDiarizer();
        final t = make(diarizer: () async => d)..start();
        async.flushMicrotasks();
        asrError = StateError('gone');
        t.addAudio(audio(20, mic: true, withSystem: false)); // in person
        d.emit(0, [...rows(14, 0), ...rows(6, null)]);
        async.flushMicrotasks();
        unawaited(t.stop());
        async.elapse(const Duration(seconds: 3));
        expect(saved.single.text, '');
        expect(saved.single.speaker, 'speaker_0');
        t.dispose();
      });
    },
  );

  test(
    'while someone is still talking, a partial shows their words and name',
    () {
      fakeAsync((async) {
        final d = FakeDiarizer();
        final t = OnDeviceMeetingTranscriber(
          asr: asr,
          diarizer: () async => d,
          partialEvery: Duration.zero,
        )..start();
        async.flushMicrotasks();
        replies = ['so far'];
        t.addAudio(audio(20, system: true));
        d.emit(0, rows(20, 2)); // still speaking: no pause yet
        async.flushMicrotasks();
        t.addAudio(audio(1, system: true));
        async.flushMicrotasks();
        expect(t.value.partial, 'so far');
        expect(t.value.partialSpeaker, 'speaker_2');
        expect(t.value.segments, isEmpty);
        t.dispose();
      });
    },
  );
}
