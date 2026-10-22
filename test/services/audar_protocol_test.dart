import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/core/errors/error_code.dart';
import 'package:speakly/services/stt/audar_stt_session.dart';

AudarStep run(AudarSessionState s, List<AudarSignal> signals) {
  AudarStep step = (state: s, actions: const []);
  for (final sig in signals) {
    step = reduceAudar(step.state, sig);
  }
  return step;
}

ServerMessage msg(AudarEvent e) => ServerMessage(e);

void main() {
  group('parseAudarMessage', () {
    test('every frame type', () {
      expect(
          parseAudarMessage('{"type":"ready","session_id":"as_9","language":"zh"}'),
          isA<AudarReady>()
              .having((e) => e.sessionId, 'sessionId', 'as_9')
              .having((e) => e.language, 'language', 'zh'));
      expect(
          parseAudarMessage('{"type":"partial","text":"今天","segment":2,"language":"zh"}'),
          isA<AudarPartial>().having((e) => e.text, 'text', '今天').having((e) => e.segment, 'segment', 2));
      expect(
          parseAudarMessage('{"type":"segment","segment_index":3,"text":"hi","audio_duration":1.2,"reason":"silence"}'),
          isA<AudarSegment>().having((e) => e.index, 'index', 3).having((e) => e.text, 'text', 'hi'));
      expect(
          parseAudarMessage('{"type":"final","text":"a b","language":"en","duration":2.5}'),
          isA<AudarFinal>()
              .having((e) => e.text, 'text', 'a b')
              .having((e) => e.language, 'language', 'en')
              .having((e) => e.duration, 'duration', 2.5));
      expect(
          parseAudarMessage('{"type":"polished","text":"A, b.","model":"audar-polish-1","latency_ms":640}'),
          isA<AudarPolished>()
              .having((e) => e.text, 'text', 'A, b.')
              .having((e) => e.model, 'model', 'audar-polish-1')
              .having((e) => e.latencyMs, 'latencyMs', 640));
      expect(
          parseAudarMessage('{"type":"polish_error","code":503,"message":"LLM unavailable"}'),
          isA<AudarPolishError>()
              .having((e) => e.code, 'code', 503)
              .having((e) => e.message, 'message', 'LLM unavailable'));
      expect(parseAudarMessage('{"type":"error","code":1008,"message":"bad token"}'),
          isA<AudarServerError>().having((e) => e.code, 'code', 1008));
    });

    test('lenient fields', () {
      expect(parseAudarMessage('{"type":"segment","text":"x"}'),
          isA<AudarSegment>().having((e) => e.index, 'index', isNull));
      expect(parseAudarMessage('{"type":"partial"}'), isA<AudarPartial>().having((e) => e.text, 'text', ''));
      expect(parseAudarMessage('{"type":"error","code":"402"}'),
          isA<AudarServerError>().having((e) => e.code, 'code', 402).having((e) => e.message, 'message', ''));
      expect(parseAudarMessage('{"type":"polished","text":"x","latency_ms":12.7}'),
          isA<AudarPolished>().having((e) => e.latencyMs, 'latencyMs', 12));
    });

    test('ignored, unknown and malformed frames', () {
      for (final t in ['polished_delta', 'refined', 'speaker_turn', 'whatever']) {
        expect(parseAudarMessage('{"type":"$t","text":"x"}'), isA<AudarIgnored>().having((e) => e.type, 'type', t));
      }
      for (final bad in ['not json', '[1,2]', '{"no":"type"}', '{"type":5}', '']) {
        expect(parseAudarMessage(bad), isA<AudarIgnored>().having((e) => e.type, 'type', 'malformed'));
      }
    });
  });

  group('start frame', () {
    test('no polish field unless enabled', () {
      expect(buildAudarStartFrame(null), {'type': 'start'});
      expect(buildAudarStartFrame(const AudarPolishConfig(enabled: false)), {'type': 'start'});
    });

    test('only known fields, clamped', () {
      final frame = buildAudarStartFrame(AudarPolishConfig(
        enabled: true,
        mode: 'dictation',
        language: 'zh',
        appName: 'Slack',
        appBundleId: 'com.tinyspeck.slackmacgap',
        cursorBefore: '${'a' * 10}${'b' * 2048}',
        cursorAfter: '${'c' * 2048}${'d' * 10}',
        dictionary: List.generate(250, (i) => 'w$i'),
        instruction: 'x' * 2500,
      ));
      final p = frame['polish'] as Map;
      expect(p['enabled'], true);
      expect(p['mode'], 'dictation');
      expect(p['language'], 'zh');
      expect(p['app'], {'name': 'Slack', 'bundle_id': 'com.tinyspeck.slackmacgap'});
      expect((p['cursor'] as Map)['before_text'], 'b' * 2048); // keeps the text next to the cursor
      expect((p['cursor'] as Map)['after_text'], 'c' * 2048);
      expect((p['cursor'] as Map).containsKey('selected_text'), isFalse);
      expect((p['dictionary'] as List).length, 200);
      expect((p['instruction'] as String).length, 2000);
    });

    test('fromContext', () {
      final c = AudarPolishConfig.fromContext(
          {'formatLevel': 1, 'mode': 'hands-free-no-wake', 'dictionary': ['Audar', 3, 'Speakly'], 'app': {'version': '1'}},
          language: 'zh-TW');
      expect(c.toJson(), {
        'enabled': true,
        'mode': 'hands-free',
        'language': 'zh-TW',
        'dictionary': ['Audar', 'Speakly'],
      });
      expect(AudarPolishConfig.fromContext({'formatLevel': 0, 'mode': 'dictation'}).enabled, isFalse);
      expect(AudarPolishConfig.fromContext({'formatLevel': 1, 'mode': 'screen-query'}).mode, isNull);
    });

    test('ws url', () {
      final u = buildAudarWsUrl(Uri.parse('wss://api.staging.audarai.com/'),
          token: 'stk_1', language: 'zh', hotwords: ['Audar', 'Speakly']);
      expect(u.path, '/v1/speech/audio/transcriptions/ws');
      expect(u.queryParameters, {'token': 'stk_1', 'language': 'zh', 'context': 'Audar Speakly'});
      expect(buildAudarWsUrl(Uri.parse('wss://h'), token: 't').queryParameters, {'token': 't'});
    });
  });

  group('reduceAudar', () {
    const start = AudarSessionState();
    const polishOn = AudarSessionState(polishEnabled: true);

    test('ready → start + flush', () {
      final s = run(start, [msg(const AudarReady(language: 'zh'))]);
      expect(s.state.phase, AudarPhase.streaming);
      expect(s.state.language, 'zh');
      expect(s.actions, [const SendStart(), const FlushBufferedAudio()]);
    });

    test('commit before ready: stop goes out right after start', () {
      final c = run(start, [const CommitRequested()]);
      expect(c.state.commitPending, isTrue);
      expect(c.actions, [const ArmTimer(AudarTimer.finish)]);
      final r = reduceAudar(c.state, msg(const AudarReady()));
      expect(r.state.phase, AudarPhase.stopping);
      expect(r.actions, [const SendStart(), const FlushBufferedAudio(), const SendStop()]);
    });

    test('commit while streaming', () {
      final s = run(start, [msg(const AudarReady()), const CommitRequested()]);
      expect(s.state.phase, AudarPhase.stopping);
      expect(s.actions, [const SendStop(), const ArmTimer(AudarTimer.finish)]);
      expect(reduceAudar(s.state, const CommitRequested()).actions, isEmpty);
    });

    test('partials show finished segments plus the current sentence', () {
      final s0 = run(start, [msg(const AudarReady())]).state;
      var s = reduceAudar(s0, msg(const AudarPartial('今天')));
      expect(s.actions, [const EmitPartial('今天')]);
      s = reduceAudar(s.state, msg(const AudarSegment('今天天气不错。', index: 0)));
      expect(s.actions, [const EmitPartial('今天天气不错。')]);
      s = reduceAudar(s.state, msg(const AudarPartial('我们', segment: 1)));
      expect(s.actions, [const EmitPartial('今天天气不错。我们')]);
    });

    test('final without polish completes with joined segments and closes', () {
      final s = run(start, [
        msg(const AudarReady()),
        msg(const AudarSegment('Hello there.', index: 0)),
        msg(const AudarSegment('How are you?')), // no index → appended
        const CommitRequested(),
        msg(const AudarFinal('ignored', language: 'en')),
      ]);
      expect(s.state.phase, AudarPhase.done);
      expect(s.actions, [
        const Complete('Hello there. How are you?', asr: 'Hello there. How are you?', language: 'en'),
        const CloseSocket(),
      ]);
    });

    test('final.text is used only when no segment arrived', () {
      final s = run(start, [msg(const AudarReady()), const CommitRequested(), msg(const AudarFinal('  hi  '))]);
      expect(s.actions.first, const Complete('hi', asr: 'hi'));
    });

    test('repeated segment index replaces', () {
      final s = run(start, [
        msg(const AudarReady()),
        msg(const AudarSegment('a', index: 0)),
        msg(const AudarSegment('b', index: 0)),
      ]);
      expect(s.state.orderedSegments, ['b']);
    });

    group('polish', () {
      final afterFinal = run(polishOn, [
        msg(const AudarReady()),
        msg(const AudarSegment('今天天气不错', index: 0)),
        const CommitRequested(),
        msg(const AudarFinal('今天 天气不错')),
      ]);

      test('final → wait for polished', () {
        expect(afterFinal.state.phase, AudarPhase.awaitingPolish);
        expect(afterFinal.state.rawText, '今天天气不错');
        expect(afterFinal.actions, [const CancelTimer(AudarTimer.finish), const ArmTimer(AudarTimer.polish)]);
      });

      test('polished replaces the original', () {
        final s = reduceAudar(afterFinal.state, msg(const AudarPolished('今天天气不错。')));
        expect(s.state.phase, AudarPhase.done);
        expect(s.actions, [const Complete('今天天气不错。', asr: '今天天气不错'), const CloseSocket()]);
      });

      test('polish_error, late error, close, timeout, empty polished → original', () {
        for (final sig in <AudarSignal>[
          msg(const AudarPolishError(code: 503)),
          msg(const AudarServerError(code: 1011)),
          const SocketClosed(1000),
          const TimerFired(AudarTimer.polish),
          msg(const AudarPolished('  ')),
        ]) {
          final s = reduceAudar(afterFinal.state, sig);
          expect(s.state.phase, AudarPhase.done, reason: '$sig');
          expect(s.actions.first, const Complete('今天天气不错', asr: '今天天气不错'), reason: '$sig');
        }
      });

      test('late partials/segments, finish timer and polished_delta are ignored', () {
        for (final sig in <AudarSignal>[
          msg(const AudarPartial('x')),
          msg(const AudarSegment('x')),
          msg(const AudarFinal('x')),
          msg(const AudarIgnored('polished_delta')),
          const TimerFired(AudarTimer.finish),
        ]) {
          expect(reduceAudar(afterFinal.state, sig).actions, isEmpty, reason: '$sig');
        }
      });

      test('empty final skips polish', () {
        final s = run(polishOn, [msg(const AudarReady()), const CommitRequested(), msg(const AudarFinal(''))]);
        expect(s.state.phase, AudarPhase.done);
        expect(s.actions.first, const Complete('', asr: ''));
      });
    });

    test('server error codes before final', () {
      final ready = run(start, [msg(const AudarReady())]).state;
      expect(reduceAudar(ready, msg(const AudarServerError(code: 1008, message: 'bad'))).actions,
          [const Fail(ErrorCode.authInvalidCredentials, 'bad'), const CloseSocket()]);
      expect(reduceAudar(ready, msg(const AudarServerError(code: 402))).actions.first,
          const Fail(ErrorCode.quotaExceeded));
      expect(reduceAudar(ready, msg(const AudarServerError(code: 1011))).actions.first,
          const Fail(ErrorCode.voiceRecognitionFailed));
    });

    test('error frame wins over the close that follows', () {
      final s = run(start, [msg(const AudarServerError(code: 402)), const SocketClosed(1008)]);
      expect(s.state.phase, AudarPhase.failed);
      expect(s.actions, isEmpty);
    });

    test('close before final fails by close code', () {
      final s = reduceAudar(start, const SocketClosed(1008));
      expect(s.state.phase, AudarPhase.failed);
      expect((s.actions.first as Fail).code, ErrorCode.authInvalidCredentials);
      final stopping = run(start, [msg(const AudarReady()), const CommitRequested(), const SocketClosed(1000)]);
      expect((stopping.actions.first as Fail).code, ErrorCode.voiceRecognitionFailed);
    });

    test('finish timeout', () {
      final s = run(start, [msg(const AudarReady()), const CommitRequested(), const TimerFired(AudarTimer.finish)]);
      expect((s.actions.first as Fail).code, ErrorCode.connectionTimeout);
    });

    test('cancel', () {
      final s = reduceAudar(start, const CancelRequested());
      expect(s.state.phase, AudarPhase.cancelled);
      expect(s.actions, [const Fail(ErrorCode.voiceCancelledByUser), const CloseSocket()]);
    });

    test('terminal states ignore everything', () {
      const done = AudarSessionState(phase: AudarPhase.done);
      for (final sig in <AudarSignal>[
        msg(const AudarReady()),
        msg(const AudarPolished('x')),
        const SocketClosed(1011),
        const CancelRequested(),
        const LocalFailure(1),
      ]) {
        expect(reduceAudar(done, sig).actions, isEmpty);
      }
    });
  });
}
