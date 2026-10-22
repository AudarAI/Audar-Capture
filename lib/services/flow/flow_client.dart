import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/auth/auth_helpers.dart';
import '../../core/dictation/session_rules.dart';
import '../../core/errors/error_code.dart';
import '../../core/protocol/flow_tlv.dart';
import 'flow_socket.dart';

class FlowError implements Exception {
  FlowError(this.code, [this.message = '']);
  final int code;
  final String message;
  @override
  String toString() => 'FlowError($code${message.isEmpty ? '' : ': $message'})';
}

/// Static identity sent with every connection (SPEC S-1).
class FlowClientConfig {
  const FlowClientConfig({
    this.wsBase = 'wss://www.genspark.ai',
    required this.clientId,
    required this.appVersion,
    required this.channel,
    required this.appId,
    required this.userAgent,
    this.distributionId = '',
    this.signer,
  });

  final String wsBase;
  final String clientId;
  final String appVersion;
  final String channel;
  final String appId;
  final String userAgent;
  final String distributionId;

  /// Optional `GS-Genspark-Auth` signer; no key is bundled with this app.
  final ApiSigner? signer;
}

enum FlowConnState { idle, connecting, ready, backoff, closed }

/// Callbacks for one business session multiplexed on the socket.
abstract interface class FlowSessionListener {
  void onEnvelope(String name, Object payload);

  /// Transport dropped; the client reconnects while sessions remain.
  void onTransportLost(int code);

  /// Transport is ready (initial connect or after a reconnect).
  void onTransportReady();
}

/// One shared WebSocket carrying every session, keyed by sid (SPEC S-2..S-5).
class FlowClient {
  FlowClient({
    required this.config,
    required this.connector,
    required this.sessionCookie,
    math.Random? random,
    DateTime Function()? clock,
    this.log = _noLog,
  })  : _random = random ?? math.Random(),
        _clock = clock ?? DateTime.now;

  static void _noLog(String _) {}

  static const openTimeout = Duration(seconds: 5);
  static const welcomeTimeout = Duration(seconds: 12);
  static const pingIntervalIdle = Duration(milliseconds: 5000);
  static const pingIntervalBusy = Duration(milliseconds: 3000);

  final FlowClientConfig config;
  final FlowSocketConnector connector;
  final String? Function() sessionCookie;
  final void Function(String) log;
  final math.Random _random;
  final DateTime Function() _clock;

  final Map<String, FlowSessionListener> _sessions = {};
  final _stateCtl = StreamController<FlowConnState>.broadcast();
  FlowConnState _state = FlowConnState.idle;
  FlowSocket? _socket;
  StreamSubscription<Object>? _sub;
  FlowTlvStreamDecoder _decoder = FlowTlvStreamDecoder();
  Completer<void>? _ready;
  Timer? _welcomeTimer, _pingTimer, _reconnectTimer;
  DateTime _lastInbound = DateTime.fromMillisecondsSinceEpoch(0);
  int _reconnectAttempt = 0;
  int? lastRttMs;
  String? connectionId;
  String? serverProtocol;

  FlowConnState get state => _state;
  Stream<FlowConnState> get states => _stateCtl.stream;
  bool get isReady => _state == FlowConnState.ready;
  int get reconnectAttempt => _reconnectAttempt;
  Duration get pingInterval => _sessions.isNotEmpty ? pingIntervalBusy : pingIntervalIdle;

  int get _unixSeconds => _clock().millisecondsSinceEpoch ~/ 1000;

  void _setState(FlowConnState s) {
    if (_state == s) return;
    _state = s;
    if (!_stateCtl.isClosed) _stateCtl.add(s);
  }

  Uri buildUrl(String connId) =>
      Uri.parse('${config.wsBase}/api/voice-realtime/ws/flow?t=$_unixSeconds&gs-request-id=$connId');

  Map<String, String> buildHeaders(Uri url, String connId, String session) => {
        'GS-Request-Id': connId,
        'GS-Client-Id': config.clientId,
        'GS-Version': config.appVersion,
        'GS-Channel': config.channel,
        'GS-AppId': config.appId,
        'User-Agent': config.userAgent,
        if (config.distributionId.isNotEmpty) 'GS-Distribution': config.distributionId,
        'GS-Genspark-Auth':
            ?config.signer?.generateHeaderFromUrl('GET', url.toString(), config.clientId, '', _unixSeconds, 2),
        'Cookie': 'session_id=$session',
      };

  String _newConnectionId() {
    const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final suffix = List.generate(5, (_) => alphabet[_random.nextInt(alphabet.length)]).join();
    return 'flow${_clock().millisecondsSinceEpoch}$suffix';
  }

  /// Connects (if needed) and completes once `welcome` has been received.
  Future<void> ensureReady() {
    if (_state == FlowConnState.ready) return Future.value();
    if (_ready case final r? when !r.isCompleted) return r.future;
    final r = _ready = Completer<void>();
    if (_state != FlowConnState.connecting && _state != FlowConnState.backoff) unawaited(_connect());
    return r.future;
  }

