import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';
import 'edge_hub.dart';
import 'edge_runtime.dart';
import 'edge_server.dart';

const _log = Logger('edge');

/// Where the on-device model is in its life on this Mac.
enum EdgePhase {
  /// Reading what is installed.
  checking,

  /// This Mac can't run it (Intel, or macOS too old).
  unsupported,
  notInstalled,
  downloading,

  /// Download stopped by the user; the partial files are kept.
  paused,

  /// Installing the runtime after the download.
  settingUp,

  /// Installed, not loaded.
  stopped,

  /// Loading the model into memory.
  starting,

  /// Loaded and answering on loopback.
  ready,

  /// Something failed; [EdgeModelManager.failure] says what, and
  /// [EdgeModelManager.failedDuring] which step to retry.
  failed,
}

/// What this Mac offers against what the model needs.
class EdgeRequirements {
  const EdgeRequirements({
    required this.appleSilicon,
    required this.macosOk,
    required this.memoryBytes,
    required this.freeBytes,
  });

  final bool appleSilicon;
  final bool macosOk;
  final int memoryBytes;
  final int freeBytes;

  static const minMacos = 14;
  static const minMemory = 8 * 1024 * 1024 * 1024;

  bool get supported => appleSilicon && macosOk;
  bool get enoughMemory => memoryBytes == 0 || memoryBytes >= minMemory;
}

/// Reads the hardware facts [EdgeRequirements] needs.
class EdgeSystemProbe {
  const EdgeSystemProbe();

  /// Runs on a background isolate: the commands block, and the UI must not.
  Future<EdgeRequirements> check(Directory root) {
    if (!Platform.isMacOS) {
      return Future.value(
        const EdgeRequirements(
          appleSilicon: false,
          macosOk: false,
          memoryBytes: 0,
          freeBytes: 0,
        ),
      );
    }
    final path = root.path;
    return Isolate.run(() => _checkSync(path));
  }

  static String _run(String exe, List<String> args) {
    try {
      return '${Process.runSync(exe, args).stdout}'.trim();
    } catch (_) {
      return '';
    }
  }

  static EdgeRequirements _checkSync(String root) {
    final arm = _run('/usr/sbin/sysctl', ['-n', 'hw.optional.arm64']);
    final mem =
        int.tryParse(_run('/usr/sbin/sysctl', ['-n', 'hw.memsize'])) ?? 0;
    final ver = _run('/usr/bin/sw_vers', ['-productVersion']);
    final major = int.tryParse(ver.split('.').first) ?? 0;
    return EdgeRequirements(
      appleSilicon: arm == '1',
      macosOk: major >= EdgeRequirements.minMacos,
      memoryBytes: mem,
      freeBytes: _freeSync(root),
    );
  }

  /// Free space on the volume that will hold [dir].
  static Future<int> freeBytes(Directory dir) {
    final path = dir.path;
    return Isolate.run(() => _freeSync(path));
  }

  static int _freeSync(String path) {
    var d = Directory(path);
    while (!d.existsSync() && d.parent.path != d.path) {
      d = d.parent;
    }
    final lines = _run('/bin/df', ['-k', d.path]).split('\n');
    final cols = lines.last.trim().split(RegExp(r'\s+'));
    return cols.length > 3 ? (int.tryParse(cols[3]) ?? 0) * 1024 : 0;
  }

  /// Size of [dir] on disk.
  static Future<int> usedBytes(Directory dir) {
    final path = dir.path;
    return Isolate.run(() {
      if (!Directory(path).existsSync()) return 0;
      return (int.tryParse(
                _run('/usr/bin/du', ['-sk', path]).split(RegExp(r'\s')).first,
              ) ??
              0) *
          1024;
    });
  }
}

/// Downloads, installs, runs, updates and removes the on-device model.
///
/// Layout under [root]:
/// `models/<revision>/` the installed snapshot, `staging/<revision>/` a
/// download in progress, `runtime/` its Python, `logs/`, and `state.json`.
class EdgeModelManager extends ChangeNotifier {
  EdgeModelManager({
    required this.root,
    EdgeHub? hub,
    EdgeRuntime? runtime,
    EdgeServer Function(EdgeRuntime runtime, Directory modelDir, File log)?
    serverFactory,
    this.probe = const EdgeSystemProbe(),
  }) : hub = hub ?? EdgeHub(),
       runtime = runtime ?? EdgeRuntime(Directory('${root.path}/runtime')),
       _serverFactory =
           serverFactory ??
           ((rt, dir, log) =>
               EdgeServer(runtime: rt, modelDir: dir, logFile: log));

