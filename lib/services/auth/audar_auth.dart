import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/config/user_config.dart';
import '../../core/errors/error_code.dart';
import '../../platform/platform_services.dart';
import '../stt/audar_stt_session.dart'
    show
        AudarApiException,
        AudarHttp,
        AudarHttpResponse,
        ioHttp,
        unwrapAudarData;
import '../stt/recognition_session.dart' show SttError;

/// Where the Keycloak relay sends the browser back after login. Must match the
/// relay's `return_to` allow-list exactly (query parameters are allowed).
final audarCallbackBase = Uri(
  scheme: urlScheme,
  host: 'auth',
  path: '/callback',
);

enum AudarAuthStatus { signedOut, signingIn, signedIn }

/// Tokens from the relay plus the profile from `/v1/account/sync`.
@immutable
class AudarCredentials {
  const AudarCredentials({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.refreshExpiresAt,
    this.idToken,
    this.email = '',
    this.displayName = '',
  });

  /// From a relay `TokenSet`; a refresh may omit tokens that stay valid.
  factory AudarCredentials.fromTokenSet(
    Map<String, Object?> t,
    DateTime now, {
    AudarCredentials? previous,
  }) {
    final access = t['access_token'];
    if (access is! String || access.isEmpty) {
      throw FormatException('TokenSet without access_token');
    }
    DateTime? after(Object? secs) =>
        secs is num ? now.add(Duration(seconds: secs.toInt())) : null;
    return AudarCredentials(
      accessToken: access,
      expiresAt: after(t['expires_in']) ?? now.add(const Duration(minutes: 5)),
      refreshToken: t['refresh_token'] as String? ?? previous?.refreshToken,
      refreshExpiresAt: t.containsKey('refresh_token')
          ? after(t['refresh_expires_in'])
          : previous?.refreshExpiresAt,
      idToken: t['id_token'] as String? ?? previous?.idToken,
      email: previous?.email ?? '',
      displayName: previous?.displayName ?? '',
    );
  }

