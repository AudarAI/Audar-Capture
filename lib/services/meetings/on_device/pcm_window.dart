import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

/// The recent stretch of a s16le mono stream, addressed by sample index
/// since the stream began. Old audio is dropped with [trimBefore].
class PcmWindow {
  final _chunks = ListQueue<Uint8List>();
  int _start = 0; // sample index of the first byte of _chunks.first
  int _samples = 0;

  /// Sample index just past the newest audio.
  int get end => _start + _samples;

  /// Sample index of the oldest audio still held.
  int get start => _start;

  void add(Uint8List pcm) {
    if (pcm.length < 2) return;
    final whole = pcm.length.isOdd
        ? Uint8List.sublistView(pcm, 0, pcm.length - 1)
        : pcm;
    _chunks.add(whole);
    _samples += whole.length ~/ 2;
  }

  /// Samples [from, to), clipped to what is held.
  Uint8List slice(int from, int to) {
    final a = math.max(from, _start), b = math.min(to, end);
    if (b <= a) return Uint8List(0);
    final out = Uint8List((b - a) * 2);
    var pos = _start, written = 0;
    for (final c in _chunks) {
      final n = c.length ~/ 2;
      final lo = math.max(a, pos), hi = math.min(b, pos + n);
      if (hi > lo) {
        out.setRange(written, written + (hi - lo) * 2, c, (lo - pos) * 2);
        written += (hi - lo) * 2;
      }
      pos += n;
      if (pos >= b) break;
    }
    return out;
  }

  /// Forgets whole chunks that end before [sample].
  void trimBefore(int sample) {
    while (_chunks.isNotEmpty) {
      final n = _chunks.first.length ~/ 2;
      if (_start + n > sample) break;
      _chunks.removeFirst();
      _start += n;
      _samples -= n;
    }
  }
}
