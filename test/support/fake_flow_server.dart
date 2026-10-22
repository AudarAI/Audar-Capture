import 'dart:async';
import 'dart:typed_data';

import 'package:speakly/core/protocol/flow_tlv.dart';
import 'package:speakly/services/flow/flow_socket.dart';

/// What the fake server received from the client.
class ClientFrame {
  ClientFrame(this.payload);
  final FlowPayload payload;

  String get sid => switch (payload) {
        FlowAudio a => a.sessionId,
        FlowEnvelopeFrame e => e.envelope.sid,
      };
  String? get name => payload is FlowEnvelopeFrame ? (payload as FlowEnvelopeFrame).envelope.name : null;
  Map get body => payload is FlowEnvelopeFrame ? (payload as FlowEnvelopeFrame).envelope.payload as Map : const {};
  bool get isAudio => payload is FlowAudio;
  String? get forwardType => name == FlowMsg.forward ? body['type'] as String? : null;
}

class FakeFlowSocket implements FlowSocket {
  FakeFlowSocket(this.server, this.url, this.headers);
  final FakeFlowServer server;
  final Uri url;
  final Map<String, String> headers;
  final _toClient = StreamController<Object>();
  final _decoder = FlowTlvStreamDecoder();
  bool closed = false;

  @override
  Stream<Object> get messages => _toClient.stream;

  @override
  void send(Uint8List data) {
    if (closed) throw StateError('send on closed socket');
    for (final p in _decoder.feed(data)) {
      final f = ClientFrame(p);
      server.received.add(f);
      server.onClientFrame?.call(this, f);
    }
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    if (closed) return;
    closed = true;
    unawaited(_toClient.close());
  }

  // ---- server → client helpers
  void pushEnvelope(String sid, String name, Object? payload) =>
      _toClient.add(buildFlowEnvelopeTlv(sid, name, payload));
  void pushForward(String sid, String type, Map<String, Object?> data) =>
      pushEnvelope(sid, FlowMsg.forward, {'type': type, 'data': data});
  void pushRaw(Object frame) => _toClient.add(frame);
  void welcome() => pushEnvelope('', FlowMsg.welcome, {'ts': 1, 'protocol': flowProtocolVersion});

  /// Server-initiated drop (like an abnormal 1006 close).
  Future<void> drop() => close();
}

/// In-process stand-in for the voice backend.
class FakeFlowServer {
  final List<FakeFlowSocket> connections = [];
  final List<ClientFrame> received = [];
  bool autoWelcome = true;
  bool refuse = false;
  void Function(FakeFlowSocket socket, ClientFrame frame)? onClientFrame;

  FakeFlowSocket get last => connections.last;

  Future<FlowSocket> connect(Uri url, Map<String, String> headers) async {
    if (refuse) throw Exception('connection refused');
    final s = FakeFlowSocket(this, url, headers);
    connections.add(s);
    if (autoWelcome) scheduleMicrotask(s.welcome);
    return s;
  }

  List<ClientFrame> forSid(String sid) => received.where((f) => f.sid == sid).toList();

  List<String> sequence(String sid) =>
      [for (final f in forSid(sid)) f.isAudio ? 'audio' : (f.forwardType != null ? 'forward:${f.forwardType}' : f.name!)];

  int pings() => received.where((f) => f.sid.isEmpty && f.name == FlowMsg.ping).length;
}

/// Simple scripted recogniser: on commit, echoes deltas + insert + finish.
void scriptRecognizer(FakeFlowServer server, {String text = 'hello world', bool insert = true}) {
  server.onClientFrame = (s, f) {
    if (f.forwardType == 'start') s.pushEnvelope(f.sid, FlowMsg.initAck, {'ok': true});
    if (f.forwardType == 'commit') {
      scheduleMicrotask(() {
        s.pushForward(f.sid, 'transcription_delta', {'text': text.split(' ').first});
        s.pushForward(f.sid, 'transcription_delta', {'text': text});
        s.pushForward(f.sid, 'transcription_complete', {'text': text, 'language': 'en'});
        if (insert) {
          s.pushForward(f.sid, 'computer', {
            'actions': [
              {'type': 'insert', 'value': text},
            ],
          });
        }
        s.pushForward(f.sid, 'finish', {'has_voice': insert});
      });
    }
  };
}
