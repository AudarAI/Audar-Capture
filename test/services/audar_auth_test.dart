import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/services/auth/audar_auth.dart';
import 'package:audar/services/stt/recognition_session.dart';

import '../support/fake_audar_server.dart';

class RecordingOpener implements UrlOpener {
  final List<Uri> opened = [];
  Object? error;

  @override
  Future<void> open(Uri url) async {
    if (error case final e?) throw e;
    opened.add(url);
  }
}

Map<String, Object?> tokenSet(
  String access, {
  String? refresh = 'rt-1',
  int expiresIn = 300,
  int? refreshExpiresIn,
}) => {
  'access_token': access,
  'token_type': 'Bearer',
  'expires_in': expiresIn,
  'refresh_token': refresh,
  'id_token': 'idt-1',
  'refresh_expires_in': refreshExpiresIn,
};

void main() {
  late FakeAudarHttp http;
  late RecordingOpener opener;
  late StreamController<Uri> links;
  late UserConfigStore store;

  setUp(() {
    http = FakeAudarHttp()
      ..on(
        'POST /v1/auth/exchange',
        (_, body) => FakeAudarHttp.ok(tokenSet('at-1')),
      )
      ..on(
        'POST /v1/account/sync',
        (_, _) => FakeAudarHttp.ok({
          'id': 'u1',
          'email': 'ada@audar.ai',
          'display_name': 'Ada',
        }),
      )
      ..on(
        'GET /v1/account/me',
        (_, _) =>
            FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}),
      )
      ..on(
        'GET /v1/account/balance',
        (_, _) => FakeAudarHttp.ok({
          'currency': 'USD',
          'balance': 12.5,
          'reserved': 0,
        }),
      );
    opener = RecordingOpener();
    links = StreamController<Uri>.broadcast();
    store = UserConfigStore(MemoryConfigBackend());
  });

  AudarAuth makeAuth(FakeAsync async) => AudarAuth(
    apiBase: () => Uri.parse('https://api.test'),
    store: store,
    opener: opener,
    callbacks: links.stream,
    http: http.request,
    clock: () => DateTime.fromMillisecondsSinceEpoch(0).add(async.elapsed),
    random: Random(1),
  );

  /// The `state` the app put into the login URL it opened.
  String openedState() {
    final returnTo = Uri.parse(
      opener.opened.last.queryParameters['return_to']!,
    );
    return returnTo.queryParameters['state']!;
  }

  Uri callback(Map<String, String> q) =>
      Uri.parse('audar://auth/callback').replace(queryParameters: q);

  /// Drives a full successful sign-in.
  AudarAuth signedIn(FakeAsync async) {
    final auth = makeAuth(async);
    auth.signIn();
    async.flushMicrotasks();
    links.add(callback({'state': openedState(), 'transfer_code': 'tc-1'}));
    async.flushMicrotasks();
    expect(auth.status, AudarAuthStatus.signedIn);
    return auth;
  }

  group('sign in', () {
    test('opens the relay login with audar://auth/callback?state=…', () {
      fakeAsync((async) {
        final auth = makeAuth(async);
        auth.signIn();
        async.flushMicrotasks();
        expect(auth.status, AudarAuthStatus.signingIn);
        final url = opener.opened.single;
        expect(
          '${url.scheme}://${url.host}${url.path}',
          'https://api.test/v1/auth/login',
        );
        final returnTo = Uri.parse(url.queryParameters['return_to']!);
        expect(
          '${returnTo.scheme}://${returnTo.host}${returnTo.path}',
          'audar://auth/callback',
        );
        expect(
          returnTo.queryParameters['state'],
          hasLength(greaterThanOrEqualTo(40)),
        );
        auth.cancelSignIn();
      });
    });

    test('callback → exchange → sync → signed in and persisted', () {
      fakeAsync((async) {
        final auth = makeAuth(async);
        bool? ok;
        auth.signIn().then((v) => ok = v);
        async.flushMicrotasks();
        links.add(callback({'state': openedState(), 'transfer_code': 'tc-1'}));
        async.flushMicrotasks();

        expect(ok, isTrue);
        expect(auth.status, AudarAuthStatus.signedIn);
        expect(http.calls.first.body, {'transfer_code': 'tc-1'});
        expect(http.routesCalled.take(2), [
          'POST /v1/auth/exchange',
          'POST /v1/account/sync',
        ]);
        expect(http.calls[1].headers['Authorization'], 'Bearer at-1');
        expect(auth.credentials!.email, 'ada@audar.ai');
        expect(auth.account!.balance, 12.5); // fetchAccount after sign-in

        final restored = makeAuth(async); // survives a restart
        expect(restored.status, AudarAuthStatus.signedIn);
        expect(restored.credentials!.refreshToken, 'rt-1');
        expect(restored.account!.email, 'ada@audar.ai');
      });
    });

    test('a failed sync still signs in', () {
      fakeAsync((async) {
        http.on('POST /v1/account/sync', (_, _) => FakeAudarHttp.fail(500));
        final auth = signedIn(async);
        expect(auth.credentials!.accessToken, 'at-1');
      });
    });

    test('foreign state and unrelated links are ignored; sign-in keeps waiting', () {
      fakeAsync((async) {
        final auth = makeAuth(async);
        auth.signIn();
        async.flushMicrotasks();
        links
          ..add(callback({'state': 'forged', 'transfer_code': 'tc-x'}))
          ..add(
            Uri.parse(
              'audar://auth/other?state=${openedState()}&transfer_code=tc-x',
            ),
          )
          ..add(
            Uri.parse(
              'https://evil.test/auth/callback?state=${openedState()}&transfer_code=tc-x',
            ),
          );
        async.flushMicrotasks();
        expect(http.calls, isEmpty);
        expect(auth.status, AudarAuthStatus.signingIn);
        auth.cancelSignIn();
      });
    });

    test('error callback fails sign-in and reports it', () {
      fakeAsync((async) {
        final auth = makeAuth(async);
        final failures = <SttError>[];
        auth.failures.listen(failures.add);
        bool? ok;
        auth.signIn().then((v) => ok = v);
        async.flushMicrotasks();
        links.add(
          callback({
            'state': openedState(),
            'error': 'access_denied',
            'error_description': 'denied',
          }),
        );
        async.flushMicrotasks();
        expect(ok, isFalse);
        expect(auth.status, AudarAuthStatus.signedOut);
        expect(failures.single.message, 'denied');
      });
    });

    test('rejected transfer code', () {
      fakeAsync((async) {
        http.on(
          'POST /v1/auth/exchange',
          (_, _) => FakeAudarHttp.fail(400, 'invalid transfer_code'),
        );
        final auth = makeAuth(async);
        final failures = <SttError>[];
        auth.failures.listen(failures.add);
        auth.signIn();
        async.flushMicrotasks();
        links.add(callback({'state': openedState(), 'transfer_code': 'used'}));
        async.flushMicrotasks();
        expect(auth.status, AudarAuthStatus.signedOut);
        expect(failures.single.message, contains('invalid transfer_code'));
        expect(store.get('audarAuth', 'credentials'), isEmpty);
      });
    });

    test(
      'times out after 5 minutes; cancel resolves false without a notice',
      () {
        fakeAsync((async) {
          final auth = makeAuth(async);
          final failures = <SttError>[];
          auth.failures.listen(failures.add);
          bool? ok;
          auth.signIn().then((v) => ok = v);
          async.elapse(const Duration(minutes: 5));
          expect(ok, isFalse);
          expect(failures.single.code, ErrorCode.connectionTimeout);

          auth.signIn().then((v) => ok = v);
          async.flushMicrotasks();
          auth.cancelSignIn();
          async.flushMicrotasks();
          expect(ok, isFalse);
          expect(failures, hasLength(1));
          expect(async.pendingTimers, isEmpty);
        });
      },
    );

    test('browser cannot be opened', () {
      fakeAsync((async) {
        opener.error = Exception('no browser');
        final auth = makeAuth(async);
        bool? ok;
        auth.signIn().then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        expect(auth.status, AudarAuthStatus.signedOut);
      });
    });

    test('a second signIn() while pending joins the first', () {
      fakeAsync((async) {
        final auth = makeAuth(async);
        auth.signIn();
        auth.signIn();
        async.flushMicrotasks();
        expect(opener.opened, hasLength(1));
        auth.cancelSignIn();
      });
    });
  });

  group('access token', () {
    test('cached until 30 s before expiry, then refreshed', () {
      fakeAsync((async) {
        final auth = signedIn(async);
        http.on('POST /v1/auth/refresh', (_, body) {
          expect(body, {'refresh_token': 'rt-1'});
          return FakeAudarHttp.ok(
            tokenSet('at-2', refresh: null),
          ); // refresh token kept
        });
        String? t;
        async.elapse(const Duration(seconds: 269));
        auth.accessToken().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'at-1');
        async.elapse(const Duration(seconds: 1));
        auth.accessToken().then((v) => t = v);
        async.flushMicrotasks();
        expect(t, 'at-2');
        expect(auth.credentials!.refreshToken, 'rt-1');
        expect(auth.credentials!.email, 'ada@audar.ai');
      });
    });

    test('concurrent callers share one refresh', () {
      fakeAsync((async) {
        final auth = signedIn(async);
        http.on(
          'POST /v1/auth/refresh',
          (_, _) => FakeAudarHttp.ok(tokenSet('at-2')),
        );
        async.elapse(const Duration(minutes: 10));
        final got = <String>[];
        auth.accessToken().then(got.add);
        auth.accessToken().then(got.add);
        auth.forceRefresh();
        async.flushMicrotasks();
        expect(got, ['at-2', 'at-2']);
        expect(
          http.routesCalled.where((r) => r == 'POST /v1/auth/refresh'),
          hasLength(1),
        );
      });
    });

    test(
      'refresh rejected → signed out, credentials cleared, expiry reported',
      () {
        fakeAsync((async) {
          final auth = signedIn(async);
          final failures = <SttError>[];
          auth.failures.listen(failures.add);
          http.on(
            'POST /v1/auth/refresh',
            (_, _) => FakeAudarHttp.fail(400, 'invalid_grant'),
          );
          async.elapse(const Duration(minutes: 10));
          Object? err;
          auth.accessToken().catchError((Object e) {
            err = e;
            return '';
          });
          async.flushMicrotasks();
          expect(
            err,
            isA<SttError>().having(
              (e) => e.code,
              'code',
              ErrorCode.authExpired,
            ),
          );
          expect(auth.status, AudarAuthStatus.signedOut);
          expect(store.get('audarAuth', 'credentials'), isEmpty);
          expect(failures.single.code, ErrorCode.authExpired);
        });
      },
    );

    test('network error during refresh keeps the credentials', () {
      fakeAsync((async) {
        final auth = signedIn(async);
        http.networkError = Exception('offline');
        async.elapse(const Duration(minutes: 10));
        Object? err;
        auth.accessToken().catchError((Object e) {
          err = e;
          return '';
        });
        async.flushMicrotasks();
        expect(
          err,
          isA<SttError>().having((e) => e.code, 'code', ErrorCode.networkError),
        );
        expect(auth.status, AudarAuthStatus.signedIn);
      });
    });

    test('expired refresh token → signed out without a request', () {
      fakeAsync((async) {
        http.on(
          'POST /v1/auth/exchange',
          (_, _) => FakeAudarHttp.ok(tokenSet('at-1', refreshExpiresIn: 1800)),
        );
        final auth = signedIn(async);
        final before = http.calls.length;
        async.elapse(const Duration(minutes: 31));
        auth.accessToken().catchError((Object e) => '');
        async.flushMicrotasks();
        expect(auth.status, AudarAuthStatus.signedOut);
        expect(http.calls.length, before);
      });
    });

    test('not signed in', () {
      fakeAsync((async) {
        Object? err;
        makeAuth(async).accessToken().catchError((Object e) {
          err = e;
          return '';
        });
        async.flushMicrotasks();
        expect(
          err,
          isA<SttError>().having((e) => e.code, 'code', ErrorCode.authExpired),
        );
      });
    });
  });

  test('sign out only clears locally; the browser is not opened', () {
    fakeAsync((async) {
      final auth = signedIn(async);
      final opened = opener.opened.length;
      auth.signOut();
      async.flushMicrotasks();
      expect(auth.status, AudarAuthStatus.signedOut);
      expect(auth.account, isNull);
      expect(store.get('audarAuth', 'credentials'), isEmpty);
      expect(opener.opened, hasLength(opened));
    });
  });

  test('fetchAccount failure keeps the previous values', () {
    fakeAsync((async) {
      final auth = signedIn(async);
      http.on('GET /v1/account/balance', (_, _) => FakeAudarHttp.fail(503));
      bool? ok;
      auth.fetchAccount().then((v) => ok = v);
      async.flushMicrotasks();
      expect(ok, isFalse);
      expect(auth.account!.balance, 12.5);
    });
  });

  test('corrupt stored credentials read as signed out', () {
    fakeAsync((async) {
      store.set('audarAuth', 'credentials', '{"access_token": 5}');
      expect(makeAuth(async).status, AudarAuthStatus.signedOut);
      store.set('audarAuth', 'credentials', 'nope');
      expect(makeAuth(async).status, AudarAuthStatus.signedOut);
    });
  });
}
