import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/audio/two_track_mixer.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/fake_audar_server.dart';

void main() {
  late FakeAudarServer server;
  late FakeTokenEndpoint tokens;
  var elapsed = 0;

  MeetingLiveTranscriber make() => MeetingLiveTranscriber(
    tokens: AudarTokenProvider.apiKey(
      apiBase: Uri.parse('https://api.example.com'),
      apiKey: 'k',
      http: tokens.request,
    ),
    connector: server.connect,
    wsBase: Uri.parse('wss://api.example.com'),
    elapsedMs: () => elapsed,
    language: 'en',
  );

  MeetingAudio pcm(int ms) {
    final silence = Uint8List(32 * ms); // 16 kHz s16le
    return MeetingAudio(mix: silence, mic: silence);
  }

  setUp(() {
    server = FakeAudarServer()..onConnect = (s) => s.ready();
    tokens = FakeTokenEndpoint();
    elapsed = 0;
  });

  test(
    'sends start after ready, streams the 16 kHz mix and time-stamps sentences',
    () {
      fakeAsync((async) {
        final live = make()..start();
        async.flushMicrotasks();
        final s = server.last;
        expect(s.url.queryParameters['language'], 'en');
        expect(s.texts.first, {'type': 'start'});
        expect(live.value.status, LiveStatus.live);

        live.addAudio(pcm(300));
        expect(
          s.audioBytes,
          300 * 32,
          reason: 'the 16 kHz mix goes out as it is',
        );

        elapsed = 4200;
        s.partial('hello', segment: 0);
        async.flushMicrotasks();
        elapsed = 6000;
        s.partial('hello every', segment: 0);
        async.flushMicrotasks();
        expect(live.value.partial, 'hello every');
        s.segment(0, 'Hello everyone.');
        async.flushMicrotasks();
        expect(live.value.partial, '');
        expect(live.value.segments.single.text, 'Hello everyone.');
        expect(
          live.value.segments.single.startMs,
          4200,
          reason: 'stamped when the sentence first appeared',
        );
        live.dispose();
      });
    },
  );

  test(
    'a dropped connection reconnects with backoff and keeps what was heard',
    () {
      fakeAsync((async) {
        final live = make()..start();
        async.flushMicrotasks();
        server.last.partial('half a sent', segment: 3);
        async.flushMicrotasks();
        server.last.closeWith(1011);
        async.flushMicrotasks();
        expect(live.value.status, LiveStatus.reconnecting);
        expect(
          live.value.segments.single.text,
          'half a sent',
          reason: 'the partial is kept on a drop',
        );
        expect(server.sockets, hasLength(1));
        async.elapse(const Duration(seconds: 1));
        expect(server.sockets, hasLength(2));
        expect(live.value.status, LiveStatus.live);
        server.last.segment(0, 'Back again.');
        async.flushMicrotasks();
        expect(live.value.segments.map((s) => s.text), [
          'half a sent',
          'Back again.',
        ]);

        // Second drop in a row waits 2 s, then 4 s.
        server.last.closeWith(1006);
        async.flushMicrotasks();
        server.connectError = Exception('offline');
        async.elapse(const Duration(seconds: 1));
        expect(
          server.sockets,
          hasLength(2),
          reason: 'attempt 1 waits 1 s and fails',
        );
        server.connectError = null;
        async.elapse(const Duration(seconds: 1));
        expect(server.sockets, hasLength(2));
        async.elapse(const Duration(seconds: 1));
        expect(server.sockets, hasLength(3));
        live.dispose();
      });
    },
  );

  test('quota and auth errors stop the live transcript for good', () {
    fakeAsync((async) {
      final live = make()..start();
      async.flushMicrotasks();
      server.last.error(402, 'insufficient balance');
      async.flushMicrotasks();
      server.last.closeWith(1008);
      async.flushMicrotasks();
      expect(live.value.status, LiveStatus.unavailable);
      expect(live.value.errorCode, ErrorCode.quotaExceeded);
      async.elapse(const Duration(minutes: 1));
      expect(server.sockets, hasLength(1));
      live.dispose();
    });
  });

  test(
    'while paused, silence keeps the session alive; stop waits for final',
    () {
      fakeAsync((async) {
        server.onText = (s, m) {
          if (m['type'] == 'stop') {
            s.segment(1, 'Last words.');
            s.finalText('Last words.');
            s.closeWith(1000);
          }
        };
        final live = make()..start();
        async.flushMicrotasks();
        final s = server.last;
        live.pause();
        live.addAudio(pcm(100));
        expect(s.audioBytes, 0, reason: 'no capture audio while paused');
        async.elapse(const Duration(seconds: 31));
        expect(s.binaries, hasLength(2));
        expect(s.binaries.first.length, 3200);
        live.resume();
        async.elapse(const Duration(seconds: 30));
        expect(s.binaries, hasLength(2));

        var done = false;
        live.stop().then((_) => done = true);
        async.flushMicrotasks();
        expect(done, isTrue);
        expect(live.value.status, LiveStatus.stopped);
        expect(live.value.segments.single.text, 'Last words.');
        async.elapse(const Duration(seconds: 5));
        expect(server.sockets, hasLength(1), reason: 'no reconnect after stop');
        live.dispose();
      });
    },
  );

  test('stop gives up waiting for final after the timeout', () {
    fakeAsync((async) {
      final live = make()..start();
      async.flushMicrotasks();
      server.last.partial('trailing', segment: 0);
      async.flushMicrotasks();
      var done = false;
      live.stop().then((_) => done = true);
      async.elapse(const Duration(seconds: 7));
      expect(done, isFalse);
      async.elapse(const Duration(seconds: 2));
      expect(done, isTrue);
      expect(live.value.segments.single.text, 'trailing');
      live.dispose();
    });
  });
}
