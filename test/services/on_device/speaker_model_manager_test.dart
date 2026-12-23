import 'dart:io';

import 'package:audar/services/edge/edge_hub.dart';
import 'package:audar/services/edge/edge_model_manager.dart';
import 'package:audar/services/edge/speaker_model_manager.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_edge.dart';

void main() {
  late Directory root;
  late FakeSpeakerRuntime runtime;
  late EdgeModelManager edge;
  late FakeEdgeHub hub;
  var requirements = 'nemo-toolkit==3.0.0 --hash=sha256:aa';

  SpeakerModelManager make() => SpeakerModelManager(
        edge: edge,
        hub: hub,
        assets: (key) async => key.endsWith('.txt') ? requirements : 'print("service")',
      );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('audar-speakers-');
    runtime = FakeSpeakerRuntime(Directory('${root.path}/runtime'));
    edge = EdgeModelManager(
      root: root,
      hub: FakeEdgeHub(fakeSnap('a' * 40)),
      runtime: runtime,
      serverFactory: (r, d, l) => FakeEdgeServer(r, d, l),
      probe: const FakeEdgeProbe(),
    );
    hub = FakeEdgeHub(speakerSnap());
    requirements = 'nemo-toolkit==3.0.0 --hash=sha256:aa';
    await edge.init();
  });

  tearDown(() async {
    edge.dispose();
    if (await root.exists()) await root.delete(recursive: true);
  });

  /// The speech model's install leaves its runtime's interpreter in place.
  Future<void> installEdge() async {
    await File(runtime.python).create(recursive: true);
    await edge.install();
  }

  test('needs the on-device model first; offered once it is installed', () async {
    final s = make();
    await s.init();
    expect(s.phase, SpeakerPhase.needsEdge);
    expect(s.connector, isNull);
    await installEdge();
    expect(s.phase, SpeakerPhase.notInstalled);
    expect(s.connector, isNull);
    s.dispose();
  });

  test('installs the pinned weights and locked packages beside the speech runtime', () async {
    await installEdge();
    final s = make();
    await s.init();
    final stages = <String?>[];
    s.addListener(() => stages.add(s.stage));
    await s.install();

    expect(s.phase, SpeakerPhase.ready, reason: '${s.failure}');
    expect(s.isInstalled, isTrue);
    expect(stages.toSet().containsAll(['download', 'packages', 'convert', 'check']), isTrue);
    expect(hub.downloaded, containsAll(['config.yaml', 'model.safetensors']));

    final pip = runtime.uvCalls.firstWhere((a) => a.contains('pip'));
    expect(pip, containsAll(['--target', '--no-deps', '--require-hashes', '--compile-bytecode', '--python']));
    expect(pip[pip.indexOf('--python') + 1], runtime.python, reason: 'the speech model\'s interpreter');
    expect(runtime.pyCalls.map((a) => a[2]), ['convert', 'check']);

    expect(await File('${s.modelDir.path}/model.safetensors').readAsString(), 'fp16');
    expect(await File('${s.modelDir.path}/config.yaml').exists(), isTrue);
    expect(await Directory('${s.siteDir.path}/nemo').exists(), isTrue);
    expect(await Directory('${s.root.path}/staging').exists(), isFalse);
    expect(s.connector, isNotNull);

    // Survives a restart; a different package lock means it must be redone.
    final again = make();
    await again.init();
    expect(again.phase, SpeakerPhase.ready);
    requirements = 'nemo-toolkit==3.1.0 --hash=sha256:bb';
    final changed = make();
    await changed.init();
    expect(changed.phase, SpeakerPhase.notInstalled);
    for (final m in [s, again, changed]) {
      m.dispose();
    }
  });

  test('refuses weights that are not the pinned ones', () async {
    await installEdge();
    hub = FakeEdgeHub(speakerSnap(sha: 'f' * 64));
    final s = make();
    await s.init();
    await s.install();
    expect(s.phase, SpeakerPhase.failed);
    expect(s.failure?.failure, EdgeFailure.integrity);
    expect(runtime.uvCalls, isEmpty, reason: 'nothing installed');
    expect(await Directory('${s.root.path}/staging').exists(), isFalse);
    s.dispose();
  });

  test('a failed check leaves nothing half-installed; retry installs again', () async {
    await installEdge();
    runtime.failCheck = true;
    final s = make();
    await s.init();
    await s.install();
    expect(s.phase, SpeakerPhase.failed);
    expect(s.failedDuring, SpeakerPhase.installing);
    expect(s.isInstalled, isFalse);
    expect(await s.modelDir.exists(), isFalse);
    runtime.failCheck = false;
    await s.retry();
    expect(s.phase, SpeakerPhase.ready);
    s.dispose();
  });

  test('remove deletes only the speaker files; removing the speech model removes them too', () async {
    await installEdge();
    final s = make();
    await s.init();
    await s.install();
    await s.remove();
    expect(s.phase, SpeakerPhase.notInstalled);
    expect(await s.root.exists(), isFalse);
    expect(edge.isInstalled, isTrue, reason: 'the speech model stays');

    await s.install();
    expect(s.phase, SpeakerPhase.ready);
    await edge.remove();
    expect(s.isInstalled, isFalse);
    expect(s.phase, SpeakerPhase.needsEdge);
    s.dispose();
  });
}