  Future<void> _connect() async {
    _reconnectTimer?.cancel();
    final session = sessionCookie();
    if (session == null || session.isEmpty) {
      _setState(FlowConnState.idle);
      _failReady(FlowError(ErrorCode.authFailed403, 'not logged in'));
      return;
    }
    _setState(FlowConnState.connecting);
    final connId = connectionId = _newConnectionId();
    final url = buildUrl(connId);
    try {
      final socket = await connector(url, buildHeaders(url, connId, session)).timeout(openTimeout);
      if (_state == FlowConnState.closed) {
        await socket.close();
        return;
      }
      _attach(socket);
    } catch (e) {
      log('flow connect failed: $e');
      _onTransportLost(e is TimeoutException ? ErrorCode.connectionTimeout : ErrorCode.connectionFailed);
    }
  }

  void _attach(FlowSocket socket) {
    _socket = socket;
    _decoder = FlowTlvStreamDecoder();
    _lastInbound = _clock();
    _sub = socket.messages.listen(_onMessage,
        onDone: () => _onTransportLost(1006), onError: (Object _) => _onTransportLost(1006));
    _welcomeTimer = Timer(welcomeTimeout, () {
      log('flow: no welcome within $welcomeTimeout');
      _onTransportLost(ErrorCode.connectionTimeout);
    });
  }

  void _onMessage(Object msg) {
    _lastInbound = _clock();
    if (msg is String) {
      log('flow: unexpected text frame, dropping connection');
      _onTransportLost(ErrorCode.webSocketError);
      return;
    }
    final List<FlowPayload> payloads;
    try {
      payloads = _decoder.feed(msg as Uint8List);
    } catch (e) {
      log('flow: decode error $e');
      return;
    }
    for (final p in payloads) {
      if (p is! FlowEnvelopeFrame) continue; // inbound audio is ignored
      final env = p.envelope;
      if (env.sid.isEmpty) {
        _onConnectionMessage(env.name, env.payload);
      } else if (_sessions[env.sid] case final l?) {
        l.onEnvelope(env.name, env.payload);
      } else {
        log('flow: orphan envelope ${env.name} for sid ${env.sid}');
      }
    }
  }

  void _onConnectionMessage(String name, Object payload) {
    final p = payload is Map ? payload : const {};
    switch (name) {
      case FlowMsg.welcome:
        _welcomeTimer?.cancel();
        serverProtocol = p['protocol'] as String?;
        if (serverProtocol != flowProtocolVersion) log('flow: protocol mismatch $serverProtocol');
        _reconnectAttempt = 0;
        _setState(FlowConnState.ready);
        _sendPing();
        _schedulePing();
        if (_ready case final r? when !r.isCompleted) r.complete();
        for (final l in [..._sessions.values]) {
          l.onTransportReady();
        }
      case FlowMsg.pong:
        final ts = p['timestamp'];
        if (ts is num) lastRttMs = _clock().millisecondsSinceEpoch - ts.toInt();
      case FlowMsg.error:
        log('flow: connection error ${p['error_code']} ${p['msg']}');
        _onTransportLost((p['error_code'] as num?)?.toInt() ?? ErrorCode.webSocketError);
    }
  }

  void _sendPing() => _send('', FlowMsg.ping, {'timestamp': _clock().millisecondsSinceEpoch});

  void _schedulePing() {
    _pingTimer?.cancel();
    _pingTimer = Timer(pingInterval, () {
      if (_state != FlowConnState.ready) return;
      final silentMs = _clock().difference(_lastInbound).inMilliseconds;
      if (silentMs > flowConnTimeoutMs(pingInterval.inMilliseconds)) {
        log('flow: inbound silence ${silentMs}ms, connection considered dead');
        _onTransportLost(ErrorCode.connectionTimeout);
        return;
      }
      _sendPing();
      _schedulePing();
    });
  }

  void _send(String sid, String name, Object? payload) {
    final s = _socket;
    if (s == null) throw FlowError(ErrorCode.notConnected);
    s.send(buildFlowEnvelopeTlv(sid, name, payload));
  }

  void _failReady(Object e) {
    if (_ready case final r? when !r.isCompleted) r.completeError(e);
  }

  void _teardownSocket() {
    _welcomeTimer?.cancel();
    _pingTimer?.cancel();
    unawaited(_sub?.cancel());
    _sub = null;
    final s = _socket;
    _socket = null;
    unawaited(s?.close().catchError((_) {}));
  }

  void _onTransportLost(int code) {
    if (_state == FlowConnState.closed) return;
    _teardownSocket();
    for (final l in [..._sessions.values]) {
      l.onTransportLost(code);
    }
    if (_sessions.isEmpty) {
      _setState(FlowConnState.idle);
      _failReady(FlowError(code));
      return;
    }
    _reconnectAttempt++;
    final delay = reconnectDelayMs(_reconnectAttempt, _random);
    _setState(FlowConnState.backoff);
    _reconnectTimer = Timer(Duration(milliseconds: delay), () => unawaited(_connect()));
  }

  // ---------------------------------------------------------------- sessions
  void register(String sid, FlowSessionListener listener) {
    _sessions[sid] = listener;
    if (isReady) _schedulePing(); // switch to the busy ping interval
  }

  void unregister(String sid) => _sessions.remove(sid);

  void sendEnvelope(String sid, String name, Object? payload) => _send(sid, name, payload);

  void sendAudio(String sid, List<int> bytes) {
    final s = _socket;
    if (s == null) throw FlowError(ErrorCode.notConnected);
    s.send(buildFlowAudioTlv(sid, bytes));
  }

  Future<void> close() async {
    _reconnectTimer?.cancel();
    _teardownSocket();
    _setState(FlowConnState.closed);
    _failReady(FlowError(ErrorCode.connectionClosed));
    await _stateCtl.close();
  }
}
