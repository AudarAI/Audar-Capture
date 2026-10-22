import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:speakly/app/app_services.dart';
import 'package:speakly/core/config/user_config.dart';
import 'package:speakly/core/hotkeys/blacklist.dart';
import 'package:speakly/platform/platform_services.dart';
import 'package:speakly/services/auth/audar_auth.dart';
import 'package:speakly/services/stt/audar_stt_session.dart';
import 'package:speakly/services/stt/stt_session.dart';
import 'package:speakly/ui/speakly_app.dart';

import '../support/fake_audar_server.dart';
import '../support/fake_flow_server.dart';

class _Opener implements UrlOpener {
  final opened = <Uri>[];
  @override
  Future<void> open(Uri url) async => opened.add(url);
}

class _Links implements DeepLinks {
  final ctl = StreamController<Uri>.broadcast();
  @override
  Stream<Uri> get links => ctl.stream;
}

void main() {
  late FakeAudarHttp http;
  late _Opener opener;
  late _Links links;

  setUp(() {
    http = FakeAudarHttp()
      ..on('POST /v1/auth/exchange',
          (_, _) => FakeAudarHttp.ok({'access_token': 'at-1', 'expires_in': 300, 'refresh_token': 'rt-1'}))
      ..on('POST /v1/account/sync', (_, _) => FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}))
      ..on('GET /v1/account/me', (_, _) => FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}))
      ..on('GET /v1/account/balance', (_, _) => FakeAudarHttp.ok({'currency': 'USD', 'balance': 12.5}));
    opener = _Opener();
    links = _Links();
  });

  Future<AppServices> pumpApp(WidgetTester tester, {Map<String, Map<String, String>> config = const {}}) async {
    final services = AppServices.create(
      backend: MemoryConfigBackend({...config}),
      connector: FakeFlowServer().connect,
      audarHttp: http.request,
      audarConnector: FakeAudarServer().connect,
      urlOpener: opener,
      deepLinks: links,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SpeaklyApp(services: services));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    return services;
  }

  Future<void> reveal(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
    await tester.pump();
  }

  testWidgets('backend switch is persisted and picks the session per utterance', (tester) async {
    final s = await pumpApp(tester);
    expect(s.dictation.createSession('sid', 'pcm'), isA<SttSession>());

    await reveal(tester, find.byKey(const Key('stt-backend')));
    await tester.tap(find.byKey(const Key('stt-backend')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audar').last);
    await tester.pumpAndSettle();

    expect(s.settings.sttBackend, 'audar');
    expect(s.settings.store.get('connection', 'sttBackend'), 'audar');
    final session = s.dictation.createSession('sid', 'pcm');
    expect(session, isA<AudarSttSession>());
    expect((session as AudarSttSession).wsBase.toString(), 'wss://api.staging.audarai.com');
    s.settings.store.flush();
  });

  testWidgets('API base and language fields', (tester) async {
    final s = await pumpApp(tester);
    await reveal(tester, find.byKey(const Key('audar-language')));
    await tester.enterText(find.byKey(const Key('audar-api-base')), 'http://localhost:8080 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.enterText(find.byKey(const Key('audar-language')), 'zh');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(s.settings.audarApiBase, 'http://localhost:8080');
    expect(s.settings.audarWsBase.toString(), 'ws://localhost:8080');
    expect(s.settings.audarLanguage, 'zh');
    s.settings.store.flush();
  });

  testWidgets('sign in → signing in → signed in (email, balance) → sign out', (tester) async {
    final s = await pumpApp(tester);
    await reveal(tester, find.byKey(const Key('audar-sign-in')));
    expect(find.text('Not signed in to Audar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('audar-sign-in')));
    await tester.pump();
    expect(find.byKey(const Key('audar-cancel-sign-in')), findsOneWidget);
    expect(find.text('Finish signing in in your browser…'), findsOneWidget);
    final returnTo = Uri.parse(opener.opened.single.queryParameters['return_to']!);

    links.ctl.add(Uri.parse('speakly://auth/callback').replace(
        queryParameters: {'state': returnTo.queryParameters['state']!, 'transfer_code': 'tc-1'}));
    await tester.pump();
    await tester.pump();
    expect(s.audarAuth.status, AudarAuthStatus.signedIn);
    expect(find.text('Signed in as ada@audar.ai'), findsOneWidget);
    expect(find.text('Balance: 12.50 USD'), findsOneWidget);

    await tester.tap(find.byKey(const Key('audar-sign-out')));
    await tester.pump();
    expect(find.byKey(const Key('audar-sign-in')), findsOneWidget);
    expect(opener.opened.last.path, '/v1/auth/logout');
    s.settings.store.flush();
  });

  testWidgets('sign-in failure shows a notice; cancel returns to signed out', (tester) async {
    final s = await pumpApp(tester);
    await reveal(tester, find.byKey(const Key('audar-sign-in')));
    await tester.tap(find.byKey(const Key('audar-sign-in')));
    await tester.pump();
    final state = Uri.parse(opener.opened.single.queryParameters['return_to']!).queryParameters['state']!;
    links.ctl.add(Uri.parse('speakly://auth/callback?state=$state&error=access_denied&error_description=denied'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Audar sign-in failed: denied'), findsOneWidget);
    expect(find.byKey(const Key('audar-sign-in')), findsOneWidget);

    await tester.tap(find.byKey(const Key('audar-sign-in')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('audar-cancel-sign-in')));
    await tester.pump();
    expect(find.byKey(const Key('audar-sign-in')), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5)); // let the SnackBar go
    s.settings.store.flush();
  });

  testWidgets('a stored session shows as signed in at startup', (tester) async {
    final creds = AudarCredentials(
      accessToken: 'at-0',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      refreshToken: 'rt-0',
      email: 'ada@audar.ai',
    );
    final s = await pumpApp(tester, config: {
      'audarAuth': {'credentials': creds.toJson()},
    });
    await reveal(tester, find.byKey(const Key('audar-sign-out')));
    expect(find.text('Signed in as ada@audar.ai'), findsOneWidget);
    expect(http.routesCalled, containsAll(['GET /v1/account/me', 'GET /v1/account/balance']));
    s.settings.store.flush();
  });
}
