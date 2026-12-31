import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audar/services/auth/audar_auth.dart';
import 'package:audar/services/stt/audar_stt_session.dart';

/// One connection to the fake Audar WS endpoint.
class FakeAudarSocket implements AudarSocket {
  FakeAudarSocket(this.server, this.url);
  final FakeAudarServer server;
  final Uri url;
  final _toClient = StreamController<Object>();

  /// Everything the client sent, in order: decoded JSON maps and [Uint8List]s.
  final List<Object> received = [];
  bool closed = false;

  /// Code passed to a client-initiated [close].
  int? closedByClientWith;

  @override
  int? closeCode;

  List<Map<String, Object?>> get texts =>
      received.whereType<Map<String, Object?>>().toList();
  List<Uint8List> get binaries => received.whereType<Uint8List>().toList();
  int get audioBytes => binaries.fold(0, (n, b) => n + b.length);

  @override
  Stream<Object> get messages => _toClient.stream;

  @override
  void sendText(String text) {
    if (closed) throw StateError('send on closed socket');
    final msg = (jsonDecode(text) as Map).cast<String, Object?>();
    received.add(msg);
    server.onText?.call(this, msg);
  }

  @override
  void sendBinary(Uint8List data) {
    if (closed) throw StateError('send on closed socket');
    received.add(data);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    if (closed) return;
    closedByClientWith = code;
    _shut(code);
  }

  void _shut(int? code) {
    closed = true;
    closeCode ??= code;
    unawaited(_toClient.close());
  }

  // ---- server → client helpers
  void push(Map<String, Object?> msg) => _toClient.add(jsonEncode(msg));
  void pushRaw(String frame) => _toClient.add(frame);
  void ready({String sessionId = 'as_1', String? language}) =>
      push({'type': 'ready', 'session_id': sessionId, 'language': language});
  void partial(String text, {int segment = 0}) =>
      push({'type': 'partial', 'text': text, 'segment': segment});
  void segment(int index, String text) => push({
    'type': 'segment',
    'segment_index': index,
    'text': text,
    'audio_duration': 1.2,
    'reason': 'silence',
  });
  void finalText(String text, {String? language}) => push({
    'type': 'final',
    'text': text,
    'language': language,
    'duration': 2.5,
  });
  void polished(String text) => push({
    'type': 'polished',
    'text': text,
    'model': 'audar-polish-1',
    'latency_ms': 640,
  });
  void error(int code, [String message = '']) =>
      push({'type': 'error', 'code': code, 'message': message});

  /// Server-initiated close.
  void closeWith(int? code) {
    if (!closed) _shut(code);
  }
}

class FakeAudarServer {
  final List<FakeAudarSocket> sockets = [];

  /// Called right after a client connects (e.g. to send `ready`).
  void Function(FakeAudarSocket s)? onConnect;

  /// Called for every text frame the client sends.
  void Function(FakeAudarSocket s, Map<String, Object?> msg)? onText;

  /// When set, connecting throws this.
  Object? connectError;

  FakeAudarSocket get last => sockets.last;

  Future<AudarSocket> connect(Uri url) async {
    if (connectError case final e?) throw e;
    final s = FakeAudarSocket(this, url);
    sockets.add(s);
    onConnect?.call(s);
    return s;
  }
}

/// Fake `POST /v1/speech/session-tokens`.
class FakeTokenEndpoint {
  final List<({Uri url, Map<String, String> headers, String body})> requests =
      [];
  int status = 200;
  int expiresIn = 300;

  /// Replaces the response body when set.
  String? body;

  /// When set, the request completes only when this does.
  Completer<void>? gate;

  int get calls => requests.length;

  /// Unauthorized replies to send before succeeding (e.g. an expired JWT).
  int rejectNext = 0;

  Future<AudarHttpResponse> request(
    String method,
    Uri url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    requests.add((url: url, headers: headers, body: body ?? ''));
    if (rejectNext > 0) {
      rejectNext--;
      return (
        status: 401,
        body: '{"code":401,"message":"unauthorized","data":null}',
      );
    }
    final n = requests.length;
    if (gate case final g?) await g.future;
    return (
      status: status,
      body:
          this.body ??
          jsonEncode({
            'code': 0,
            'message': 'ok',
            'data': {
              'token': 'stk_$n',
              'expires_in': expiresIn,
              'expires_at': 0,
            },
          }),
    );
  }
}

/// Fake Audar HTTP API: routes `METHOD /path` to handlers and records calls.
class FakeAudarHttp {
  final Map<
    String,
    AudarHttpResponse Function(Map<String, String> headers, Object? body)
  >
  routes = {};
  final List<
    ({String method, Uri url, Map<String, String> headers, Object? body})
  >
  calls = [];

  /// When set, every call fails like a dropped connection.
  Object? networkError;

  /// When set, calls complete only when this does.
  Completer<void>? gate;

  void on(
    String route,
    AudarHttpResponse Function(Map<String, String> headers, Object? body)
    handler,
  ) => routes[route] = handler;

  /// `{code: 0, message: ok, data}` with HTTP 200.
  static AudarHttpResponse ok(Object? data) => (
    status: 200,
    body: jsonEncode({'code': 0, 'message': 'ok', 'data': data}),
  );
  static AudarHttpResponse fail(int status, [String message = 'error']) => (
    status: status,
    body: jsonEncode({'code': status, 'message': message, 'data': null}),
  );

  List<String> get routesCalled => [
    for (final c in calls) '${c.method} ${c.url.path}',
  ];

  Future<AudarHttpResponse> request(
    String method,
    Uri url,
    Map<String, String> headers, [
    String? body,
  ]) async {
    final decoded = body == null || body.isEmpty ? null : jsonDecode(body);
    calls.add((method: method, url: url, headers: headers, body: decoded));
    if (gate case final g?) await g.future;
    if (networkError case final e?) throw e;
    final handler = routes['$method ${url.path}'];
    if (handler == null) return fail(404, 'no route');
    return handler(headers, decoded);
  }
}

/// Config sections that make `AudarAuth` start signed in, with the first-run
/// guide already finished (the guide's own tests remove `onboarding`).
Map<String, Map<String, String>> signedInAudarConfig() => {
  'audarAuth': {
    'credentials': AudarCredentials(
      accessToken: 'at-1',
      expiresAt: DateTime(2100),
    ).toJson(),
  },
  'onboarding': {'firstRun': 'completed'},
};

/// Account and session-token routes a signed-in app needs.
FakeAudarHttp signedInAudarHttp() => FakeAudarHttp()
  ..on(
    'GET /v1/account/me',
    (_, _) =>
        FakeAudarHttp.ok({'email': 'ada@audar.ai', 'display_name': 'Ada'}),
  )
  ..on(
    'GET /v1/account/balance',
    (_, _) => FakeAudarHttp.ok({'currency': 'USD', 'balance': 12.5}),
  )
  ..on(
    'POST /v1/speech/session-tokens',
    (_, _) => FakeAudarHttp.ok({'token': 'stk_1', 'expires_in': 300}),
  );

/// Simple scripted recogniser: on `stop`, sends [text] as segment + final.
void scriptAudarRecognizer(
  FakeAudarServer server, {
  String text = 'hello world',
}) {
  server.onConnect = (s) => s.ready();
  server.onText = (s, m) {
    if (m['type'] != 'stop') return;
    s.segment(0, text);
    s.finalText(text, language: 'en');
  };
}
