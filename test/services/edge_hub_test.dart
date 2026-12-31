import 'dart:convert';
import 'dart:io';

import 'package:audar/services/edge/edge_hub.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_home.dart';

/// A stand-in for the Hub: the revision API, `resolve` with a redirect to a
/// "CDN" that honours Range.
class _FakeHub {
  _FakeHub(this.files);
  final Map<String, List<int>> files;
  late HttpServer server;
  int requests = 0;
  final ranges = <String?>[];

  /// Paths to cut off after this many bytes (simulated drop).
  final cutAfter = <String, int>{};
  int status = 200;

  String get base => 'http://127.0.0.1:${server.port}';

  static String gitSha1(List<int> b) =>
      sha1.convert([...utf8.encode('blob ${b.length}\u0000'), ...b]).toString();

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests++;
      final path = req.uri.path;
      if (path.startsWith('/api/models/')) {
        req.response.statusCode = status;
        req.response.write(
          jsonEncode({
            'sha': 'a' * 40,
            'siblings': [
              for (final e in files.entries)
                {
                  'rfilename': e.key,
                  'size': e.value.length,
                  'blobId': gitSha1(e.value),
                  if (e.key.endsWith('.safetensors'))
                    'lfs': {
                      'sha256': sha256.convert(e.value).toString(),
                      'size': e.value.length,
                    },
                },
              {'rfilename': 'assets/big.png', 'size': 10},
              {'rfilename': '../evil', 'size': 1, 'blobId': 'x'},
            ],
          }),
        );
        await req.response.close();
        return;
      }
      if (path.contains('/resolve/')) {
        final name = path.split('/resolve/').last.split('/').skip(1).join('/');
        req.response.statusCode = 302;
        req.response.headers.set('location', '/cdn/$name');
        await req.response.close();
        return;
      }
      if (path.startsWith('/cdn/')) {
        final name = path.substring(5);
        final body = files[name]!;
        final range = req.headers.value('range');
        ranges.add(range);
        var from = 0;
        if (range != null) {
          from = int.parse(
            RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!,
          );
          req.response.statusCode = 206;
        }
        final cut = cutAfter.remove(name);
        if (cut != null) {
          // Promise the whole file, send part of it, drop the connection.
          final s = await req.response.detachSocket(writeHeaders: false);
          s.write(
            'HTTP/1.1 200 OK\r\nContent-Length: ${body.length - from}\r\n\r\n',
          );
          s.add(body.sublist(from, from + cut));
          await s.flush();
          s.destroy();
          return;
        }
        req.response.contentLength = body.length - from;
        req.response.add(body.sublist(from));
        await req.response.close();
      }
    });
  }
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('edge-hub'));
  tearDown(() => deleteTempDir(tmp));

  final weights = List<int>.generate(300000, (i) => (i * 7) % 251);
  final files = {
    'weights/model.safetensors': weights,
    'edge/server.py': utf8.encode('print("hi")\n'),
    'requirements-server.txt': utf8.encode('fastapi\n'),
    'SHA256SUMS': utf8.encode('x  weights/model.safetensors\n'),
    'README.md': utf8.encode('not wanted'),
  };

  test('snapshot keeps only runtime files, with checksums, and refuses unsafe paths', () async {
    final hub = _FakeHub(files);
    await hub.start();
    final snap = await EdgeHub(base: hub.base).snapshot();
    expect(snap.revision, 'a' * 40);
    expect(snap.files.map((f) => f.path).toSet(), {
      'weights/model.safetensors',
      'edge/server.py',
      'requirements-server.txt',
      'SHA256SUMS',
    });
    expect(
      snap.files.firstWhere((f) => f.path.endsWith('.safetensors')).sha256,
      isNotNull,
    );
    expect(
      snap.totalBytes,
      files.entries
          .where((e) => e.key != 'README.md')
          .fold(0, (n, e) => n + e.value.length),
    );
    await hub.server.close(force: true);
  });

  test('snapshot reports a missing or private repo as unavailable', () async {
    final hub = _FakeHub(files)..status = 401;
    await hub.start();
    await expectLater(
      EdgeHub(base: hub.base).snapshot(),
      throwsA(
        isA<EdgeException>().having(
          (e) => e.failure,
          'failure',
          EdgeFailure.unavailable,
        ),
      ),
    );
    await hub.server.close(force: true);
  });

  test(
    'download follows the redirect, resumes after a drop and verifies',
    () async {
      final hub = _FakeHub(files);
      await hub.start();
      final eh = EdgeHub(base: hub.base);
      final snap = await eh.snapshot();
      final f = snap.files.firstWhere((f) => f.path.endsWith('.safetensors'));
      final dest = File('${tmp.path}/weights/model.safetensors');
      var got = 0;
      hub.cutAfter['weights/model.safetensors'] = 120000;
      await expectLater(
        eh.download(
          f,
          snap.revision,
          dest,
          onBytes: (d) => got += d,
          cancel: EdgeCancelToken(),
        ),
        throwsA(isA<EdgeException>()),
      );
      expect(dest.existsSync(), isFalse);
      final part = File('${dest.path}.part');
      expect(part.lengthSync(), greaterThan(0));
      final had = part.lengthSync();
      await eh.download(
        f,
        snap.revision,
        dest,
        onBytes: (d) => got += d,
        cancel: EdgeCancelToken(),
      );
      expect(dest.readAsBytesSync(), weights);
      expect(got, weights.length);
      expect(hub.ranges.last, 'bytes=$had-');
      expect(part.existsSync(), isFalse);
      await hub.server.close(force: true);
    },
  );

  test(
    'a file that does not match its checksum is deleted, never installed',
    () async {
      final hub = _FakeHub(files);
      await hub.start();
      final eh = EdgeHub(base: hub.base);
      final snap = await eh.snapshot();
      final f = snap.files.firstWhere((f) => f.path == 'edge/server.py');
      final wrong = EdgeFile(path: f.path, size: f.size, gitSha1: '0' * 40);
      final dest = File('${tmp.path}/edge/server.py');
      await expectLater(
        eh.download(
          wrong,
          snap.revision,
          dest,
          onBytes: (_) {},
          cancel: EdgeCancelToken(),
        ),
        throwsA(
          isA<EdgeException>().having(
            (e) => e.failure,
            'failure',
            EdgeFailure.integrity,
          ),
        ),
      );
      expect(dest.existsSync(), isFalse);
      expect(File('${dest.path}.part').existsSync(), isFalse);
      await eh.download(
        f,
        snap.revision,
        dest,
        onBytes: (_) {},
        cancel: EdgeCancelToken(),
      );
      expect(await EdgeHub.verify(f, dest), isTrue);
      await hub.server.close(force: true);
    },
  );

  test('cancel stops a download and keeps the partial file', () async {
    final hub = _FakeHub(files);
    await hub.start();
    final eh = EdgeHub(base: hub.base);
    final snap = await eh.snapshot();
    final f = snap.files.firstWhere((f) => f.path.endsWith('.safetensors'));
    final token = EdgeCancelToken();
    final dest = File('${tmp.path}/w.safetensors');
    var n = 0;
    await expectLater(
      eh.download(
        f,
        snap.revision,
        dest,
        cancel: token,
        onBytes: (d) {
          n += d;
          if (n > 1000) token.cancel();
        },
      ),
      throwsA(isA<EdgeCancelled>()),
    );
    expect(dest.existsSync(), isFalse);
    expect(File('${dest.path}.part').existsSync(), isTrue);
    await hub.server.close(force: true);
  });

  test('sameContent compares by checksum', () {
    const a = EdgeFile(path: 'x', size: 3, sha256: 'aa', gitSha1: '1');
    const b = EdgeFile(path: 'x', size: 3, sha256: 'aa', gitSha1: '2');
    const c = EdgeFile(path: 'x', size: 3, gitSha1: '1');
    expect(a.sameContent(b), isTrue);
    expect(
      c.sameContent(const EdgeFile(path: 'x', size: 3, gitSha1: '1')),
      isTrue,
    );
    expect(
      c.sameContent(const EdgeFile(path: 'x', size: 3, gitSha1: '3')),
      isFalse,
    );
  });
}
