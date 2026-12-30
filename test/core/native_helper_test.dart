import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/config/text_operation_config.dart';
import 'package:audar/core/hotkeys/chord_matcher.dart';
import 'package:audar/core/native/cursor_text.dart';
import 'package:audar/core/native/insertion.dart';
import 'package:audar/core/native/text_operation_rules.dart';

// Empty defaults by default, so built-in fallbacks are exercised. The native
// resolver only falls back when a field is empty.
TextOperationConfig cfgWith({
  Map<String, String> defaults = const {},
  Map<String, Map<String, Map<String, String>>> levels = const {},
  List<String> browsers = const [],
}) => TextOperationConfig(
  version: 1,
  defaults: defaults,
  levels: {for (final l in TextOperationConfig.levelKeys) l: levels[l] ?? {}},
  browserBundleIds: browsers,
  postInsertDelayMs: 5000,
);

void main() {
  group('N-1 rule resolution', () {
    test(
      'lookup keys: most specific first, level3 only when all parts present',
      () {
        expect(
          textOperationLookupKeys(
            bundleId: 'com.foo',
            role: 'AXTextArea',
            url: 'https://x',
          ).map((e) => e.$1),
          ['level3', 'level2', 'level1', 'level0'],
        );
        expect(
          textOperationLookupKeys(
            bundleId: 'com.foo',
            role: 'AXTextArea',
          ).map((e) => e.$1),
          ['level2', 'level1', 'level0'],
        );
        expect(textOperationLookupKeys(bundleId: 'com.Foo').map((e) => e.$2), [
          'darwin:com.foo',
          'darwin',
        ]);
        expect(textOperationLookupKeys().map((e) => e.$2), ['darwin']);
      },
    );

    test('built-in defaults: selectMethod none without a config, clipboard with one', () {
      final r = resolveTextOperation(null, bundleId: 'com.foo');
      expect(
        (r.insertMethod, r.selectMethod, r.verifyMode, r.verifyFallback),
        ('clipboard', 'none', 'auto', 'success'),
      );
      // A config present (even with no selectMethod field) flips the fallback.
      expect(resolveTextOperation(cfgWith()).selectMethod, 'clipboard');
      // An explicit defaults.selectMethod is honoured verbatim.
      expect(
        resolveTextOperation(cfgWith(defaults: {'selectMethod': 'none'}))
            .selectMethod,
        'none',
      );
    });

    test('most specific entry wins; only its non-empty fields overlay; no cascade', () {
      final cfg = cfgWith(
        levels: {
          'level0': {
            'darwin': {'verifyMode': 'skip'},
          },
          'level1': {
            'darwin:com.foo': {'insertMethod': 'keyboard'},
          },
          'level2': {
            'darwin:com.foo:axtextarea': {'selectMethod': 'ax'},
          },
        },
      );
      final r = resolveTextOperation(
        cfg,
        bundleId: 'com.foo',
        role: 'AXTextArea',
      );
      expect(r.matchedLevel, 'level2');
      expect(r.selectMethod, 'ax');
      // level1/level0 do NOT cascade: insertMethod/verifyMode stay at defaults.
      expect(r.insertMethod, 'clipboard');
      expect(r.verifyMode, 'auto');
    });

    test('level1 used when role has no level2 entry', () {
      final cfg = cfgWith(
        levels: {
          'level1': {
            'darwin:com.foo': {'insertMethod': 'keyboard'},
          },
        },
      );
      expect(
        resolveTextOperation(
          cfg,
          bundleId: 'com.foo',
          role: 'AXUnknown',
        ).matchedLevel,
        'level1',
      );
    });

    test('level3 never matches at insert time (url empty)', () {
      final cfg = cfgWith(
        levels: {
          'level3': {
            'darwin:com.foo:axwebarea:https://x': {'insertMethod': 'keyboard'},
          },
        },
      );
      expect(
        resolveTextOperation(
          cfg,
          bundleId: 'com.foo',
          role: 'AXWebArea',
        ).matchedLevel,
        isNull,
      );
    });

    test('isBrowserBundleId is a lower-cased prefix match', () {
      const browsers = ['com.google.chrome', 'com.apple.safari'];
      expect(isBrowserBundleId('com.google.Chrome.helper', browsers), isTrue);
      expect(isBrowserBundleId('COM.APPLE.SAFARI', browsers), isTrue);
      expect(isBrowserBundleId('com.foo.bar', browsers), isFalse);
      expect(isBrowserBundleId('anything', ['']), isFalse);
    });
  });

  group('N-2 insertion', () {
    test('keyboard chunking is 250 UTF-16 units, surrogate-agnostic', () {
      expect(keyboardChunks('abc'), ['abc']);
      final long = 'x' * 600;
      final chunks = keyboardChunks(long);
      expect(chunks.map((c) => c.length).toList(), [250, 250, 100]);
      expect(chunks.join(), long);
      // An emoji at the boundary can be split (two UTF-16 units).
      final s = '${'y' * 249}😀';
      expect(keyboardChunks(s).first.length, 250);
    });

    test('insert path selection', () {
      ResolvedTextOperation ro(String m) => ResolvedTextOperation(
        insertMethod: m,
        selectMethod: 'none',
        verifyMode: 'auto',
        verifyFallback: 'success',
      );
      expect(
        chooseInsertPath(ro('keyboard'), hasElement: false),
        InsertPath.keyboard,
      );
      expect(
        chooseInsertPath(ro('ax'), hasElement: true),
        InsertPath.accessibility,
      );
      expect(
        chooseInsertPath(ro('ax'), hasElement: false),
        InsertPath.clipboard,
      );
      expect(
        chooseInsertPath(ro('clipboard'), hasElement: true),
        InsertPath.clipboard,
      );
    });

    test('clipboard paste plan order and timings', () {
      final plan = clipboardPastePlan('hi');
      expect(plan.map((s) => s.runtimeType.toString()).toList(), [
        'SavePasteboard',
        'SetPasteboardString',
        'KeyEventStep',
        'WaitStep',
        'KeyEventStep', //
        'KeyEventStep', 'KeyEventStep', 'WaitStep', 'RestorePasteboard',
      ]);
      final waits = plan.whereType<WaitStep>().map((w) => w.duration).toList();
      expect(waits, [pasteModifierLead, pasteRestoreDelay]);
      expect((plan[1] as SetPasteboardString).text, 'hi');
    });

    test('verification is skipped for editable fields unless forced', () {
      expect(
        shouldVerifyInsertion(verifyMode: 'skip', elementEditable: false),
        isFalse,
      );
      expect(
        shouldVerifyInsertion(verifyMode: 'auto', elementEditable: true),
        isFalse,
      );
      expect(
        shouldVerifyInsertion(verifyMode: 'force', elementEditable: true),
        isTrue,
      );
      expect(
        shouldVerifyInsertion(verifyMode: 'auto', elementEditable: false),
        isTrue,
      );
    });

    test('verification verdicts', () {
      VerifyResult v(
        String before,
        String after, {
        String role = 'AXGroup',
        String fb = 'success',
      }) => verifyInsertion(
        originalSelection: before,
        rereadSelection: after,
        elementRole: role,
        verifyFallback: fb,
      );
      expect(v('sel', 'sel').passed, isFalse); // unchanged
      expect(v('sel', '').passed, isTrue); // replaced
      expect(v('a', 'b').passed, isTrue); // changed
      expect(v('', '', role: 'AXWebArea').passed, isFalse);
      expect(v('', '', role: 'AXStaticText').passed, isFalse);
      expect(v('', '', fb: 'success').passed, isTrue);
      expect(v('', '', fb: 'failure').passed, isFalse);
      // Quirk: the validator-allowed "fail" is NOT "failure", so it passes.
      expect(v('', '', fb: 'fail').passed, isTrue);
    });
  });

  group('N-3 cursor text windows', () {
    test('before/after caret capped at 2048 with surrogate trimming', () {
      final value = '${'a' * 3000}CARET${'b' * 3000}';
      final caret = 3000;
      expect(beforeCaretText(value, caret).length, 2048);
      expect(beforeCaretText(value, caret).endsWith('a'), isTrue);
      final after = afterCaretText(value, caret + 5, 0); // after "CARET"
      expect(after.length, 2048);
      expect(after.startsWith('b'), isTrue);
    });

    test('orphan surrogate halves are trimmed at window edges', () {
      // '😀😀' = units [H,L,H,L]. Before: window [L,H,L] drops the leading low half.
      final out = beforeCaretText('😀😀', 4, 3);
      expect(out.length, 2);
      expect(
        out.codeUnitAt(0) >= 0xDC00 && out.codeUnitAt(0) <= 0xDFFF,
        isFalse,
      );
      // After: window [H,L,H] drops the trailing high half.
      final after = afterCaretText('😀😀', 0, 0, 3);
      expect(after.length, 2);
      expect(
        after.codeUnitAt(after.length - 1) >= 0xD800 &&
            after.codeUnitAt(after.length - 1) <= 0xDBFF,
        isFalse,
      );
    });

    test('safeTruncate never splits a pair', () {
      expect(safeTruncate('hello', 10), 'hello');
      expect(safeTruncate('${'a' * 9}😀', 10).length, 9); // would split -> drop
      expect(safeTruncate('a' * 20, 10).length, 10);
    });
  });

  group('N-4 chord matcher', () {
    test('exact-set match, order-independent, no extra keys', () {
      final m = ChordMatcher({
        'dictation': {59, 58},
      });
      expect(m.press(58, 1000), isEmpty); // partial
      final hit = m.press(59, 1001);
      expect(hit.single.hotkeyId, 'dictation');
      expect(hit.single.edge, HotkeyEdge.pressed);
      expect(hit.single.timestampMs, 1001);
      // Already triggered: no re-fire on further presses.
      expect(m.press(9, 1002), isEmpty);
    });

    test('extra key before the full set means no match', () {
      final m = ChordMatcher({
        'hk': {55, 9},
      });
      m.press(1, 0); // unrelated key down first
      expect(m.press(55, 1), isEmpty);
      expect(m.press(9, 2), isEmpty); // pressed set {1,55,9} != {55,9}
    });

    test('release fires when the set is no longer held', () {
      final m = ChordMatcher({
        'hk': {55, 9},
      });
      m.press(55, 0);
      m.press(9, 1);
      final rel = m.release(9, 2);
      expect(rel.single.edge, HotkeyEdge.released);
      expect(m.activeHotkeys, isEmpty);
    });

    test('mouse-button chord (encoded 0x10000 + button)', () {
      final m = ChordMatcher({
        'nowake': {56, 0x10002},
      });
      m.press(56, 0);
      expect(m.press(0x10002, 1).single.hotkeyId, 'nowake');
      expect(m.shouldSwallow(0x10002), isTrue);
      expect(m.isRelevant(0x10002), isTrue);
      expect(m.isRelevant(99), isFalse);
    });

    test('Fn suppression swallows Fn and globe only when enabled', () {
      expect(suppressesFnKey(fnKeyCode, suppressionEnabled: true), isTrue);
      expect(suppressesFnKey(globeKeyCode, suppressionEnabled: true), isTrue);
      expect(suppressesFnKey(9, suppressionEnabled: true), isFalse);
      expect(suppressesFnKey(fnKeyCode, suppressionEnabled: false), isFalse);
    });
  });
}