  final Directory root;
  final EdgeHub hub;
  final EdgeRuntime runtime;
  final EdgeServer Function(EdgeRuntime, Directory, File) _serverFactory;
  final EdgeSystemProbe probe;

  /// Rough size of the installed Python runtime, for the disk check.
  static const runtimeBytes = 1200 * 1024 * 1024;

  EdgePhase _phase = EdgePhase.checking;
  EdgePhase get phase => _phase;

  EdgeRequirements? _req;
  EdgeRequirements? get requirements => _req;

  EdgeSnapshot? _installed;
  DateTime? _installedAt;

  /// The installed snapshot, or null.
  EdgeSnapshot? get installed => _installed;
  DateTime? get installedAt => _installedAt;
  bool get isInstalled => _installed != null;

  EdgeException? _failure;
  EdgePhase? _failedDuring;
  EdgeException? get failure => _failure;

  /// The step that failed: downloading, settingUp or starting.
  EdgePhase? get failedDuring => _failedDuring;

  // install progress
  int _done = 0, _total = 0;
  double _speed = 0;
  String? _stage;
  double? _stageFraction;
  String? _stageDetail;
  int get doneBytes => _done;
  int get totalBytes => _total;

  /// Download speed in bytes per second (smoothed).
  double get bytesPerSecond => _speed;

  /// Set-up stage: tool, python, packages, check, finish.
  String? get stage => _stage;
  double? get stageFraction => _stageFraction;
  String? get stageDetail => _stageDetail;

  /// Remaining download time, when it can be estimated.
  Duration? get eta => _speed < 1 || _total <= _done
      ? null
      : Duration(seconds: ((_total - _done) / _speed).ceil());

  // update
  EdgeSnapshot? _latest;
  DateTime? _checkedAt;
  bool _checking = false;
  bool get checkingForUpdate => _checking;
  DateTime? get lastUpdateCheck => _checkedAt;

  /// A newer snapshot whose files differ from the installed ones.
  EdgeSnapshot? get update {
    final a = _installed, b = _latest;
    if (a == null || b == null || a.revision == b.revision) return null;
    final same =
        a.files.length == b.files.length &&
        b.files.every(
          (f) => a.files.any((g) => g.path == f.path && g.sameContent(f)),
        );
    return same ? null : b;
  }

  /// Download size of [update]: only the files that changed.
  int get updateBytes {
    final a = _installed, b = update;
    if (a == null || b == null) return 0;
    return b.files
        .where((f) => !a.files.any((g) => g.path == f.path && g.sameContent(f)))
        .fold(0, (n, f) => n + f.size);
  }

  int? _diskBytes;

  /// Space the model, runtime and logs take.
  int? get diskBytes => _diskBytes;

  double? _memoryGib;

  /// Peak memory of the loaded model.
  double? get memoryGib => _memoryGib;

  /// Whether the user wants the model loaded (the on-device engine is
  /// selected). Loading follows this.
  bool _wantRunning = false;
  bool get wantRunning => _wantRunning;

  EdgeCancelToken? _op;
  bool _cancelRequested = false;
  EdgeServer? _server;
  StreamSubscription<int>? _exitSub;
  Future<Uri>? _starting;
  DateTime? _lastCrashRestart;
  Timer? _speedTimer;
  int _speedMark = 0;
  final _notifyClock = Stopwatch()..start();
  bool _disposed = false;

  /// The loaded model's URL (also while an update downloads).
  Uri? get endpoint => _server?.base;
  Directory? get modelDir => _installed == null
      ? null
      : Directory('${root.path}/models/${_installed!.revision}');
  File get serverLog => File('${root.path}/logs/server.log');
  File get installLog => runtime.logFile;

  File get _stateFile => File('${root.path}/state.json');
  Directory get _stagingRoot => Directory('${root.path}/staging');
  File get _stagedSnapshot => File('${_stagingRoot.path}/snapshot.json');

