import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/log/logger.dart';
import '../meetings/on_device/diarizer_client.dart';
import 'edge_hub.dart';
import 'edge_model_manager.dart';

const _log = Logger('speakers');

/// The speaker model: who speaks when, for on-device meeting transcripts.
const speakerRepo = 'audarai/Audar-Diarization-V1';
const speakerModelName = 'Audar-Diarization-V1';
const speakerModelPage = 'https://huggingface.co/$speakerRepo';

/// Pinned so the weights can't change under an installed app.
const speakerRevision = '230e5afed3f87637c12c8fb819dd0be9b1ddf6cb';
const speakerWeightsSha256 =
    '86444dd50d63cad3875ef3aab679ebc842466511c49753f9869b8e4ad5395cba';

/// What an install downloads (the fp32 weights and the packages) and what
/// stays on disk (packages and half-precision weights), measured.
const speakerDownloadBytes = 1100 * 1000 * 1000;
const speakerInstallBytes = 1000 * 1000 * 1000;

bool _speakerFileWanted(String p) =>
    p == 'config.yaml' || p == 'model.safetensors';

enum SpeakerPhase {
  /// The on-device speech model (whose runtime this builds on) isn't installed.
  needsEdge,
  notInstalled,
  installing,

  /// Installed, not running.
  ready,
  starting,
  running,
  failed,
}

/// Reads an asset; swapped out in tests.
typedef AssetText = Future<String> Function(String key);

/// Installs, runs and removes the speaker model.
///
/// It runs on the on-device speech model's Python runtime: the extra packages
/// it needs live in their own folder ([siteDir]) placed in front of that
/// runtime's, pinned by version and hash, so installing or removing speaker
/// labels never changes the speech model's environment.
///
/// Starts the speaker service process (`Process.start` without the parent's environment).
typedef ServiceStarter = Future<Process> Function(
  String executable,
  List<String> args, {
  Map<String, String>? environment,
  String? workingDirectory,
});

/// Layout under `<edge root>/speakers/`: `model/` (config + fp16 weights),
/// `site/` (packages), `speaker_service.py`, `state.json`; logs in
/// `<edge root>/logs/`.
class SpeakerModelManager extends ChangeNotifier {
  SpeakerModelManager({
    required this.edge,
    EdgeHub? hub,
    AssetText? assets,
    this.idleStop = const Duration(seconds: 60),
    this.startTimeout = const Duration(minutes: 3),
    this.connectOverride,
    ServiceStarter? startService,
  }) : _startProcess = startService ?? _defaultStart,
       hub =
           hub ??
           EdgeHub(
             repo: speakerRepo,
             wanted: _speakerFileWanted,
             required: const ['config.yaml', 'model.safetensors'],
           ),
       _assets = assets ?? rootBundle.loadString {
    edge.addListener(_onEdge);
  }

  final EdgeModelManager edge;
  final EdgeHub hub;
  final AssetText _assets;

  /// Replaces the real service (tests).
  final DiarizerConnector? connectOverride;

  /// Starts the service process; a fake in tests.
  final ServiceStarter _startProcess;
  static Future<Process> _defaultStart(
    String executable,
    List<String> args, {
    Map<String, String>? environment,
    String? workingDirectory,
  }) => Process.start(
    executable,
    args,
    environment: environment,
    workingDirectory: workingDirectory,
    includeParentEnvironment: false,
  );

  /// The service stops this long after the last meeting used it.
  final Duration idleStop;
  final Duration startTimeout;

  Directory get root => Directory('${edge.root.path}/speakers');
  Directory get modelDir => Directory('${root.path}/model');
  Directory get siteDir => Directory('${root.path}/site');
  Directory get _staging => Directory('${root.path}/staging');
  File get _state => File('${root.path}/state.json');
  File get _script => File('${root.path}/speaker_service.py');
  File get installLog => File('${edge.root.path}/logs/speakers-install.log');
  File get serviceLog => File('${edge.root.path}/logs/speakers.log');

  SpeakerPhase _phase = SpeakerPhase.needsEdge;
  SpeakerPhase get phase => _phase;
  bool _installed = false;
  bool get isInstalled => _installed;

  EdgeException? _failure;
  EdgeException? get failure => _failure;
  SpeakerPhase? _failedDuring;
  SpeakerPhase? get failedDuring => _failedDuring;

  /// Install stage: download, packages, convert, check.
  String? stage;
  int doneBytes = 0, totalBytes = 0;

