import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';
import 'edge_hub.dart';
import 'edge_runtime.dart';

const _log = Logger('edge-server');

/// Starts uvicorn with the model's own server, on loopback only, and exits
/// when the app does (even if the app is force-quit).
/// The Python script that runs the model server (written next to the model).
@visibleForTesting
const edgeLauncherScript = r'''
import os, sys, threading, time
parent, port, model = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]

def _watch():
    while os.getppid() == parent:
        time.sleep(1)
    os._exit(0)

threading.Thread(target=_watch, daemon=True).start()

# MLX keeps every freed GPU buffer for reuse and never gives it back: after a
# few full-quality passes the server held 17 GB on a 24 GB Mac. Cap the cache.
try:
    import mlx.core as mx
    mx.set_cache_limit(1 << 30)  # 1 GiB
except Exception as e:
    print(f"[launcher] MLX cache not limited: {e}", flush=True)

sys.path.insert(0, model)
os.chdir(model)
import uvicorn
uvicorn.run("edge.server:app", host="127.0.0.1", port=port, workers=1,
            access_log=False, limit_concurrency=8, log_level="info")
''';

/// What `/health` reports once the model is loaded.
class EdgeHealth {
  const EdgeHealth({required this.ready, this.peakMemoryGib, this.runtime});
  final bool ready;
  final double? peakMemoryGib;
  final String? runtime;
}

/// The model's local HTTP server as a child process of the app.
class EdgeServer {
  EdgeServer({
    required this.runtime,
    required this.modelDir,
    required this.logFile,
    this.starter,
    HttpClient Function()? client,
  }) : _client = client ?? HttpClient.new;

  final EdgeRuntime runtime;
  final Directory modelDir;
  final File logFile;
  final EdgeProcessStarter? starter;
  final HttpClient Function() _client;

  Process? _process;
  Uri? _base;
  final _exited = StreamController<int>.broadcast();

  /// Base URL while running.
  Uri? get base => _base;
  bool get running => _process != null;

  /// Fires with the exit code when the process ends on its own.
  Stream<int> get exited => _exited.stream;

  static Future<int> _freePort() async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    return port;
  }

  /// Starts the server and waits until the model has loaded.
  Future<Uri> start({
    Duration timeout = const Duration(minutes: 4),
    EdgeCancelToken? cancel,
  }) async {
    if (_process != null && _base != null) return _base!;
    final port = await _freePort();
    final script = File('${modelDir.parent.parent.path}/launcher.py');
    await script.writeAsString(edgeLauncherScript);
    await logFile.parent.create(recursive: true);
    final log = logFile.openWrite(mode: FileMode.write);
    log.writeln(
      '[${DateTime.now().toIso8601String()}] starting ${modelDir.path} on 127.0.0.1:$port',
    );
    final env = runtime.environment();
    final p = await (starter ?? _defaultStart)(
      runtime.python,
      ['-I', script.path, '$pid', '$port', modelDir.path],
      environment: env,
      workingDirectory: modelDir.path,
    );
    _process = p;
    final tail = <String>[];
    void line(String l) {
      log.writeln(l);
      tail.add(l);
      if (tail.length > 20) tail.removeAt(0);
    }

    p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line);
    p.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(line);
    var exitCode = -1;
    final exit = p.exitCode.then((c) {
      exitCode = c;
      unawaited(log.flush().then((_) => log.close()).catchError((_) {}));
      if (identical(_process, p)) {
        _process = null;
        _base = null;
        _exited.add(c);
      }
      return c;
    });
    final base = Uri.parse('http://127.0.0.1:$port');
    final deadline = DateTime.now().add(timeout);
    final off = cancel?.onCancel(() => p.kill());
    try {
      while (true) {
        if (cancel?.isCancelled ?? false) throw const EdgeCancelled();
        if (exitCode >= 0 || !identical(_process, p)) {
          final why = tail.lastWhere(
            (l) => l.trim().isNotEmpty,
            orElse: () => 'exit $exitCode',
          );
          throw EdgeException(EdgeFailure.server, why);
        }
        if (DateTime.now().isAfter(deadline)) {
          p.kill();
          throw EdgeException(
            EdgeFailure.server,
            'timed out loading the model',
          );
        }
        final h = await health(base);
        if (h?.ready ?? false) {
          _base = base;
          _log.info('ready on $base (${h!.runtime ?? ''})');
          return base;
        }
        await Future.any([
          exit,
          Future<void>.delayed(const Duration(milliseconds: 500)),
        ]);
      }
    } finally {
      off?.call();
    }
  }

  static Future<Process> _defaultStart(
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

  /// Model state, or null when the server doesn't answer.
  Future<EdgeHealth?> health([Uri? at]) async {
    final base = at ?? _base;
    if (base == null) return null;
    final client = _client()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(base.resolve('/health'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      final body = await utf8
          .decodeStream(res)
          .timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) return const EdgeHealth(ready: false);
      final j = jsonDecode(body) as Map;
      return EdgeHealth(
        ready: j['status'] == 'ok',
        peakMemoryGib: (j['peak_rss_gib'] as num?)?.toDouble(),
        runtime: j['runtime'] as String?,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop() async {
    final p = _process;
    _process = null;
    _base = null;
    if (p == null) return;
    p.kill(ProcessSignal.sigterm);
    final done = await p.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        p.kill(ProcessSignal.sigkill);
        return -9;
      },
    );
    _log.info('stopped (exit $done)');
  }

  void dispose() {
    _process?.kill(ProcessSignal.sigterm);
    _process = null;
    unawaited(_exited.close());
  }
}
