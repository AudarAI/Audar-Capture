import 'dart:io';

import 'package:audar/app/app_services.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/meetings/live_transcriber.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:audar/services/stt/edge_stt_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_edge.dart';
import '../support/fake_permissions.dart';

class _NoLinks implements DeepLinks {
  @override
  Stream<Uri> get links => const Stream.empty();
}

/// The stored spoken languages reach each engine as the value it takes:
/// the cloud socket's `language` and the on-device model's `mode`.
void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('speech-lang'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  AppServices create(
    WidgetTester tester,
    FakeAudarServer server, {
    Map<String, Map<String, String>> config = const {},
  }) => AppServices.create(
    backend: MemoryConfigBackend({...signedInAudarConfig(), ...config}),
    audarHttp: signedInAudarHttp().request,
    audarConnector: server.connect,
    platform: HotkeyPlatform.mac,
    systemLocale: 'en_GB',
    clock: () => tester.binding.clock.now(),
    edge: fakeEdgeManager(Directory('${root.path}/edge')),
    deepLinks: _NoLinks(),
    meetingsDir: Directory('${root.path}/meetings'),
    liveTranslateDir: Directory('${root.path}/lt'),
    clipboardDir: Directory('${root.path}/clipboard'),
    permissions: FakePermissions(
      microphone: PermissionState.granted,
      accessibility: true,
    ),
  );

  Future<Uri> connectedUrl(
    WidgetTester tester,
    AppServices s,
    FakeAudarServer server,
  ) async {
    final session = s.dictation.createSession('sid', 'pcm') as AudarSttSession;
    final before = server.sockets.length;
    await tester.runAsync(() async {
      // Resolves once the socket is open (the fake never sends `ready`).
      await session
          .start(const {})
          .timeout(const Duration(seconds: 2), onTimeout: () {});
    });
    await session.cancel();
    expect(server.sockets.length, before + 1);
    return server.last.url;
  }

  testWidgets(
    'cloud dictation sends the chosen language and omits it for automatic',
    (tester) async {
      final server = FakeAudarServer();
      final s = create(tester, server);
      expect(s.settings.speechEngine, 'cloud');

      expect(
        (await connectedUrl(
          tester,
          s,
          server,
        )).queryParameters.containsKey('language'),
        isFalse,
      );

      s.settings.speechLanguages = const ['ar'];
      expect(
        (await connectedUrl(tester, s, server)).queryParameters['language'],
        'ar',
      );

      s.settings.speechLanguages = const ['en'];
      expect(
        (await connectedUrl(tester, s, server)).queryParameters['language'],
        'en',
      );

      // Two languages: the cloud takes one, so it falls back to detection.
      s.settings.speechLanguages = const ['ar', 'en'];
      expect(
        (await connectedUrl(
          tester,
          s,
          server,
        )).queryParameters.containsKey('language'),
        isFalse,
      );
      expect(
        s.settings.speechEngine,
        'cloud',
        reason: 'the engine is never switched to fit',
      );
      s.settings.store.flush();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('meeting live text and Live Translation use the cloud language', (
    tester,
  ) async {
    final server = FakeAudarServer();
    final s = create(tester, server)..settings.speechLanguages = const ['zh'];
    final live =
        s.meetingRecorder.liveTranscriber(() => 0) as MeetingLiveTranscriber;
    expect(live.language, 'zh');
    final translator = s.liveTranslate.translator('en-US', () => 0);
    expect(translator.sourceLanguage, 'zh');
    translator.dispose();

    s.settings.speechLanguages = const [];
    expect(
      (s.meetingRecorder.liveTranscriber(
        () => 0,
      ) as MeetingLiveTranscriber).language,
      isNull,
    );
    final auto = s.liveTranslate.translator('en-US', () => 0);
    expect(auto.sourceLanguage, isNull);
    auto.dispose();
    s.settings.store.flush();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('on-device dictation gets the matching model mode', (
    tester,
  ) async {
    final server = FakeAudarServer();
    final s = create(tester, server)..settings.speechEngine = 'edge';
    String mode() => (s.dictation.createSession(
      'sid',
      'pcm',
    ) as EdgeSttSession).options.mode;

    expect(mode(), 'auto');
    s.settings.speechLanguages = const ['ar'];
    expect(mode(), 'ar');
    s.settings.speechLanguages = const ['en'];
    expect(mode(), 'en');
    s.settings.speechLanguages = const ['ar-gulf'];
    expect(mode(), 'emirati');
    s.settings.speechLanguages = const ['ar', 'en'];
    expect(mode(), 'auto', reason: 'mixed Arabic and English');
    s.settings.speechLanguages = const ['ja'];
    expect(
      mode(),
      'auto',
      reason: 'unsupported → automatic, still on this Mac',
    );
    expect(s.settings.speechEngine, 'edge');
    s.settings.store.flush();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'an existing install keeps its languages after the move to the new key',
    (tester) async {
      final server = FakeAudarServer();
      final s = create(
        tester,
        server,
        config: {
          'connection': {'audarLanguage': 'ar'},
          'speech': {'engine': 'edge', 'edgeMode': 'en'},
        },
      );
      // On-device was selected, so its mode is what carries over.
      expect(s.settings.speechLanguages, ['en']);
      expect(s.settings.store.has('speech', 'languages'), isTrue);
      expect(
        (s.dictation.createSession(
          'sid',
          'pcm',
        ) as EdgeSttSession).options.mode,
        'en',
      );
      s.settings.store.flush();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
