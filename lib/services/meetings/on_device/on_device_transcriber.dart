import 'dart:async';
import 'dart:math' as math;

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
typedef OnDeviceAsr = Future<String> Function(Uint8List pcm, {required bool fast});

/// [text] with nothing but punctuation and spaces (what the model returns for
/// noise) counts as no words.
String wordsOrEmpty(String text) {
  final t = text.trim();
  return RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t) ? t : '';
}

/// Speaker labels when the speaker model is not available.
const youLabel = 'you';
const othersLabel = 'others';

/// The live transcript of a meeting recorded on this Mac, with speakers.
///
/// Audio goes to the speaker model (who speaks when, ~1 s behind) and into a
/// short buffer. Turns cut from the speaker frames are transcribed by the
/// on-device speech model as soon as they end; while someone is still
/// talking, a quick pass over their turn so far is shown as the partial.
///
/// Without the speaker model (not installed, or it fails mid-meeting) a
/// level-based voice detector cuts the turns and the two recorded tracks
/// tell "You" (the microphone) from "Others" (what the Mac played).
class OnDeviceMeetingTranscriber extends ValueNotifier<LiveTranscript> implements MeetingTranscriber {
  OnDeviceMeetingTranscriber({
    required this.asr,
    this.diarizer,
    this.onSegment,
    this.partialEvery = const Duration(milliseconds: 1200),
    this.diarizerWait = const Duration(seconds: 90),
    this.finishTimeout = const Duration(seconds: 60),
    TurnSegmenter? segmenter,
  })  : _segmenter = segmenter ?? TurnSegmenter(),
        super(const LiveTranscript());

  final OnDeviceAsr asr;

  /// Opens the speaker model session; null when it is not installed.
  final DiarizerConnector? diarizer;

  /// Every finished line, in order, as soon as it has its text.
  final void Function(LiveSegment segment)? onSegment;
  final Duration partialEvery;

  /// How long audio is held for a speaker model that is still loading before
  /// falling back to "You" / "Others".
  final Duration diarizerWait;
  final Duration finishTimeout;

  final TurnSegmenter _segmenter;
  final _audio = PcmWindow();

  /// Per 80 ms frame since the start: mix level and whether system audio was active.
  final _energy = <({double db, bool system})>[];
  int _energyBase = 0; // session frame of _energy[0]
  int _frameFill = 0;
  double _frameSum = 0, _frameSysSum = 0;
  bool _hasSystem = false;

  // speaker model
  DiarizerSession? _session;
  StreamSubscription<DiarizerFrames>? _framesSub;
  final _held = <Uint8List>[]; // audio waiting for the speaker model
  bool _useDiarizer = false;
  Timer? _diarizerTimer;
  int _diarized = 0; // frames received from the speaker model

  // level-based fallback
  double _noiseFloor = -60;

  /// Level of the system track when nobody on the call is talking (it is
  /// digital, so usually near silence); speech is judged against it.
  double _systemFloor = -100;

  // transcription
  final _finals = <Turn>[];
  bool _working = false;
  Future<void>? _partialJob;
  DateTime _lastPartial = DateTime.fromMillisecondsSinceEpoch(0);

  /// Wait before the next partial: at least [partialEvery], and twice what
  /// the last one took, so a long monologue never keeps the model more than
  /// about a third busy with partials.
  Duration _partialGap = Duration.zero;
  final _votes = <String, int>{};

  bool _started = false, _paused = false, _stopping = false, _closed = false;
  Completer<void>? _drained;

  bool get _wantsDiarizer => diarizer != null;

  @override
  void start() {
    if (_started) return;
    _started = true;
    value = value.copyWith(status: LiveStatus.live, labels: _wantsDiarizer ? SpeakerLabels.loading : SpeakerLabels.youAndOthers);
    if (_wantsDiarizer) unawaited(_connect());
  }

  Future<void> _connect() async {
    _diarizerTimer = Timer(diarizerWait, () {
      if (!_useDiarizer) _fallBack('the speaker model did not start in time');
    });
    try {
      final session = await diarizer!();
      if (_closed || value.labels == SpeakerLabels.youAndOthers) {
        unawaited(session.close());
        return;
      }
      _session = session;
      _useDiarizer = true;
      _diarizerTimer?.cancel();
      _framesSub = session.frames.listen(_onFrames, onError: (Object e) => _fallBack('$e'), onDone: () {
        if (!_stopping && !_closed) _fallBack('the speaker model stopped');
      });
      for (final pcm in _held) {
        session.add(pcm);
      }
      _held.clear();
      value = value.copyWith(labels: SpeakerLabels.speakers);
      _log.info('speaker model connected');
    } catch (e) {
      _fallBack('$e');
    }
  }

