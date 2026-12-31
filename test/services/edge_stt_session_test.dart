import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audar/core/errors/error_code.dart';
import 'package:audar/services/stt/edge_stt_session.dart';
import 'package:audar/services/stt/recognition_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eventually.dart';

/// Answers `/v1/audio/transcriptions` like the model's server.
class _FakeModel {
  late HttpServer server;
  final requests = <Map<String, String>>[];
  final wavBytes = <int>[];
  int loadingFor = 0;
  int status = 200;
  Duration delay = Duration.zero;
  String Function(Map<String, String> fields) reply = (f) =>
      f['fast'] == 'true' ? 'partial' : 'مرحبا بالعالم';

  Uri get base => Uri.parse('http://127.0.0.1:${server.port}');

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final body = await req.fold<List<int>>([], (a, b) => a..addAll(b));
      final boundary = req.headers.contentType!.parameters['boundary']!;
      final fields = <String, String>{};
      final text = latin1.decode(body);
      for (final part in text.split('--$boundary')) {
        final m = RegExp(
          r'name="([^"]+)"(?:; filename="[^"]*")?\r\n(?:Content-Type: [^\r]*\r\n)?\r\n',
          dotAll: true,
        ).firstMatch(part);
        if (m == null) continue;
        final value = part.substring(m.end, part.length - 2);
        if (m.group(1) == 'file') {
          wavBytes
            ..clear()
            ..addAll(latin1.encode(value));
        } else {
          fields[m.group(1)!] = value;
        }
      }
      requests.add(fields);
      await Future<void>.delayed(delay);
      if (loadingFor > 0) {
        loadingFor--;
        req.response.statusCode = 503;
        await req.response.close();
        return;
      }
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({'text': reply(fields), 'raw_text': 'raw', 'lang': 'ar'}),
      );
      await req.response.close();
    });
  }
}

Uint8List _pcm(double seconds, {int rate = 24000}) {
  final n = (seconds * rate).round();
  final s = Int16List(n);
  for (var i = 0; i < n; i++) {
    s[i] = (i % 100) * 50 - 2500;
  }
  return s.buffer.asUint8List();
}

void main() {
  late _FakeModel model;
  setUp(() async {
    model = _FakeModel();
    await model.start();
  });
  tearDown(() => model.server.close(force: true));

  EdgeSttSession session({
    EdgeSttOptions options = const EdgeSttOptions(mode: 'ar', beams: 4),
    bool ready = true,
  }) => EdgeSttSession(
    endpoint: () async => model.base,
    readyEndpoint: () => ready ? model.base : null,
    sampleRate: 24000,
    options: options,
    partialEvery: Duration.zero,
  );

  test(
    'the final pass uses the chosen mode and beams and returns the text',
    () async {
      final s = session();
      await s.start({'wants_partial_results': false});
      s.sendAudio(_pcm(2));
      final r = await s.commitAndWait();
      expect(r.text, 'مرحبا بالعالم');
      expect(r.asr, 'raw');
      expect(r.language, 'ar');
      expect(model.requests.single, containsPair('mode', 'ar'));
      expect(model.requests.single, containsPair('beam', '4'));
      expect(model.requests.single, containsPair('fast', 'false'));
      // A real 24 kHz mono 16-bit WAV.
      final wav = Uint8List.fromList(model.wavBytes);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ByteData.sublistView(wav).getUint32(24, Endian.little), 24000);
      expect(wav.length, 44 + 2 * 24000 * 2);
      await s.dispose();
    },
  );

  test('live text comes from quick one-beam passes while recording', () async {
    final s = session();
    final partials = <String>[];
    s.partials.listen(partials.add);
    await s.start({'wants_partial_results': true});
    for (var i = 0; i < 6; i++) {
      s.sendAudio(_pcm(0.5));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    await eventually(() => partials.isNotEmpty);
    final r = await s.commitAndWait();
    expect(partials, isNotEmpty);
    expect(partials.first, 'partial');
    expect(
      model.requests
          .where((f) => f['fast'] == 'true')
          .every((f) => f['beam'] == '1'),
      isTrue,
    );
    expect(model.requests.last['fast'], 'false');
    expect(r.text, 'مرحبا بالعالم');
    await s.dispose();
  });

  test('no live text while the model is still loading', () async {
    final s = session(ready: false);
    final partials = <String>[];
    s.partials.listen(partials.add);
    await s.start({'wants_partial_results': true});
    s.sendAudio(_pcm(3));
    await s.commitAndWait();
    expect(partials, isEmpty);
    expect(model.requests, hasLength(1));
    await s.dispose();
  });

  test('waits through 503 while the model loads', () async {
    model.loadingFor = 2;
    final s = session();
    await s.start({});
    s.sendAudio(_pcm(1));
    final r = await s.commitAndWait();
    expect(r.text, isNotNull);
    expect(model.requests, hasLength(3));
    await s.dispose();
  });

  test(
    'a too-short recording is "no voice" without asking the model',
    () async {
      final s = session();
      await s.start({});
      s.sendAudio(_pcm(0.1));
      final r = await s.commitAndWait();
      expect(r.text, isNull);
      expect(r.hasVoice, isFalse);
      expect(model.requests, isEmpty);
    },
  );

  test('recordings over five minutes are sent in parts and joined', () async {
    var n = 0;
    model.reply = (_) => 'part${++n}';
    final s = session();
    await s.start({});
    s.sendAudio(_pcm(300));
    final r = await s.commitAndWait();
    expect(r.text, 'part1 part2');
    expect(model.requests, hasLength(2));
  });

  test('an unavailable model becomes a clear SttError', () async {
    final s = EdgeSttSession(
      endpoint: () async => throw StateError('not installed'),
      readyEndpoint: () => null,
      sampleRate: 24000,
    );
    await s.start({});
    s.sendAudio(_pcm(1));
    await expectLater(
      s.commitAndWait(),
      throwsA(
        isA<SttError>().having((e) => e.code, 'code', ErrorCode.notConnected),
      ),
    );
  });

  test('a server error becomes recognition failed', () async {
    model.status = 500;
    final s = session();
    await s.start({});
    s.sendAudio(_pcm(1));
    await expectLater(
      s.commitAndWait(),
      throwsA(
        isA<SttError>().having(
          (e) => e.code,
          'code',
          ErrorCode.voiceRecognitionFailed,
        ),
      ),
    );
  });

  test('cancel aborts the request in flight', () async {
    model.delay = const Duration(seconds: 5);
    final s = session();
    await s.start({});
    s.sendAudio(_pcm(1));
    final f = s.commitAndWait();
    await eventually(() => model.requests.isNotEmpty);
    await s.cancel();
    await expectLater(f, throwsA(isA<SttError>()));
  });

  test('a file can be transcribed directly', () async {
    final dir = Directory.systemTemp.createTempSync('edge-file');
    final f = File('${dir.path}/a.wav')..writeAsBytesSync([1, 2, 3, 4]);
    final text = await edgeTranscribeFile(
      model.base,
      f,
      const EdgeSttOptions(mode: 'en', beams: 1),
    );
    expect(text, 'مرحبا بالعالم');
    expect(model.requests.single, containsPair('mode', 'en'));
    expect(model.requests.single, containsPair('beam', '1'));
    dir.deleteSync(recursive: true);
  });
}
