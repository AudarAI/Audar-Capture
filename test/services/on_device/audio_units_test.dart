import 'dart:typed_data';

import 'package:audar/core/audio/two_track_mixer.dart';
import 'package:audar/services/meetings/meeting_models.dart';
import 'package:audar/services/meetings/on_device/pcm_window.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List pcm(List<int> samples) =>
    Int16List.fromList(samples).buffer.asUint8List();
List<int> samplesOf(Uint8List b) =>
    Int16List.sublistView(b, 0, b.length ~/ 2 * 2).toList();

void main() {
  group('TwoTrackMixer', () {
    test(
      'without system audio the mix is the microphone, resampled to 16 kHz',
      () {
        final m = TwoTrackMixer(micRate: 24000);
        final a = m.addMic(pcm(List.filled(2400, 1000))); // 100 ms at 24 kHz
        expect(a.samples, closeTo(1600, 1));
        expect(a.system, isNull);
        expect(samplesOf(a.mix).every((v) => v == 1000), isTrue);
      },
    );

    test('system samples line up with the microphone and are summed', () {
      final m = TwoTrackMixer(micRate: 16000);
      m.addSystem(pcm([10, 20, 30, 40]));
      final a = m.addMic(pcm([1, 2, 3]));
      expect(samplesOf(a.mic), [1, 2, 3]);
      expect(samplesOf(a.system!), [10, 20, 30]);
      expect(samplesOf(a.mix), [11, 22, 33]);
      final b = m.addMic(pcm([1, 1, 1]));
      expect(samplesOf(b.system!), [
        40,
        0,
        0,
      ], reason: 'late system audio is silence, not a shift');
    });

    test('the mix is clipped, not wrapped', () {
      final m = TwoTrackMixer(micRate: 16000)..addSystem(pcm([30000, -30000]));
      expect(samplesOf(m.addMic(pcm([10000, -10000])).mix), [32767, -32768]);
    });

    test(
      'system audio running ahead is dropped so the tracks stay in step',
      () {
        final m = TwoTrackMixer(
          micRate: 16000,
          maxSystemLag: const Duration(milliseconds: 10),
        ); // 160 samples
        m.addSystem(pcm(List.generate(1000, (i) => i)));
        final a = m.addMic(pcm(List.filled(100, 0)));
        expect(samplesOf(a.system!).first, 0);
        expect(m.droppedSystemSamples, 1000 - 100 - 160);
        final b = m.addMic(pcm(List.filled(1, 0)));
        expect(
          samplesOf(b.system!).single,
          1000 - 160,
          reason: 'continues from the newest 160 samples',
        );
      },
    );

    test(
      'dropSystem forgets queued audio and goes back to the microphone only',
      () {
        final m = TwoTrackMixer(micRate: 16000)..addSystem(pcm([5, 5]));
        m.dropSystem();
        expect(m.addMic(pcm([1, 1])).system, isNull);
      },
    );
  });

  group('odd offsets', oddOffsetTests);

  group('PcmWindow', () {
    test('slices across chunks by sample index and trims whole chunks', () {
      final w = PcmWindow()
        ..add(pcm([0, 1, 2]))
        ..add(pcm([3, 4]))
        ..add(pcm([5, 6, 7]));
      expect(w.end, 8);
      expect(samplesOf(w.slice(1, 6)), [1, 2, 3, 4, 5]);
      w.trimBefore(4);
      expect(w.start, 3, reason: 'only chunks ending before 4 go');
      expect(samplesOf(w.slice(0, 5)), [
        3,
        4,
      ], reason: 'clipped to what is held');
      expect(w.slice(9, 12), isEmpty);
    });

    test('an odd trailing byte is ignored', () {
      final w = PcmWindow()..add(Uint8List.fromList([1, 0, 9]));
      expect(w.end, 1);
    });
  });

  group('pcm16Dbfs', () {
    test('full scale is about 0 dB and silence is -120', () {
      expect(pcm16Dbfs(pcm(List.filled(100, 32767))), closeTo(0, 0.01));
      expect(pcm16Dbfs(pcm(List.filled(100, 0))), -120);
    });
  });

  group('defaultSpeakerNames', () {
    test('the one voice from the room is You; the rest are numbered in order of appearance', () {
      final n = defaultSpeakerNames(
        ['speaker_2', 'speaker_0', 'speaker_2', 'speaker_1'],
        {
          'speaker_0': SpeakerSide.room,
          'speaker_2': SpeakerSide.call,
          'speaker_1': SpeakerSide.call,
        },
      );
      expect(n['speaker_0']!.kind, SpeakerNameKind.you);
      expect(n['speaker_2'], (kind: SpeakerNameKind.numbered, n: 1));
      expect(n['speaker_1'], (kind: SpeakerNameKind.numbered, n: 2));
    });

    test(
      'two voices in the room are both numbered (nobody is guessed to be You)',
      () {
        final n = defaultSpeakerNames(
          ['speaker_0', 'speaker_1'],
          {'speaker_0': SpeakerSide.room, 'speaker_1': SpeakerSide.room},
        );
        expect(
          n.values.map((v) => v.kind),
          everyElement(SpeakerNameKind.numbered),
        );
      },
    );

    test('you and others labels', () {
      final n = defaultSpeakerNames(['others', 'you'], const {});
      expect(n['you']!.kind, SpeakerNameKind.you);
      expect(n['others']!.kind, SpeakerNameKind.others);
    });
  });
}

/// A copy of [bytes] viewed at an odd offset, as platform channels can hand out.
Uint8List oddView(Uint8List bytes) {
  final backing = Uint8List(bytes.length + 1)
    ..setRange(1, bytes.length + 1, bytes);
  return Uint8List.sublistView(backing, 1);
}

void oddOffsetTests() {
  test('PCM handed over at an odd byte offset is read, not rejected', () {
    final odd = oddView(pcm([7, -7, 300]));
    expect(odd.offsetInBytes.isOdd, isTrue);
    expect(pcm16Samples(odd), [7, -7, 300]);
    final m = TwoTrackMixer(micRate: 16000)
      ..addSystem(oddView(pcm([100, 200])));
    final a = m.addMic(oddView(pcm([1, 2])));
    expect(samplesOf(a.mix), [101, 202]);
    expect(pcm16Dbfs(oddView(pcm(List.filled(10, 32767)))), closeTo(0, 0.01));
  });
}