  /// Carries on with "You" / "Others" from the frames not yet labelled.
  void _fallBack(String why) {
    if (_closed || value.labels == SpeakerLabels.youAndOthers) return;
    _log.warn('speaker labels fall back to You / Others: $why');
    _diarizerTimer?.cancel();
    _useDiarizer = false;
    final s = _session;
    _session = null;
    unawaited(_framesSub?.cancel());
    _framesSub = null;
    unawaited(s?.close());
    _held.clear();
    value = value.copyWith(labels: SpeakerLabels.youAndOthers, speakerModelFailed: true);
    // Label the frames already measured but never diarized.
    for (var f = _diarized; f < _energyBase + _energy.length; f++) {
      _feedLevel(f);
    }
    _afterFrames();
  }

  // ------------------------------------------------------------------ audio

  @override
  void addAudio(MeetingAudio audio) {
    if (!_started || _paused || _stopping || _closed || audio.mix.isEmpty) return;
    if (audio.system != null) _hasSystem = true;
    _audio.add(audio.mix);
    _measure(audio);
    if (_useDiarizer) {
      _session?.add(audio.mix);
    } else if (_wantsDiarizer && value.labels == SpeakerLabels.loading) {
      _held.add(audio.mix);
    }
    _maybePartial();
  }

  /// Splits the audio into 80 ms frames: mix level and system activity.
  void _measure(MeetingAudio a) {
    final mix = pcm16Samples(a.mix);
    final sys = a.system == null ? null : pcm16Samples(a.system!);
    for (var i = 0; i < mix.length; i++) {
      final m = mix[i] / 32768;
      _frameSum += m * m;
      if (sys != null) {
        final v = sys[i] / 32768;
        _frameSysSum += v * v;
      }
      if (++_frameFill == frameSamples) {
        double db(double sum) => sum <= 0 ? -120 : 10 * math.log(sum / frameSamples) / math.ln10;
        final sysDb = db(_frameSysSum);
        // Follows quiet frames at once and loud ones slowly, like the voice
        // detector: a call's level varies with the person and their mic.
        _systemFloor = sysDb < _systemFloor ? sysDb : math.min(_systemFloor + 0.02, sysDb);
        _energy.add((db: db(_frameSum), system: sys != null && sysDb > _systemFloor + _systemSpeechAbove && sysDb > _systemMinDb));
        _frameFill = 0;
        _frameSum = 0;
        _frameSysSum = 0;
        if (!_useDiarizer && !(_wantsDiarizer && value.labels == SpeakerLabels.loading)) {
          _feedLevel(_energyBase + _energy.length - 1);
          _afterFrames();
        }
      }
    }
  }

  /// Speaker probabilities summing above this mean someone is speaking.
  static const _speechTotal = 0.5;

  /// System audio this far above its quiet level, and above [_systemMinDb],
  /// is someone talking on the call.
  static const _systemSpeechAbove = 15.0;
  static const _systemMinDb = -85.0;

  ({double db, bool system})? _energyAt(int frame) {
    final i = frame - _energyBase;
    return i >= 0 && i < _energy.length ? _energy[i] : null;
  }

  /// Level-based voice detection for one frame.
  void _feedLevel(int frame) {
    final e = _energyAt(frame);
    if (e == null) return;
    // The floor follows quiet frames quickly and loud ones slowly.
    _noiseFloor = e.db < _noiseFloor ? e.db : math.min(_noiseFloor + 0.05, e.db);
    final speech = e.db > -50 && e.db > _noiseFloor + 12;
    final label = !speech ? null : (_hasSystem ? (e.system ? othersLabel : youLabel) : youLabel);
    _addTurns(_segmenter.add(FrameInfo(speaker: label, systemActive: e.system), energyDb: e.db));
  }

  void _onFrames(DiarizerFrames f) {
    for (var k = 0; k < f.probs.length; k++) {
      final frame = f.start + k;
      if (frame < _diarized) continue;
      _diarized = frame + 1;
      // Someone is speaking when the slots together say so, even if no
      // single slot is sure who: with an unfamiliar voice the model spreads
      // it across slots, and the words must not be lost. The likeliest slot
      // is the speaker.
      final row = f.probs[k];
      var best = 0;
      var total = 0.0;
      for (var s = 0; s < row.length; s++) {
        total += row[s];
        if (row[s] > row[best]) best = s;
      }
      final e = _energyAt(frame);
      _addTurns(_segmenter.add(
        FrameInfo(speaker: total > _speechTotal ? 'speaker_$best' : null, systemActive: e?.system ?? false),
        energyDb: e?.db ?? -120,
      ));
    }
    _afterFrames();
  }

  void _addTurns(List<Turn> turns) {
    for (final t in turns) {
      _finals.add(t);
      if (t.speaker != youLabel && t.speaker != othersLabel) {
        _votes[t.speaker] = (_votes[t.speaker] ?? 0) + (t.fromSystem ? t.speechFrames : -t.speechFrames);
      }
    }
  }

  void _afterFrames() {
    _trim();
    if (_finals.isNotEmpty) unawaited(_work());
    final open = _segmenter.open;
    if (open == null && value.partial.isNotEmpty && !_working) {
      value = value.copyWith(partial: '', clearPartialStart: true, clearPartialSpeaker: true);
    }
  }