  static AudarCredentials? tryParse(String json) {
    try {
      final m = jsonDecode(json);
      if (m is! Map || m['access_token'] is! String) return null;
      DateTime? at(Object? ms) =>
          ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;
      return AudarCredentials(
        accessToken: m['access_token'] as String,
        expiresAt:
            at(m['expires_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
        refreshToken: m['refresh_token'] as String?,
        refreshExpiresAt: at(m['refresh_expires_at']),
        idToken: m['id_token'] as String?,
        email: m['email'] as String? ?? '',
        displayName: m['display_name'] as String? ?? '',
      );
    } catch (_) {
      return null; // missing or corrupt: treat as signed out
    }
  }

  final String accessToken;
  final DateTime expiresAt;
  final String? refreshToken;

  /// Null when the relay did not say (treated as "may still be valid").
  final DateTime? refreshExpiresAt;
  final String? idToken;
  final String email;
  final String displayName;

  AudarCredentials withProfile({
    required String email,
    required String displayName,
  }) => AudarCredentials(
    accessToken: accessToken,
    expiresAt: expiresAt,
    refreshToken: refreshToken,
    refreshExpiresAt: refreshExpiresAt,
    idToken: idToken,
    email: email,
    displayName: displayName,
  );

  String toJson() => jsonEncode({
    'access_token': accessToken,
    'expires_at': expiresAt.millisecondsSinceEpoch,
    if (refreshToken != null) 'refresh_token': refreshToken,
    if (refreshExpiresAt != null)
      'refresh_expires_at': refreshExpiresAt!.millisecondsSinceEpoch,
    if (idToken != null) 'id_token': idToken,
    'email': email,
    'display_name': displayName,
  });
}

/// Account summary shown in Settings.
@immutable
class AudarAccount {
  const AudarAccount({
    this.email = '',
    this.displayName = '',
    this.balance,
    this.currency = '',
  });
  final String email;
  final String displayName;
  final double? balance;
  final String currency;
}

/// Audar sign-in through the Keycloak relay (`/v1/auth/*`):
/// browser → `login?return_to=audar://auth/callback?state=…` → SSO →
/// `audar://auth/callback?state=…&transfer_code=…` → `exchange` → tokens.
/// Access tokens are short-lived (≈300 s) and refreshed through the relay.
class AudarAuth extends ChangeNotifier {
  AudarAuth({
    required this.apiBase,
    required this.store,
    required this.opener,
    required Stream<Uri> callbacks,
    AudarHttp? http,
    DateTime Function()? clock,
    Random? random,
    this.signInTimeout = const Duration(minutes: 5),
    this.refreshMargin = const Duration(seconds: 30),
  }) : _http = http ?? ioHttp,
       _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure() {
    _creds = AudarCredentials.tryParse(store.get(_section, _key));
    if (_creds != null) {
      _account = AudarAccount(
        email: _creds!.email,
        displayName: _creds!.displayName,
      );
    }
    _sub = callbacks.listen(handleCallback);
  }

  static const _section = 'audarAuth';
  static const _key = 'credentials';

  /// Read on every request, so a settings change applies immediately.
  final Uri Function() apiBase;
  final UserConfigStore store;
  final UrlOpener opener;
  final Duration signInTimeout;
  final Duration refreshMargin;
  final AudarHttp _http;
  final DateTime Function() _clock;
  final Random _random;
  final _failures = StreamController<SttError>.broadcast();

  late final StreamSubscription<Uri> _sub;
  AudarCredentials? _creds;
  AudarAccount? _account;
  ({String state, Completer<bool> done})? _pending;
  Timer? _signInTimer;
  Future<String>? _refreshing;
  SttError? _lastError;

  AudarAuthStatus get status => _pending != null
      ? AudarAuthStatus.signingIn
      : _creds != null
      ? AudarAuthStatus.signedIn
      : AudarAuthStatus.signedOut;
  AudarCredentials? get credentials => _creds;
  AudarAccount? get account => _account;

  /// Why the last sign-in failed or the session ended, until the next
  /// sign-in starts. Lets a login screen built after the event show it.
  SttError? get lastError => _lastError;

  /// Sign-in failures and session expiry, for user-facing notices.
  Stream<SttError> get failures => _failures.stream;

  Uri _endpoint(String path) {
    final base = apiBase();
    return base.replace(
      path: '${base.path.replaceAll(RegExp(r'/+$'), '')}$path',
    );
  }

  Uri loginUrl(String state) => _endpoint('/v1/auth/login').replace(
    queryParameters: {
      'return_to': audarCallbackBase
          .replace(queryParameters: {'state': state})
          .toString(),
    },
  );

  // ---------------------------------------------------------------- sign in

  /// Opens the SSO page in the browser and resolves when the callback has been
  /// exchanged (true) or sign-in failed, timed out or was cancelled (false).
  /// Failures are also reported on [failures]. Never throws.
  Future<bool> signIn() async {
    if (_pending case final p?) return p.done.future;
    final state = base64Url
        .encode(List.generate(32, (_) => _random.nextInt(256)))
        .replaceAll('=', '');
    final done = Completer<bool>();
    _pending = (state: state, done: done);
    _lastError = null;
    _signInTimer = Timer(
      signInTimeout,
      () => _endSignIn(
        SttError(ErrorCode.connectionTimeout, 'sign-in timed out'),
      ),
    );
    notifyListeners();
    try {
      await opener.open(loginUrl(state));
    } catch (e) {
      _endSignIn(
        SttError(ErrorCode.connectionFailed, 'cannot open the browser: $e'),
      );
    }
    return done.future;
  }

  /// Opens the pending sign-in's SSO page again (e.g. the tab was closed).
  Future<void> reopenSignIn() async {
    final p = _pending;
    if (p == null) return;
    try {
      await opener.open(loginUrl(p.state));
    } catch (e) {
      _endSignIn(
        SttError(ErrorCode.connectionFailed, 'cannot open the browser: $e'),
      );
    }
  }

  void cancelSignIn() =>
      _endSignIn(SttError(ErrorCode.cancelled), report: false);

  /// Handles a `audar://auth/callback` link. Links for other paths, without a
  /// pending sign-in or with a foreign `state`
  /// are ignored.
  Future<void> handleCallback(Uri uri) async {
    if (uri.scheme != audarCallbackBase.scheme ||
        uri.host != audarCallbackBase.host ||
        uri.path != audarCallbackBase.path) {
      return;
    }
    final p = _pending;
    final q = uri.queryParameters;
    if (p == null || q['state'] != p.state) return;
    if (q['error'] case final error?) {
      _endSignIn(
        SttError(
          ErrorCode.authInvalidCredentials,
          q['error_description'] ?? error,
        ),
      );
      return;
    }
    final code = q['transfer_code'];
    if (code == null || code.isEmpty) {
      _endSignIn(
        SttError(
          ErrorCode.authInvalidCredentials,
          'callback without transfer_code',
        ),
      );
      return;
    }
    try {
      final data = await _post('/v1/auth/exchange', {'transfer_code': code});
      if (!identical(_pending, p)) return; // cancelled meanwhile
      _save(AudarCredentials.fromTokenSet(data, _clock()));
      await _sync();
      if (!identical(_pending, p)) return;
      _endSignIn(null);
      unawaited(fetchAccount());
    } on SttError catch (e) {
      _endSignIn(e);
    } on FormatException catch (e) {
      _endSignIn(SttError(ErrorCode.authInvalidCredentials, e.message));
    }
  }

  /// First login creates the account and personal tenant; the profile fills
  /// the account row. Best-effort: a failure does not undo the sign-in.
  Future<void> _sync() async {
    final c = _creds;
    if (c == null) return;
    try {
      final me = await _authed('POST', '/v1/account/sync');
      if (identical(_creds, c)) {
        _save(
          c.withProfile(
            email: '${me['email'] ?? ''}',
            displayName: '${me['display_name'] ?? ''}',
          ),
        );
      }
    } on SttError {
      // keep the tokens; the profile is refreshed by fetchAccount() later
    }
  }

  void _endSignIn(SttError? error, {bool report = true}) {
    final p = _pending;
    if (p == null) return;
    _pending = null;
    _signInTimer?.cancel();
    _signInTimer = null;
    if (!p.done.isCompleted) p.done.complete(error == null);
    if (report) _lastError = error;
    if (error != null && report) _failures.add(error);
    notifyListeners();
  }

  // ---------------------------------------------------------------- tokens

  /// A valid access token, refreshed when it expires within [refreshMargin].
  /// Throws [SttError]: `authExpired` when signed out or the session ended,
  /// `networkError` when the relay is unreachable (credentials are kept).
  Future<String> accessToken() {
    final c = _creds;
    if (c == null) {
      return Future.error(
        SttError(ErrorCode.authExpired, 'not signed in to Audar'),
      );
    }
    if (_clock().isBefore(c.expiresAt.subtract(refreshMargin))) {
      return Future.value(c.accessToken);
    }
    return _refreshing ??= _refresh(c).whenComplete(() => _refreshing = null);
  }

  /// Refreshes regardless of the local expiry (the server rejected the token).
  Future<void> forceRefresh() {
    final c = _creds;
    if (c == null) {
      return Future.error(
        SttError(ErrorCode.authExpired, 'not signed in to Audar'),
      );
    }
    return _refreshing ??= _refresh(c).whenComplete(() => _refreshing = null);
  }

  Future<String> _refresh(AudarCredentials c) async {
    final rt = c.refreshToken;
    if (rt == null || (c.refreshExpiresAt?.isBefore(_clock()) ?? false)) {
      _expire();
      throw SttError(ErrorCode.authExpired, 'session expired');
    }
    final Map<String, Object?> data;
    try {
      data = await _post('/v1/auth/refresh', {'refresh_token': rt});
    } on SttError catch (e) {
      // A 4xx means the refresh token is dead; anything else may be transient.
      if (e.code == ErrorCode.authExpired) _expire();
      rethrow;
    }
    if (!identical(_creds, c)) {
      throw SttError(ErrorCode.authExpired, 'signed out');
    }
    final next = AudarCredentials.fromTokenSet(data, _clock(), previous: c);
    _save(next);
    return next.accessToken;
  }

  void _expire() {
    if (_creds == null) return;
    _clear();
    _lastError = SttError(ErrorCode.authExpired, 'session expired');
    _failures.add(_lastError!);
    notifyListeners();
  }

  // ---------------------------------------------------------------- sign out

  /// Forgets the tokens locally. The browser's SSO session is left alone (no
  /// logout page is opened), so signing in again can reuse it.
  void signOut() {
    cancelSignIn();
    if (_creds == null) return;
    _clear();
    notifyListeners();
  }

  // ---------------------------------------------------------------- account

  /// Reloads profile and balance. Returns false (keeping the old values) on
  /// failure; never throws.
  Future<bool> fetchAccount() async {
    if (_creds == null) return false;
    try {
      final me = await _authed('GET', '/v1/account/me');
      final bal = await _authed('GET', '/v1/account/balance');
      final b = bal['balance'];
      _account = AudarAccount(
        email: '${me['email'] ?? ''}',
        displayName: '${me['display_name'] ?? ''}',
        balance: b is num ? b.toDouble() : null,
        currency: '${bal['currency'] ?? ''}',
      );
      notifyListeners();
      return true;
    } on SttError {
      return false;
    }
  }

  // ---------------------------------------------------------------- http

  Future<Map<String, Object?>> _authed(String method, String path) async {
    Future<AudarHttpResponse> send() async => _call(method, path, {
      'Authorization': 'Bearer ${await accessToken()}',
    }, null);
    var res = await send();
    if (res.status == 401) {
      await forceRefresh();
      res = await send();
    }
    return _unwrap(res);
  }

  Future<Map<String, Object?>> _post(
    String path,
    Map<String, Object?> body,
  ) async => _unwrap(
    await _call('POST', path, {
      'Content-Type': 'application/json; charset=utf-8',
    }, jsonEncode(body)),
  );

  Future<AudarHttpResponse> _call(
    String method,
    String path,
    Map<String, String> headers,
    String? body,
  ) async {
    try {
      return await _http(method, _endpoint(path), headers, body);
    } catch (e) {
      throw SttError(ErrorCode.networkError, '$path: $e');
    }
  }

  /// 4xx → `authExpired` (bad/expired credential or code); other → `httpStatusError`.
  Map<String, Object?> _unwrap(AudarHttpResponse res) {
    try {
      return unwrapAudarData(res);
    } on AudarApiException catch (e) {
      final clientError = e.status >= 400 && e.status < 500;
      throw SttError(
        clientError ? ErrorCode.authExpired : ErrorCode.httpStatusError,
        e.toString(),
      );
    }
  }

  void _save(AudarCredentials c) {
    _creds = c;
    _account = AudarAccount(
      email: c.email,
      displayName: c.displayName,
      balance: _account?.balance,
      currency: _account?.currency ?? '',
    );
    store.set(_section, _key, c.toJson());
    notifyListeners();
  }

  void _clear() {
    _creds = null;
    _account = null;
    store.remove(_section, _key);
  }

  @override
  void dispose() {
    _signInTimer?.cancel();
    unawaited(_sub.cancel());
    unawaited(_failures.close());
    super.dispose();
  }
}
