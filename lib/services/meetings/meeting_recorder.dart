import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/audio/pcm_resampler.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../../platform/platform_services.dart';
import '../stt/audar_stt_session.dart' show AudarApiException, audarSampleRate;
import '../stt/recognition_session.dart' show SttError;
import 'live_transcriber.dart';
import 'meeting_drafts.dart';
import 'meetings_api.dart';

const _log = Logger('meeting');

enum MeetingRecPhase { idle, starting, recording, paused, saving, uploading, failed }

/// Why a recording could not be turned into a meeting.
enum MeetingFailure { microphone, noAudio, tooLarge, upload, network, auth, quota }

/// Builds the live transcriber for one recording; [elapsedMs] is the
/// recording position used to time-stamp sentences.
typedef LiveTranscriberFactory = MeetingLiveTranscriber Function(int Function() elapsedMs);

/// Records a meeting and hands it to the Audar Meeting Notes pipeline:
///
/// mic → 16 kHz WAV on disk (a [MeetingDraft]) + live preview transcript →
/// stop → `POST /meetings` → PUT the WAV → `POST /meetings/{id}/start`.
///
/// The server then transcribes (with speakers) and writes the notes; the
/// detail screen polls for them. A recording whose upload fails stays a draft
/// that can be retried or discarded, and one interrupted by a crash is
/// recovered as such a draft on the next launch.
class MeetingRecorder extends ChangeNotifier {
  MeetingRecorder({
    required this.capture,
    required this.api,
    required this.drafts,
    required this.liveTranscriber,
    this.microphoneId,
    this.notesLanguage,
    this.inputSampleRate = 24000,
    this.maxDuration = const Duration(hours: 4),
    this.autoEndEnabled,
    this.noContentIdle = const Duration(seconds: 60),
    this.endCountdown = const Duration(seconds: 60),
    this.tickEvery = const Duration(seconds: 1),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _recoverInterrupted();
  }

  final AudioCapture capture;
  final MeetingsApi api;
  final MeetingDraftStore drafts;
  final LiveTranscriberFactory liveTranscriber;
  final String? Function()? microphoneId;

  /// `auto` or a language code; read when the meeting is created.
  final String Function()? notesLanguage;
  final int inputSampleRate;

  /// Recording stops by itself after this long.
  final Duration maxDuration;

  /// `preferences.meetingAutoEndEnabled`: offer to end a meeting nobody
  /// speaks in. After [noContentIdle] without live transcript a reminder
  /// counts down [endCountdown], then the recording stops and uploads.
  final bool Function()? autoEndEnabled;
  final Duration noContentIdle;
  final Duration endCountdown;

  /// Timer / auto-end / max-duration check interval.
  final Duration tickEvery;
  final DateTime Function() _clock;

  /// Interrupted recordings smaller than this are dropped on recovery.
  static const minRecoverableBytes = 45 * 1024;

  final _created = StreamController<String>.broadcast();

  /// Meeting ids handed to the server (navigate to their detail page).
  Stream<String> get created => _created.stream;

  MeetingRecPhase _phase = MeetingRecPhase.idle;
  MeetingRecPhase get phase => _phase;
  bool get isActive => _phase == MeetingRecPhase.recording || _phase == MeetingRecPhase.paused || _phase == MeetingRecPhase.starting;
  bool get isBusy => _phase != MeetingRecPhase.idle && _phase != MeetingRecPhase.failed;

  String title = '';
  String personalNotes = '';
  double level = 0;

  /// 0..1 while uploading.
  double uploadProgress = 0;
  MeetingFailure? failure;
  String? failureDetail;

  /// Draft being recorded or uploaded.
  String? draftId;
  MeetingLiveTranscriber? live;

  WavFileWriter? _writer;
  PcmResampler? _resampler;
  StreamSubscription<AudioFrame>? _audioSub;
  Timer? _ticker;
  Duration _accumulated = Duration.zero;
  DateTime? _runningSince;

  DateTime? _lastActivity;
  DateTime? _endDeadline;

  /// Time left before the auto-end stops the recording; null when no
  /// reminder is showing.
  Duration? get autoEndRemaining {
    final d = _endDeadline;
    if (d == null) return null;
    final left = d.difference(_clock());
    return left.isNegative ? Duration.zero : left;
  }

  Duration get elapsed {
    final since = _runningSince;
    return since == null ? _accumulated : _accumulated + _clock().difference(since);
  }

  void _set(MeetingRecPhase p) {
    _phase = p;
    notifyListeners();
  }

  void _recoverInterrupted() {
    for (final d in drafts.drafts.where((d) => d.error == null)) {
      _log.warn('recovering interrupted recording ${d.id}');
      unawaited(() async {
        try {
          final bytes = await d.file.length();
          // Like the original: a stub under 45 KB is not worth keeping.
          if (bytes < minRecoverableBytes) {
            await drafts.remove(d.id);
            return;
          }
          await repairWavHeader(d.file, sampleRate: audarSampleRate);
          drafts.put(d.copyWith(error: 'interrupted', durationMs: (bytes - 44) * 1000 ~/ (audarSampleRate * 2)));
        } catch (e) {
          _log.warn('cannot recover ${d.id}: $e');
        }
      }());
    }
  }

  // ------------------------------------------------------------- recording

  Future<void> start({String title = ''}) async {
    if (isBusy) return;
    this.title = title;
    personalNotes = '';
    failure = null;
    failureDetail = null;
    level = 0;
    uploadProgress = 0;
    _accumulated = Duration.zero;
    _runningSince = null;
    _set(MeetingRecPhase.starting);
    final now = _clock();
    final id = 'm${now.millisecondsSinceEpoch}';
    draftId = id;
    final file = drafts.fileFor(id);
    try {
      _writer = await WavFileWriter.create(file, sampleRate: audarSampleRate);
    } catch (e, st) {
      _log.error('cannot create ${file.path}', e, st);
      _fail(MeetingFailure.microphone, '$e');
      return;
    }
    drafts.put(MeetingDraft(id: id, path: file.path, createdAt: now, title: title, notesLanguage: notesLanguage?.call() ?? 'auto'));
    live?.dispose();
    live = liveTranscriber(() => elapsed.inMilliseconds)
      ..addListener(_onLiveActivity)
      ..start();
    _openCapture();
    _runningSince = _clock();
    _lastActivity = _clock();
    _endDeadline = null;
    _ticker = Timer.periodic(tickEvery, (_) => _tick());
    _log.info('meeting recording $id started');
    _set(MeetingRecPhase.recording);
  }

  void _tick() {
    if (_phase != MeetingRecPhase.recording) {
      notifyListeners();
      return;
    }
    final now = _clock();
    if (elapsed >= maxDuration) {
      _log.info('maximum duration reached, stopping');
      unawaited(stop());
      return;
    }
    if (_endDeadline case final d? when !now.isBefore(d)) {
      _log.info('no speech for a while, auto-ending the meeting');
      unawaited(stop());
      return;
    }
    // Only judge silence while the live transcript can actually hear speech.
    final listening = live?.value.status == LiveStatus.live;
    if (_endDeadline == null &&
        listening &&
        (autoEndEnabled?.call() ?? false) &&
        now.difference(_lastActivity ?? now) >= noContentIdle) {
      _endDeadline = now.add(endCountdown);
    }
    notifyListeners();
  }

  String _lastLiveText = '';

  void _onLiveActivity() {
    final v = live?.value;
    if (v == null) return;
    final text = '${v.segments.length}:${v.partial}';
    if (text == _lastLiveText) return;
    _lastLiveText = text;
    _lastActivity = _clock();
    if (_endDeadline != null) {
      _endDeadline = null;
      notifyListeners();
    }
  }

  /// "Keep recording" on the auto-end reminder: ask again after another idle period.
  void keepRecording() {
    _endDeadline = null;
    _lastActivity = _clock();
    notifyListeners();
  }

  void _openCapture() {
    _resampler = PcmResampler(inputSampleRate, audarSampleRate);
    _audioSub = capture.start(deviceId: microphoneId?.call()).listen(
      (f) {
        _writer?.add(_resampler!.convert(f.data));
        live?.addAudio(f.data);
        level = f.level;
      },
      onError: (Object e, StackTrace st) {
        _log.error('capture failed', e, st);
        // Keep what was recorded: stop and upload it if there is any.
        if (_phase == MeetingRecPhase.recording) unawaited(stop(captureError: e));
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
    if (_phase != MeetingRecPhase.recording) return;
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    _endDeadline = null;
    live?.pause();
    _set(MeetingRecPhase.paused);
  }

  void resume() {
    if (_phase != MeetingRecPhase.paused) return;
    _runningSince = _clock();
    _lastActivity = _clock();
    live?.resume();
    _openCapture();
    _set(MeetingRecPhase.recording);
  }

  /// Ends the recording and uploads it.
  Future<void> stop({Object? captureError}) async {
    if (_phase != MeetingRecPhase.recording && _phase != MeetingRecPhase.paused) return;
    _ticker?.cancel();
    _endDeadline = null;
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    _set(MeetingRecPhase.saving);
    await live?.stop();
    final writer = _writer!;
    _writer = null;
    await writer.close();
    final id = draftId!;
    final transcript = live?.value.segments.map((s) => s.text).join('\n') ?? '';
    var draft = drafts.byId(id)!.copyWith(
      title: title.trim(),
      personalNotes: personalNotes,
      durationMs: writer.duration.inMilliseconds,
      liveTranscript: transcript,
    );
    _log.info('meeting recording $id stopped: ${writer.dataBytes} bytes, ${writer.duration.inSeconds}s');
    if (writer.dataBytes < audarSampleRate * 2) {
      // Under a second: nothing worth transcribing.
      await drafts.remove(id);
      _fail(captureError != null ? MeetingFailure.microphone : MeetingFailure.noAudio, captureError?.toString());
      return;
    }
    drafts.put(draft = draft.copyWith(error: 'pending'));
    await _upload(draft);
  }

  /// Throws the recording away.
  Future<void> discard() async {
    if (!isActive) return;
    _ticker?.cancel();
    _endDeadline = null;
    _closeCapture();
    _runningSince = null;
    live?.dispose();
    live = null;
    await _writer?.close();
    _writer = null;
    if (draftId case final id?) await drafts.remove(id);
    draftId = null;
    _set(MeetingRecPhase.idle);
  }

  // ---------------------------------------------------------------- upload

  /// Uploads a draft left by a failed upload or an interrupted recording.
  Future<void> retry(String id) async {
    if (isBusy) return;
    final d = drafts.byId(id);
    if (d == null) return;
    failure = null;
    failureDetail = null;
    draftId = id;
    title = d.title;
    _accumulated = Duration(milliseconds: d.durationMs);
    await _upload(d);
  }

  Future<void> _upload(MeetingDraft draft) async {
    uploadProgress = 0;
    _set(MeetingRecPhase.uploading);
    var meetingId = draft.meetingId;
    try {
      if (meetingId == null) {
        final ticket = await api.create(
          filename: _filename(draft),
          contentType: 'audio/wav',
          notesLanguage: draft.notesLanguage,
          title: draft.title,
          personalNotes: draft.personalNotes,
        );
        final size = await draft.file.length();
        if (ticket.maxBytes > 0 && size > ticket.maxBytes) {
          unawaited(api.delete(ticket.meetingId).catchError((_) {}));
          drafts.put(draft.copyWith(error: 'too_large'));
          _fail(MeetingFailure.tooLarge, '$size > ${ticket.maxBytes}');
          return;
        }
        try {
          await api.upload(ticket, draft.file, contentType: 'audio/wav', onProgress: (sent, total) {
            uploadProgress = total == 0 ? 0 : sent / total;
            notifyListeners();
          });
        } catch (_) {
          // The presigned URL is single-use: start over next time.
          unawaited(api.delete(ticket.meetingId).catchError((_) {}));
          rethrow;
        }
        meetingId = ticket.meetingId;
        drafts.put(draft = draft.copyWith(meetingId: meetingId));
      }
      await api.start(meetingId);
      await drafts.remove(draft.id);
      _log.info('meeting $meetingId uploaded and started');
      draftId = null;
      live?.dispose();
      live = null;
      _set(MeetingRecPhase.idle);
      _created.add(meetingId);
    } catch (e, st) {
      _log.error('upload of ${draft.id} failed', e, st);
      drafts.put(draft.copyWith(error: '$e'));
      _fail(_failureOf(e), '$e');
    }
  }

  static MeetingFailure _failureOf(Object e) => switch (e) {
        SttError(code: ErrorCode.authExpired || ErrorCode.authInvalidCredentials) => MeetingFailure.auth,
        SttError(code: ErrorCode.networkError) => MeetingFailure.network,
        AudarApiException(isUnauthorized: true) => MeetingFailure.auth,
        AudarApiException(status: 402) => MeetingFailure.quota,
        AudarApiException(status: 0) => MeetingFailure.network,
        _ => MeetingFailure.upload,
      };

  String _filename(MeetingDraft d) {
    final t = d.createdAt;
    String two(int n) => n.toString().padLeft(2, '0');
    return 'meeting-${t.year}-${two(t.month)}-${two(t.day)}-${two(t.hour)}${two(t.minute)}.wav';
  }

  void _fail(MeetingFailure f, [String? detail]) {
    _ticker?.cancel();
    failure = f;
    failureDetail = detail;
    _set(MeetingRecPhase.failed);
  }

  /// Back to idle after the user has seen a failure.
  void acknowledge() {
    if (_phase != MeetingRecPhase.failed) return;
    live?.dispose();
    live = null;
    draftId = null;
    _set(MeetingRecPhase.idle);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_audioSub?.cancel());
    if (isActive) unawaited(capture.stop());
    unawaited(_writer?.close());
    live?.dispose();
    unawaited(_created.close());
    super.dispose();
  }
}
