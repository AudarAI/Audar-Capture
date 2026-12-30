import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../js_compat.dart';

/// Request signer for the legacy `gs-v{n}-…` signed-header scheme (SPEC M-5).
/// Not used by the Audar Capture runtime, which authenticates with Audar
/// tokens; kept only for its existing tests.
///
/// No key is bundled: callers must inject one (from secure config), or skip
/// signing.
class ApiSigner {
  const ApiSigner({
    required this.accessKey,
    required this.secretKey,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String accessKey;
  final String secretKey;
  final DateTime Function() _clock;

  /// MD5 hex of `v{n}\nMETHOD\npath\nak\nclientId\nts\nsk\n` + payload.
  String generateSignature(
    String method,
    String path,
    String ak,
    String clientId,
    String payload,
    int timestamp,
    String sk, [
    int version = 1,
  ]) {
    final base =
        'v$version\n${method.toUpperCase()}\n$path\n$ak\n$clientId\n$timestamp\n$sk\n';
    return md5.convert([
      ...utf8.encode(base),
      if (payload.isNotEmpty) ...utf8.encode(payload),
    ]).toString();
  }

  /// `gs-v{n}-{ak}-{sig}-{ts}`. GET and v2+ sign an empty payload.
  String generateHeader(
    String method,
    String path,
    String clientId,
    String payload, [
    int timestampSeconds = 0,
    int version = 1,
  ]) {
    final ts = timestampSeconds == 0
        ? _clock().millisecondsSinceEpoch ~/ 1000
        : timestampSeconds;
    final signed = (method.toUpperCase() == 'GET' || version >= 2)
        ? ''
        : payload;
    final sig = generateSignature(
      method,
      path,
      accessKey,
      clientId,
      signed,
      ts,
      secretKey,
      version,
    );
    return 'gs-v$version-$accessKey-$sig-$ts';
  }

  /// Signs `pathname + search` of an absolute URL; null if it is not one.
  String? generateHeaderFromUrl(
    String method,
    String url,
    String clientId,
    String payload, [
    int timestampSeconds = 0,
    int version = 1,
  ]) {
    final target = urlPathAndSearch(url);
    if (target == null) return null;
    return generateHeader(
      method,
      target,
      clientId,
      payload,
      timestampSeconds,
      version,
    );
  }
}

const _specialSchemes = {'http', 'https', 'ws', 'wss', 'ftp', 'file'};

/// WHATWG-style `url.pathname + url.search` for absolute URLs, else null.
String? urlPathAndSearch(String url) {
  final Uri uri;
  try {
    uri = Uri.parse(jsTrim(url).replaceAll(' ', '%20'));
  } on FormatException {
    return null;
  }
  if (!uri.hasScheme) return null;
  final special = _specialSchemes.contains(uri.scheme);
  if (special && uri.scheme != 'file' && uri.host.isEmpty) return null;
  var path = uri.path;
  if (special && path.isEmpty) path = '/';
  final search = uri.hasQuery && uri.query.isNotEmpty ? '?${uri.query}' : '';
  return '$path$search';
}

String _b64url(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// PKCE S256 pair (SPEC M-6). [randomBytes] is injectable for tests.
({String verifier, String challenge}) createPkcePair([List<int>? randomBytes]) {
  final bytes =
      randomBytes ??
      List<int>.generate(32, (_) => Random.secure().nextInt(256));
  final verifier = _b64url(bytes);
  return (
    verifier: verifier,
    challenge: _b64url(sha256.convert(ascii.encode(verifier)).bytes),
  );
}

enum IsLoginAction { keep, accept, invalidate }

/// Lenient `/api/is_login` interpretation (SPEC M-11). Note the
/// precedence: `{status:0, data:{is_login:false}}` is *accepted*.
({IsLoginAction action, Object? data}) interpretIsLoginResponse({
  required bool httpOk,
  Object? body,
}) {
  if (!httpOk) return (action: IsLoginAction.keep, data: null);
  if (body is Map && body['status'] == 0 && jsTruthy(body['data'])) {
    return (action: IsLoginAction.accept, data: body['data']);
  }
  if (body is Map &&
      body['data'] is Map &&
      (body['data'] as Map)['is_login'] == false) {
    return (action: IsLoginAction.invalidate, data: null);
  }
  return (action: IsLoginAction.keep, data: null);
}

/// `/session_id=([^;]+)/` across Set-Cookie header values.
String? extractSessionId(Iterable<String> setCookieHeaders) {
  final re = RegExp(r'session_id=([^;]+)');
  for (final h in setCookieHeaders) {
    final m = re.firstMatch(h);
    if (m != null) return m.group(1);
  }
  return null;
}

const deepLinkScheme = 'audar';

/// Route path of an `audar://` URL, e.g. `/auth/callback` (SPEC M-13).
/// Returns null for other schemes.
String? deepLinkRoute(String url) {
  final Uri uri;
  try {
    uri = Uri.parse(url);
  } on FormatException {
    return null;
  }
  if (uri.scheme != deepLinkScheme) return null;
  final host = uri.host, path = uri.path;
  var p = (host.isNotEmpty && path.isNotEmpty)
      ? '/$host$path'
      : (path.isNotEmpty ? path : '/$host');
  if (p.startsWith('//')) p = p.substring(1);
  if (!p.startsWith('/')) p = '/$p';
  return p;
}

/// Query parameters of a deep link (decoded once; last duplicate wins).
/// Values are not decoded a second time.
Map<String, String> deepLinkParams(String url) {
  try {
    return Uri.parse(url).queryParameters;
  } on FormatException {
    return const {};
  }
}
