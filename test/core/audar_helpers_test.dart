import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/audio/pcm_resampler.dart';
import 'package:audar/core/text/segment_join.dart';

Uint8List pcm(List<int> samples) {
  final b = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    b.setInt16(i * 2, samples[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

List<int> samplesOf(Uint8List bytes) {
  final v = ByteData.sublistView(bytes);
  return [
    for (var i = 0; i < bytes.length ~/ 2; i++)
      v.getInt16(i * 2, Endian.little),
  ];
}

void main() {
  group('PcmResampler', () {
    test('passthrough when rates match', () {
      final r = PcmResampler(16000, 16000);
      final input = pcm([1, 2, 3]);
      expect(r.convert(input), input);
    });

    test('24 kHz → 16 kHz yields 2/3 of the samples', () {
      final r = PcmResampler(24000, 16000);
      final out = samplesOf(r.convert(pcm(List.filled(2400, 1000))));
      expect(out.length, closeTo(1600, 1));
      expect(
        out.every((s) => s == 1000),
        isTrue,
      ); // constant signal stays constant
    });

    test('linear interpolation between samples', () {
      final r = PcmResampler(3, 2); // step 1.5
      // Positions 0, 1.5, 3.0 → 0, midpoint(300,600), last sample.
      expect(samplesOf(r.convert(pcm([0, 300, 600, 900]))), [0, 450, 900]);
    });

    test('chunked conversion equals one-shot conversion', () {
      final input = List.generate(5000, (i) => ((i * 37) % 2000) - 1000);
      final whole = samplesOf(PcmResampler(24000, 16000).convert(pcm(input)));
      final chunked = PcmResampler(24000, 16000);
      final parts = <int>[];
      var i = 0;
      for (final size in [1, 7, 333, 2048, 1, 911]) {
        final end = (i + size).clamp(0, input.length);
        parts.addAll(samplesOf(chunked.convert(pcm(input.sublist(i, end)))));
        i = end;
      }
      parts.addAll(samplesOf(chunked.convert(pcm(input.sublist(i)))));
      expect(parts, whole);
    });

    test('empty and odd-length input', () {
      final r = PcmResampler(24000, 16000);
      expect(r.convert(Uint8List(0)), isEmpty);
      expect(r.convert(Uint8List(1)), isEmpty); // half a sample is ignored
    });
  });

  group('joinSegments', () {
    test('no spaces around CJK, spaces between other scripts', () {
      expect(joinSegments(['今天天气不错。', '我们出去走走吧。']), '今天天气不错。我们出去走走吧。');
      expect(
        joinSegments(['Hello there.', 'How are you?']),
        'Hello there. How are you?',
      );
      expect(joinSegments(['我在用', 'Audar', '听写']), '我在用Audar听写');
      expect(joinSegments(['こんにちは。', 'ありがとう']), 'こんにちは。ありがとう');
    });

    test('trims and skips empty segments', () {
      expect(joinSegments(['  hi ', '', '   ', 'there']), 'hi there');
      expect(joinSegments([]), '');
    });
  });
}