  /// Drops audio and levels no turn can still need.
  void _trim() {
    final open = _segmenter.open;
    var keepFrame = _segmenter.frame;
    if (open != null) keepFrame = math.min(keepFrame, open.start);
    if (_finals.isNotEmpty) keepFrame = math.min(keepFrame, _finals.first.start);
    keepFrame = math.max(0, keepFrame - 2);
    _audio.trimBefore(keepFrame * frameSamples);
    final drop = keepFrame - _energyBase;
    if (drop > 0 && drop <= _energy.length) {
      _energy.removeRange(0, drop);
      _energyBase = keepFrame;
    }
  }

  // ---------------------------------------------------------- transcription

  /// Audio of frames [start, end) with a little margin.
  Uint8List _turnAudio(int start, int end) {
    const pad = 2; // 160 ms
    return _audio.slice(math.max(0, start - pad) * frameSamples, (end + pad) * frameSamples);
  }

  Future<void> _work() async {
    if (_working) return;
    _working = true;
    try {
      await _partialJob;
      while (_finals.isNotEmpty && !_closed) {
        final t = _finals.first;
        final pcm = _turnAudio(t.start, t.end);
        String text;
        try {
          text = wordsOrEmpty(await asr(pcm, fast: true));
          if (value.status == LiveStatus.reconnecting) value = value.copyWith(status: LiveStatus.live);
        } catch (e) {
          _log.warn('turn ${t.start}-${t.end} not transcribed: $e');
          if (_stopping) {
            text = ''; // kept: the later full-quality pass fills it in
          } else {
            value = value.copyWith(status: LiveStatus.reconnecting);
            await Future<void>.delayed(const Duration(seconds: 2));
            continue;
          }
        }
        _finals.removeAt(0);
        if (_closed) break;
        final seg = LiveSegment(startMs: t.startMs, endMs: t.endMs, text: text, speaker: _labelled ? t.speaker : null);
        final sides = {...value.sides, if (seg.speaker != null) seg.speaker!: _sideOf(seg.speaker!)};
        final samePartial = value.partialStartMs == t.startMs;
        value = value.copyWith(
          segments: text.isEmpty && !_stopping ? null : [...value.segments, seg],
          sides: sides,
          partial: samePartial ? '' : null,
          clearPartialStart: samePartial,
          clearPartialSpeaker: samePartial,
        );
        if (text.isNotEmpty || _stopping) onSegment?.call(seg);
        _trim();
      }
    } finally {
      _working = false;
      if (_finals.isEmpty) _completeDrained();
    }
    _maybePartial();
  }

  bool get _labelled => value.labels != SpeakerLabels.youAndOthers || _hasSystem;

  SpeakerSide _sideOf(String label) => switch (label) {
        youLabel => SpeakerSide.room,
        othersLabel => SpeakerSide.call,
        _ => (_votes[label] ?? 0) > 0 ? SpeakerSide.call : SpeakerSide.room,
      };

  /// A quick pass over the turn still being spoken.
  void _maybePartial() {
    if (_working || _partialJob != null || _stopping || _closed || _finals.isNotEmpty) return;
    final open = _segmenter.open;
    if (open == null) return;
    final now = DateTime.now();
    final gap = _partialGap > partialEvery ? _partialGap : partialEvery;
    if (now.difference(_lastPartial) < gap) return;
    final endSample = _audio.end;
    final startSample = math.max(0, open.start - 2) * frameSamples;
    final seconds = (endSample - startSample) / meetingSampleRate;
    if (seconds < 1.0 || seconds > 25) return;
    _lastPartial = now;
    final pcm = _audio.slice(startSample, endSample);
    final turnStart = open.start;
    _partialJob = () async {
      final took = Stopwatch()..start();
      try {
        final text = wordsOrEmpty(await asr(pcm, fast: true));
        _partialGap = took.elapsed * 2;
        final still = _segmenter.open;
        if (_closed || _stopping || still == null || still.start != turnStart || text.isEmpty) return;
        value = value.copyWith(
          partial: text,
          partialStartMs: turnStart * frameMs,
          partialSpeaker: _labelled ? still.speaker : null,
          clearPartialSpeaker: !_labelled,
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
      if (_useDiarizer && _session != null) {
        await _session!.finish();
      } else if (_wantsDiarizer && value.labels == SpeakerLabels.loading) {
        _fallBack('the meeting ended before the speaker model was ready');
      }
      _addTurns(_segmenter.flush());
      await _partialJob;
      if (_finals.isNotEmpty || _working) {
        final drained = _drained ??= Completer<void>();
        unawaited(_work());
        await drained.future.timeout(finishTimeout, onTimeout: () {
          _log.warn('${_finals.length} turns left untranscribed at the end');
        });
      }
    } finally {
      await _closeSession();
      if (!_closed) {
        value = value.copyWith(status: LiveStatus.stopped, partial: '', clearPartialStart: true, clearPartialSpeaker: true);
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
