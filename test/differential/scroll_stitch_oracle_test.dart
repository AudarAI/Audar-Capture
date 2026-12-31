// Differential test for scroll-capture stitching: the synthetic scroll
// sessions recorded in test/fixtures/scroll_stitch_oracle.json are rebuilt
// here frame for frame,
// and the Dart implementation must report the same status for every frame and
// build the same image.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/clipboard/scroll_stitch.dart';

// ------------------------------------------------------------ frames
// Must match the frame generator used to record the fixture.

int _imul(int a, int b) => (a * b).toUnsigned(32);

int mix(int a, int b, int c) {
  var h = _imul(a, 0x9e3779b1) ^ _imul(b, 0x85ebca77) ^ _imul(c, 0xc2b2ae3d);
  h ^= h >> 15;
  h = _imul(h, 0x2c1b3c6d);
  h ^= h >> 12;
  return h;
}

const _paper = [250, 250, 250], _ink = [28, 28, 32];

List<int> pagePixel(int seed, int x, int y) {
  final line = y ~/ 22;
  final inLine = y % 22;
  if (line % 13 == 7) {
    return [(y * 3 + x) & 255, (y * 7) & 255, (x * 5 + line) & 255];
  }
  if (line % 10 == 4 && inLine == 18) return const [200, 200, 205];
  if (inLine >= 16) return _paper;
  final word = x ~/ 36;
  final lineLen = 3 + (mix(seed, line, 1) % 6);
  if (word >= lineLen || x % 36 >= 30 || mix(seed, line, word + 100) % 7 == 0) {
    return _paper;
  }
  final glyph = (x % 36) ~/ 6;
  final g = mix(seed, line * 8 + glyph, word);
  final col = x % 6;
  final stroke = col == g % 5 || (inLine == 3 + (g % 9) && col < 4);
  return stroke && inLine >= 2 ? _ink : _paper;
}

StitchPlane frameAt(Map<String, Object?> spec, int offset) {
  final w = spec['width'] as int, h = spec['height'] as int;
  final sidebar = spec['sidebar'] as int,
      header = spec['header'] as int,
      footer = spec['footer'] as int;
  final seed = spec['seed'] as int;
  final floating = (spec['floating'] as Map?)?.cast<String, int>();
  final data = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      List<int> px;
      if (floating != null &&
          x >= floating['x']! &&
          x < floating['x']! + floating['w']! &&
          y >= floating['y']! &&
          y < floating['y']! + floating['h']!) {
        px = const [40, 90, 220];
      } else if (x < sidebar) {
        px = [(30 + (y % 50)) & 255, 60, (90 + ((x * 3) % 40)) & 255];
      } else if (y < header) {
        px = [235, 235, (x * 2 + y) & 255];
      } else if (y >= h - footer) {
        px = [(x + y * 3) & 255, 240, 240];
      } else {
        px = pagePixel(seed, x - sidebar, offset + y);
      }
      final i = (y * w + x) * 4;
      data[i] = px[0];
      data[i + 1] = px[1];
      data[i + 2] = px[2];
      data[i + 3] = 255;
    }
  }
  return StitchPlane(w, h, data);
}

int fnv(Uint8List bytes) {
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h = _imul(h ^ b, 0x01000193);
  }
  return h;
}

void main() {
  final fixture = jsonDecode(
    File('test/fixtures/scroll_stitch_oracle.json').readAsStringSync(),
  ) as Map;
  final scenarios = (fixture['scenarios'] as List).cast<Map<String, Object?>>();

  test('the fixture covers the cases that matter', () {
    expect(
      scenarios.map((s) => s['name']),
      containsAll([
        'sidebar, sticky header and footer',
        'starts at the bottom, scrolls up',
      ]),
    );
  });

  for (final s in scenarios) {
    test('matches the recorded session: ${s['name']}', () {
      final spec = (s['spec'] as Map).cast<String, Object?>();
      final offsets = (s['offsets'] as List).cast<int>();
      final expected = (s['statuses'] as List).cast<Map<String, Object?>>();
      final engine = StitchEngine();
      for (final (i, o) in offsets.indexed) {
        expect(
          engine.submitFrame(frameAt(spec, o)).toJson(),
          expected[i],
          reason: 'frame $i at offset $o',
        );
      }
      expect(engine.height, s['height']);
      expect(fnv(engine.canvas?.toBytes() ?? Uint8List(0)), s['imageHash']);
    });
  }
}
