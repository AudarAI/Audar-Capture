import 'package:audar/services/meetings/on_device/turn_segmenter.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feeds a frame pattern: each character is one 80 ms frame. `.` is silence,
/// a letter is that speaker, an upper-case letter means system audio active.
List<Turn> feed(TurnSegmenter s, String pattern, {List<double>? energies}) {
  final out = <Turn>[];
  for (var i = 0; i < pattern.length; i++) {
    final ch = pattern[i];
    out.addAll(
      s.add(
        FrameInfo(
          speaker: ch == '.' ? null : ch.toLowerCase(),
          systemActive: ch != '.' && ch == ch.toUpperCase(),
        ),
        energyDb: energies?[i] ?? -20,
      ),
    );
  }
  return out;
}

String describe(Turn t) => '${t.speaker}:${t.start}-${t.end}';

void main() {
  test('a pause of 6 frames ends the turn at its last speech frame', () {
    final s = TurnSegmenter();
    final turns = feed(s, 'aaaaa......');
    expect(turns.map(describe), ['a:0-5']);
    expect(s.open, isNull);
  });

  test('a short pause inside a turn does not split it', () {
    final s = TurnSegmenter();
    expect(feed(s, 'aaaa....aaaa'), isEmpty);
    expect(s.open!.start, 0);
    expect(s.flush().map(describe), ['a:0-12']);
  });

  test('another speaker holding the floor for 4 frames starts a new turn where they began', () {
    final s = TurnSegmenter();
    final turns = feed(s, '${'a' * 20}bbbb');
    expect(turns.map(describe), ['a:0-20']);
    expect(s.open!.speaker, 'b');
    expect(s.open!.start, 20);
    expect(s.flush().map(describe), ['b:20-24']);
  });

  test('a fragment under 1.2 s taken over by another voice becomes part of their turn', () {
    final s = TurnSegmenter();
    expect(
      feed(s, 'aaaaaaaabbbbbbbb'),
      isEmpty,
      reason: 'the speaker model re-labelled a new voice',
    );
    expect(s.flush().map(describe), ['b:0-16']);
  });

  test('a short turn between pauses stands alone', () {
    final s = TurnSegmenter();
    final turns = feed(s, '${'a' * 20}......bbbb......');
    expect(turns.map(describe), ['a:0-20', 'b:26-30']);
  });

  test('a brief interjection does not take the turn', () {
    final s = TurnSegmenter();
    expect(feed(s, 'aaaabbbaaaa'), isEmpty);
    expect(s.flush().single.speaker, 'a');
  });

  test('noise shorter than 3 frames of speech is dropped', () {
    final s = TurnSegmenter();
    expect(feed(s, 'aa........'), isEmpty);
    expect(s.flush(), isEmpty);
  });

  test(
    'a turn longer than the maximum is cut at the quietest frame nearby',
    () {
      final s = TurnSegmenter(maxFrames: 30);
      final energies = List<double>.filled(40, -20);
      energies[25] = -60; // a breath
      final turns = feed(s, 'a' * 40, energies: energies);
      expect(turns.map(describe), ['a:0-26']);
      expect(s.open!.start, 26);
      expect(s.flush().map(describe), ['a:26-40']);
    },
  );

  test('turns record whether their voice came through system audio', () {
    final s = TurnSegmenter();
    final call = feed(s, 'AAAAA......').single;
    final room = feed(s, 'bbbbb......').single;
    expect(call.fromSystem, isTrue);
    expect(room.fromSystem, isFalse);
    expect(call.startMs, 0);
    expect(room.startMs, 11 * frameMs);
  });
}
