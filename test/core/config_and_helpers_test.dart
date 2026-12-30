import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/auth/auth_helpers.dart';
import 'package:audar/core/config/text_operation_config.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/i18n/locales.dart';
import 'package:audar/core/js_compat.dart';
import 'package:audar/core/layout/layout.dart';
import 'package:audar/core/net/stream_parsers.dart';

void main() {
  group('C-1 UserConfigStore', () {
    test('string semantics and typed getters', () {
      final s = UserConfigStore(MemoryConfigBackend());
      expect(s.get('preferences', 'theme'), 'system');
      expect(s.get('window', 'width'), '1200');
      expect(s.getBool('preferences', 'missing', true), isTrue);
      s.set('preferences', 'flag', '1');
      expect(s.getBool('preferences', 'flag', false), isTrue);
      s.set('preferences', 'flag', 'yes');
      expect(s.getBool('preferences', 'flag', true), isFalse);
      s.set('x', 'n', '42px');
      expect(s.getInt('x', 'n', 0), 42);
      s.set('x', 'n', 'abc');
      expect(s.getInt('x', 'n', 7), 7);
      s.set('x', 'f', '1.5e1z');
      expect(s.getFloat('x', 'f', 0), 15);
      s.set('x', 'b', false);
      expect(s.get('x', 'b'), 'false');
      s.set('x', 'd', 2.0);
      expect(s.get('x', 'd'), '2');
    });

    test('writes are flushed after 1 s, coalesced', () {
      fakeAsync((async) {
        final be = MemoryConfigBackend();
        final s = UserConfigStore(be);
        s.set('a', 'k', 'v1');
        s.set('a', 'k', 'v2');
        async.elapse(const Duration(milliseconds: 999));
        expect(be.saves, 0);
        async.elapse(const Duration(milliseconds: 2));
        expect(be.saves, 1);
        expect(be.data['a']!['k'], 'v2');
      });
    });

    test('JSON file backend round-trips', () {
      final dir = Directory.systemTemp.createTempSync('audar_cfg');
      final f = File('${dir.path}/user-config.json');
      final s = UserConfigStore(JsonFileConfigBackend(f))
        ..set('voiceModes', 'voiceInputMode', 'faithful');
      s.flush();
      expect(
        UserConfigStore(JsonFileConfigBackend(f))
            .get('voiceModes', 'voiceInputMode'),
        'faithful',
      );
      dir.deleteSync(recursive: true);
    });
  });

  group('C-3 TextOperationConfig', () {
    final local = TextOperationConfig.localDefault();
    test('local defaults keep ^C selection capture off', () {
      expect(local.defaults['selectMethod'], 'none');
      expect(local.defaults['insertMethod'], 'clipboard');
      expect(local.postInsertDelayMs, 5000);
      expect(local.browserBundleIds, contains('com.openai.atlas'));
    });
    test('validateOptions keeps only allowed values', () {
      expect(validateTextOperationOptions(null), isNull);
      expect(
        validateTextOperationOptions({'insertMethod': 'teleport'}),
        isNull,
      );
      expect(
        validateTextOperationOptions({
          'insertMethod': 'keyboard',
          'selectMethod': 'ax',
          'x': 1,
        }),
        {'insertMethod': 'keyboard', 'selectMethod': 'ax'},
      );
    });
    test('remote merge: strictly newer version, rules.default (singular), lower-cased level keys', () {
      Map resp(Object cfg) => {
        'status': 0,
        'data': {'text_operation_config': cfg},
      };
      expect(
        mergeRemoteTextOperationConfig(local, resp({'version': 0})),
        isNull,
      );
      expect(mergeRemoteTextOperationConfig(local, {'status': 1}), isNull);
      final merged = mergeRemoteTextOperationConfig(
        local,
        resp({
          'version': 3,
          'rules': {
            'default': {'insertMethod': 'keyboard', 'verifyMode': 'bogus'},
            'defaults': {'selectMethod': 'ax'},
            'level1': {
              'COM.Apple.Terminal': {'insertMethod': 'keyboard'},
              'bad': {'nothing': 'valid'},
            },
          },
          'browserBundleIds': ['a', 5, 'b'],
          'postInsertDelayMs': -1,
        }),
      )!;
      expect(merged.version, 3);
      expect(merged.defaults['insertMethod'], 'keyboard');
      expect(
        merged.defaults['selectMethod'],
        'none',
      ); // 'defaults' on the wire is ignored
      expect(merged.defaults['verifyMode'], 'auto');
      expect(merged.levels['level1'], {
        'com.apple.terminal': {'insertMethod': 'keyboard'},
      });
      expect(merged.browserBundleIds, ['a', 'b']);
      expect(merged.postInsertDelayMs, 5000);
    });
  });

  group('misc helpers', () {
    test('L-3 UI locale normalisation', () {
      expect(normalizeUiLanguage('ZH-hk'), 'zh-TW');
      expect(normalizeUiLanguage('zh-SG'), 'zh-CN');
      expect(normalizeUiLanguage('zh_TW'), 'en'); // only '-' splits
      expect(normalizeUiLanguage('pt-PT'), 'pt-BR');
      expect(normalizeUiLanguage('EN-gb'), 'en');
      expect(normalizeUiLanguage('ja-jp'), 'ja-JP');
      expect(normalizeUiLanguage('sv-SE'), 'en');
    });
    test('C-4 popup auto-hide clamp and MRU languages', () {
      expect(
        [-3, -0.5, 0, 0.4, 0.5, 1, 4.5, 10, 11.6].map(clampPopupAutoHideSec),
        [0, 0, 0, 0, 1, 1, 5, 10, 10],
      );
      expect(addToRecentLanguages(['en', 'ja', 'fr', 'de', 'ko'], 'fr'), [
        'fr',
        'en',
        'ja',
        'de',
        'ko',
      ]);
      expect(addToRecentLanguages(['en', 'ja', 'fr', 'de', 'ko'], 'zh'), [
        'zh',
        'en',
        'ja',
        'fr',
        'de',
      ]);
    });
    test('M-13 deep links', () {
      expect(
        deepLinkRoute('audar://auth/callback?session_id=x'),
        '/auth/callback',
      );
      expect(deepLinkRoute('audar:///auth/callback'), '/auth/callback');
      expect(deepLinkRoute('audar://auth'), '/auth');
      expect(deepLinkRoute('audar://adb2c/api/auth?code=1'), '/adb2c/api/auth');
      expect(deepLinkRoute('https://evil/auth/callback'), isNull);
      expect(deepLinkParams('audar://a/b?x=1&x=2&y=%2525'), {
        'x': '2',
        'y': '%25',
      });
    });
    test('M-14 SSE frames', () {
      final r = parseSseFrames(
        'data: {"type":"delta","data":{"t":"a"}}\n\ndata: [DONE]\n\ndata: nope\n\n'
        'data: {"type":"x",\ndata: "data":5}\n\ndata: {"partial"',
      );
      expect(r.events.map((e) => e.type), ['delta', 'x']);
      expect(r.events.first.data, {'t': 'a'});
      expect(r.events.last.data, 5);
      expect(r.rest, 'data: {"partial"');
    });
    test('M-15 proxy result', () {
      expect(parseProxyResult('DIRECT').kind, ProxyKind.direct);
      final p = parseProxyResult('PROXY corp.example:8080; DIRECT');
      expect((p.kind, p.host, p.port), (ProxyKind.http, 'corp.example', 8080));
      expect(parseProxyResult('socks5 127.0.0.1:1080').kind, ProxyKind.socks5);
      expect(parseProxyResult('SOCKS h:1').kind, ProxyKind.socks4);
    });
    test('session cookie extraction', () {
      expect(
        extractSessionId(['a=1', 'session_id=abc; Path=/; HttpOnly']),
        'abc',
      );
      expect(extractSessionId(['x=y']), isNull);
    });
    test('JS compatibility shims', () {
      expect(jsTrim('\u0085x '), '\u0085x'); // U+0085 is not JS whitespace
      expect(jsNumber(' 0x1f '), 31);
      expect(jsNumber(''), 0);
      expect(jsNumber('1e3'), 1000);
      expect(jsNumber('12px').isNaN, isTrue);
      expect(jsRound(-0.5), 0);
      expect(jsRound(2.5), 3);
      expect(jsSlice('abcdef', -2), 'ef');
    });
  });
}
