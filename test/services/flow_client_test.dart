import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/core/auth/auth_helpers.dart';
import 'package:speakly/core/dictation/session_rules.dart';
import 'package:speakly/core/errors/error_code.dart';
import 'package:speakly/core/protocol/flow_tlv.dart';
import 'package:speakly/services/flow/flow_client.dart';

import '../support/fake_flow_server.dart';

class RecordingListener implements FlowSessionListener {
  final events = <String>[];
  @override
  void onEnvelope(String name, Object payload) => events.add('env:$name');
  @override
  void onTransportLost(int code) => events.add('lost:$code');
  @override
  void onTransportReady() => events.add('ready');
}

const config = FlowClientConfig(
  clientId: 'cid0123',
  appVersion: '0.1.0',
  channel: 'macos',
  appId: '{APP}',
  userAgent: 'SpeaklyFlutter/0.1.0',
);

void main() {
  late FakeFlowServer server;
  FlowClient makeClient(FakeAsync async, {String? session = 'sess-1', FlowClientConfig cfg = config, int seed = 1}) =>
      FlowClient(
        config: cfg,
        connector: server.connect,
        sessionCookie: () => session,
        random: math.Random(seed),
        clock: () => DateTime.fromMillisecondsSinceEpoch(1700000000000).add(async.elapsed),
      );

  setUp(() => server = FakeFlowServer());

  test('S-1: URL and headers; refuses without a session (AuthFailed403)', () {
    fakeAsync((async) {
      final c = makeClient(async,
          cfg: const FlowClientConfig(
              clientId: 'cid0123',
              appVersion: '0.1.0',
              channel: 'macos',
              appId: '{APP}',
              userAgent: 'UA',
              distributionId: 'sp000001',
              signer: ApiSigner(accessKey: 'ak', secretKey: 'test-sk')));
      c.ensureReady();
      async.flushMicrotasks();
      final s = server.last;
      expect(s.url.path, '/api/voice-realtime/ws/flow');
      expect(s.url.queryParameters['t'], '1700000000');
      expect(s.url.queryParameters['gs-request-id'], c.connectionId);
      expect(s.headers['GS-Request-Id'], c.connectionId);
      expect(s.headers['GS-Client-Id'], 'cid0123');
      expect(s.headers['GS-Channel'], 'macos');
      expect(s.headers['GS-Distribution'], 'sp000001');
      expect(s.headers['Cookie'], 'session_id=sess-1');
      expect(s.headers['GS-Genspark-Auth'], startsWith('gs-v2-ak-'));
      expect(s.headers['GS-Genspark-Auth'], endsWith('-1700000000'));
      // No signer configured → no auth header at all.
      final plain = makeClient(async)..ensureReady();
      async.flushMicrotasks();
      expect(server.last.headers.containsKey('GS-Genspark-Auth'), isFalse);
      expect(plain.isReady, isTrue);

      Object? err;
      makeClient(async, session: null).ensureReady().catchError((Object e) {
        err = e;
      });
      async.flushMicrotasks();
      expect(err, isA<FlowError>().having((e) => e.code, 'code', ErrorCode.authFailed403));
    });
  });

  test('S-2: ready only after welcome; immediate ping; welcome timeout 12 s', () {
    fakeAsync((async) {
      server.autoWelcome = false;
      final c = makeClient(async);
      var ready = false;
      Object? err;
      c.ensureReady().then((_) {
        ready = true;
      }, onError: (Object e) {
        err = e;
      });
      async.flushMicrotasks();
      expect(ready, isFalse);
      server.last.welcome();
      async.flushMicrotasks();
      expect(ready, isTrue);
      expect(err, isNull);
      expect(c.serverProtocol, flowProtocolVersion);
      expect(server.pings(), 1);

      final c2 = makeClient(async);
      c2.ensureReady().catchError((Object e) {
        err = e;
      });
      async.elapse(const Duration(milliseconds: 11999));
      expect(err, isNull);
      async.elapse(const Duration(milliseconds: 2));
      expect(err, isA<FlowError>());
    });
  });

  test('S-3: ping every 5 s idle / 3 s busy; dead after max(3p+2000,10000) of silence', () {
    fakeAsync((async) {
      final c = makeClient(async);
      c.ensureReady();
      async.flushMicrotasks();
      expect(server.pings(), 1);
      // Server answers pongs so the link stays alive.
      server.onClientFrame = (s, f) {
        if (f.name == FlowMsg.ping) s.pushEnvelope('', FlowMsg.pong, f.body);
      };
      async.elapse(const Duration(seconds: 15));
      expect(server.pings(), 4); // t=0,5,10,15
      final l = RecordingListener();
      c.register('sid-a', l);
      async.elapse(const Duration(seconds: 9));
      expect(server.pings(), 7); // +3 at 3 s cadence
      expect(c.lastRttMs, 0);

      // Silence: stop answering. Busy timeout = max(3*3000+2000, 10000) = 11000.
      server.onClientFrame = null;
      final before = server.connections.length;
      async.elapse(const Duration(seconds: 9));
      expect(c.isReady, isTrue);
      async.elapse(const Duration(seconds: 6));
      expect(l.events, contains('lost:${ErrorCode.connectionTimeout}'));
      expect(flowConnTimeoutMs(3000), 11000);
      expect(flowConnTimeoutMs(5000), 17000);
      // Reconnect attempt 1 after a fixed 1000 ms, then ready again.
      async.elapse(const Duration(milliseconds: 1001));
      expect(server.connections.length, before + 1);
      expect(l.events.last, 'ready');
    });
  });

  test('S-4: reconnect delays 1000×3 then full-jitter capped at 30 s', () {
    expect([1, 2, 3].map(reconnectCeilingMs), [1000, 1000, 1000]);
    expect([4, 5, 6, 7, 8, 9].map(reconnectCeilingMs), [2000, 4000, 8000, 16000, 30000, 30000]);
    final r = math.Random(7);
    for (var n = 4; n < 12; n++) {
      for (var i = 0; i < 50; i++) {
        expect(reconnectDelayMs(n, r), inInclusiveRange(0, reconnectCeilingMs(n)));
      }
    }
    fakeAsync((async) {
      server.refuse = true;
      final c = makeClient(async);
      c.register('sid', RecordingListener());
      c.ensureReady().ignore();
      async.flushMicrotasks();
      expect(c.reconnectAttempt, 1);
      async.elapse(const Duration(milliseconds: 1000));
      async.elapse(const Duration(milliseconds: 1000));
      expect(c.reconnectAttempt, 3);
      server.refuse = false;
      async.elapse(const Duration(seconds: 31));
      expect(c.isReady, isTrue);
      expect(c.reconnectAttempt, 0);
    });
  });

  test('S-5: text frame drops the socket; unknown sid and audio are ignored', () {
    fakeAsync((async) {
      final c = makeClient(async);
      final l = RecordingListener();
      c.register('known', l);
      c.ensureReady();
      async.flushMicrotasks();
      server.last.pushEnvelope('other', FlowMsg.forward, {'type': 'x'});
      server.last.pushRaw(buildFlowAudioTlv('known', [1, 2, 3]));
      server.last.pushEnvelope('known', FlowMsg.forward, {'type': 'y'});
      async.flushMicrotasks();
      expect(l.events, ['ready', 'env:forward']);
      server.last.pushRaw('{"text":"frame"}');
      async.flushMicrotasks();
      expect(l.events.last, 'lost:${ErrorCode.webSocketError}');
      expect(server.connections.first.closed, isTrue);
    });
  });

  test('connection-level error tears down every session', () {
    fakeAsync((async) {
      final c = makeClient(async);
      final a = RecordingListener(), b = RecordingListener();
      c
        ..register('a', a)
        ..register('b', b);
      c.ensureReady();
      async.flushMicrotasks();
      server.last.pushEnvelope('', FlowMsg.error, {'msg': 'bye', 'error_code': 103});
      async.flushMicrotasks();
      expect(a.events.last, 'lost:103');
      expect(b.events.last, 'lost:103');
    });
  });
}
