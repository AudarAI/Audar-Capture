import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../core/audio/two_track_mixer.dart';
import '../../../core/log/logger.dart';
import '../live_transcriber.dart';
import 'diarizer_client.dart';
import 'pcm_window.dart';
import 'turn_segmenter.dart';

const _log = Logger('meeting-on-device');

/// Transcribes s16le 16 kHz [pcm] on this Mac. [fast] is the quick single-beam
/// pass used live; otherwise the user's chosen quality.
typedef OnDeviceAsr = Future<String> Function(
  Uint8List pcm, {
  required bool fast,
});

/// [text] with nothing but punctuation and spaces (what the model returns for
/// noise) counts as no words.
String wordsOrEmpty(String text) {
  final t = text.trim();
  return RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t) ? t : '';
}

/// Speaker labels without the speaker model.
const youLabel = 'you';
const othersLabel = 'others';

/// Which recorded track a line came from.
const micTrack = 'mic';
const systemTrack = 'system';

/// One recorded track and the turns cut from it.
class _Lane {
  _Lane(
    this.track, {
    required this.label,
    required this.minSpeechDb,
    required this.floorRise,
  });

  final String track;

  /// Speaker of every turn when the speaker model does not label this lane.
  final String label;

  /// Below this nothing counts as speech, whatever the noise floor.
  final double minSpeechDb;

  /// How fast the noise floor follows louder sound (dB per frame).
  final double floorRise;

  final audio = PcmWindow();
  final seg = TurnSegmenter();

  /// Level (dB) of each 80 ms frame, from frame [energyBase].
  final energy = <double>[];
  int energyBase = 0;
  int _fill = 0;
  double _sum = 0;
  double floor = -60;

  /// The speaker model labels this lane's turns.
  bool diarized = false;
  int diarizedFrames = 0;

  /// Audio waiting for the speaker model.
  final held = <Uint8List>[];

  DateTime lastPartial = DateTime.fromMillisecondsSinceEpoch(0);

  int get measuredFrames => energyBase + energy.length;

  double? energyAt(int frame) {
    final i = frame - energyBase;
    return i >= 0 && i < energy.length ? energy[i] : null;
  }

  /// Adds samples; returns how many whole frames completed.
  int measure(Int16List s) {
    var done = 0;
    for (var i = 0; i < s.length; i++) {
      final v = s[i] / 32768;
      _sum += v * v;
      if (++_fill == frameSamples) {
        energy.add(
          _sum <= 0 ? -120 : 10 * math.log(_sum / frameSamples) / math.ln10,
        );
        _fill = 0;
        _sum = 0;
        done++;
      }
    }
    return done;
  }

  /// Level-based voice detection for [frame].
  bool levelSpeech(int frame) {
    final db = energyAt(frame);
    if (db == null) return false;
    // The floor follows quiet frames at once and loud ones slowly.
    floor = db < floor ? db : math.min(floor + floorRise, db);
    return db > minSpeechDb && db > floor + 12;
  }

  /// Drops audio and levels no turn can still need.
  void trim(int frame) {
    final keep = math.max(0, frame - 2);
    audio.trimBefore(keep * frameSamples);
    final drop = keep - energyBase;
    if (drop > 0 && drop <= energy.length) {
      energy.removeRange(0, drop);
      energyBase = keep;
    }
  }
}

