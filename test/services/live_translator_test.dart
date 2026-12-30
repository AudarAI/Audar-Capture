import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/services/live_translate/live_translator.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

import '../support/fake_audar_server.dart';

/// Server frames of `/v1/speech/audio/translations/ws`, as the Audar
/// translation service sends them.
extension on FakeAudarSocket {
  void sttPartial(String text, {int segment = 0}) => push({
    'type': 'stt_partial',
    'text': text,
    'language': 'zh',
    'segment': segment,
  });
  void sttSegment(int index, String text) => push({
    'type': 'stt_segment',
    'text': text,
    'language': 'zh',
    'segment_index': index,
  });
  void translated(int index, String text) => push({
    'type': 'translation_complete',
    'text': text,
    'source_lang': 'zh',
    'target_lang': url.queryParameters['target_lang'],
    'segment_index': index,
  });
  void segmentDone(int index, String source, String translated) => push({
    'type': 'segment_complete',
    'segment_index': index,
    'source_text': source,
    'translated_text': translated,
  });
  void pipelineComplete() =>
      push({'type': 'pipeline_complete', 'duration': 12.3});
}

void main() {
  late FakeAudarServer server;
  late FakeTokenEndpoint tokens;
  var elapsed = 0;

  LiveTranslator make({String target = 'en-US'}) => LiveTranslator(
    tokens: AudarTokenProvider.apiKey(
      apiBase: Uri.parse('https://api.example.com'),
      apiKey: 'k',
      http: tokens.request,
    ),
    connector: server.connect,
    wsBase: Uri.parse('wss://api.example.com'),
    elapsedMs: () => elapsed,
    targetLanguage: target,
  );

  Uint8List pcm(int ms) => Uint8List(48 * ms); // 24 kHz s16le silence

  setUp(() {
    server = FakeAudarServer()..onConnect = (s) => s.ready();
    tokens = FakeTokenEndpoint();
    elapsed = 0;
  });

  group('parseLtMessage', () {
    test('maps both endpoints onto one event set', () {
      expect(
        parseLtMessage('{"type":"stt_partial","text":"a","segment":2}'),
        isA<LtPartial>().having((e) => e.segment, 'segment', 2),
      );
      expect(
        parseLtMessage('{"type":"partial","text":"a","segment":2}'),
        isA<LtPartial>(),
      );
      expect(
        parseLtMessage('{"type":"stt_segment","text":"a","segment_index":1}'),
        isA<LtSegment>().having((e) => e.index, 'index', 1),
      );
      expect(
        parseLtMessage(
          '{"type":"translation_complete","text":"b","segment_index":1}',
        ),
        isA<LtTranslated>().having((e) => e.text, 'text', 'b'),
      );
      expect(parseLtMessage('{"type":"pipeline_complete"}'), isA<LtComplete>());
      expect(parseLtMessage('{"type":"final","text":""}'), isA<LtComplete>());
      expect(
        parseLtMessage(
          '{"type":"error","stage":"translation","message":"x","segment_index":3}',
        ),
        isA<LtError>()
            .having((e) => e.stage, 'stage', 'translation')
            .having((e) => e.index, 'index', 3),
      );
      expect(
        parseLtMessage('{"type":"tts_chunk","audio":""}'),
        isA<LtIgnored>(),
      );
      expect(parseLtMessage('not json'), isA<LtIgnored>());
    });

    test('the gateway rejection without a type is an error', () {
      expect(
        parseLtMessage(
          '{"code":1008,"message":"WebSocket requires a session token (stk_)"}',
        ),
        isA<LtError>()
            .having((e) => e.code, 'code', 1008)
            .having((e) => e.stage, 'stage', isNull),
      );
    });

    test('the URL asks for the target and no speech synthesis', () {
      final u = buildAudarTranslationWsUrl(
        Uri.parse('wss://h/base/'),
        token: 'stk_1',
        targetLanguage: 'ja-JP',
        sourceLanguage: 'zh',
      );
      expect(u.path, '/base/v1/speech/audio/translations/ws');
      expect(u.queryParameters, {
        'token': 'stk_1',
        'target_lang': 'ja-JP',
        'source_lang': 'zh',
        'tts_enabled': 'false',
      });
    });
  });

  test(
    'streams audio after ready and pairs each sentence with its translation',
    () {
      fakeAsync((async) {
        final t = make()..start();
        async.flushMicrotasks();
        final s = server.last;
        expect(s.url.path, '/v1/speech/audio/translations/ws');
        expect(s.url.queryParameters['target_lang'], 'en-US');
        expect(
          s.texts,
          isEmpty,
          reason: 'the translation endpoint needs no start frame',
        );
        expect(t.value.status, LiveStatus.live);

        t.addAudio(pcm(300));
        expect(s.audioBytes, 300 * 32);

        elapsed = 1200;
        s.sttPartial('你好');
        async.flushMicrotasks();
        expect(t.value.partial, '你好');
        elapsed = 2500;
        s.sttSegment(0, '你好，大家。');
        async.flushMicrotasks();
        expect(t.value.partial, '');
        final row = t.value.rows.single;
        expect((row.text, row.pending, row.startMs), ('你好，大家。', true, 1200));
        expect(t.value.translating, isTrue);

        s.translated(0, 'Hello, everyone.');
        async.flushMicrotasks();
        expect(t.value.rows.single.translation, 'Hello, everyone.');
        expect(t.value.rows.single.pending, isFalse);

        // A failed translation leaves the original alone.
        s.sttSegment(1, '第二句。');
        s.push({
          'type': 'error',
          'stage': 'translation',
          'message': 'LLM down',
          'segment_index': 1,
        });
        async.flushMicrotasks();
        expect(t.value.rows.last.pending, isFalse);
        expect(t.value.rows.last.translation, isNull);
        expect(
          t.value.status,
          LiveStatus.live,
          reason: 'one sentence failing does not end the session',
        );
        t.dispose();
      });
    },
  );

  test('segment_complete settles a sentence whose translation never came', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      server.last.sttSegment(0, 'Hola.');
      server.last.segmentDone(0, 'Hola.', 'Hello.');
      async.flushMicrotasks();
      expect(t.value.rows.single.translation, 'Hello.');
      t.dispose();
    });
  });

  test(
    'translation off uses the transcription endpoint with its start frame',
    () {
      fakeAsync((async) {
        final t = make(target: '')..start();
        async.flushMicrotasks();
        final s = server.last;
        expect(s.url.path, '/v1/speech/audio/transcriptions/ws');
        expect(s.texts.single, {'type': 'start'});
        s.segment(0, 'Just the transcript.');
        async.flushMicrotasks();
        expect(t.value.rows.single.pending, isFalse);
        t.dispose();
      });
    },
  );

  test('switching language reconnects; the old connection still delivers its translations', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      final first = server.last;
      first.sttSegment(0, '第一句。');
      async.flushMicrotasks();

      t.setTargetLanguage('ja-JP');
      async.flushMicrotasks();
      expect(server.sockets, hasLength(2));
      final second = server.last;
      expect(second.url.queryParameters['target_lang'], 'ja-JP');
      expect(first.texts.last, {'type': 'stop'});
      expect(t.value.targetLanguage, 'ja-JP');

      t.addAudio(pcm(100));
      expect(second.audioBytes, 100 * 32);
      expect(
        first.audioBytes,
        0,
        reason: 'audio goes to the new connection only',
      );

      first.translated(0, 'The first sentence.');
      first.pipelineComplete();
      async.flushMicrotasks();
      expect(first.closed, isTrue);
      expect(t.value.rows.single.translation, 'The first sentence.');

      second.sttSegment(0, '第二句。');
      second.translated(0, '二番目の文。');
      async.flushMicrotasks();
      expect(t.value.rows.map((r) => r.translation), [
        'The first sentence.',
        '二番目の文。',
      ]);
      t.dispose();
    });
  });

  test('a token rejection gives up; a drop reconnects and keeps the half-said sentence', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      server.last.sttPartial('half a sent');
      async.flushMicrotasks();
      server.last.closeWith(1011);
      async.flushMicrotasks();
      expect(t.value.status, LiveStatus.reconnecting);
      expect(t.value.rows.single.text, 'half a sent');
      async.elapse(const Duration(seconds: 1));
      expect(server.sockets, hasLength(2));
      expect(t.value.status, LiveStatus.live);

      server.last.push({'code': 1008, 'message': 'expired'});
      async.flushMicrotasks();
      expect(t.value.status, LiveStatus.unavailable);
      expect(t.value.errorCode, ErrorCode.authInvalidCredentials);
      async.elapse(const Duration(minutes: 1));
      expect(server.sockets, hasLength(2));
      t.dispose();
    });
  });

  test('stop waits for the last translation, then closes', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      final s = server.last;
      var done = false;
      t.stop().then((_) => done = true);
      async.flushMicrotasks();
      expect(s.texts.last, {'type': 'stop'});
      expect(done, isFalse);
      s.sttSegment(0, '最后一句。');
      s.translated(0, 'The last sentence.');
      s.pipelineComplete();
      async.flushMicrotasks();
      expect(done, isTrue);
      expect(t.value.status, LiveStatus.stopped);
      expect(t.value.rows.single.translation, 'The last sentence.');
      t.dispose();
    });
  });

  test(
    'stop gives up waiting after the timeout and keeps untranslated sentences',
    () {
      fakeAsync((async) {
        final t = make()..start();
        async.flushMicrotasks();
        server.last.sttSegment(0, '没有翻译。');
        var done = false;
        t.stop().then((_) => done = true);
        async.elapse(const Duration(seconds: 13));
        expect(done, isTrue);
        expect(t.value.rows.single.pending, isFalse);
        t.dispose();
      });
    },
  );

  test(
    'audio heard before the server is ready is sent once it is, in order',
    () {
      fakeAsync((async) {
        server.onConnect = null; // ready comes later
        final t = make()..start();
        t.addAudio(pcm(400)); // still fetching the token
        async.flushMicrotasks();
        final s = server.last;
        t.addAudio(pcm(600)); // connected, not ready
        expect(s.audioBytes, 0);
        s.ready();
        async.flushMicrotasks();
        expect(
          s.audioBytes,
          1000 * 32,
          reason: 'nothing said while connecting is lost',
        );
        t.addAudio(pcm(100));
        expect(s.audioBytes, 1100 * 32);
        t.dispose();
      });
    },
  );

  test('a long wait keeps only the last 30 s', () {
    fakeAsync((async) {
      server.onConnect = null;
      final t = make()..start();
      async.flushMicrotasks();
      for (var i = 0; i < 40; i++) {
        t.addAudio(pcm(1000));
      }
      server.last.ready();
      async.flushMicrotasks();
      expect(server.last.audioBytes, 30 * audarBytesPerSecond);
      t.dispose();
    });
  });

  test('audio during a reconnect reaches the new connection', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      server.last.closeWith(1011);
      async.flushMicrotasks();
      t.addAudio(pcm(500));
      async.elapse(const Duration(seconds: 1));
      expect(server.sockets, hasLength(2));
      expect(server.last.audioBytes, 500 * 32);
      t.dispose();
    });
  });

  test('pcmDbfs measures loudness', () {
    expect(pcmDbfs(Uint8List(3200)), -120);
    final b = ByteData(3200);
    for (var i = 0; i < 1600; i++) {
      b.setInt16(
        i * 2,
        i.isEven ? 3277 : -3277,
        Endian.little,
      ); // 0.1 full scale
    }
    expect(pcmDbfs(b.buffer.asUint8List()), closeTo(-20, 0.1));
  });

  test('keeps the connection alive with silence while paused', () {
    fakeAsync((async) {
      final t = make()..start();
      async.flushMicrotasks();
      t.pause();
      t.addAudio(pcm(100));
      expect(server.last.audioBytes, 0);
      async.elapse(const Duration(seconds: 31));
      expect(server.last.binaries, hasLength(2));
      t.resume();
      async.elapse(const Duration(seconds: 31));
      expect(server.last.binaries, hasLength(2));
      t.dispose();
    });
  });
}
