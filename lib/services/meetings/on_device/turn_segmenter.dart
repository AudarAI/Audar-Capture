import 'dart:math' as math;

/// Length of one analysis frame: the diarizer's 80 ms output frame.
const frameMs = 80;
const frameSamples = 16000 * frameMs ~/ 1000;

/// What is known about one 80 ms frame of the meeting.
class FrameInfo {
  const FrameInfo({required this.speaker, required this.systemActive});

  /// Who is speaking (a diarizer slot such as `speaker_2`, or `you` /
  /// `others` without the diarizer); null in silence.
  final String? speaker;

  /// Whether what the Mac played (the remote side of a call) had speech-level
  /// sound in this frame.
  final bool systemActive;
}

/// A finished stretch of one person speaking, in frames since the session
/// started. [systemFrames] counts its frames during which system audio was
/// active: most of them means the voice came from the call, not the room.
class Turn {
  const Turn({
    required this.start,
    required this.end,
    required this.speaker,
    required this.speechFrames,
    required this.systemFrames,
  });
  final int start;
  final int end;
  final String speaker;
  final int speechFrames;
  final int systemFrames;

  int get startMs => start * frameMs;
  int get endMs => end * frameMs;
  bool get fromSystem => speechFrames > 0 && systemFrames * 2 >= speechFrames;
}

/// The turn still being spoken.
class OpenTurn {
  const OpenTurn({
    required this.start,
    required this.end,
    required this.speaker,
  });
  final int start;
  final int end;
  final String speaker;
}

/// Cuts the frame stream into speaker turns.
///
/// A turn ends after [silenceFrames] of silence, when another speaker has
/// held the floor for [switchFrames], or at [maxFrames] (cut at the quietest
/// nearby frame so words are not split). Turns with less than [minSpeech]
/// frames of speech are dropped as noise.
///
/// A turn that another speaker takes over before it has [minTakeover]
/// frames of speech is given to them instead of being cut off: the speaker
/// model often needs a moment to tell a new voice from the last one, and a
/// sub-second fragment would be transcribed badly on its own. A turn that
/// starts after a pause and stops at one still stands alone, however short.
class TurnSegmenter {
  TurnSegmenter({
    this.silenceFrames = 6, // 0.48 s
    this.switchFrames = 4, // 0.32 s
    this.maxFrames = 250, // 20 s
    this.minSpeech = 3, // 0.24 s
    this.minTakeover = 15, // 1.2 s
  });

  final int silenceFrames;
  final int switchFrames;
  final int maxFrames;
  final int minSpeech;
  final int minTakeover;

  int _frame = 0;
  int? _start;
  String? _speaker;
  int _lastSpeech = -1;
  int _speech = 0, _system = 0;

  // A different speaker seen at the end of the current turn.
  String? _rival;
  int _rivalSince = 0, _rivalRun = 0, _rivalSpeech = 0, _rivalSystem = 0;

  /// Per frame of the open turn: was it speech, was system audio active.
  final _frames = <(bool, bool, double)>[];

  /// Frames processed so far.
  int get frame => _frame;

  OpenTurn? get open => _start == null || _speaker == null
      ? null
      : OpenTurn(
          start: _start!,
          end: math.max(_lastSpeech + 1, _start! + 1),
          speaker: _speaker!,
        );

  /// Adds the next frame; returns the turns it finished. [energyDb] (the mix
  /// level) picks where an over-long turn is cut.
  List<Turn> add(FrameInfo f, {double energyDb = 0}) {
    final out = <Turn>[];
    final i = _frame++;
    final s = f.speaker;
    if (_start == null) {
      if (s == null) return out;
      _begin(i, s);
    }
    if (s != null && s != _speaker) {
      if (s == _rival) {
        _rivalRun++;
      } else {
        _rival = s;
        _rivalSince = i;
        _rivalRun = 1;
        _rivalSpeech = 0;
        _rivalSystem = 0;
      }
      _rivalSpeech++;
      if (f.systemActive) _rivalSystem++;
      if (_rivalRun >= switchFrames && _speech < minTakeover) {
        // Too short to stand alone: the new voice takes the whole turn.
        _speaker = s;
        _speech += _rivalSpeech;
        _system += _rivalSystem;
        _rival = null;
        _rivalRun = 0;
        _frames.add((true, f.systemActive, energyDb));
        _lastSpeech = i;
        return out;
      }
      if (_rivalRun >= switchFrames) {
        // The floor changed hands where the new voice started.
        final t = _close(_rivalSince);
        if (t != null) out.add(t);
        final speech = _rivalSpeech, system = _rivalSystem, since = _rivalSince;
        _begin(since, s);
        for (var k = since; k <= i; k++) {
          _frames.add((true, false, 0));
        }
        _speech = speech;
        _system = system;
        _lastSpeech = i;
        return out;
      }
    } else if (s != null) {
      _rival = null;
      _rivalRun = 0;
    }
    _frames.add((s != null, f.systemActive, energyDb));
    if (s != null) {
      _lastSpeech = i;
      if (s == _speaker) {
        _speech++;
        if (f.systemActive) _system++;
      }
    } else if (i - _lastSpeech >= silenceFrames) {
      final t = _close(_lastSpeech + 1);
      if (t != null) out.add(t);
      return out;
    }
    if (i + 1 - _start! >= maxFrames) {
      // Cut at the quietest frame in the last 1.5 s.
      final look = math.min(19, _frames.length - minSpeech);
      var cut = i + 1;
      if (look > 0) {
        var best = double.infinity;
        for (var k = _frames.length - look; k < _frames.length; k++) {
          if (_frames[k].$3 < best) {
            best = _frames[k].$3;
            cut = _start! + k + 1;
          }
        }
      }
      final keep = i + 1 - cut;
      final tail = _frames.sublist(_frames.length - keep);
      final speaker = _speaker!;
      final t = _close(cut);
      if (t != null) out.add(t);
      if (keep > 0) {
        _begin(cut, speaker);
        for (final fr in tail) {
          _frames.add(fr);
          if (fr.$1) {
            _speech++;
            if (fr.$2) _system++;
          }
        }
        _lastSpeech = i;
      }
    }
    return out;
  }

  void _begin(int at, String speaker) {
    _start = at;
    _speaker = speaker;
    _speech = 0;
    _system = 0;
    _frames.clear();
    _rival = null;
    _rivalRun = 0;
  }

  /// Ends the open turn at frame [end].
  Turn? _close(int end) {
    final start = _start, speaker = _speaker;
    _start = null;
    _speaker = null;
    _rival = null;
    _rivalRun = 0;
    _frames.clear();
    if (start == null || speaker == null || end <= start) return null;
    if (_speech < minSpeech) return null;
    return Turn(
      start: start,
      end: end,
      speaker: speaker,
      speechFrames: _speech,
      systemFrames: _system,
    );
  }

  /// The session ended: finishes the open turn.
  List<Turn> flush() {
    if (_start == null) return const [];
    final t = _close(_lastSpeech + 1);
    return t == null ? const [] : [t];
  }
}