  EdgeCancelToken? _op;
  Process? _process;
  Uri? _base;
  Future<Uri>? _starting;
  int _users = 0;
  Timer? _idleTimer;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _set(SpeakerPhase p) {
    _phase = p;
    if (p != SpeakerPhase.failed) {
      _failure = null;
      _failedDuring = null;
    }
    _notify();
  }

  void _fail(SpeakerPhase during, Object e) {
    _failure = edgeFailureFrom(e);
    _failedDuring = during;
    _log.warn('${during.name} failed: $_failure');
    _phase = SpeakerPhase.failed;
    _notify();
  }

  /// Whether the speech model's runtime is there to build on.
  bool get _edgeReady =>
      edge.isInstalled && File(edge.runtime.python).existsSync();

  // ------------------------------------------------------------------ state

  Future<void> init() async {
    try {
      if (await _state.exists()) {
        final j = jsonDecode(await _state.readAsString()) as Map;
        _installed =
            j['revision'] == speakerRevision &&
            j['requirements'] == await _requirementsHash() &&
            await File('${modelDir.path}/model.safetensors').exists();
      }
    } catch (e) {
      _log.warn('unreadable state: $e');
      _installed = false;
    }
    _syncPhase();
  }

  Future<String> _requirementsHash() async => sha256
      .convert(
        utf8.encode(await _assets('assets/on_device/speaker-requirements.txt')),
      )
      .toString();

  void _syncPhase() {
    if (_op != null || _phase == SpeakerPhase.failed) return _notify();
    if (_process != null) return;
    if (!_edgeReady) {
      _set(SpeakerPhase.needsEdge);
    } else {
      _set(_installed ? SpeakerPhase.ready : SpeakerPhase.notInstalled);
    }
  }

  void _onEdge() {
    // Removing the speech model removes its folder, this one included.
    if (!edge.isInstalled && _installed) {
      _installed = false;
      unawaited(_stopService());
      if (_phase == SpeakerPhase.failed) _phase = SpeakerPhase.needsEdge;
    }
    if (_phase == SpeakerPhase.needsEdge ||
        _phase == SpeakerPhase.notInstalled ||
        _phase == SpeakerPhase.ready) {
      _syncPhase();
    }
  }

  // ---------------------------------------------------------------- install

  Future<void> install() async {
    if (_op != null || !_edgeReady) return;
    final token = _op = EdgeCancelToken();
    stage = 'download';
    doneBytes = 0;
    totalBytes = 0;
    _set(SpeakerPhase.installing);
    await installLog.parent.create(recursive: true);
    final log = installLog.openWrite(mode: FileMode.write);
    log.writeln(
      '[${DateTime.now().toIso8601String()}] installing $speakerModelName @ $speakerRevision',
    );
    try {
      final free = await EdgeSystemProbe.freeBytes(edge.root);
      if (free > 0 && free < speakerInstallBytes + 600 * 1024 * 1024) {
        throw EdgeException(EdgeFailure.diskFull, '$speakerInstallBytes');
      }
      await _stopService();
      if (await _staging.exists()) await _staging.delete(recursive: true);
      final stageModel = Directory('${_staging.path}/model');
      final stageSite = Directory('${_staging.path}/site');
      await stageModel.create(recursive: true);

      // 1. Weights, from the pinned revision, checked against the pinned hash.
      final snap = await hub.snapshot(revision: speakerRevision, cancel: token);
      final weights = snap.files.firstWhere(
        (f) => f.path == 'model.safetensors',
      );
      if (snap.revision != speakerRevision ||
          weights.sha256 != speakerWeightsSha256) {
        throw EdgeException(
          EdgeFailure.integrity,
          'unexpected revision of $speakerRepo',
        );
      }
      totalBytes = snap.totalBytes;
      for (final f in snap.files) {
        token.throwIfCancelled();
        await hub.download(
          f,
          snap.revision,
          File('${_staging.path}/download/${f.path}'),
          cancel: token,
          onBytes: (d) {
            doneBytes = (doneBytes + d).clamp(0, totalBytes);
            _notify();
          },
        );
      }

      // 2. Packages, layered over the speech model's runtime.
      stage = 'packages';
      _notify();
      final reqs = File('${_staging.path}/speaker-requirements.txt');
      await reqs.writeAsString(
        await _assets('assets/on_device/speaker-requirements.txt'),
      );
      await edge.runtime.uv(
        [
          'pip',
          'install',
          '--python',
          edge.runtime.python,
          '--target',
          stageSite.path,
          '--no-deps',
          '--require-hashes',
          '--compile-bytecode',
          '--no-config',
          '-r',
          reqs.path,
        ],
        log,
        token,
      );
      await edge.runtime.uv(['cache', 'clean'], log, token).catchError((_) {});

      // 3. Half-precision weights (the download is fp32).
      stage = 'convert';
      _notify();
      await _writeScript(_script);
      await File('${_staging.path}/download/config.yaml')
          .copy('${stageModel.path}/config.yaml');
      await edge.runtime.runPython(
        [
          '-I',
          _script.path,
          'convert',
          '${_staging.path}/download/model.safetensors',
          '${stageModel.path}/model.safetensors',
        ],
        log,
        token,
      );
      await Directory('${_staging.path}/download').delete(recursive: true);

      // 4. Load it once: proves the install and warms the caches so the
      //    first meeting starts quickly.
      stage = 'check';
      _notify();
      await edge.runtime.runPython(
        [
          '-I',
          _script.path,
          'check',
          stageModel.path,
          '--site',
          stageSite.path,
        ],
        log,
        token,
      );

      for (final d in [modelDir, siteDir]) {
        if (await d.exists()) await d.delete(recursive: true);
      }
      await stageModel.rename(modelDir.path);
      await stageSite.rename(siteDir.path);
      await _staging.delete(recursive: true);
      await _state.writeAsString(
        jsonEncode({
          'revision': speakerRevision,
          'requirements': await _requirementsHash(),
          'precision': 'fp16',
          'installedAt': DateTime.now().toIso8601String(),
        }),
      );
      _installed = true;
      _op = null;
      stage = null;
      _set(SpeakerPhase.ready);
      _log.info('installed $speakerModelName');
      unawaited(edge.refreshDiskUsage());
    } on EdgeCancelled {
      _op = null;
      stage = null;
      await _dropStaging();
      _syncPhase();
    } catch (e) {
      _op = null;
      stage = null;
      log.writeln('failed: $e');
      await _dropStaging();
      _fail(SpeakerPhase.installing, e);
    } finally {
      await log.flush();
      await log.close();
      if (identical(_op, token)) _op = null;
    }
  }

