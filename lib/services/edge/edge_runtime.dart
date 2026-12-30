import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../core/log/logger.dart';
import 'edge_hub.dart';

const _log = Logger('edge-runtime');

/// Starts a process; swapped out in tests.
typedef EdgeProcessStarter = Future<Process> Function(
  String exe,
  List<String> args, {
  Map<String, String>? environment,
  String? workingDirectory,
});

Future<Process> _startProcess(
  String exe,
  List<String> args, {
  Map<String, String>? environment,
  String? workingDirectory,
}) => Process.start(
  exe,
  args,
  environment: environment,
  workingDirectory: workingDirectory,
  includeParentEnvironment: false,
);

/// The Python runtime the model runs in, set up with `uv` inside [dir] so that
/// nothing touches the user's own Python, and removing [dir] removes it all.
///
/// `uv` is pinned by version and checksum; it fetches a standalone CPython and
/// the model's pinned `requirements-server.txt`.
class EdgeRuntime {
  EdgeRuntime(
    this.dir, {
    HttpClient Function()? client,
    EdgeProcessStarter? start,
    this.uvUrl = _uvUrl,
    this.uvSha256 = _uvSha256,
  }) : _client = client ?? HttpClient.new,
       _start = start ?? _startProcess;

  final Directory dir;
  final HttpClient Function() _client;
  final EdgeProcessStarter _start;
  final String uvUrl;
  final String uvSha256;

  static const uvVersion = '0.14.0';
  static const pythonVersion = '3.12';
  static const _uvUrl =
      'https://github.com/astral-sh/uv/releases/download/$uvVersion/uv-aarch64-apple-darwin.tar.gz';
  static const _uvSha256 =
      '9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1';

  String get python => '${dir.path}/venv/bin/python';
  File get _uv => File('${dir.path}/uv/uv-aarch64-apple-darwin/uv');
  File get _marker => File('${dir.path}/ready.json');
  File get logFile => File('${dir.path}/install.log');

  /// Whether the runtime is ready for the given requirements file content.
  Future<bool> isReadyFor(String requirements) async {
    try {
      if (!await File(python).exists() || !await _marker.exists()) return false;
      final j = jsonDecode(await _marker.readAsString()) as Map;
      return j['requirements'] == _hash(requirements);
    } catch (_) {
      return false;
    }
  }

  static String _hash(String s) =>
      sha256.convert(utf8.encode(s.replaceAll('\r\n', '\n').trim())).toString();

  /// Environment for every runtime process: nothing from the user's shell
  /// except what networking needs, and every uv path inside [dir].
  Map<String, String> environment() {
    final env = Platform.environment;
    return {
      'HOME': env['HOME'] ?? dir.path,
      'PATH': '/usr/bin:/bin:/usr/sbin:/sbin',
      'LANG': 'en_US.UTF-8',
      'TMPDIR': env['TMPDIR'] ?? '/tmp',
      for (final k in const [
        'HTTPS_PROXY',
        'HTTP_PROXY',
        'NO_PROXY',
        'https_proxy',
        'http_proxy',
        'no_proxy',
        'SSL_CERT_FILE',
      ])
        if (env[k] != null) k: env[k]!,
      'UV_CACHE_DIR': '${dir.path}/cache',
      'UV_PYTHON_INSTALL_DIR': '${dir.path}/python',
      'UV_PYTHON_PREFERENCE': 'only-managed',
      'UV_NO_CONFIG': '1',
      'UV_NO_PROGRESS': '1',
      'NO_COLOR': '1',
      'PYTHONDONTWRITEBYTECODE': '1',
      'HF_HUB_OFFLINE': '1',
      'HF_HUB_DISABLE_TELEMETRY': '1',
    };
  }

