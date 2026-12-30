import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/audio/pcm_resampler.dart';
import '../../core/log/logger.dart';
import '../../platform/platform_services.dart';
import '../meetings/meeting_drafts.dart';
import '../stt/audar_stt_session.dart' show audarSampleRate;
import 'live_translator.dart';
import 'lt_idle.dart';
import 'lt_models.dart';

const _log = Logger('live-translate');

enum LtPhase { idle, live, paused, ending }

/// Builds the translator for one session.
typedef LiveTranslatorFactory = LiveTranslator Function(
  String targetLanguage,
  int Function() elapsedMs,
);

/// Hands a finished recording to Meeting Notes for AI notes; completes with
/// the meeting id, or null when the upload failed (the recording then waits
/// in the Meeting Notes list for a retry).
typedef NotesRequester = Future<String?> Function(MeetingDraft draft);

/// How a session ended.
enum LtEndResult { saved, empty }

/// One Live Translation session:
///
/// mic → [LiveTranslator] (sentences + translations on screen) and a 16 kHz
/// WAV kept until the end → End saves the transcript to [history]; with
/// "Generate AI notes" the WAV goes to Meeting Notes, which transcribes it
/// and writes the notes (Audar has no notes-from-text endpoint). A session
/// that heard nothing saves nothing.
class LiveTranslateSession extends ChangeNotifier {
  LiveTranslateSession({
    required this.capture,
    required this.translator,
    required this.history,
    required this.audioDir,
    this.requestNotes,
    this.microphoneId,
    this.snoozedUntil,
    this.setSnoozedUntil,
    this.inputSampleRate = 24000,
    LtIdleWatcher? idle,
    this.tickEvery = const Duration(seconds: 1),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       idle = idle ?? LtIdleWatcher() {
    _sweepAudio();
  }

  final AudioCapture capture;
  final LiveTranslatorFactory translator;
  final LtHistoryStore history;

  /// Where the session's WAV lives until the end.
  final Directory audioDir;
  final NotesRequester? requestNotes;
  final String? Function()? microphoneId;

  /// Shared with Meeting Notes (`preferences.meetingAutoEndSnoozeUntilSec`).
  final DateTime? Function()? snoozedUntil;
  final void Function(DateTime until)? setSnoozedUntil;
  final int inputSampleRate;
  final LtIdleWatcher idle;
  final Duration tickEvery;
  final DateTime Function() _clock;

  final _autoStopped = StreamController<void>.broadcast();
  final _ended = StreamController<({String? recordId, bool notes})>.broadcast();

  /// The idle countdown ran out and ended the session.
  Stream<void> get autoStopped => _autoStopped.stream;

  /// A session ended: the saved record (null when nothing was heard) and
  /// whether AI notes were asked for.
  Stream<({String? recordId, bool notes})> get ended => _ended.stream;

  LtPhase _phase = LtPhase.idle;
  LtPhase get phase => _phase;
  bool get isActive => _phase != LtPhase.idle;
  bool get isPaused => _phase == LtPhase.paused;

  LiveTranslator? live;
  double level = 0;

  /// Speech has been heard while the transcript is still empty
  /// ("Recognizing…" instead of "Start speaking").
  bool speechHeard = false;

  /// Shown as floating subtitles instead of in the window.
  bool subtitleMode = false;

  /// Display options of the transcript and the subtitles (not persisted).
  bool showOriginal = true;
  bool showTranslation = true;

  void setDisplay({bool? original, bool? translation}) {
    showOriginal = original ?? showOriginal;
    showTranslation = translation ?? showTranslation;
    notifyListeners();
  }

  /// Record ids whose AI notes are being uploaded.
  final Set<String> notesUploading = {};

  String? _id;
  DateTime? _startedAt;
  WavFileWriter? _writer;
  PcmResampler? _resampler;
  StreamSubscription<AudioFrame>? _audioSub;
  Timer? _ticker;
  Duration _accumulated = Duration.zero;
  DateTime? _runningSince;

  Duration get elapsed {
    final since = _runningSince;
    return since == null
        ? _accumulated
        : _accumulated + _clock().difference(since);
  }

  String get targetLanguage => live?.targetLanguage ?? '';

  /// Time left on the idle end countdown; null when it is not showing.
  Duration? get autoEndRemaining => isActive ? idle.remaining(_clock()) : null;

  void _set(LtPhase p) {
    _phase = p;
    notifyListeners();
  }

  /// Leftovers of a session interrupted by a crash.
  void _sweepAudio() {
    try {
      if (!audioDir.existsSync()) return;
      for (final f in audioDir.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.wav'),
      )) {
        f.deleteSync();
      }
    } catch (e) {
      _log.warn('cannot clean ${audioDir.path}: $e');
    }
  }

  // ---------------------------------------------------------------- session

  Future<void> start({
    required String targetLanguage,
    bool subtitles = false,
  }) async {
    if (isActive) return;
    final now = _clock();
    final id = 'lt${now.millisecondsSinceEpoch}';
    _id = id;
    _startedAt = now;
    _accumulated = Duration.zero;
    _runningSince = now;
    level = 0;
    speechHeard = false;
    subtitleMode = subtitles;
    _set(LtPhase.live);
    try {
      _writer = await WavFileWriter.create(
        File('${audioDir.path}/$id.wav'),
        sampleRate: audarSampleRate,
      );
    } catch (e, st) {
      // Notes need the recording, the translation does not.
      _log.warn('cannot record ${audioDir.path}/$id.wav', e, st);
    }
    if (_id != id || !isActive) return;
    live?.dispose();
    live = translator(targetLanguage, () => elapsed.inMilliseconds)
      ..addListener(_onLive)
      ..start();
    idle.start();
    _openCapture();
    _ticker = Timer.periodic(tickEvery, (_) => _tick());
    _log.info(
      'session $id started (target ${targetLanguage.isEmpty ? 'off' : targetLanguage})',
    );
    notifyListeners();
  }

  void setTargetLanguage(String lang) {
    live?.setTargetLanguage(lang);
    notifyListeners();
  }

  void setSubtitleMode(bool on) {
    if (subtitleMode == on) return;
    subtitleMode = on;
    notifyListeners();
  }

  String _lastLive = '';

  void _onLive() {
    final v = live?.value;
    if (v == null) return;
    final key = '${v.rows.length}:${v.partial}';
    if (key != _lastLive) {
      _lastLive = key;
      if (!v.isEmpty) {
        final was = idle.showing;
        idle.activity(_clock());
        if (was) notifyListeners();
      }
    }
  }

  void _tick() {
    if (!isActive || _phase == LtPhase.ending) return;
    final now = _clock();
    final action = idle.tick(
      now,
      listening:
          live?.value.status == LiveStatus.live && _phase == LtPhase.live,
      snoozed: snoozedUntil?.call()?.isAfter(now) ?? false,
    );
    switch (action) {
      case LtIdleAction.remind:
        _log.info('idle reminder');
      case LtIdleAction.stop:
        _log.info('idle countdown ran out, ending the session');
        _autoStopped.add(null);
        unawaited(end());
        return;
      case LtIdleAction.none:
        break;
    }
    notifyListeners();
  }

  void _openCapture() {
    _resampler = PcmResampler(inputSampleRate, audarSampleRate);
    _audioSub = capture
        .start(deviceId: microphoneId?.call())
        .listen(
          (f) {
            _writer?.add(_resampler!.convert(f.data));
            live?.addAudio(f.data);
            level = f.level;
            // A raw RMS of 0.01 is −40 dB, i.e. 1/3 on this dB scale.
            if (!speechHeard &&
                f.level >= 1 / 3 &&
                (live?.value.isEmpty ?? true)) {
              speechHeard = true;
            }
          },
          onError: (Object e, StackTrace st) {
            _log.error('capture failed', e, st);
            if (_phase == LtPhase.live) unawaited(end());
          },
        );
  }

  void _closeCapture() {
    unawaited(_audioSub?.cancel());
    _audioSub = null;
    unawaited(capture.stop());
    level = 0;
  }

  void pause() {
    if (_phase != LtPhase.live) return;
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    idle.paused(_clock());
    live?.pause();
    _set(LtPhase.paused);
  }

  void resume() {
    if (_phase != LtPhase.paused) return;
    _runningSince = _clock();
    idle.resumed(_clock());
    live?.resume();
    _openCapture();
    _set(LtPhase.live);
  }

  void togglePause() => isPaused ? resume() : pause();

  // --------------------------------------------------------- idle reminder

  void keepTranslating() {
    idle.keepTranslating(_clock());
    notifyListeners();
  }

  void snoozeReminders(int minutes) {
    setSnoozedUntil?.call(_clock().add(Duration(minutes: minutes)));
    keepTranslating();
  }

  void reminderHovered(bool on) => idle.hovered(_clock(), on);

  // -------------------------------------------------------------------- end

  /// Whether anything has been heard (End then offers to save).
  bool get hasContent => !(live?.value.isEmpty ?? true);

  /// Ends the session: saves the transcript, and with [notes] hands the
  /// recording to Meeting Notes ([notesLanguage]: `auto` or a code).
  Future<LtEndResult> end({
    bool notes = false,
    String notesLanguage = 'auto',
  }) async {
    if (!isActive || _phase == LtPhase.ending) return LtEndResult.empty;
    _ticker?.cancel();
    idle.stop();
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    _set(LtPhase.ending);
    await live?.stop();
    final writer = _writer;
    _writer = null;
    await writer?.close();
    final id = _id!;
    final v = live?.value;
    final rows = [
      for (final r in v?.rows ?? const <LtRow>[])
        (startMs: r.startMs, text: r.text, translation: r.translation),
      if (v != null && v.partial.trim().isNotEmpty)
        (
          startMs: v.partialStartMs ?? 0,
          text: v.partial.trim(),
          translation: null,
        ),
    ];
    live?.dispose();
    live = null;
    subtitleMode = false;
    if (rows.isEmpty) {
      _log.info('session $id heard nothing, discarded');
      await _deleteQuietly(writer?.file);
      _set(LtPhase.idle);
      _ended.add((recordId: null, notes: false));
      return LtEndResult.empty;
    }
    final record = LtRecord(
      id: id,
      createdAt: _startedAt!,
      durationMs: _accumulated.inMilliseconds,
      targetLanguage: v?.targetLanguage ?? '',
      rows: rows,
    );
    history.put(record);
    _log.info('session $id saved: ${rows.length} sentences');
    final upload =
        notes &&
        writer != null &&
        requestNotes != null &&
        writer.dataBytes >= audarSampleRate * 2;
    if (upload) {
      unawaited(_uploadNotes(record, writer, notesLanguage));
    } else {
      await _deleteQuietly(writer?.file);
    }
    _set(LtPhase.idle);
    _ended.add((recordId: id, notes: upload));
    return LtEndResult.saved;
  }

  Future<void> _uploadNotes(
    LtRecord record,
    WavFileWriter writer,
    String notesLanguage,
  ) async {
    notesUploading.add(record.id);
    notifyListeners();
    try {
      final meetingId = await requestNotes!(
        MeetingDraft(
          id: record.id,
          path: writer.file.path,
          createdAt: record.createdAt,
          notesLanguage: notesLanguage,
          durationMs: writer.duration.inMilliseconds,
          liveTranscript: record.rows.map((r) => r.text).join('\n'),
          error: 'pending',
        ),
      );
      if (meetingId != null) history.put(record.withMeeting(meetingId));
    } catch (e, st) {
      _log.error('notes for ${record.id} failed', e, st);
    } finally {
      notesUploading.remove(record.id);
      notifyListeners();
    }
  }

  Future<void> _deleteQuietly(File? f) async {
    try {
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_audioSub?.cancel());
    if (isActive) unawaited(capture.stop());
    unawaited(_writer?.close());
    live?.dispose();
    unawaited(_autoStopped.close());
    unawaited(_ended.close());
    super.dispose();
  }
}