/// The live transcript of a meeting recorded on this Mac.
///
/// The microphone (echo-cancelled) and what the Mac plays are transcribed
/// separately: turns on the microphone are you, turns in the system audio
/// are the people on the call. The speaker model (when installed) tells the
/// people on the call apart; in a meeting without call audio it labels the
/// voices in the room instead. Each turn is transcribed by the on-device
/// model as soon as it ends, and the turn still being spoken is shown as a
/// partial that is refreshed as it grows.
class OnDeviceMeetingTranscriber extends ValueNotifier<LiveTranscript>
    implements MeetingTranscriber {
  OnDeviceMeetingTranscriber({
    required this.asr,
    this.diarizer,
    this.onSegment,
    this.partialEvery = const Duration(milliseconds: 600),
    this.diarizerWait = const Duration(seconds: 90),
    this.finishTimeout = const Duration(seconds: 60),
    this.laneDecisionFrames = 12,
    this.systemAudioPending,
    this.systemWaitFrames = 125,
  }) : super(const LiveTranscript());

  final OnDeviceAsr asr;

  /// Opens the speaker model session; null when it is not installed.
  final DiarizerConnector? diarizer;

  /// Every finished line, as soon as it has its text.
  final void Function(LiveSegment segment)? onSegment;

  /// Partials are refreshed at most this often (and never more than about
  /// two thirds of the time the model is busy).
  final Duration partialEvery;

  /// How long audio is held for a speaker model that is still loading.
  final Duration diarizerWait;
  final Duration finishTimeout;

  /// The speaker model goes on the system track if call audio shows up
  /// within this many frames (1 s), else on the microphone (in person).
  final int laneDecisionFrames;

  /// True while the recording has asked for what the Mac plays and it has
  /// not arrived yet. System capture can take several seconds to start; the
  /// lane decision waits for it (up to [systemWaitFrames]) instead of
  /// putting the speaker model on the microphone during a call.
  final bool Function()? systemAudioPending;

  /// Longest wait for pending system audio before deciding anyway (10 s).
  final int systemWaitFrames;

  final _mic = _Lane(
    micTrack,
    label: youLabel,
    minSpeechDb: -50,
    floorRise: 0.05,
  );

  /// A microphone turn this quiet at its loudest is room noise or what is
  /// left of the call's echo, not someone speaking into it: measured speech
  /// peaks at -25..-9 dBFS, leftover echo and noise at about -40.
  static const _micTurnPeakDb = -35.0;

  /// When the first audio arrived, to time how fast lines appear.
  DateTime? _audioStart;
  final _sys = _Lane(
    systemTrack,
    label: othersLabel,
    minSpeechDb: -85,
    floorRise: 0.02,
  );
  bool _sawSystem = false;
  _Lane? _diarLane;

  // speaker model
  DiarizerSession? _session;
  StreamSubscription<DiarizerFrames>? _framesSub;
  bool _useDiarizer = false;
  Timer? _diarizerTimer;

  // transcription
  final _finals = <(_Lane, Turn)>[];
  bool _working = false;
  Future<void>? _partialJob;
  Duration _partialGap = Duration.zero;

  /// Recent call-side lines, to drop the microphone's echo of them when
  /// echo cancellation was not available.
  final _recentCall = <(int, int, Set<String>)>[];

  bool _started = false, _paused = false, _stopping = false, _closed = false;
  Completer<void>? _drained;

  bool get _wantsDiarizer => diarizer != null;
  bool get _fallenBack => value.labels == SpeakerLabels.youAndOthers;

  /// The lanes wait (their audio held) until the speaker model's lane is known.
  bool get _undecided => _diarLane == null && _wantsDiarizer && !_fallenBack;

  @override
  void start() {
    if (_started) return;
    _started = true;
    value = value.copyWith(
      status: LiveStatus.live,
      labels: _wantsDiarizer
          ? SpeakerLabels.loading
          : SpeakerLabels.youAndOthers,
    );
    if (_wantsDiarizer) unawaited(_connect());
  }

  Future<void> _connect() async {
    _diarizerTimer = Timer(diarizerWait, () {
      if (!_useDiarizer) _fallBack('the speaker model did not start in time');
    });
    try {
      final session = await diarizer!();
      if (_closed || _fallenBack) {
        unawaited(session.close());
        return;
      }
      _session = session;
      _useDiarizer = true;
      _diarizerTimer?.cancel();
      _framesSub = session.frames.listen(
        _onFrames,
        onError: (Object e) => _fallBack('$e'),
        onDone: () {
          if (!_stopping && !_closed) _fallBack('the speaker model stopped');
        },
      );
      value = value.copyWith(labels: SpeakerLabels.speakers);
      _log.info('speaker model connected');
      _flushHeld();
    } catch (e) {
      _fallBack('$e');
    }
  }

  /// Sends the speaker model's lane's held audio once both are known.
  void _flushHeld() {
    final lane = _diarLane, s = _session;
    if (lane == null || s == null || !lane.diarized) return;
    for (final pcm in lane.held) {
      s.add(pcm);
    }
    lane.held.clear();
  }

  /// Carries on with "You" / "Others" from the frames not yet labelled.
  void _fallBack(String why) {
    if (_closed || _fallenBack) return;
    _log.warn('speaker labels fall back to You / Others: $why');
    _diarizerTimer?.cancel();
    _useDiarizer = false;
    final s = _session;
    _session = null;
    unawaited(_framesSub?.cancel());
    _framesSub = null;
    unawaited(s?.close());
    value = value.copyWith(
      labels: SpeakerLabels.youAndOthers,
      speakerModelFailed: true,
    );
    for (final l in [_mic, _sys]) {
      l.held.clear();
      final from = l.diarized ? l.diarizedFrames : l.seg.frame;
      l.diarized = false;
      for (var f = from; f < l.measuredFrames; f++) {
        _feedLevel(l, f);
      }
    }
    _diarLane ??= _sys;
    _afterFrames();
  }

  // ------------------------------------------------------------------ audio

  @override
  void addAudio(MeetingAudio audio) {
    if (!_started || _paused || _stopping || _closed || audio.mic.isEmpty) {
      return;
    }
    _audioStart ??= DateTime.now();
    final sys = audio.system;
    // Call audio is being captured (it may well be silent for now).
    if (sys != null) _sawSystem = true;
    _ingest(_mic, audio.mic);
    _ingest(_sys, sys ?? Uint8List(audio.mic.length));
    _decideLane();
    _maybePartial();
  }

  void _ingest(_Lane lane, Uint8List pcm) {
    lane.audio.add(pcm);
    final before = lane.measuredFrames;
    final done = lane.measure(pcm16Samples(pcm));
    if (_undecided || lane.diarized) {
      // Labelled by the speaker model, or waiting to know which lane it takes.
      if (_useDiarizer && lane.diarized) {
        _session!.add(pcm);
      } else {
        lane.held.add(pcm);
      }
      return;
    }
    for (var f = before; f < before + done; f++) {
      _feedLevel(lane, f);
    }
    if (done > 0) _afterFrames();
  }

  /// After the first second: the speaker model takes the call audio if there
  /// is any, else the microphone (an in-person meeting). While system audio
  /// is still starting, it waits for it.
  void _decideLane({bool now = false}) {
    if (!_undecided) return;
    if (!now) {
      if (_mic.measuredFrames < laneDecisionFrames) return;
      final waiting = !_sawSystem && (systemAudioPending?.call() ?? false);
      if (waiting && _mic.measuredFrames < systemWaitFrames) return;
    }
    final lane = _diarLane = _sawSystem ? _sys : _mic;
    lane.diarized = true;
    _log.info(
      'speaker model listens to the ${lane.track} track after ${_mic.measuredFrames * frameMs} ms'
      '${!_sawSystem && (systemAudioPending?.call() ?? false) ? ' (system audio still not arrived)' : ''}',
    );
    final other = lane == _mic ? _sys : _mic;
    other.held.clear();
    for (var f = other.seg.frame; f < other.measuredFrames; f++) {
      _feedLevel(other, f);
    }
    _flushHeld();
    _afterFrames();
  }

  void _feedLevel(_Lane lane, int frame) {
    final speech = lane.levelSpeech(frame);
    _addTurns(
      lane,
      lane.seg.add(
        FrameInfo(
          speaker: speech ? lane.label : null,
          systemActive: lane == _sys,
        ),
        energyDb: lane.energyAt(frame) ?? -120,
      ),
    );
  }

  void _onFrames(DiarizerFrames f) {
    final lane = _diarLane;
    if (lane == null || !lane.diarized) return;
    for (var k = 0; k < f.probs.length; k++) {
      final frame = f.start + k;
      if (frame < lane.diarizedFrames) continue;
      lane.diarizedFrames = frame + 1;
      // Someone is speaking when the slots together say so, even if no
      // single slot is sure who; the likeliest slot is the speaker.
      final row = f.probs[k];
      var best = 0;
      var total = 0.0;
      for (var s = 0; s < row.length; s++) {
        total += row[s];
        if (row[s] > row[best]) best = s;
      }
      _addTurns(
        lane,
        lane.seg.add(
          FrameInfo(
            speaker: total > _speechTotal ? 'speaker_$best' : null,
            systemActive: lane == _sys,
          ),
          energyDb: lane.energyAt(frame) ?? -120,
        ),
      );
    }
    _afterFrames();
  }

  /// Speaker probabilities summing above this mean someone is speaking.
  static const _speechTotal = 0.5;

  void _addTurns(_Lane lane, List<Turn> turns) {
    if (turns.isEmpty) return;
    for (final t in turns) {
      _finals.add((lane, t));
    }
    // Both lanes feed one queue, first finished first.
    _finals.sort((a, b) => a.$2.end.compareTo(b.$2.end));
  }

  void _afterFrames() {
    for (final l in [_mic, _sys]) {
      if (_undecided || (l.diarized && !_useDiarizer)) continue; // still held
      var keep = l.diarized ? l.diarizedFrames : l.seg.frame;
      final open = l.seg.open;
      if (open != null) keep = math.min(keep, open.start);
      for (final (fl, t) in _finals) {
        if (fl == l) keep = math.min(keep, t.start);
      }
      l.trim(keep);
    }
    if (_finals.isNotEmpty) unawaited(_work());
    if (_mic.seg.open == null &&
        _sys.seg.open == null &&
        value.partial.isNotEmpty &&
        !_working) {
      value = value.copyWith(
        partial: '',
        clearPartialStart: true,
        clearPartialSpeaker: true,
      );
    }
  }

  // ---------------------------------------------------------- transcription

  Uint8List _turnAudio(_Lane lane, Turn t) {
    const pad = 2; // 160 ms
    return lane.audio.slice(
      math.max(0, t.start - pad) * frameSamples,
      (t.end + pad) * frameSamples,
    );
  }

  SpeakerSide _side(_Lane lane) =>
      lane == _sys ? SpeakerSide.call : SpeakerSide.room;

  Future<void> _work() async {
    if (_working) return;
    _working = true;
    try {
      await _partialJob;
      while (_finals.isNotEmpty && !_closed) {
        final (lane, t) = _finals.first;
        if (lane == _mic && !_loudEnough(lane, t)) {
          _finals.removeAt(0);
          _afterFrames();
          continue;
        }
        String text;
        var failed = false;
        try {
          text = wordsOrEmpty(await asr(_turnAudio(lane, t), fast: true));
          if (value.status == LiveStatus.reconnecting) {
            value = value.copyWith(status: LiveStatus.live);
          }
        } catch (e) {
          _log.warn('turn ${t.start}-${t.end} not transcribed: $e');
          if (_stopping) {
            text = ''; // kept: the later full-quality pass fills it in
            failed = true;
          } else {
            value = value.copyWith(status: LiveStatus.reconnecting);
            await Future<void>.delayed(const Duration(seconds: 2));
            continue;
          }
        }
        _finals.removeAt(0);
        if (_closed) break;
        if (lane == _mic && text.isNotEmpty && _isEcho(t, text)) {
          _log.debug('dropped an echo of the call at ${t.startMs} ms');
          text = '';
        }
        if (lane == _sys && text.isNotEmpty) _remember(t, text);
        final seg = LiveSegment(
          startMs: t.startMs,
          endMs: t.endMs,
          text: text,
          speaker: t.speaker,
          track: lane.track,
        );
        final keep = text.isNotEmpty || failed;
        final samePartial = value.partialStartMs == t.startMs;
        value = value.copyWith(
          segments: keep ? _insert(value.segments, seg) : null,
          sides: {...value.sides, t.speaker: _side(lane)},
          partial: samePartial ? '' : null,
          clearPartialStart: samePartial,
          clearPartialSpeaker: samePartial,
        );
        if (keep) onSegment?.call(seg);
        if (text.isNotEmpty && _audioStart != null && !_stopping) {
          final ended = _audioStart!.add(Duration(milliseconds: t.endMs));
          _log.info(
            '${lane.track} line ${DateTime.now().difference(ended).inMilliseconds} ms after the speech ended',
          );
        }
        _afterFrames();
      }
    } finally {
      _working = false;
      if (_finals.isEmpty) _completeDrained();
    }
    _maybePartial();
  }

  bool _loudEnough(_Lane lane, Turn t) {
    var peak = -120.0;
    for (var f = t.start; f < t.end; f++) {
      final db = lane.energyAt(f);
      if (db != null && db > peak) peak = db;
    }
    return peak >= _micTurnPeakDb;
  }

  /// Lines stay in time order whichever lane finished first.
  static List<LiveSegment> _insert(List<LiveSegment> list, LiveSegment s) {
    var i = list.length;
    while (i > 0 && list[i - 1].startMs > s.startMs) {
      i--;
    }
    return [...list.sublist(0, i), s, ...list.sublist(i)];
  }

  static Set<String> _words(String text) => RegExp(
    r'[\p{L}\p{N}]+',
    unicode: true,
  ).allMatches(text.toLowerCase()).map((m) => m.group(0)!).toSet();

  void _remember(Turn t, String text) {
    _recentCall.add((t.startMs, t.endMs, _words(text)));
    _recentCall.removeWhere((c) => c.$2 < t.startMs - 30000);
  }

  /// A microphone line that repeats what was just said on the call is the
  /// speakers' sound coming back in.
  bool _isEcho(Turn t, String text) {
    final w = _words(text);
    if (w.isEmpty) return false;
    for (final (s, e, cw) in _recentCall) {
      if (e < t.startMs - 2000 || s > t.endMs + 2000) continue;
      final common = w.intersection(cw).length;
      if (common >= 2 && common / w.length >= 0.6) return true;
    }
    return false;
  }

  /// A quick pass over the turn still being spoken (the longest-waiting lane).
  void _maybePartial() {
    if (_working ||
        _partialJob != null ||
        _stopping ||
        _closed ||
        _finals.isNotEmpty) {
      return;
    }
    final now = DateTime.now();
    final gap = _partialGap > partialEvery ? _partialGap : partialEvery;
    _Lane? pick;
    for (final l in [_mic, _sys]) {
      final open = l.seg.open;
      if (open == null || now.difference(l.lastPartial) < gap) continue;
      final seconds =
          (l.audio.end - math.max(0, open.start - 2) * frameSamples) /
          meetingSampleRate;
      if (seconds < 0.8 || seconds > 25) continue;
      if (pick == null || l.lastPartial.isBefore(pick.lastPartial)) pick = l;
    }
    final lane = pick;
    if (lane == null) return;
    final open = lane.seg.open!;
    lane.lastPartial = now;
    final pcm = lane.audio.slice(
      math.max(0, open.start - 2) * frameSamples,
      lane.audio.end,
    );
    _partialJob = () async {
      final took = Stopwatch()..start();
      try {
        final text = wordsOrEmpty(await asr(pcm, fast: true));
        _partialGap = took.elapsed * 3 ~/ 2;
        final still = lane.seg.open;
        if (_closed ||
            _stopping ||
            still == null ||
            still.start != open.start ||
            text.isEmpty) {
          return;
        }
        value = value.copyWith(
          partial: text,
          partialStartMs: open.start * frameMs,
          partialSpeaker: still.speaker,
        );
      } catch (e) {
        _log.debug('partial skipped: $e');
      } finally {
        _partialJob = null;
      }
    }();
  }

  // ------------------------------------------------------------- lifecycle

  @override
  void pause() => _paused = true;

  @override
  void resume() => _paused = false;

  @override
  Future<void> stop() async {
    if (_stopping || _closed) return;
    _stopping = true;
    _diarizerTimer?.cancel();
    try {
      _decideLane(now: true);
      if (_useDiarizer && _session != null) {
        await _session!.finish();
      } else if (_wantsDiarizer && !_fallenBack) {
        _fallBack('the meeting ended before the speaker model was ready');
      }
      for (final l in [_mic, _sys]) {
        _addTurns(l, l.seg.flush());
      }
      await _partialJob;
      if (_finals.isNotEmpty || _working) {
        final drained = _drained ??= Completer<void>();
        unawaited(_work());
        await drained.future.timeout(
          finishTimeout,
          onTimeout: () {
            _log.warn('${_finals.length} turns left untranscribed at the end');
          },
        );
      }
    } finally {
      await _closeSession();
      if (!_closed) {
        value = value.copyWith(
          status: LiveStatus.stopped,
          partial: '',
          clearPartialStart: true,
          clearPartialSpeaker: true,
        );
      }
    }
  }

  void _completeDrained() {
    final d = _drained;
    _drained = null;
    if (d != null && !d.isCompleted) d.complete();
  }

  Future<void> _closeSession() async {
    final s = _session;
    _session = null;
    // Not awaited: nothing depends on it, and a cancel future may complete
    // outside this zone.
    unawaited(_framesSub?.cancel());
    _framesSub = null;
    await s?.close();
  }

  @override
  void dispose() {
    _closed = true;
    _diarizerTimer?.cancel();
    unawaited(_closeSession());
    _completeDrained();
    super.dispose();
  }
}
