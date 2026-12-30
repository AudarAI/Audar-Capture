import 'dart:typed_data';

/// Streaming linear-interpolation resampler for mono s16le PCM.
///
/// Chunks may arrive at any size; the fractional read position and the last
/// input sample carry over, so splitting a stream into chunks yields the same
/// output as converting it in one piece.
class PcmResampler {
  PcmResampler(this.inputRate, this.outputRate)
    : assert(inputRate > 0 && outputRate > 0),
      _step = inputRate / outputRate;

  final int inputRate;
  final int outputRate;
  final double _step;
  double _pos = 0;
  int? _carry;

  bool get isPassthrough => inputRate == outputRate;

  Uint8List convert(List<int> bytes) {
    if (isPassthrough) {
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    }
    final view = ByteData.sublistView(
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
    );
    final n = view.lengthInBytes ~/ 2;
    if (n == 0) return Uint8List(0);
    // samples[0] is the carried-over last sample of the previous chunk, if any.
    final offset = _carry == null ? 0 : 1;
    int sample(int i) =>
        i < offset ? _carry! : view.getInt16((i - offset) * 2, Endian.little);
    final total = n + offset;
    final last = total - 1;
    final count = _pos > last ? 0 : ((last - _pos) / _step).floor() + 1;
    final out = ByteData(count * 2);
    var pos = _pos;
    for (var k = 0; k < count; k++) {
      final i = pos.floor();
      final f = pos - i;
      final a = sample(i);
      final v = i < last ? a + (sample(i + 1) - a) * f : a.toDouble();
      out.setInt16(k * 2, v.round().clamp(-32768, 32767), Endian.little);
      pos += _step;
    }
    _carry = sample(last);
    _pos = pos - last;
    return out.buffer.asUint8List();
  }
}
