import 'dart:async';
import 'dart:io';

import 'package:audar/services/edge/edge_hub.dart';
import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eventually.dart';
import '../support/fake_edge.dart';
import '../support/test_home.dart';

void main() {
  late Directory root;
  late FakeEdgeHub hub;
  late FakeEdgeRuntime rt;

  EdgeModelManager make({bool supported = true}) => EdgeModelManager(
    root: root,
    hub: hub,
    runtime: rt,
    serverFactory: (r, d, l) => FakeEdgeServer(r, d, l),
    probe: FakeEdgeProbe(supported: supported),
  );

  setUp(() {
    root = Directory.systemTemp.createTempSync('edge-mgr');
    hub = FakeEdgeHub(fakeSnap('a' * 40));
    rt = FakeEdgeRuntime(Directory('${root.path}/runtime'));
    FakeEdgeServer.starts = FakeEdgeServer.stops = 0;
  });
  tearDown(() async {
    if (root.existsSync()) await deleteTempDir(root);
  });

  test(
    'fresh install: download, runtime, swap in, then load when wanted',
    () async {
      final m = make();
      await m.init();
      expect(m.phase, EdgePhase.notInstalled);
      m.wantRunning = true;
      final phases = <EdgePhase>{};
      m.addListener(() => phases.add(m.phase));
      await m.install();
      expect(
        phases,
        containsAll([
          EdgePhase.downloading,
          EdgePhase.settingUp,
          EdgePhase.starting,
          EdgePhase.ready,
        ]),
      );
      expect(m.phase, EdgePhase.ready);
      expect(m.endpoint, isNotNull);
      expect(m.memoryGib, 2.1);
      expect(rt.installs, 1);
      expect(
        File('${root.path}/models/${'a' * 40}/weights/model.safetensors')
            .existsSync(),
        isTrue,
      );
      expect(Directory('${root.path}/staging').existsSync(), isFalse);

      // A new manager reads it back as installed.
      final again = make();
      await again.init();
      expect(again.isInstalled, isTrue);
      expect(again.installed!.revision, 'a' * 40);
      expect(again.phase, EdgePhase.stopped);
    },
  );

  test('not wanted: installs but stays unloaded', () async {
    final m = make();
    await m.init();
    await m.install();
    expect(m.phase, EdgePhase.stopped);
    expect(FakeEdgeServer.starts, 0);
    m.wantRunning = true;
    await eventually(() => m.phase == EdgePhase.ready);
    expect(m.phase, EdgePhase.ready);
    m.wantRunning = false;
    await eventually(() => m.phase == EdgePhase.stopped);
    expect(m.phase, EdgePhase.stopped);
    expect(FakeEdgeServer.stops, 1);
  });

  test(
    'pause keeps the partial download, and a restart resumes it as paused',
    () async {
      final m = make();
      await m.init();
      hub.gate = Completer();
      final f = m.install();
      await eventually(() => m.phase == EdgePhase.downloading);
      expect(m.phase, EdgePhase.downloading);
      m.pause();
      await f;
      expect(m.phase, EdgePhase.paused);
      expect(File('${root.path}/staging/snapshot.json').existsSync(), isTrue);

      final again = make();
      await again.init();
      expect(again.phase, EdgePhase.paused);
      hub.gate = null;
      await again.install();
      expect(again.isInstalled, isTrue);
    },
  );

  test('cancel deletes the partial download', () async {
    final m = make();
    await m.init();
    hub.gate = Completer();
    final f = m.install();
    await eventually(() => m.phase == EdgePhase.downloading);
    await m.cancelInstall();
    await f;
    expect(m.phase, EdgePhase.notInstalled);
    expect(Directory('${root.path}/staging').existsSync(), isFalse);
  });

  test('a failed download says why and can be retried', () async {
    final m = make();
    await m.init();
    hub.failWith = EdgeException(EdgeFailure.unavailable, '404');
    await m.install();
    expect(m.phase, EdgePhase.failed);
    expect(m.failure!.failure, EdgeFailure.unavailable);
    expect(m.failedDuring, EdgePhase.downloading);
    hub.failWith = null;
    await m.retry();
    expect(m.isInstalled, isTrue);
  });

  test(
    'updates: only real file changes count, and unchanged files are reused',
    () async {
      final m = make();
      await m.init();
      await m.install();
      hub.downloaded.clear();

      // Same files under a new commit (e.g. a README edit): no update.
      hub.snap = fakeSnap('b' * 40);
      await m.checkForUpdate();
      expect(m.update, isNull);

      hub.snap = fakeSnap('c' * 40, weights: 'w2');
      await m.checkForUpdate();
      expect(m.update, isNotNull);
      expect(m.updateBytes, 10);
      await m.installUpdate();
      expect(m.installed!.revision, 'c' * 40);
      expect(hub.downloaded, ['weights/model.safetensors']);
      expect(
        Directory('${root.path}/models/${'a' * 40}').existsSync(),
        isFalse,
      );
      expect(rt.installs, 1, reason: 'requirements unchanged, runtime kept');
    },
  );

  test('remove deletes everything', () async {
    final m = make();
    await m.init();
    m.wantRunning = true;
    await m.install();
    await m.remove();
    expect(m.phase, EdgePhase.notInstalled);
    expect(m.isInstalled, isFalse);
    expect(root.existsSync(), isFalse);
    expect(m.endpoint, isNull);
  });

  test('an unsupported Mac never downloads', () async {
    final m = make(supported: false);
    await m.init();
    expect(m.phase, EdgePhase.unsupported);
    await m.install();
    expect(hub.downloaded, isEmpty);
  });

  test('ensureRunning loads an installed model on demand', () async {
    final m = make();
    await m.init();
    await m.install();
    expect(m.phase, EdgePhase.stopped);
    final uri = await m.ensureRunning();
    expect(uri.port, 1);
    expect(m.phase, EdgePhase.ready);
  });
}