  Future<void> _dropStaging() async {
    try {
      if (await _staging.exists()) await _staging.delete(recursive: true);
    } catch (_) {}
  }

  void cancelInstall() => _op?.cancel();

  /// After a failure: back to ready if it failed to start (the next meeting
  /// tries again), otherwise installs again.
  Future<void> retry() async {
    if (_failedDuring == SpeakerPhase.starting && _installed) {
      _set(SpeakerPhase.ready);
      return;
    }
    _set(SpeakerPhase.notInstalled);
    await install();
  }

  /// Deletes the speaker model and its packages; the speech model is untouched.
  Future<void> remove() async {
    _op?.cancel();
    await _stopService();
    try {
      if (await root.exists()) await root.delete(recursive: true);
    } catch (e) {
      _log.warn('remove failed: $e');
    }
    _installed = false;
    _phase = SpeakerPhase.notInstalled;
    _syncPhase();
    unawaited(edge.refreshDiskUsage());
  }

  Future<void> _writeScript(File f) async {
    await f.parent.create(recursive: true);
    await f.writeAsString(await _assets('assets/on_device/speaker_service.py'));
  }

  Future<void> openLog() async {
    final f = _failedDuring == SpeakerPhase.starting ? serviceLog : installLog;
    if (await f.exists()) await Process.run('/usr/bin/open', ['-t', f.path]);
  }

  // ---------------------------------------------------------------- running

  /// A live session for one meeting; starts the service if needed. Null
  /// when speaker labels are not installed.
  DiarizerConnector? get connector {
    if (connectOverride != null) return connectOverride;
    if (!_installed || !_edgeReady) return null;
    return () async {
      _users++;
      _idleTimer?.cancel();
      try {
        final base = await _ensureRunning();
        final s = await WsDiarizerSession.connect(base);
        return _TrackedSession(s, _release);
      } catch (e) {
        _release();
        rethrow;
      }
    };
  }

  void _release() {
    _users = (_users - 1).clamp(0, 1 << 30);
    _scheduleIdleStop();
  }