  void _set(EdgePhase p) {
    _phase = p;
    if (p != EdgePhase.failed) {
      _failure = null;
      _failedDuring = null;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _fail(EdgePhase during, Object e) {
    final ex = edgeFailureFrom(e);
    _log.warn('${during.name} failed: $ex');
    _failure = ex;
    _failedDuring = during;
    _phase = EdgePhase.failed;
    _notify();
  }

  // ------------------------------------------------------------------ state

  /// Reads what is installed and resumes loading it if wanted.
  Future<void> init() async {
    _req = await probe.check(root);
    try {
      if (await _stateFile.exists()) {
        final j =
            jsonDecode(await _stateFile.readAsString()) as Map<String, Object?>;
        final snap = EdgeSnapshot.fromJson(
          (j['snapshot']! as Map).cast<String, Object?>(),
        );
        if (await Directory('${root.path}/models/${snap.revision}').exists()) {
          _installed = snap;
          _installedAt = DateTime.tryParse(j['installedAt'] as String? ?? '');
        }
      }
    } catch (e) {
      _log.warn('unreadable state.json: $e');
    }
    final staged = await _readStaged();
    if (staged != null) {
      _total = staged.totalBytes;
      _done = await _stagedBytes(staged);
    }
    if (_installed != null) {
      _set(EdgePhase.stopped);
    } else if (staged != null) {
      _set(EdgePhase.paused);
    } else {
      _set(_req!.supported ? EdgePhase.notInstalled : EdgePhase.unsupported);
    }
    unawaited(refreshDiskUsage());
    if (_wantRunning && _installed != null) unawaited(_startSafely());
  }

  Future<EdgeSnapshot?> _readStaged() async {
    try {
      if (!await _stagedSnapshot.exists()) return null;
      return EdgeSnapshot.fromJson(
        (jsonDecode(await _stagedSnapshot.readAsString()) as Map)
            .cast<String, Object?>(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<int> _stagedBytes(EdgeSnapshot s) async {
    var n = 0;
    for (final f in s.files) {
      final done = File('${_stagingRoot.path}/${s.revision}/${f.path}');
      final part = File('${done.path}.part');
      if (await done.exists()) {
        n += await done.length();
      } else if (await part.exists()) {
        n += await part.length();
      }
    }
    return n;
  }

  Future<void> refreshDiskUsage() async {
    try {
      _diskBytes = await EdgeSystemProbe.usedBytes(root);
      _notify();
    } catch (_) {}
  }

  // ---------------------------------------------------------------- install

  /// Downloads (or resumes) and installs the newest model, or [target].
  Future<void> install({EdgeSnapshot? target}) async {
    if (_op != null) return;
    final req = _req;
    if (req != null && !req.supported) return;
    final token = _op = EdgeCancelToken();
    _cancelRequested = false;
    _stage = null;
    _set(EdgePhase.downloading);
    _startSpeedTimer();
    var step = EdgePhase.downloading;
    try {
      final snap =
          target ?? await _readStaged() ?? await hub.snapshot(cancel: token);
      if (_installed?.revision == snap.revision) {
        _set(EdgePhase.stopped);
        return;
      }
      final stage = Directory('${_stagingRoot.path}/${snap.revision}');
      await stage.create(recursive: true);
      // A different revision may have been staged before: drop it.
      await for (final e in _stagingRoot.list()) {
        if (e is Directory && e.path != stage.path) {
          await e.delete(recursive: true);
        }
      }
      await _stagedSnapshot.writeAsString(jsonEncode(snap.toJson()));
      _total = snap.totalBytes;
      _done = await _stagedBytes(snap);
      _notify();

      final runtimeReady = await runtime.isReadyFor(
        await _requirementsOf(snap, stage) ?? '',
      );
      final need =
          (_total - _done) +
          (runtimeReady ? 0 : runtimeBytes) +
          300 * 1024 * 1024;
      final free = await EdgeSystemProbe.freeBytes(root);
      if (free > 0 && free < need) {
        throw EdgeException(EdgeFailure.diskFull, '$need');
      }

      final old = modelDir;
      for (final f in snap.files) {
        token.throwIfCancelled();
        final dest = File('${stage.path}/${f.path}');
        if (await dest.exists()) continue; // verified when it was renamed in
        final prev = _installed?.files
            .where((g) => g.path == f.path && g.sameContent(f))
            .firstOrNull;
        if (prev != null &&
            old != null &&
            await _reuse(File('${old.path}/${f.path}'), dest, f)) {
          final part = File('${dest.path}.part');
          if (await part.exists()) {
            _done -= await part.length();
            await part.delete();
          }
          _done += f.size;
          _notify();
          continue;
        }
        await _downloadWithRetry(f, snap.revision, dest, token);
      }

      step = EdgePhase.settingUp;
      _stopSpeedTimer();
      _stage = 'packages';
      _set(EdgePhase.settingUp);
      final reqs = await File('${stage.path}/requirements-server.txt')
          .readAsString();
      if (!await runtime.isReadyFor(reqs)) {
        // Packages change under a running server otherwise.
        await _stopServer();
        await runtime.install(
          stage,
          cancel: token,
          progress: (s, frac, detail) {
            _stage = s;
            _stageFraction = frac;
            _stageDetail = detail;
            _notify();
          },
        );
      }
      token.throwIfCancelled();
      _stage = 'finish';
      _stageFraction = null;
      _stageDetail = null;
      _notify();

      // Swap in the new snapshot.
      final wasRunning = _server?.running ?? false;
      await _stopServer();
      final dest = Directory('${root.path}/models/${snap.revision}');
      await dest.parent.create(recursive: true);
      if (await dest.exists()) await dest.delete(recursive: true);
      await stage.rename(dest.path);
      await _stateFile.writeAsString(
        jsonEncode({
          'snapshot': snap.toJson(),
          'installedAt': DateTime.now().toIso8601String(),
        }),
      );
      if (old != null && old.path != dest.path && await old.exists()) {
        await old.delete(recursive: true);
      }
      if (await _stagingRoot.exists()) {
        await _stagingRoot.delete(recursive: true);
      }
      _installed = snap;
      _installedAt = DateTime.now();
      _latest = snap;
      _op = null;
      _set(EdgePhase.stopped);
      _log.info('installed ${snap.shortRevision}');
      unawaited(refreshDiskUsage());
      if (_wantRunning || wasRunning) await _startSafely();
    } on EdgeCancelled {
      _op = null;
      if (_cancelRequested) {
        await _dropStaging();
        _set(
          _installed != null
              ? (_server?.base != null ? EdgePhase.ready : EdgePhase.stopped)
              : EdgePhase.notInstalled,
        );
        if (_installed != null && _wantRunning && _server?.base == null) {
          unawaited(_startSafely());
        }
      } else {
        // An update that is stopped keeps its files for next time; the
        // installed model stays in use.
        _set(
          _installed != null
              ? (_server?.base != null ? EdgePhase.ready : EdgePhase.stopped)
              : EdgePhase.paused,
        );
      }
      unawaited(refreshDiskUsage());
    } catch (e) {
      _op = null;
      _fail(step, e);
    } finally {
      _stopSpeedTimer();
      if (identical(_op, token)) _op = null;
    }
  }

  Future<String?> _requirementsOf(EdgeSnapshot snap, Directory stage) async {
    final f = File('${stage.path}/requirements-server.txt');
    if (await f.exists()) return f.readAsString();
    final old = modelDir;
    final prev = _installed?.files
        .where((g) => g.path == 'requirements-server.txt')
        .firstOrNull;
    final next = snap.files
        .where((g) => g.path == 'requirements-server.txt')
        .firstOrNull;
    if (old != null && prev != null && next != null && prev.sameContent(next)) {
      return File('${old.path}/requirements-server.txt').readAsString();
    }
    return null;
  }

  /// Hard-links (or copies) an unchanged file from the installed snapshot.
  Future<bool> _reuse(File from, File to, EdgeFile f) async {
    try {
      if (!await from.exists() || await from.length() != f.size) return false;
      await to.parent.create(recursive: true);
      // Without /bin/ln (Windows) Process.run throws: copy instead.
      var linked = false;
      try {
        final r = await Process.run('/bin/ln', [from.path, to.path]);
        linked = r.exitCode == 0;
      } on ProcessException {
        linked = false;
      }
      if (!linked) await from.copy(to.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _downloadWithRetry(
    EdgeFile f,
    String rev,
    File dest,
    EdgeCancelToken token,
  ) async {
    const waits = [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
    ];
    for (var attempt = 0; ; attempt++) {
      try {
        await hub.download(
          f,
          rev,
          dest,
          cancel: token,
          onBytes: (d) {
            _done = (_done + d).clamp(0, _total);
            if (_notifyClock.elapsedMilliseconds > 150) {
              _notifyClock.reset();
              _notify();
            }
          },
        );
        _notify();
        return;
      } on EdgeException catch (e) {
        final retry =
            (e.failure == EdgeFailure.network ||
                e.failure == EdgeFailure.integrity) &&
            attempt < waits.length;
        if (!retry) rethrow;
        _log.warn('retrying ${f.path} after ${e.failure.name}: ${e.detail}');
        await Future.any([
          Future<void>.delayed(waits[attempt]),
          _whenCancelled(token),
        ]);
        token.throwIfCancelled();
      }
    }
  }

  static Future<void> _whenCancelled(EdgeCancelToken t) {
    final c = Completer<void>();
    t.onCancel(() {
      if (!c.isCompleted) c.complete();
    });
    return c.future;
  }

  void _startSpeedTimer() {
    _speedTimer?.cancel();
    _speedMark = _done;
    _speed = 0;
    _speedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final delta = (_done - _speedMark).clamp(0, 1 << 40);
      _speedMark = _done;
      _speed = _speed == 0 ? delta.toDouble() : _speed * 0.7 + delta * 0.3;
      _notify();
    });
  }

  void _stopSpeedTimer() {
    _speedTimer?.cancel();
    _speedTimer = null;
    _speed = 0;
  }

  /// Stops the download and keeps what has arrived.
  void pause() {
    if (_op == null || _phase != EdgePhase.downloading) return;
    _op!.cancel();
  }

  /// Stops the download or set-up and deletes its files.
  Future<void> cancelInstall() async {
    if (_op != null) {
      _cancelRequested = true;
      _op!.cancel();
      return;
    }
    await _dropStaging();
    _set(
      _installed != null
          ? EdgePhase.stopped
          : (_req?.supported ?? true)
          ? EdgePhase.notInstalled
          : EdgePhase.unsupported,
    );
    unawaited(refreshDiskUsage());
  }

  Future<void> _dropStaging() async {
    try {
      if (await _stagingRoot.exists()) {
        await _stagingRoot.delete(recursive: true);
      }
    } catch (_) {}
    _done = 0;
    _total = 0;
  }

  /// Retries whatever failed.
  Future<void> retry() async {
    switch (_failedDuring) {
      case EdgePhase.starting:
        await start();
      default:
        await install();
    }
  }

  // ---------------------------------------------------------------- running

  /// Follows the engine choice: loads the model when wanted, unloads it
  /// when not.
  set wantRunning(bool v) {
    if (_wantRunning == v) return;
    _wantRunning = v;
    if (v && (_phase == EdgePhase.stopped)) {
      unawaited(_startSafely());
    } else if (!v &&
        (_phase == EdgePhase.ready || _phase == EdgePhase.starting)) {
      unawaited(stop());
    }
    _notify();
  }

  Future<void> _startSafely() async {
    try {
      await start();
    } catch (_) {}
  }

  /// Loads the model; resolves with its URL.
  Future<Uri> start() {
    final s = _starting;
    if (s != null) return s;
    final f = _starting = _start();
    f.whenComplete(() => _starting = null).ignore();
    return f;
  }

  Future<Uri> _start() async {
    final dir = modelDir;
    if (dir == null) throw EdgeException(EdgeFailure.unknown, 'not installed');
    final ready = _server?.base;
    if (ready != null && _phase == EdgePhase.ready) return ready;
    _set(EdgePhase.starting);
    try {
      final reqs = await File('${dir.path}/requirements-server.txt')
          .readAsString();
      if (!await runtime.isReadyFor(reqs)) {
        // The runtime was removed or damaged: set it up again.
        _stage = 'python';
        _set(EdgePhase.settingUp);
        final token = _op = EdgeCancelToken();
        try {
          await runtime.install(
            dir,
            cancel: token,
            progress: (s, frac, detail) {
              _stage = s;
              _stageFraction = frac;
              _stageDetail = detail;
              _notify();
            },
          );
        } finally {
          _op = null;
        }
        _set(EdgePhase.starting);
      }
      final server = _server ??= _serverFactory(runtime, dir, serverLog);
      await _exitSub?.cancel();
      _exitSub = server.exited.listen(_onServerExit);
      final base = await server.start();
      _memoryGib = (await server.health())?.peakMemoryGib;
      _set(EdgePhase.ready);
      return base;
    } catch (e) {
      _fail(EdgePhase.starting, e);
      rethrow;
    }
  }

  void _onServerExit(int code) {
    _log.warn('server exited with $code');
    _memoryGib = null;
    if (_phase != EdgePhase.ready) return;
    // Restart once; a second crash within a minute is shown to the user.
    final last = _lastCrashRestart;
    if (_wantRunning &&
        (last == null ||
            DateTime.now().difference(last) > const Duration(minutes: 1))) {
      _lastCrashRestart = DateTime.now();
      unawaited(_startSafely());
    } else {
      _fail(
        EdgePhase.starting,
        EdgeException(EdgeFailure.server, 'exit $code'),
      );
    }
  }

  /// Unloads the model and frees its memory.
  Future<void> stop() async {
    await _stopServer();
    if (_installed != null &&
        (_phase == EdgePhase.ready ||
            _phase == EdgePhase.starting ||
            _phase == EdgePhase.failed)) {
      _set(EdgePhase.stopped);
    }
  }

  Future<void> _stopServer() async {
    final s = _server;
    _server = null;
    await _exitSub?.cancel();
    _exitSub = null;
    _memoryGib = null;
    await s?.stop();
  }

  /// The model's URL, loading it first if it is installed but not loaded.
  Future<Uri> ensureRunning() async {
    final e = endpoint;
    if (e != null) return e;
    if (_installed == null) {
      throw EdgeException(EdgeFailure.unknown, 'not installed');
    }
    if (_phase == EdgePhase.settingUp || _phase == EdgePhase.downloading) {
      throw EdgeException(EdgeFailure.unknown, 'busy');
    }
    return start();
  }

  // ----------------------------------------------------------------- update

  /// Looks for a newer snapshot on the Hub.
  Future<void> checkForUpdate() async {
    if (_checking || _installed == null) return;
    _checking = true;
    _notify();
    try {
      _latest = await hub.snapshot();
      _checkedAt = DateTime.now();
    } catch (e) {
      _log.warn('update check failed: $e');
    } finally {
      _checking = false;
      _notify();
    }
  }

  Future<void> installUpdate() async {
    final u = update;
    if (u != null) await install(target: u);
  }

  // ----------------------------------------------------------------- remove

  /// Deletes the model, its runtime and logs.
  Future<void> remove() async {
    _op?.cancel();
    _cancelRequested = true;
    await _stopServer();
    try {
      if (await root.exists()) await root.delete(recursive: true);
    } catch (e) {
      _log.warn('remove failed: $e');
    }
    _installed = null;
    _installedAt = null;
    _latest = null;
    _done = _total = 0;
    _set(
      (_req?.supported ?? true)
          ? EdgePhase.notInstalled
          : EdgePhase.unsupported,
    );
    unawaited(refreshDiskUsage());
  }

  /// Opens the install folder in Finder.
  Future<void> reveal() async {
    final dir = modelDir ?? root;
    await Process.run('/usr/bin/open', [
      if (await dir.exists()) dir.path else root.parent.path,
    ]);
  }

  /// Opens the log that explains the last failure.
  Future<void> openLog() async {
    final f =
        _failedDuring == EdgePhase.settingUp ||
            _failedDuring == EdgePhase.downloading
        ? installLog
        : serverLog;
    if (await f.exists()) await Process.run('/usr/bin/open', ['-t', f.path]);
  }

  @override
  void dispose() {
    _disposed = true;
    _op?.cancel();
    _speedTimer?.cancel();
    unawaited(_exitSub?.cancel());
    _server?.dispose();
    super.dispose();
  }
}
