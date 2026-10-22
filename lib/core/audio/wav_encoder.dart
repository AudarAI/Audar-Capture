import 'dart:convert';
import 'dart:typed_data';

/// Canonical 44-byte RIFF/WAVE (PCM) writer (SPEC A-4).
Uint8List encodeWav(
  List<List<int>> chunks, {
  required int sampleRate,
  required int channels,
  int bitsPerSample = 16,
}) {
  final samples = chunks.fold<int>(0, (n, c) => n + c.length);
  final dataSize = samples * (bitsPerSample ~/ 8);
  final out = Uint8List(44 + dataSize);
  final v = ByteData.sublistView(out);
  void tag(int at, String s) => out.setRange(at, at + 4, ascii.encode(s));
  tag(0, 'RIFF');
  v.setUint32(4, 36 + dataSize, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  v
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * channels * bitsPerSample ~/ 8, Endian.little)
    ..setUint16(32, channels * bitsPerSample ~/ 8, Endian.little)
    ..setUint16(34, bitsPerSample, Endian.little);
  tag(36, 'data');
  v.setUint32(40, dataSize, Endian.little);
  var off = 44;
  for (final c in chunks) {
    for (final s in c) {
      v.setInt16(off, s, Endian.little);
      off += 2;
    }
  }
  return out;
}