  /// Stops the service after [idleStop] unless a meeting or [keepWarm] needs it.
  void _scheduleIdleStop() {
    if (_users > 0 || _warm || _process == null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(idleStop, () => unawaited(_stopService()));
  }

  bool _warm = false;

  /// Keeps the service loaded while [on] (a meeting app has the microphone),
  /// so a meeting started then gets speaker labels from its first lines
  /// instead of after the ~10 s load. Off: the usual idle stop applies once
  /// no meeting uses it. Does nothing unless speaker labels are installed.
  void keepWarm(bool on) {
    if (on == _warm) return;
    _warm = on;
    if (!on) {
      _scheduleIdleStop();
      return;
    }
    if (!_installed || !_edgeReady) return;
    _idleTimer?.cancel();
    unawaited(
      _ensureRunning().then(
        (_) {},
        onError: (Object e) => _log.warn('could not warm the speaker model', e),
      ),
    );
  }

  Future<Uri> _ensureRunning() {
    if (_base != null && _process != null) return Future.value(_base);
    return _starting ??= _startService().whenComplete(() => _starting = null);
  }

  Future<Uri> _startService() async {
    _set(SpeakerPhase.starting);
    try {
      await _writeScript(_script);
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = s.port;
      await s.close();
      await serviceLog.parent.create(recursive: true);
      final log = serviceLog.openWrite(mode: FileMode.write);
      log.writeln(
        '[${DateTime.now().toIso8601String()}] starting on 127.0.0.1:$port',
      );
      final p = await _startProcess(
        edge.runtime.python,
        [
          '-I',
          _script.path,
          '$pid',
          '$port',
          modelDir.path,
          '--site',
          siteDir.path,
        ],
        environment: edge.runtime.environment(),
        workingDirectory: root.path,
      );
      _process = p;
      p.stdout.transform(utf8.decoder).listen(log.write, onError: (_) {});
      p.stderr.transform(utf8.decoder).listen(log.write, onError: (_) {});
      var exited = false;
      unawaited(
        p.exitCode.then((code) {
          exited = true;
          unawaited(log.flush().then((_) => log.close()).catchError((_) {}));
          if (identical(_process, p)) {
            _log.warn('service exited with $code');
            _process = null;
            _base = null;
            if (_phase == SpeakerPhase.running ||
                _phase == SpeakerPhase.starting) {
              _set(SpeakerPhase.ready);
            }
          }
        }),
      );
      final base = Uri.parse('http://127.0.0.1:$port');
      final deadline = DateTime.now().add(startTimeout);
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 2);
      try {
        while (true) {
          if (exited) {
            throw EdgeException(
              EdgeFailure.server,
              'the speaker service stopped while loading',
            );
          }
          if (DateTime.now().isAfter(deadline)) {
            p.kill();
            throw EdgeException(
              EdgeFailure.server,
              'timed out loading the speaker model',
            );
          }
          try {
            final res = await (await client.getUrl(base.resolve('/health')))
                .close()
                .timeout(const Duration(seconds: 3));
            final body = jsonDecode(await utf8.decodeStream(res)) as Map;
            if (body['status'] == 'ok') break;
            if (body['status'] == 'error') {
              p.kill();
              throw EdgeException(EdgeFailure.server, '${body['detail']}');
            }
          } on EdgeException {
            rethrow;
          } catch (_) {}
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      } finally {
        client.close(force: true);
      }
      _base = base;
      _set(SpeakerPhase.running);
      _log.info('service ready on $base');
      return base;
    } catch (e) {
      _process?.kill();
      _process = null;
      _fail(SpeakerPhase.starting, e);
      rethrow;
    }
  }

  Future<void> _stopService() async {
    _idleTimer?.cancel();
    final p = _process;
    _process = null;
    _base = null;
    if (p == null) return;
    p.kill(ProcessSignal.sigterm);
    await p.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        p.kill(ProcessSignal.sigkill);
        return -9;
      },
    );
    if (_phase == SpeakerPhase.running || _phase == SpeakerPhase.starting) {
      _set(SpeakerPhase.ready);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    edge.removeListener(_onEdge);
    _op?.cancel();
    _idleTimer?.cancel();
    _process?.kill(ProcessSignal.sigterm);
    super.dispose();
  }
}

/// Releases the service when the meeting's session ends.
class _TrackedSession implements DiarizerSession {
  _TrackedSession(this._inner, this._onClose);
  final DiarizerSession _inner;
  final void Function() _onClose;
  bool _closed = false;

  @override
  Stream<DiarizerFrames> get frames => _inner.frames;

  @override
  void add(Uint8List pcm) => _inner.add(pcm);

  @override
  Future<void> finish() => _inner.finish();

  @override
  Future<void> close() async {
    await _inner.close();
    if (!_closed) {
      _closed = true;
      _onClose();
    }
  }
}
