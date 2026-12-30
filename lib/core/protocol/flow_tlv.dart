import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import '../js_compat.dart';
import '../js_json.dart';
import 'binary_tlv.dart';

/// Protocol identifier the server announces in `welcome`.
const flowProtocolVersion = 'flow_tlv_v2';
const flowMaxSidLen = 64;

/// JSON envelopes at or above this many UTF-8 bytes are gzipped (SPEC P-7).
const flowEnvelopeGzipThreshold = 4096;

/// Envelope names used on the flow socket.
abstract final class FlowMsg {
  static const welcome = 'welcome';
  static const ping = 'ping';
  static const pong = 'pong';
  static const error = 'error';
  static const init = 'init';
  static const initAck = 'init_ack';
  static const forward = 'forward';
}

class FlowEnvelope {
  const FlowEnvelope(this.sid, this.name, this.payload);
  final String sid;
  final String name;

  /// Decoded JSON object; arrays are allowed (JS `typeof [] === 'object'`).
  final Object payload;

  Map<String, Object?> toJson() => {
    'sid': sid,
    'name': name,
    'payload': payload,
  };
}

sealed class FlowPayload {
  const FlowPayload(this.type);
  final int type;
}

class FlowAudio extends FlowPayload {
  const FlowAudio(super.type, this.sessionId, this.body);
  final String sessionId;
  final Uint8List body;
}

class FlowEnvelopeFrame extends FlowPayload {
  const FlowEnvelopeFrame(super.type, this.envelope);
  final FlowEnvelope envelope;
}

class FlowSidTooLong implements Exception {
  FlowSidTooLong(this.length);
  final int length;
  String get message => 'sid too long: $length max:$flowMaxSidLen';
  @override
  String toString() => message;
}

/// `u16le sidLen ‖ sid ‖ body` (SPEC P-6).
Uint8List buildFlowSessionValue(String sessionId, List<int> body) {
  final sid = utf8.encode(sessionId);
  if (sid.length > flowMaxSidLen) throw FlowSidTooLong(sid.length);
  final out = Uint8List(2 + sid.length + body.length);
  ByteData.sublistView(out).setUint16(0, sid.length, Endian.little);
  out
    ..setRange(2, 2 + sid.length, sid)
    ..setRange(2 + sid.length, out.length, body);
  return out;
}

({String sessionId, Uint8List body})? parseFlowSessionValue(Uint8List value) {
  if (value.length < 2) return null;
  final sidLen = ByteData.sublistView(value).getUint16(0, Endian.little);
  if (sidLen > flowMaxSidLen || value.length < 2 + sidLen) return null;
  final sid = sidLen == 0
      ? ''
      : utf8.decode(value.sublist(2, 2 + sidLen), allowMalformed: true);
  return (sessionId: sid, body: Uint8List.sublistView(value, 2 + sidLen));
}

Uint8List buildFlowAudioTlv(String sessionId, List<int> audio) =>
    buildTlvFrame(BinaryType.audio, buildFlowSessionValue(sessionId, audio));

Uint8List buildFlowEnvelopeTlv(
  String sid,
  String name,
  Object? payload, [
  int gzipThreshold = flowEnvelopeGzipThreshold,
]) {
  final body = utf8.encode(jsJsonStringify({'name': name, 'payload': payload}));
  if (body.length >= gzipThreshold) {
    return buildTlvFrame(
      BinaryType.jsonGzip,
      buildFlowSessionValue(sid, gzip.encode(body)),
    );
  }
  return buildTlvFrame(BinaryType.json, buildFlowSessionValue(sid, body));
}

/// Validates a decoded `{name, payload}` message. `name` must be a string; a
/// payload that is not a truthy object becomes `{}`.
({String name, Object payload})? parseFlowMessage(Object? raw) {
  if (raw is! Map) return null;
  final name = raw['name'];
  if (name is! String) return null;
  final p = raw['payload'];
  return (
    name: name,
    payload: jsIsObject(p) ? p as Object : <String, Object?>{},
  );
}

FlowPayload? parseFlowTlvPayload(int type, Uint8List value) {
  final v = parseFlowSessionValue(value);
  if (v == null) return null;
  if (type == BinaryType.audio) return FlowAudio(type, v.sessionId, v.body);
  if (type != BinaryType.json && type != BinaryType.jsonGzip) return null;
  final Object? decoded;
  try {
    final bytes = type == BinaryType.jsonGzip ? gzip.decode(v.body) : v.body;
    decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
  } catch (_) {
    return null;
  }
  final msg = parseFlowMessage(decoded);
  if (msg == null) return null;
  return FlowEnvelopeFrame(
    type,
    FlowEnvelope(v.sessionId, msg.name, msg.payload),
  );
}

/// Streaming decoder that yields parsed flow payloads and silently drops
/// frames that do not parse.
class FlowTlvStreamDecoder {
  final TlvStreamDecoder _tlv = TlvStreamDecoder();

  int pendingBytes() => _tlv.pendingBytes();

  List<FlowPayload> feed(List<int> data) => [
    for (final f in _tlv.feed(data)) ?parseFlowTlvPayload(f.type, f.payload),
  ];
}
