// Guards against a vacuous differential harness: corrupting expected outputs
// in memory must make the comparison fail for every suite.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'oracle_test.dart' show adapters, canon, dec, deepEq;

bool caseMatches(String suite, Map c) {
  final args = (dec(c['args']) as List).cast<Object?>();
  final expected = c['out'];
  try {
    final actual = adapters[suite]!(args);
    if (expected is Map && expected.containsKey(r'$error')) return false;
    return deepEq(actual, canon(expected));
  } catch (_) {
    return expected is Map && expected.containsKey(r'$error');
  }
}

Object corrupt(Object? out) => switch (out) {
  final String s => '$s\u0000corrupted',
  final num n => n + 7,
  final bool b => !b,
  null => 'not-null',
  final List l => [...l, 'extra'],
  final Map mm when mm.containsKey(r'$error') => 'no error',
  final Map mm => {...mm, '__extra__': 1},
  _ => 'x',
};

void main() {
  final suites =
      (jsonDecode(File('test/fixtures/oracle.json').readAsStringSync())
              as Map)['suites']
          as Map;

  test('deepEq basics', () {
    expect(
      deepEq(
        {
          'a': [1, 2.0],
        },
        {
          'a': [1.0, 2],
        },
      ),
      isTrue,
    );
    expect(deepEq({'a': 1}, {'a': 1, 'b': null}), isFalse);
    expect(deepEq([1], [1, 1]), isFalse);
  });

  test('every suite detects a corrupted expected output', () {
    final undetected = <String>[];
    var checked = 0;
    for (final e in suites.entries) {
      final cases = (e.value as List).cast<Map>();
      // Corrupt the first, middle and last case of each suite.
      for (final i in {0, cases.length ~/ 2, cases.length - 1}) {
        final c = cases[i];
        expect(
          caseMatches(e.key as String, c),
          isTrue,
          reason: 'baseline ${e.key}#$i should match',
        );
        final bad = {'args': c['args'], 'out': corrupt(c['out'])};
        checked++;
        if (caseMatches(e.key as String, bad)) undetected.add('${e.key}#$i');
      }
    }
    expect(undetected, isEmpty, reason: 'corruptions not detected');
    expect(checked, greaterThan(150));
  });
}
