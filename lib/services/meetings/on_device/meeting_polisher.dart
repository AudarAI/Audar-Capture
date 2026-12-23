import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/log/logger.dart';
import '../local_meetings.dart';
import 'on_device_transcriber.dart' show wordsOrEmpty;

const _log = Logger('meeting-polish');

/// Transcribes s16le 16 kHz [pcm] at the user's chosen (full) quality.
typedef FullQualityAsr = Future<String> Function(Uint8List pcm);

/// After an on-device meeting, re-transcribes each line at full quality
/// (live lines use the quick single-beam pass), one line at a time and only
/// while the app is otherwise idle, so it never competes with a recording
/// or a dictation. A line with no words in either pass was noise and is
/// removed; when only the full pass comes back empty, the live text stays.
class MeetingPolisher {
  MeetingPolisher({
    required this.store,
    required this.asr,
    required this.idle,
    required this.enabled,
    this.checkEvery = const Duration(seconds: 3),
  });

  final LocalMeetingStore store;
  final FullQualityAsr asr;

  /// Nothing else needs the speech model now (no meeting, no dictation, and
  /// the model is loaded).
  final bool Function() idle;

  /// The user chose full quality (with "Faster" the live lines are final).
  final bool Function() enabled;
  final Duration checkEvery;

  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;

  /// Lines that failed twice this session are not retried until restart.
  final _failed = <String, int>{};

  /// Watches [store]; the timer only runs while some line is waiting.
  void start() {
    store.addListener(_onStore);
    _onStore();
  }

  void _onStore() {
    final waiting = enabled() && _nextLine() != null;
    if (waiting) {
      _timer ??= Timer.periodic(checkEvery, (_) => unawaited(_tick()));
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// A meeting was saved or a setting changed: look again soon.
  void poke() {
    if (_disposed) return;
    _onStore();
    if (_timer != null) unawaited(_tick());
  }

  Future<void> _tick() async {
    if (_busy || _disposed || !enabled() || !idle() || _nextLine() == null) return;
    _busy = true;
    try {
      while (!_disposed && enabled() && idle()) {
        final job = _nextLine();
        if (job == null) break;
        await _polish(job.$1, job.$2);
      }
    } finally {
      _busy = false;
    }
  }

  (LocalMeeting, int)? _nextLine() {
    for (final m in store.meetings) {
      if (m.recording) continue;
      for (var i = 0; i < m.segments.length; i++) {
        final s = m.segments[i];
        if (!s.polished && (_failed['${m.id}@${s.startMs}'] ?? 0) < 2) return (m, i);
      }
    }
    return null;
  }

  Future<void> _polish(LocalMeeting m, int index) async {
    final seg = m.segments[index];
    final key = '${m.id}@${seg.startMs}';
    try {
      final pcm = await readWavSlice(store.audioFile(m.id), seg.startMs - 160, seg.endMs + 160);
      if (pcm.length < 16000 * 2 ~/ 5) {
        // Under 0.2 s: nothing to improve.
        store.polishSegment(m.id, index, seg.text);
        return;
      }
      final text = wordsOrEmpty(await asr(pcm));
      // The meeting may have been edited or deleted meanwhile.
      final now = store.byId(m.id);
      if (now == null || index >= now.segments.length || now.segments[index].startMs != seg.startMs) return;
      store.polishSegment(m.id, index, text.trim().isEmpty && seg.text.trim().isNotEmpty ? seg.text : text);
    } catch (e) {
      _failed[key] = (_failed[key] ?? 0) + 1;
      _log.warn('line ${seg.startMs} of ${m.id} not polished: $e');
    }
  }

  void dispose() {
    _disposed = true;
    store.removeListener(_onStore);
    _timer?.cancel();
  }
}

/// Samples between [fromMs] and [toMs] of a 16 kHz mono s16le WAV with a
/// 44-byte header.
Future<Uint8List> readWavSlice(File wav, int fromMs, int toMs) async {
  final raf = await wav.open();
  try {
    final dataBytes = math.max(0, await raf.length() - 44);
    final from = math.max(0, fromMs) * 32;
    final to = math.min(dataBytes, math.max(0, toMs) * 32);
    if (to <= from) return Uint8List(0);
    await raf.setPosition(44 + from);
    return await raf.read(to - from);
  } finally {
    await raf.close();
  }
}
