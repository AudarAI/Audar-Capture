import 'dart:async';
import 'dart:convert';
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

  SpeakerModelManager make({
    ServiceStarter? startService,
    Duration idleStop = const Duration(seconds: 60),
  }) => SpeakerModelManager(
    edge: edge,
    hub: hub,
    assets: (key) async =>
        key.endsWith('.txt') ? requirements : 'print("service")',
    startService: startService,
    idleStop: idleStop,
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

  test(
    'needs the on-device model first; offered once it is installed',
    () async {
      final s = make();
      await s.init();
      expect(s.phase, SpeakerPhase.needsEdge);
      expect(s.connector, isNull);
      await installEdge();
      expect(s.phase, SpeakerPhase.notInstalled);
      expect(s.connector, isNull);
      s.dispose();
    },
  );

  test(
    'installs the pinned weights and locked packages beside the speech runtime',
    () async {
      await installEdge();
      final s = make();
      await s.init();
      final stages = <String?>[];
      s.addListener(() => stages.add(s.stage));
      await s.install();

      expect(s.phase, SpeakerPhase.ready, reason: '${s.failure}');
      expect(s.isInstalled, isTrue);
      expect(
        stages.toSet().containsAll([
          'download',
          'packages',
          'convert',
          'check',
        ]),
        isTrue,
      );
      expect(hub.downloaded, containsAll(['config.yaml', 'model.safetensors']));

      final pip = runtime.uvCalls.firstWhere((a) => a.contains('pip'));
      expect(
        pip,
        containsAll([
          '--target',
          '--no-deps',
          '--require-hashes',
          '--compile-bytecode',
          '--python',
        ]),
      );
      expect(
        pip[pip.indexOf('--python') + 1],
        runtime.python,
        reason: 'the speech model\'s interpreter',
      );
      expect(runtime.pyCalls.map((a) => a[2]), ['convert', 'check']);

      expect(
        await File('${s.modelDir.path}/model.safetensors').readAsString(),
        'fp16',
      );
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
    },
  );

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

  test(
    'a failed check leaves nothing half-installed; retry installs again',
    () async {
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
    },
  );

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

  group('keeping the service warm during a call', () {
    late _FakeService service;

    Future<SpeakerModelManager> installed() async {
      await installEdge();
      service = _FakeService();
      final m = make(
        startService: service.start,
        idleStop: const Duration(milliseconds: 300),
      );
      await m.init();
      await m.install();
      expect(m.isInstalled, isTrue, reason: '${m.failure}');
      return m;
    }

    Future<void> until(bool Function() ok) async {
      for (var i = 0; i < 100 && !ok(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    tearDown(() => service.closeAll());

    test(
      'loads while a meeting app has the microphone and stops after it leaves',
      () async {
        final m = await installed();
        m.keepWarm(true);
        await until(() => m.phase == SpeakerPhase.running);
        expect(m.phase, SpeakerPhase.running);
        expect(service.starts, 1);

        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(
          service.kills,
          0,
          reason: 'kept while the call is on, past the idle time',
        );

        m.keepWarm(false);
        await until(() => service.kills == 1);
        expect(
          service.kills,
          1,
          reason: 'stopped after the idle time once the call ended',
        );
        m.dispose();
      },
    );

    test('turning it on twice starts one service', () async {
      final m = await installed();
      m.keepWarm(true);
      m.keepWarm(true);
      await until(() => m.phase == SpeakerPhase.running);
      expect(service.starts, 1);
      m.keepWarm(false);
      m.dispose();
    });

    test('does nothing when speaker labels are not installed', () async {
      await installEdge();
      service = _FakeService();
      final m = make(startService: service.start);
      await m.init();
      m.keepWarm(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(service.starts, 0);
      m.dispose();
    });
  });
}

/// A stand-in for the Python service: answers `/health` on the port it is given.
class _FakeService {
  var starts = 0;
  var kills = 0;
  final _servers = <HttpServer>[];

  Future<Process> start(
    String executable,
    List<String> args, {
    Map<String, String>? environment,
    String? workingDirectory,
  }) async {
    starts++;
    final port = int.parse(args[3]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _servers.add(server);
    server.listen((req) {
      req.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'status': 'ok'}));
      unawaited(req.response.close());
    });
    return _FakeProcess(() {
      kills++;
      unawaited(server.close(force: true));
    });
  }

  Future<void> closeAll() async {
    for (final s in _servers) {
      await s.close(force: true);
    }
  }
}

class _FakeProcess implements Process {
  _FakeProcess(this._onKill);
  final void Function() _onKill;
  final _exit = Completer<int>();

  @override
  Future<int> get exitCode => _exit.future;
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  IOSink get stdin => throw UnimplementedError();
  @override
  int get pid => 4242;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (_exit.isCompleted) return false;
    _onKill();
    _exit.complete(0);
    return true;
  }
}
