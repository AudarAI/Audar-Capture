import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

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
        parseAudarMessage(
          '{"type":"ready","session_id":"as_9","language":"zh"}',
        ),
        isA<AudarReady>()
            .having((e) => e.sessionId, 'sessionId', 'as_9')
            .having((e) => e.language, 'language', 'zh'),
      );
      expect(
        parseAudarMessage(
          '{"type":"partial","text":"今天","segment":2,"language":"zh"}',
        ),
        isA<AudarPartial>()
            .having((e) => e.text, 'text', '今天')
            .having((e) => e.segment, 'segment', 2),
      );
      expect(
        parseAudarMessage(
          '{"type":"segment","segment_index":3,"text":"hi","audio_duration":1.2,"reason":"silence"}',
        ),
        isA<AudarSegment>()
            .having((e) => e.index, 'index', 3)
            .having((e) => e.text, 'text', 'hi'),
      );
      expect(
        parseAudarMessage(
          '{"type":"final","text":"a b","language":"en","duration":2.5}',
        ),
        isA<AudarFinal>()
            .having((e) => e.text, 'text', 'a b')
            .having((e) => e.language, 'language', 'en')
            .having((e) => e.duration, 'duration', 2.5),
      );
      expect(
        parseAudarMessage('{"type":"error","code":1008,"message":"bad token"}'),
        isA<AudarServerError>().having((e) => e.code, 'code', 1008),
      );
    });

    test('lenient fields', () {
      expect(
        parseAudarMessage('{"type":"segment","text":"x"}'),
        isA<AudarSegment>().having((e) => e.index, 'index', isNull),
      );
      expect(
        parseAudarMessage('{"type":"partial"}'),
        isA<AudarPartial>().having((e) => e.text, 'text', ''),
      );
      expect(
        parseAudarMessage('{"type":"error","code":"402"}'),
        isA<AudarServerError>()
            .having((e) => e.code, 'code', 402)
            .having((e) => e.message, 'message', ''),
      );
    });

    test('ignored, unknown and malformed frames', () {
      for (final t in [
        'polished',
        'polish_error',
        'polished_delta',
        'refined',
        'speaker_turn',
        'whatever',
      ]) {
        expect(
          parseAudarMessage('{"type":"$t","text":"x"}'),
          isA<AudarIgnored>().having((e) => e.type, 'type', t),
        );
      }
      for (final bad in [
        'not json',
        '[1,2]',
        '{"no":"type"}',
        '{"type":5}',
        '',
      ]) {
        expect(
          parseAudarMessage(bad),
          isA<AudarIgnored>().having((e) => e.type, 'type', 'malformed'),
        );
      }
    });
  });

  group('ws url', () {
    test('path and query', () {
      final u = buildAudarWsUrl(
        Uri.parse('wss://api.staging.audarai.com/'),
        token: 'stk_1',
        language: 'zh',
        hotwords: ['Audar', 'Dictation'],
      );
      expect(u.path, '/v1/speech/audio/transcriptions/ws');
      expect(u.queryParameters, {
        'token': 'stk_1',
        'language': 'zh',
        'context': 'Audar Dictation',
      });
      expect(
        buildAudarWsUrl(Uri.parse('wss://h'), token: 't').queryParameters,
        {'token': 't'},
      );
    });
  });

  group('reduceAudar', () {
    const start = AudarSessionState();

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
      expect(r.actions, [
        const SendStart(),
        const FlushBufferedAudio(),
        const SendStop(),
      ]);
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

    test('final completes with joined segments and closes', () {
      final s = run(start, [
        msg(const AudarReady()),
        msg(const AudarSegment('Hello there.', index: 0)),
        msg(const AudarSegment('How are you?')), // no index → appended
        const CommitRequested(),
        msg(const AudarFinal('ignored', language: 'en')),
      ]);
      expect(s.state.phase, AudarPhase.done);
      expect(s.actions, [
        const Complete(
          'Hello there. How are you?',
          asr: 'Hello there. How are you?',
          language: 'en',
        ),
        const CloseSocket(),
      ]);
    });

    test('final.text is used only when no segment arrived', () {
      final s = run(start, [
        msg(const AudarReady()),
        const CommitRequested(),
        msg(const AudarFinal('  hi  ')),
      ]);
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

    test('empty final completes with nothing', () {
      final s = run(start, [
        msg(const AudarReady()),
        const CommitRequested(),
        msg(const AudarFinal('')),
      ]);
      expect(s.state.phase, AudarPhase.done);
      expect(s.actions.first, const Complete('', asr: ''));
    });

    test('server error codes before final', () {
      final ready = run(start, [msg(const AudarReady())]).state;
      expect(
        reduceAudar(
          ready,
          msg(const AudarServerError(code: 1008, message: 'bad')),
        ).actions,
        [
          const Fail(ErrorCode.authInvalidCredentials, 'bad'),
          const CloseSocket(),
        ],
      );
      expect(
        reduceAudar(
          ready,
          msg(const AudarServerError(code: 402)),
        ).actions.first,
        const Fail(ErrorCode.quotaExceeded),
      );
      expect(
        reduceAudar(
          ready,
          msg(const AudarServerError(code: 1011)),
        ).actions.first,
        const Fail(ErrorCode.voiceRecognitionFailed),
      );
    });

    test('error frame wins over the close that follows', () {
      final s = run(start, [
        msg(const AudarServerError(code: 402)),
        const SocketClosed(1008),
      ]);
      expect(s.state.phase, AudarPhase.failed);
      expect(s.actions, isEmpty);
    });

    test('close before final fails by close code', () {
      final s = reduceAudar(start, const SocketClosed(1008));
      expect(s.state.phase, AudarPhase.failed);
      expect((s.actions.first as Fail).code, ErrorCode.authInvalidCredentials);
      final stopping = run(start, [
        msg(const AudarReady()),
        const CommitRequested(),
        const SocketClosed(1000),
      ]);
      expect(
        (stopping.actions.first as Fail).code,
        ErrorCode.voiceRecognitionFailed,
      );
    });

    test('finish timeout', () {
      final s = run(start, [
        msg(const AudarReady()),
        const CommitRequested(),
        const TimerFired(AudarTimer.finish),
      ]);
      expect((s.actions.first as Fail).code, ErrorCode.connectionTimeout);
    });

    test('cancel', () {
      final s = reduceAudar(start, const CancelRequested());
      expect(s.state.phase, AudarPhase.cancelled);
      expect(s.actions, [
        const Fail(ErrorCode.voiceCancelledByUser),
        const CloseSocket(),
      ]);
    });

    test('terminal states ignore everything', () {
      const done = AudarSessionState(phase: AudarPhase.done);
      for (final sig in <AudarSignal>[
        msg(const AudarReady()),
        msg(const AudarFinal('x')),
        const SocketClosed(1011),
        const CancelRequested(),
        const LocalFailure(1),
      ]) {
        expect(reduceAudar(done, sig).actions, isEmpty);
      }
    });
  });
}
