import 'dart:async';
import 'dart:io';

import 'package:audar/services/edge/edge_hub.dart';
import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:audar/services/edge/edge_runtime.dart';
import 'package:audar/services/edge/edge_server.dart';
import 'package:audar/services/edge/speaker_model_manager.dart';

/// Fakes for the on-device model: no network, no Python, no processes.
EdgeSnapshot fakeSnap(String rev, {String weights = 'w1'}) => EdgeSnapshot(
  revision: rev,
  files: [
    const EdgeFile(path: 'requirements-server.txt', size: 4, gitSha1: 'r'),
    EdgeFile(path: 'weights/model.safetensors', size: 10, sha256: weights),
  ],
);

class FakeEdgeHub extends EdgeHub {
  FakeEdgeHub(this.snap);
  EdgeSnapshot snap;
  final downloaded = <String>[];
  Completer<void>? gate;
  EdgeException? failWith;

  @override
  Future<EdgeSnapshot> snapshot({
    String revision = 'main',
    EdgeCancelToken? cancel,
  }) async => snap;

  @override
  Future<void> download(
    EdgeFile file,
    String revision,
    File dest, {
    required void Function(int delta) onBytes,
    required EdgeCancelToken cancel,
  }) async {
    if (failWith != null) throw failWith!;
    if (gate != null) {
      final c = Completer<void>();
      cancel.onCancel(() => c.isCompleted ? null : c.complete());
      await Future.any([gate!.future, c.future]);
      cancel.throwIfCancelled();
    }
    await dest.parent.create(recursive: true);
    await dest.writeAsString('x' * file.size);
    onBytes(file.size);
    downloaded.add(file.path);
  }
}

class FakeEdgeRuntime extends EdgeRuntime {
  FakeEdgeRuntime(super.d);
  int installs = 0;
  bool ready = false;

  @override
  Future<bool> isReadyFor(String requirements) async => ready;

  @override
  Future<void> install(
    Directory modelDir, {
    required void Function(String stage, double? fraction, String? detail)
    progress,
    required EdgeCancelToken cancel,
  }) async {
    installs++;
    progress('packages', 0.5, 'torch');
    ready = true;
  }
}

class FakeEdgeServer extends EdgeServer {
  FakeEdgeServer(EdgeRuntime rt, Directory dir, File log)
    : super(runtime: rt, modelDir: dir, logFile: log);
  static int starts = 0, stops = 0;
  Uri? _b;
  @override
  Uri? get base => _b;
  @override
  bool get running => _b != null;
  @override
  Future<Uri> start({
    Duration timeout = const Duration(minutes: 4),
    EdgeCancelToken? cancel,
  }) async {
    starts++;
    return _b = Uri.parse('http://127.0.0.1:1');
  }

  @override
  Future<EdgeHealth?> health([Uri? at]) async =>
      const EdgeHealth(ready: true, peakMemoryGib: 2.1);
  @override
  Future<void> stop() async {
    stops++;
    _b = null;
  }
}

class FakeEdgeProbe extends EdgeSystemProbe {
  const FakeEdgeProbe({this.supported = true});
  final bool supported;
  @override
  Future<EdgeRequirements> check(Directory root) async => EdgeRequirements(
    appleSilicon: supported,
    macosOk: true,
    memoryBytes: 16 << 30,
    freeBytes: 100 << 30,
  );
}

/// A manager in [root] wired to the fakes above.
EdgeModelManager fakeEdgeManager(
  Directory root, {
  FakeEdgeHub? hub,
  bool supported = true,
}) => EdgeModelManager(
  root: root,
  hub: hub ?? FakeEdgeHub(fakeSnap('a' * 40)),
  runtime: FakeEdgeRuntime(Directory('${root.path}/runtime')),
  serverFactory: (r, d, l) => FakeEdgeServer(r, d, l),
  probe: FakeEdgeProbe(supported: supported),
);

/// Records the commands the installer runs and fakes their results.
class FakeSpeakerRuntime extends FakeEdgeRuntime {
  FakeSpeakerRuntime(super.d);
  final uvCalls = <List<String>>[];
  final pyCalls = <List<String>>[];
  bool failCheck = false;

  @override
  Future<void> uv(
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) async {
    uvCalls.add(args);
    final t = args.indexOf('--target');
    if (t >= 0) await Directory('${args[t + 1]}/nemo').create(recursive: true);
  }

  @override
  Future<void> runPython(
    List<String> args,
    IOSink log,
    EdgeCancelToken cancel, {
    void Function(String line)? onLine,
  }) async {
    pyCalls.add(args);
    if (args.contains('convert')) await File(args.last).writeAsString('fp16');
    if (args.contains('check') && failCheck) {
      throw EdgeException(EdgeFailure.runtime, 'import nemo failed');
    }
  }
}

/// The speaker model's repository at the pinned revision (or not).
EdgeSnapshot speakerSnap({
  String revision = speakerRevision,
  String sha = speakerWeightsSha256,
}) => EdgeSnapshot(
  revision: revision,
  files: [
    const EdgeFile(path: 'config.yaml', size: 3, gitSha1: 'c'),
    EdgeFile(path: 'model.safetensors', size: 12, sha256: sha),
  ],
);
