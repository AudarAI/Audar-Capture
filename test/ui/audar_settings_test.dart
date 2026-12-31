import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/platform/app_tray.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/services/auth/audar_auth.dart';
import 'package:audar/services/stt/audar_stt_session.dart';
import 'package:audar/ui/audar_app.dart';

import '../support/fake_audar_server.dart';
import '../support/test_home.dart';

class _Opener implements UrlOpener {
  final opened = <Uri>[];
  @override
  Future<void> open(Uri url) async => opened.add(url);
}

class _Tray extends NoAppTray {
  int shown = 0;
  @override
  Future<void> showWindow() async => shown++;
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
  late _Tray tray;

  setUp(() {
    http = FakeAudarHttp()
      ..on(
        'POST /v1/auth/exchange',
        (_, _) => FakeAudarHttp.ok({
          'access_token': 'at-1',
          'expires_in': 300,
          'refresh_token': 'rt-1',
        }),
      )
      ..on(
        'POST /v1/account/sync',
        (_, _) =>
            FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}),
      )
      ..on(
        'GET /v1/account/me',
        (_, _) =>
            FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}),
      )
      ..on(
        'GET /v1/account/balance',
        (_, _) => FakeAudarHttp.ok({'currency': 'USD', 'balance': 12.5}),
      );
    opener = _Opener();
    links = _Links();
    tray = _Tray();
  });

  Future<AppServices> pumpApp(
    WidgetTester tester, {
    Map<String, Map<String, String>> config = const {},
    bool signedIn = true,
  }) async {
    // Never the real ~/.audar.
    final home = TestHome();
    final services = AppServices.create(
      meetingsDir: home.meetings,
      liveTranslateDir: home.liveTranslate,
      clipboardDir: home.clipboard,
      edge: home.edge(),
      permissions: const UngatedPermissions(),
      backend: MemoryConfigBackend({
        if (signedIn) ...signedInAudarConfig(),
        ...config,
      }),
      audarHttp: http.request,
      audarConnector: FakeAudarServer().connect,
      urlOpener: opener,
      deepLinks: links,
      tray: tray,
      platform: HotkeyPlatform.mac,
      systemLocale: 'en_GB',
      clock: () => tester.binding.clock.now(),
    );
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AudarApp(services: services));
    if (services.audarAuth.status == AudarAuthStatus.signedIn) {
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return services;
  }

  Future<void> reveal(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump();
  }

  /// Delivers the browser's return to the pending sign-in.
  void callback(Map<String, String> params) {
    final state = Uri.parse(opener.opened.last.queryParameters['return_to']!)
        .queryParameters['state']!;
    links.ctl.add(
      Uri.parse('audar://auth/callback')
          .replace(queryParameters: {'state': state, ...params}),
    );
  }

  testWidgets(
    'every utterance uses an Audar session; settings apply without restart',
    (tester) async {
      final s = await pumpApp(tester);
      expect(find.byKey(const Key('stt-backend')), findsNothing);
      final session = s.dictation.createSession('sid', 'pcm');
      expect(session, isA<AudarSttSession>());
      expect(
        (session as AudarSttSession).wsBase.toString(),
        'wss://api.audarai.com',
      );
      expect(session.language, isNull);

      s.settings
        ..audarApiBase = 'http://localhost:8080'
        ..speechLanguages = ['zh'];
      final next = s.dictation.createSession('sid', 'pcm') as AudarSttSession;
      expect(next.wsBase.toString(), 'ws://localhost:8080');
      expect(next.language, 'zh');
      s.settings.store.flush();
    },
  );

  // The free-text recognition language field moved to Settings › Spoken
  // languages (test/ui/spoken_language_picker_test.dart).
  testWidgets('API base field', (tester) async {
    final s = await pumpApp(tester);
    await reveal(tester, find.byKey(const Key('audar-api-base')));
    expect(find.byKey(const Key('audar-language')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('audar-api-base')),
      'http://localhost:8080 ',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(s.settings.audarApiBase, 'http://localhost:8080');
    expect(s.settings.audarWsBase.toString(), 'ws://localhost:8080');
    s.settings.store.flush();
  });

  testWidgets(
    'signed out, only the login page shows; signing in opens the app; signing out returns',
    (tester) async {
      final s = await pumpApp(tester, signedIn: false);
      expect(find.text('Voice Beyond Words.'), findsOneWidget);
      expect(find.text('By AudarAI'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);

      await tester.tap(find.byKey(const Key('login-browser')));
      await tester.pump();
      expect(find.byKey(const Key('login-pending')), findsOneWidget);
      expect(opener.opened.single.path, '/v1/auth/login');

      await tester.tap(find.byKey(const Key('login-reopen')));
      await tester.pump();
      expect(opener.opened, hasLength(2));
      expect(opener.opened.last, opener.opened.first);

      callback({'transfer_code': 'tc-1'});
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(s.audarAuth.status, AudarAuthStatus.signedIn);
      expect(tray.shown, 1, reason: 'the app comes forward from the browser');
      expect(find.byKey(const Key('login-browser')), findsNothing);
      // A first sign-in on a fresh install opens the setup guide; skip it.
      expect(find.byKey(const Key('first-run')), findsOneWidget);
      await tester.tap(find.byKey(const Key('first-run-skip')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('first-run')), findsNothing);
      // The account's name is in the account menu in the top bar.
      await tester.tap(find.byKey(const Key('sidebar-account')));
      await tester.pumpAndSettle();
      expect(find.text('Ada'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sidebar-account')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('audar-sign-out')));
      expect(find.text('Signed in as ada@audar.ai'), findsOneWidget);
      expect(find.text('Balance: 12.50 USD'), findsOneWidget);

      await tester.tap(find.byKey(const Key('audar-sign-out')));
      await tester.pump();
      expect(find.byKey(const Key('login-browser')), findsOneWidget);
      expect(opener.opened, hasLength(2)); // no logout page
      s.settings.store.flush();
    },
  );

  testWidgets(
    'a failed sign-in shows the reason on the login page; cancel ends the wait',
    (tester) async {
      final s = await pumpApp(tester, signedIn: false);
      await tester.tap(find.byKey(const Key('login-browser')));
      await tester.pump();
      callback({'error': 'access_denied', 'error_description': 'denied'});
      await tester.pump();
      await tester.pump();
      expect(find.text('Audar sign-in failed: denied'), findsOneWidget);

      await tester.tap(find.byKey(const Key('login-browser')));
      await tester.pump();
      expect(find.byKey(const Key('login-error')), findsNothing);
      await tester.tap(find.byKey(const Key('login-cancel')));
      await tester.pump();
      expect(find.byKey(const Key('login-pending')), findsNothing);
      expect(find.byKey(const Key('login-error')), findsNothing);
      expect(s.audarAuth.status, AudarAuthStatus.signedOut);
      s.settings.store.flush();
    },
  );

  testWidgets('an expired session returns to the login page with a notice', (
    tester,
  ) async {
    final s = await pumpApp(
      tester,
      config: {
        'audarAuth': {
          'credentials': AudarCredentials(
            accessToken: 'at-0',
            expiresAt: DateTime(2000),
            refreshToken: 'rt-0',
          ).toJson(),
        },
      },
    );
    http.on(
      'POST /v1/auth/refresh',
      (_, _) => FakeAudarHttp.fail(401, 'invalid_grant'),
    );
    await expectLater(s.audarAuth.accessToken(), throwsA(anything));
    await tester.pump();
    expect(find.byKey(const Key('login-browser')), findsOneWidget);
    expect(
      find.text('Your Audar session has expired. Please sign in again.'),
      findsOneWidget,
    );
    s.settings.store.flush();
  });

  testWidgets('the server can be changed before signing in', (tester) async {
    final s = await pumpApp(tester, signedIn: false);
    expect(find.text('api.audarai.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('login-server')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('login-server-field')),
      'http://localhost:8080',
    );
    await tester.tap(find.byKey(const Key('login-server-save')));
    await tester.pumpAndSettle();
    expect(s.settings.audarApiBase, 'http://localhost:8080');
    expect(find.text('localhost'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login-browser')));
    await tester.pump();
    expect(opener.opened.single.origin, 'http://localhost:8080');
    s.audarAuth.cancelSignIn();
    s.settings.store.flush();
  });

  test('packaged builds ignore and refuse a custom API base', () {
    final store = UserConfigStore(MemoryConfigBackend())
      ..set('connection', 'audarApiBase', 'http://localhost:8080');
    final settings = SettingsRepository(store, audarApiBaseEditable: false);
    expect(settings.audarApiBase, defaultAudarApiBase);
    settings.audarApiBase = 'http://evil.example';
    expect(settings.audarApiBase, defaultAudarApiBase);
    expect(settings.audarWsBase.toString(), 'wss://api.audarai.com');
  });

  testWidgets('a stored session shows as signed in at startup', (tester) async {
    final creds = AudarCredentials(
      accessToken: 'at-0',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      refreshToken: 'rt-0',
      email: 'ada@audar.ai',
    );
    final s = await pumpApp(
      tester,
      config: {
        'audarAuth': {'credentials': creds.toJson()},
      },
    );
    await reveal(tester, find.byKey(const Key('audar-sign-out')));
    expect(find.text('Signed in as ada@audar.ai'), findsOneWidget);
    expect(
      http.routesCalled,
      containsAll(['GET /v1/account/me', 'GET /v1/account/balance']),
    );
    s.settings.store.flush();
  });
}
