import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/core/dictation/session_rules.dart';
import 'package:speakly/core/errors/error_code.dart';
import 'package:speakly/services/flow/flow_client.dart';
import 'package:speakly/services/stt/stt_session.dart';

import '../support/fake_flow_server.dart';

void main() {
  late FakeFlowServer server;
  late FlowClient client;

  FlowClient makeClient(FakeAsync async) => FlowClient(
        config: const FlowClientConfig(clientId: 'c', appVersion: '0', channel: 'macos', appId: 'a', userAgent: 'u'),
        connector: server.connect,
        sessionCookie: () => 'sess',
        random: math.Random(3),
        clock: () => DateTime.fromMillisecondsSinceEpoch(0).add(async.elapsed),
      );

  setUp(() => server = FakeFlowServer());

  test('S-11: audio_format for opus vs pcm', () {
    expect(audioFormat('opus'), {
      'encoding': 'opus',
      'sample_rate': 24000,
      'channels': 1,
      'frame_duration_ms': 60,
      'opus_frame_duration_ms': 60,
      'opus_pre_skip_48k': 312,
    });
    expect(audioFormat('pcm'), {'encoding': 'pcm', 'sample_rate': 24000, 'channels': 1, 'frame_duration_ms': 60});
  });

  test('S-6/S-7/S-8: init → start → audio → commit → finish; inserts concatenated', () {
    fakeAsync((async) {
      client = makeClient(async);
      server.onClientFrame = (s, f) {
        if (f.forwardType != 'commit') return;
        s.pushForward(f.sid, 'transcription_delta', {'text': 'hel'});
        s.pushForward(f.sid, 'transcription_delta', {'text': 'hello wor'});
        s.pushForward(f.sid, 'transcription_complete', {'text': 'hello world', 'language': 'en'});
        s.pushForward(f.sid, 'computer', {
          'actions': [
            {'type': 'insert', 'value': 'Hello, '},
            {'type': 'click', 'value': 'x'},
            {'type': 'insert', 'value': null},
            {'type': 'insert', 'value': 'world.'},
          ],
        });
        s.pushForward(f.sid, 'finish', {'has_voice': false});
      };
      final st = SttSession(client: client, sessionId: 'sid-1', codec: 'opus');
      final partials = <String>[];
      st.partials.listen(partials.add);
      final states = <RecognitionState>[];
      st.states.listen(states.add);
      st.sendAudio([1]); // buffered before start
      st.start({'mode': 'dictation'});
      async.flushMicrotasks();
      st.sendAudio([2]);
      st.sendAudio([3]);
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      async.flushMicrotasks();

      expect(server.sequence('sid-1'),
          ['init', 'forward:start', 'audio', 'audio', 'audio', 'forward:commit']);
      final init = server.forSid('sid-1').first.body;
      expect(init['target'], 'stt');
      expect(init['audio_source'], 'live');
      final start = server.forSid('sid-1')[1].body['context'] as Map;
      expect(start['mode'], 'dictation');
      expect((start['audio_format'] as Map)['encoding'], 'opus');
      expect(partials, ['hel', 'hello wor']);
      expect(r!.text, 'Hello, world.');
      expect(r!.asr, 'hello world');
      expect(r!.hasVoice, isTrue); // any computer action implies voice
      expect(states, containsAllInOrder([
        RecognitionState.preparing,
        RecognitionState.connecting,
        RecognitionState.ready,
        RecognitionState.recognizing,
        RecognitionState.completed,
      ]));
      st.dispose();
      async.flushMicrotasks();
      expect(server.sequence('sid-1').last, 'forward:close');
      expect(server.forSid('sid-1').last.body['reason'], 'release');
    });
  });

  test('S-8: finish without insert actions gives null text', () {
    expect(finalInsertedText([]), isNull);
    expect(finalInsertedText([{'type': 'noop'}]), isNull);
    expect(finalInsertedText([{'type': 'insert', 'value': ''}]), '');
    fakeAsync((async) {
      client = makeClient(async);
      scriptRecognizer(server, insert: false);
      final st = SttSession(client: client, sessionId: 's', codec: 'pcm');
      st.start({});
      async.flushMicrotasks();
      RecognitionResult? r;
      st.commitAndWait().then((v) => r = v);
      async.flushMicrotasks();
      expect(r!.text, isNull);
      expect(r!.hasVoice, isFalse);
    });
  });

  test('S-7: server error 7001 → quota flag, ERROR then CANCELLED, later computer ignored', () {
    fakeAsync((async) {
      client = makeClient(async);
      server.onClientFrame = (s, f) {
        if (f.forwardType == 'commit') {
          s.pushForward(f.sid, 'error', {'code': '7001', 'msg': 'quota'});
          s.pushForward(f.sid, 'computer', {
            'actions': [
              {'type': 'insert', 'value': 'late'},
            ],
          });
        }
      };
      final st = SttSession(client: client, sessionId: 'q', codec: 'opus');
      final states = <RecognitionState>[];
      st.states.listen(states.add);
      st.start({});
      async.flushMicrotasks();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.flushMicrotasks();
      expect(st.quotaExceeded, isTrue);
      expect(err, isA<SttError>().having((e) => e.code, 'code', ErrorCode.quotaExceeded));
      expect(states.sublist(states.length - 2), [RecognitionState.error, RecognitionState.cancelled]);
    });
  });

  test('S-9: finish idle timeout 30 s, reset by partials; absolute cap 120 s', () {
    fakeAsync((async) {
      client = makeClient(async);
      final st = SttSession(client: client, sessionId: 'idle', codec: 'opus');
      st.start({});
      async.flushMicrotasks();
      Object? err;
      st.commitAndWait().catchError((Object e) {
        err = e;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      async.elapse(const Duration(seconds: 29));
      expect(err, isNull);
      async.elapse(const Duration(seconds: 2));
      expect(err, isA<SttError>());

      // Keep-alive partials every 20 s: only the 120 s cap fires.
      final st2 = SttSession(client: client, sessionId: 'cap', codec: 'opus');
      st2.start({});
      async.flushMicrotasks();
      Object? err2;
      final t0 = async.elapsed;
      Duration? failedAt;
      st2.commitAndWait().catchError((Object e) {
        err2 = e;
        failedAt = async.elapsed - t0;
        return const RecognitionResult(text: null, asr: null, hasVoice: false);
      });
      for (var i = 0; i < 7 && err2 == null; i++) {
        async.elapse(const Duration(seconds: 20));
        server.last.pushForward('cap', 'transcription_delta', {'text': 'x$i'});
        async.flushMicrotasks();
      }
      expect(failedAt, const Duration(seconds: 120));
    });
  });

  test('reconnect replays init/start and buffered audio, then commit', () {
    fakeAsync((async) {
      client = makeClient(async);
      final st = SttSession(client: client, sessionId: 'rc', codec: 'opus');
      st.start({});
      async.flushMicrotasks();
      st.sendAudio([1]);
      st.sendAudio([2]);
      server.last.drop();
      async.flushMicrotasks();
      expect(st.state, RecognitionState.reconnecting);
      st.commitAndWait().ignore();
      async.elapse(const Duration(milliseconds: 1001));
      expect(server.connections.length, 2);
      final second = server.received.where((f) => f.sid == 'rc').toList().sublist(4);
      expect(second.map((f) => f.isAudio ? 'audio' : (f.forwardType ?? f.name)).toList(),
          ['init', 'start', 'audio', 'audio', 'commit']);
    });
  });

  test('replay buffer keeps the last 45 s (750 × 60 ms frames)', () {
    expect(SttSession.maxReplayFrames, 750);
  });

  test('cancel sends cancel then close after 100 ms', () {
    fakeAsync((async) {
      client = makeClient(async);
      final st = SttSession(client: client, sessionId: 'cx', codec: 'opus');
      st.start({});
      async.flushMicrotasks();
      st.cancel();
      async.flushMicrotasks();
      expect(server.sequence('cx').last, 'forward:cancel');
      async.elapse(const Duration(milliseconds: 100));
      expect(server.sequence('cx').last, 'forward:close');
      expect(st.state, RecognitionState.cancelled);
    });
  });
}
