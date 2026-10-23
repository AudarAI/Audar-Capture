import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/core/errors/error_code.dart';
import 'package:speakly/services/stt/audar_stt_session.dart';
import 'package:speakly/services/stt/recognition_session.dart';

import '../support/fake_audar_server.dart';

/// [samples] of silence as 24 kHz s16le.
Uint8List pcm24k(int samples) => Uint8List(samples * 2);

void main() {
  late FakeAudarServer server;
  late FakeTokenEndpoint tokenEndpoint;
  late AudarTokenProvider tokens;

  AudarTokenProvider makeTokens(FakeAsync async) => AudarTokenProvider.apiKey(
        apiBase: Uri.parse('https://api.test'),
        apiKey: 'key-1',
        clock: () => DateTime.fromMillisecondsSinceEpoch(0).add(async.elapsed),
        http: tokenEndpoint.request,
      );

  AudarSttSession makeSession({String? language, List<String> hotwords = const []}) => AudarSttSession(
        tokens: tokens,
        connector: server.connect,
        wsBase: Uri.parse('wss://api.test'),
        language: language,
        hotwords: hotwords,
      );

  /// Server that answers `stop` with [onStop].
  void onStop(void Function(FakeAudarSocket s) f) {
    server.onConnect = (s) => s.ready();
    server.onText = (s, m) {
      if (m['type'] == 'stop') f(s);
    };
  }

  setUp(() {
    server = FakeAudarServer();
    tokenEndpoint = FakeTokenEndpoint();
  });

  test('no polish: segments joined CJK-aware, partials streamed, socket closed', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      onStop((s) {
        s.segment(1, '我们出去走走吧。');
        s.finalText('今天天气不错。 我们出去走走吧。', language: 'zh');
      });
      server.onConnect = (s) {
        s.ready(language: 'zh');
        s.partial('今天');
        s.segment(0, '今天天气不错。');
      };
      final st = makeSession(language: 'zh', hotwords: ['Audar']);
      final partials = <String>[];
      st.partials.listen(partials.add);
      st.start({'formatLevel': 0, 'mode': 'dictation'});
      async.flushMicrotasks();
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      async.flushMicrotasks();

      expect(r!.text, '今天天气不错。我们出去走走吧。');
      expect(r!.asr, '今天天气不错。我们出去走走吧。');
      expect(r!.hasVoice, isTrue);
      expect(r!.language, 'zh');
      expect(partials, ['今天', '今天天气不错。', '今天天气不错。我们出去走走吧。']);
      final s = server.last;
      expect(s.url.queryParameters, {'token': 'stk_1', 'language': 'zh', 'context': 'Audar'});
      expect(s.texts, [
        {'type': 'start'},
        {'type': 'stop'},
      ]);
      expect(s.closedByClientWith, 1000);
      expect(st.state.phase, AudarPhase.done);
    });
  });

  test('polish: start carries polish config, polished text is inserted', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      onStop((s) {
        s.segment(0, '今天天气不错我们出去走走吧');
        s.finalText('今天天气不错我们出去走走吧');
        s.polished('今天天气不错，我们出去走走吧。');
      });
      final st = makeSession(language: 'zh');
      st.start({'formatLevel': 1, 'mode': 'dictation', 'dictionary': ['Speakly']});
      async.flushMicrotasks();
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      async.flushMicrotasks();

      expect(server.last.texts.first, {
        'type': 'start',
        'polish': {
          'enabled': true,
          'mode': 'dictation',
          'language': 'zh',
          'dictionary': ['Speakly'],
        },
      });
      expect(r!.text, '今天天气不错，我们出去走走吧。');
      expect(r!.asr, '今天天气不错我们出去走走吧');
    });
  });

  for (final (name, script) in <(String, void Function(FakeAudarSocket))>[
    ('polish_error', (s) => s.polishError(503)),
    ('close after final (server without the extension)', (s) => s.closeWith(1000)),
  ]) {
    test('polish fallback to original: $name', () {
      fakeAsync((async) {
        tokens = makeTokens(async);
        onStop((s) {
          s.segment(0, 'hello world');
          s.finalText('hello world');
          script(s);
        });
        final st = makeSession();
        st.start({'formatLevel': 1});
        async.flushMicrotasks();
        RecognitionResult? r;
        st.commitAndWait().then((v) => r = v);
        async.flushMicrotasks();
        expect(r!.text, 'hello world');
      });
    });
  }

  test('polish timeout: original after 10 s, client hangs up', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      onStop((s) => s.finalText('hello'));
      final st = makeSession();
      st.start({'formatLevel': 1});
      async.flushMicrotasks();
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      async.elapse(const Duration(seconds: 9));
      expect(r, isNull);
      expect(server.last.closed, isFalse);
      async.elapse(const Duration(seconds: 1));
      expect(r!.text, 'hello');
      expect(server.last.closedByClientWith, 1000);
    });
  });

  test('audio before ready is buffered, resampled to 16 kHz and sent after start', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      st.sendAudio(pcm24k(2400)); // 100 ms
      st.sendAudio(pcm24k(2400));
      final s = server.last;
      expect(s.received, isEmpty);
      s.ready();
      async.flushMicrotasks();
      expect(s.received.first, {'type': 'start'});
      expect(s.audioBytes, closeTo(2 * 3200, 4)); // 2 × 1600 samples
      st.sendAudio(pcm24k(2400));
      expect(s.audioBytes, closeTo(3 * 3200, 6));
      expect(s.received.last, isA<Uint8List>());
    });
  });

  test('audio sent before the socket exists is kept too', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      tokenEndpoint.gate = Completer<void>();
      server.onConnect = (s) => s.ready();
      final st = makeSession();
      st.start({});
      st.sendAudio(pcm24k(2400));
      tokenEndpoint.gate!.complete();
      async.flushMicrotasks();
      expect(server.last.audioBytes, closeTo(3200, 2));
    });
  });

  test('commit before ready: stop follows start and buffered audio', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      st.sendAudio(pcm24k(2400));
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      st.sendAudio(pcm24k(2400)); // after commit: dropped
      final s = server.last;
      server.onText = (s, m) {
        if (m['type'] == 'stop') s.finalText('ok');
      };
      s.ready();
      async.flushMicrotasks();
      expect(s.received.first, {'type': 'start'});
      expect(s.received[1], isA<Uint8List>());
      expect(s.received.last, {'type': 'stop'});
      expect(s.audioBytes, closeTo(3200, 2));
      expect(r!.text, 'ok');
    });
  });

  for (final (code, expected) in [
    (1008, ErrorCode.authInvalidCredentials),
    (402, ErrorCode.quotaExceeded),
    (503, ErrorCode.voiceRecognitionFailed),
  ]) {
    test('server error $code → SttError($expected)', () {
      fakeAsync((async) {
        tokens = makeTokens(async);
        onStop((s) {
          s.error(code, 'nope');
          s.closeWith(1008);
        });
        final st = makeSession();
        st.start({});
        async.flushMicrotasks();
        Object? err;
        st.commitAndWait().catchError((Object e) {
          err = e;
          return const RecognitionResult(text: null, asr: null, hasVoice: false);
        });
        async.flushMicrotasks();
        expect(err, isA<SttError>().having((e) => e.code, 'code', expected).having((e) => e.message, 'msg', 'nope'));
      });
    });
  }

  test('error before commit is reported by commitAndWait', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      server.onConnect = (s) {
        s.error(402, 'insufficient balance');
        s.closeWith(1008);
      };
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      st.sendAudio(pcm24k(2400)); // terminal: ignored
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.quotaExceeded));
      expect(server.last.audioBytes, 0);
    });
  });

  test('close before final fails; 1008 drops the cached token', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      onStop((s) => s.closeWith(1008));
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.authInvalidCredentials));
      tokens.token();
      async.flushMicrotasks();
      expect(tokenEndpoint.calls, 2);
    });
  });

  test('no final within the finish timeout', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      server.onConnect = (s) => s.ready();
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.elapse(audarFinishTimeout);
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.connectionTimeout));
      expect(server.last.closedByClientWith, 1000);
    });
  });

  test('connect and token failures are thrown from start', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      server.connectError = Exception('refused');
      Object? err;
      makeSession().start({}).catchError((Object e) {
        err = e;
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.connectionFailed));

      tokenEndpoint.status = 401;
      tokens = makeTokens(async);
      final st = makeSession();
      st.start({}).catchError((Object e) {
        err = e;
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.authInvalidCredentials));
      Object? commitErr;
      st.commitAndWait().catchError((Object e) {
        commitErr = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.flushMicrotasks();
      expect(commitErr, isA<SttError>().having((e) => e.code, 'code', ErrorCode.authInvalidCredentials));
    });
  });

  test('cancel closes the socket and rejects commitAndWait', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      server.onConnect = (s) => s.ready();
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      st.cancel();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.voiceCancelledByUser));
      expect(server.last.closedByClientWith, 1000);
      expect(st.state.phase, AudarPhase.cancelled);
    });
  });

  test('cancel while connecting: socket is closed once it arrives', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      tokenEndpoint.gate = Completer<void>();
      final st = makeSession();
      st.start({});
      st.cancel();
      tokenEndpoint.gate!.complete();
      async.flushMicrotasks();
      expect(server.sockets, isEmpty);
    });
  });

  test('dispose rejects a pending commit with sessionTerminated', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      server.onConnect = (s) => s.ready();
      final st = makeSession();
      st.start({});
      async.flushMicrotasks();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      st.dispose();
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.sessionTerminated));
      expect(server.last.closed, isTrue);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('non-PCM codec fails at start, not at construction', () {
    fakeAsync((async) {
      tokens = makeTokens(async);
      final st = AudarSttSession(tokens: tokens, connector: server.connect, wsBase: Uri.parse('wss://h'), codec: 'opus');
      Object? err;
      st.start({}).catchError((Object e) {
        err = e;
      });
      async.flushMicrotasks();
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.voiceInvalidFormat));
      expect(tokenEndpoint.calls, 0);
      expect(server.sockets, isEmpty);
    });
  });

  group('AudarTokenProvider', () {
    test('request shape and caching until shortly before expiry', () {
      fakeAsync((async) {
        tokens = makeTokens(async);
        String? t;
        tokens.token().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'stk_1');
        final req = tokenEndpoint.requests.single;
        expect(req.url.toString(), 'https://api.test/v1/speech/session-tokens');
        expect(req.headers['X-API-Key'], 'key-1');
        expect(jsonDecode(req.body), {'ttl': 300});

        async.elapse(const Duration(seconds: 269));
        tokens.token().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'stk_1');
        async.elapse(const Duration(seconds: 1)); // 30 s margin reached
        tokens.token().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'stk_2');
      });
    });

    test('concurrent callers share one request', () {
      fakeAsync((async) {
        tokens = makeTokens(async);
        tokenEndpoint.gate = Completer<void>();
        final got = <String>[];
        tokens.token().then(got.add);
        tokens.token().then(got.add);
        tokenEndpoint.gate!.complete();
        async.flushMicrotasks();
        expect(got, ['stk_1', 'stk_1']);
        expect(tokenEndpoint.calls, 1);
      });
    });

    test('invalidate forces a refetch', () {
      fakeAsync((async) {
        tokens = makeTokens(async);
        tokens.token();
        async.flushMicrotasks();
        tokens.invalidate();
        String? t;
        tokens.token().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'stk_2');
      });
    });

    for (final (name, status, body, code) in [
      ('401', 401, null, ErrorCode.authInvalidCredentials),
      ('500', 500, null, ErrorCode.httpStatusError),
      ('code != 0', 200, '{"code":1,"message":"x","data":null}', ErrorCode.httpStatusError),
      ('not json', 200, 'oops', ErrorCode.httpStatusError),
    ]) {
      test('error: $name', () {
        fakeAsync((async) {
          tokens = makeTokens(async);
          tokenEndpoint
            ..status = status
            ..body = body;
          Object? err;
          tokens.token().catchError((Object e) {
            err = e;
            return '';
          });
          async.flushMicrotasks();
          expect(err, isA<SttError>().having((e) => e.code, 'code', code));
        });
      });
    }

    test('bearer credential: 401 triggers onUnauthorized once, then retries', () {
      fakeAsync((async) {
        var bearer = 'jwt-old';
        var refreshes = 0;
        tokenEndpoint.rejectNext = 1;
        final p = AudarTokenProvider(
          apiBase: () => Uri.parse('https://api.test'),
          authHeaders: () async => {'Authorization': 'Bearer $bearer'},
          onUnauthorized: () async {
            refreshes++;
            bearer = 'jwt-new';
          },
          http: tokenEndpoint.request,
        );
        String? t;
        p.token().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'stk_2');
        expect(refreshes, 1);
        expect([for (final r in tokenEndpoint.requests) r.headers['Authorization']], ['Bearer jwt-old', 'Bearer jwt-new']);
      });
    });

    test('still unauthorized after the retry → authInvalidCredentials', () {
      fakeAsync((async) {
        tokenEndpoint.rejectNext = 2;
        final p = AudarTokenProvider(
          apiBase: () => Uri.parse('https://api.test'),
          authHeaders: () async => {'Authorization': 'Bearer x'},
          onUnauthorized: () async {},
          http: tokenEndpoint.request,
        );
        Object? err;
        p.token().catchError((Object e) {
          err = e;
          return '';
        });
        async.flushMicrotasks();
        expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.authInvalidCredentials));
        expect(tokenEndpoint.calls, 2);
      });
    });

    test('authHeaders failure (not signed in) propagates', () {
      fakeAsync((async) {
        final p = AudarTokenProvider(
          apiBase: () => Uri.parse('https://api.test'),
          authHeaders: () async => throw SttError(ErrorCode.authExpired, 'not signed in'),
          http: tokenEndpoint.request,
        );
        Object? err;
        p.token().catchError((Object e) {
          err = e;
          return '';
        });
        async.flushMicrotasks();
        expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.authExpired));
        expect(tokenEndpoint.calls, 0);
      });
    });

    test('changing the API base drops the cached token', () {
      fakeAsync((async) {
        var base = Uri.parse('https://a.test');
        final p = AudarTokenProvider(apiBase: () => base, authHeaders: () async => {}, http: tokenEndpoint.request);
        p.token();
        async.flushMicrotasks();
        base = Uri.parse('https://b.test');
        p.token();
        async.flushMicrotasks();
        expect([for (final r in tokenEndpoint.requests) r.url.host], ['a.test', 'b.test']);
      });
    });

    test('network failure → networkError', () {
      fakeAsync((async) {
        final p = AudarTokenProvider.apiKey(
            apiBase: Uri.parse('https://h'), apiKey: 'k', http: (_, _, _, [_]) async => throw Exception('dns'));
        Object? err;
        p.token().catchError((Object e) {
          err = e;
          return '';
        });
        async.flushMicrotasks();
        expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.networkError));
      });
    });
  });
}
