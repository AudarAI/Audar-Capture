import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'pcm_resampler.dart';

/// Sample rate of everything a meeting records and analyses.
const meetingSampleRate = 16000;

/// [pcm] (s16le) as samples. Bytes from a platform channel are a view that
/// may start at an odd offset, which a 16-bit view cannot; those are copied.
Int16List pcm16Samples(Uint8List pcm) {
  final bytes = pcm.length ~/ 2 * 2;
  if (pcm.offsetInBytes.isEven) return Int16List.sublistView(pcm, 0, bytes);
  return Int16List.sublistView(
    Uint8List.fromList(Uint8List.sublistView(pcm, 0, bytes)),
  );
}

/// One stretch of meeting audio: the microphone, what the Mac played (the
/// other people on a call) and their mix, all s16le 16 kHz mono and the same
/// length. [system] is null when system audio is not being captured.
class MeetingAudio {
  const MeetingAudio({required this.mix, required this.mic, this.system});
  final Uint8List mix;
  final Uint8List mic;
  final Uint8List? system;

  int get samples => mix.length ~/ 2;
}

/// Lines the system-audio track up with the microphone and mixes them.
///
/// The microphone is the clock: each microphone chunk takes the same number
/// of system samples (silence while system audio is late or absent). The two
/// devices' clocks drift slightly apart, so system audio queued beyond
/// [maxSystemLag] is dropped from the front.
class TwoTrackMixer {
  TwoTrackMixer({
    required int micRate,
    this.maxSystemLag = const Duration(milliseconds: 300),
  }) : _mic = PcmResampler(micRate, meetingSampleRate);

  final PcmResampler _mic;
  final Duration maxSystemLag;

  /// Queued system samples, oldest first.
  final _queue = ListQueue<Int16List>();
  int _queueHead = 0; // read offset into _queue.first
  int _queued = 0;

  /// Whether system audio is part of the recording.
  bool hasSystem = false;

  /// System samples dropped to keep the tracks in step (for diagnostics).
  int droppedSystemSamples = 0;

  int get _maxLagSamples =>
      maxSystemLag.inMicroseconds * meetingSampleRate ~/ 1000000;

  /// s16le 16 kHz mono from system audio.
  void addSystem(Uint8List pcm) {
    if (pcm.length < 2) return;
    hasSystem = true;
    _queue.add(Int16List.fromList(pcm16Samples(pcm)));
    _queued += pcm.length ~/ 2;
  }

  /// System audio stopped: what is queued is discarded.
  void dropSystem() {
    hasSystem = false;
    _queue.clear();
    _queueHead = 0;
    _queued = 0;
  }

  /// A microphone chunk (s16le at the capture rate) and the system audio
  /// that goes with it.
  MeetingAudio addMic(Uint8List pcm) {
    final mic16 = _mic.convert(pcm);
    final n = mic16.length ~/ 2;
    final micS = pcm16Samples(mic16);
    if (!hasSystem) return MeetingAudio(mix: mic16, mic: mic16);
    final sys = Int16List(n);
    var filled = 0;
    while (filled < n && _queue.isNotEmpty) {
      final head = _queue.first;
      final take = math.min(n - filled, head.length - _queueHead);
      sys.setRange(filled, filled + take, head, _queueHead);
      filled += take;
      _queueHead += take;
      _queued -= take;
      if (_queueHead == head.length) {
        _queue.removeFirst();
        _queueHead = 0;
      }
    }
    // Drift: keep the system track from running ahead of the microphone.
    var excess = _queued - _maxLagSamples;
    while (excess > 0 && _queue.isNotEmpty) {
      final head = _queue.first;
      final drop = math.min(excess, head.length - _queueHead);
      _queueHead += drop;
      _queued -= drop;
      excess -= drop;
      droppedSystemSamples += drop;
      if (_queueHead == head.length) {
        _queue.removeFirst();
        _queueHead = 0;
      }
    }
    final mix = Int16List(n);
    for (var i = 0; i < n; i++) {
      final v = micS[i] + sys[i];
      mix[i] = v > 32767 ? 32767 : (v < -32768 ? -32768 : v);
    }
    return MeetingAudio(
      mix: mix.buffer.asUint8List(),
      mic: mic16,
      system: sys.buffer.asUint8List(),
    );
  }
}

/// Root-mean-square level of s16le samples [from, to) as dBFS (-120 for silence).
double pcm16Dbfs(Uint8List pcm, [int from = 0, int? to]) {
  final s = pcm16Samples(pcm);
  final end = math.min(to ?? s.length, s.length);
  if (end <= from) return -120;
  var sum = 0.0;
  for (var i = from; i < end; i++) {
    final v = s[i] / 32768;
    sum += v * v;
  }
  final rms = math.sqrt(sum / (end - from));
  return rms <= 1e-6 ? -120 : 20 * math.log(rms) / math.ln10;
}
