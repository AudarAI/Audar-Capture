import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

/// Binary payload types multiplexed over the voice WebSocket (SPEC P-1).
abstract final class BinaryType {
  static const audio = 1;
  static const json = 2;
  static const jsonGzip = 3;
  static const diagBlob = 4;
}

const tlvHeaderSize = 8;
const defaultMaxTlvFrameLen = 16 * 1024 * 1024;

class TlvFrame {
  const TlvFrame(this.type, this.payload);
  final int type;
  final Uint8List payload;
}

/// `u32le type ‖ u32le length ‖ payload` (SPEC P-2).
Uint8List buildTlvFrame(int type, List<int> payload) {
  if (type < 0 || type > 0xFFFFFFFF) {
    throw RangeError.range(type, 0, 0xFFFFFFFF, 'type');
  }
  final out = Uint8List(tlvHeaderSize + payload.length);
  ByteData.sublistView(out)
    ..setUint32(0, type, Endian.little)
    ..setUint32(4, payload.length, Endian.little);
  out.setRange(tlvHeaderSize, out.length, payload);
  return out;
}

/// Encodes a JSON *string* as a TLV frame, gzipping at or above [gzipThreshold]
/// bytes (SPEC P-3).
Uint8List buildJsonTlvFrame(String json, int gzipThreshold) {
  final bytes = utf8.encode(json);
  if (bytes.length >= gzipThreshold) {
    return buildTlvFrame(BinaryType.jsonGzip, gzip.encode(bytes));
  }
  return buildTlvFrame(BinaryType.json, bytes);
}

/// Parses one frame from the start of [frame]; trailing bytes are ignored and
/// no maximum length is enforced (SPEC P-4).
TlvFrame? parseTlvFrame(Uint8List frame) {
  if (frame.length < tlvHeaderSize) return null;
  final view = ByteData.sublistView(frame);
  final type = view.getUint32(0, Endian.little);
  final len = view.getUint32(4, Endian.little);
  if (frame.length < tlvHeaderSize + len) return null;
  return TlvFrame(type, Uint8List.sublistView(frame, tlvHeaderSize, tlvHeaderSize + len));
}

class TlvFrameTooLarge implements Exception {
  TlvFrameTooLarge(this.length, this.max);
  final int length;
  final int max;
  String get message => 'TLV frame length $length exceeds max $max';
  @override
  String toString() => message;
}

/// Incremental decoder for a byte stream of TLV frames (SPEC P-5).
///
/// Once an oversized length header is buffered, every subsequent [feed] throws
/// again: the offending bytes are deliberately not discarded, matching the
/// original client.
class TlvStreamDecoder {
  TlvStreamDecoder([this.maxFrameLen = defaultMaxTlvFrameLen]);

  final int maxFrameLen;
  final BytesBuilder _pending = BytesBuilder(copy: false);
  Uint8List _buf = Uint8List(0);

  int pendingBytes() => _buf.length;

  List<TlvFrame> feed(List<int> data) {
    if (data.isNotEmpty) {
      _pending
        ..add(_buf)
        ..add(data);
      _buf = _pending.takeBytes();
    }
    final frames = <TlvFrame>[];
    var offset = 0;
    try {
      while (_buf.length - offset >= tlvHeaderSize) {
        final view = ByteData.sublistView(_buf, offset);
        final type = view.getUint32(0, Endian.little);
        final len = view.getUint32(4, Endian.little);
        if (len > maxFrameLen) throw TlvFrameTooLarge(len, maxFrameLen);
        if (_buf.length - offset < tlvHeaderSize + len) break;
        final start = offset + tlvHeaderSize;
        frames.add(TlvFrame(type, Uint8List.fromList(_buf.sublist(start, start + len))));
        offset = start + len;
      }
    } finally {
      // Consumed frames are dropped even when a later header throws.
      if (offset > 0) _buf = Uint8List.fromList(_buf.sublist(offset));
    }
    return frames;
  }
}