  /// Installs (or repairs) the runtime for [modelDir]'s requirements.
  /// [progress] gets a short stage key and, when known, a 0..1 fraction.
  Future<void> install(
    Directory modelDir, {
    required void Function(String stage, double? fraction, String? detail)
    progress,
    required EdgeCancelToken cancel,
  }) async {
    await dir.create(recursive: true);
    final log = logFile.openWrite(mode: FileMode.write);
    try {
      final reqs = await File('${modelDir.path}/requirements-server.txt')
          .readAsString();
      log.writeln(
        '[${DateTime.now().toIso8601String()}] installing runtime for ${modelDir.path}',
      );
      if (!await _uv.exists()) {
        progress('tool', null, null);
        await _fetchUv(cancel);
      }
      cancel.throwIfCancelled();
      progress('python', null, null);
      await _run(
        [
          'venv',
          '--python',
          pythonVersion,
          '--allow-existing',
          '--no-project',
          '${dir.path}/venv',
        ],
        log,
        cancel,
      );
      cancel.throwIfCancelled();
      progress('packages', 0, null);
      var total = 0, done = 0;
      await _run(
        [
          'pip',
          'install',
          '--python',
          python,
          '--no-config',
          '-r',
          '${modelDir.path}/requirements-server.txt',
        ],
        log,
        cancel,
        onLine: (line) {
          final resolved = RegExp(r'^Resolved (\d+) packages').firstMatch(line);
          if (resolved != null) total = int.parse(resolved.group(1)!);
          final dl = RegExp(r'^ ?Downloading (\S+)').firstMatch(line);
          if (dl != null) {
            progress(
              'packages',
              total == 0 ? null : (done / total).clamp(0, 1),
              dl.group(1),
            );
          }
          if (RegExp(r'^ ?Downloaded ').hasMatch(line)) {
            done++;
            progress(
              'packages',
              total == 0 ? null : (done / total).clamp(0, 1),
              null,
            );
          }
          if (line.startsWith('Prepared') || line.startsWith('Installed')) {
            progress('packages', 1, null);
          }
        },
      );
      cancel.throwIfCancelled();
      progress('check', null, null);
      await _runExe(
        python,
        [
          '-I',
          '-c',
          'import mlx.core, torch, numpy, scipy, soundfile, transformers, fastapi, uvicorn, multipart; print("ok")',
        ],
        log,
        cancel,
      );
      // Wheels are kept in the cache only for the install; drop them to save
      // about a gigabyte. An update re-downloads what changed.
      await _run(['cache', 'clean'], log, cancel).catchError((_) {});
      await _marker.writeAsString(
        jsonEncode({
          'requirements': _hash(reqs),
          'uv': uvVersion,
          'python': pythonVersion,
          'at': DateTime.now().toIso8601String(),
        }),
      );
    } finally {
      await log.flush();
      await log.close();
    }
  }

  Future<void> _fetchUv(EdgeCancelToken cancel) async {
    final client = _client()..connectionTimeout = const Duration(seconds: 20);
    final off = cancel.onCancel(() => client.close(force: true));
    final tgz = File('${dir.path}/uv.tar.gz');
    try {
      final res = await (await client.getUrl(Uri.parse(uvUrl)))
          .close()
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        await res.drain<void>();
        throw EdgeException(EdgeFailure.network, 'uv: HTTP ${res.statusCode}');
      }
      final bytes = <int>[];
      await for (final c in res.timeout(const Duration(seconds: 60))) {
        bytes.addAll(c);
      }
      if (sha256.convert(bytes).toString() != uvSha256) {
        throw EdgeException(EdgeFailure.integrity, 'uv');
      }
      await tgz.writeAsBytes(bytes, flush: true);
      final out = Directory('${dir.path}/uv');
      if (await out.exists()) await out.delete(recursive: true);
      await out.create(recursive: true);
      final r = await Process.run('/usr/bin/tar', [
        '-xzf',
        tgz.path,
        '-C',
        out.path,
      ]);
      if (r.exitCode != 0 || !await _uv.exists()) {
        throw EdgeException(EdgeFailure.runtime, 'uv: ${r.stderr}');
      }
    } catch (e) {
      cancel.throwIfCancelled();
      throw edgeFailureFrom(e);
    } finally {
      off();
      client.close(force: true);
      if (await tgz.exists()) await tgz.delete();
    }
  }

  /// Runs `uv` with [args] in the runtime's environment, logging to [log].
  /// Fails with an [EdgeException] saying whether the network, the disk or
  /// the runtime was to blame.
  Future<void> uv(
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) => _run(args, log, cancel, onLine: onLine);

  /// Runs the runtime's Python with [args], like [uv].
  Future<void> runPython(
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) => _runExe(python, args, log, cancel, onLine: onLine);

  Future<void> _run(
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) => _runExe(_uv.path, args, log, cancel, onLine: onLine);

  Future<void> _runExe(
    String exe,
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) async {
    log.writeln('\$ ${exe.split('/').last} ${args.join(' ')}');
    _log.info('run ${exe.split('/').last} ${args.take(3).join(' ')}');
    final p = await _start(
      exe,
      args,
      environment: environment(),
      workingDirectory: dir.path,
    );
    final off = cancel.onCancel(() => p.kill(ProcessSignal.sigterm));
    final tail = <String>[];
    void line(String l) {
      log.writeln(l);
      tail.add(l);
      if (tail.length > 12) tail.removeAt(0);
      onLine?.call(l);
    }

    final a = p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line)
        .asFuture<void>();
    final b = p.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line)
        .asFuture<void>();
    final code = await p.exitCode;
    await Future.wait([a, b]).catchError((_) => const <void>[]);
    off();
    cancel.throwIfCancelled();
    if (code != 0) {
      final last = tail.where((l) => l.trim().isNotEmpty).toList();
      final net = last.any(
        (l) => RegExp(
          r'connect|network|dns|timed out|failed to fetch|tls',
          caseSensitive: false,
        ).hasMatch(l),
      );
      final disk = last.any(
        (l) => RegExp(r'no space left', caseSensitive: false).hasMatch(l),
      );
      throw EdgeException(
        disk
            ? EdgeFailure.diskFull
            : (net ? EdgeFailure.network : EdgeFailure.runtime),
        last.isEmpty ? 'exit $code' : last.last,
      );
    }
  }
}
