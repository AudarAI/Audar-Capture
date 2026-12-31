import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/audio/two_track_mixer.dart';
import '../../core/errors/error_code.dart';
import '../../core/log/logger.dart';
import '../../platform/platform_services.dart';
import '../../platform/system_audio_capture.dart';
import '../stt/audar_stt_session.dart' show AudarApiException, audarSampleRate;
import '../stt/recognition_session.dart' show SttError;
import 'live_transcriber.dart';
import 'local_meetings.dart';
import 'meeting_end.dart';
import 'meeting_drafts.dart';
import 'meetings_api.dart';

const _log = Logger('meeting');

enum MeetingRecPhase {
  idle,
  starting,
  recording,
  paused,
  saving,
  uploading,
  failed,
}

/// Why a recording could not be turned into a meeting.
enum MeetingFailure {
  microphone,
  noAudio,
  tooLarge,
  upload,
  network,
  auth,
  quota,
}

/// Builds the live transcriber for one recording; [elapsedMs] is the
/// recording position used to time-stamp sentences.
typedef LiveTranscriberFactory = MeetingTranscriber Function(
  int Function() elapsedMs,
);

/// Builds the on-device transcriber for one recording; it reports each
/// finished line to [onSegment]. [systemAudioPending] is true while what the
/// Mac plays is being set up but has not arrived yet.
typedef OnDeviceTranscriberFactory = MeetingTranscriber Function(
  void Function(LiveSegment segment) onSegment,
  bool Function() systemAudioPending,
);

/// Whether what the Mac plays is part of the recording right now.
enum SystemAudioState {
  /// Turned off in Settings, or nothing recording.
  off,

  /// This Mac can't (before macOS 14.4).
  unsupported,

  /// The System Audio Recording permission is missing.
  notAllowed,
  capturing,

  /// It stopped working mid-meeting; the microphone carries on.
  failed,
}

/// Records a meeting: the microphone and, when allowed, what the Mac plays
/// (the other people on a call), mixed into one 16 kHz track.
///
/// Cloud meetings: mix → WAV on disk (a [MeetingDraft]) + live preview
/// transcript → stop → `POST /meetings` → PUT the WAV →
/// `POST /meetings/{id}/start`. The server then transcribes (with speakers)
/// and writes the notes; the detail screen polls for them. A recording whose
/// upload fails stays a draft that can be retried or discarded, and one
/// interrupted by a crash is recovered as such a draft on the next launch.
///
/// On-device meetings ([onDevice]): the transcript with speakers is made live
/// on this Mac and saved with the recording in [local]; nothing is uploaded.
class MeetingRecorder extends ChangeNotifier {
  MeetingRecorder({
    required this.capture,
    required this.api,
    required this.drafts,
    required this.liveTranscriber,
    this.systemAudio = const NoSystemAudio(),
    this.recordSystemAudio,
    this.systemAudioAllowed,
    this.onDevice,
    this.cloudFallback,
    this.onDeviceTranscriber,
    this.local,
    this.onLocalSaved,
    this.microphoneId,
    this.notesLanguage,
    this.inputSampleRate = 24000,
    this.autoEndEnabled,
    this.snoozedUntil,
    this.setSnoozedUntil,
    MeetingEndWatcher? endWatcher,
    this.tickEvery = const Duration(seconds: 1),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       end = endWatcher ?? MeetingEndWatcher() {
    _recoverInterrupted();
  }

  final AudioCapture capture;
  final MeetingsApi api;
  final MeetingDraftStore drafts;
  final LiveTranscriberFactory liveTranscriber;

  /// What the Mac plays; [recordSystemAudio] (the setting) turns it on and
  /// [systemAudioAllowed] checks the permission when a recording starts.
  final SystemAudioCapture systemAudio;
  final bool Function()? recordSystemAudio;
  final Future<bool> Function()? systemAudioAllowed;

  /// Read when a recording starts: transcribe it on this Mac.
  final bool Function()? onDevice;

  /// Whether a meeting started now uses the cloud although the user chose the
  /// on-device engine.
  final bool Function()? cloudFallback;
  final OnDeviceTranscriberFactory? onDeviceTranscriber;
  final LocalMeetingStore? local;

  /// An on-device meeting was saved (its local id).
  final void Function(String id)? onLocalSaved;
  final String? Function()? microphoneId;

  /// `auto` or a language code; read when the meeting is created.
  final String Function()? notesLanguage;
  final int inputSampleRate;

  /// `preferences.meetingAutoEndEnabled` (meeting auto-end detection), read
  /// when a recording starts.
  final bool Function()? autoEndEnabled;

  /// `preferences.meetingAutoEndSnoozeUntilSec`: end reminders are muted until then.
  final DateTime? Function()? snoozedUntil;
  final void Function(DateTime until)? setSnoozedUntil;

  /// When to offer to end the meeting (see [MeetingEndWatcher]).
  final MeetingEndWatcher end;

  /// Timer / auto-end / max-duration check interval.
  final Duration tickEvery;
  final DateTime Function() _clock;

  /// Interrupted recordings smaller than this are dropped on recovery.
  static const minRecoverableBytes = 45 * 1024;

  final _created = StreamController<String>.broadcast();
  final _autoStopped = StreamController<void>.broadcast();

  /// The end reminder ran out and stopped the recording.
  Stream<void> get autoStopped => _autoStopped.stream;

  /// Whether a meeting app holds the microphone (from the meeting detector).
  bool _meetingAppPresent = false;

  /// Meeting ids handed to the server (navigate to their detail page).
  Stream<String> get created => _created.stream;

  MeetingRecPhase _phase = MeetingRecPhase.idle;
  MeetingRecPhase get phase => _phase;
  bool get isActive =>
      _phase == MeetingRecPhase.recording ||
      _phase == MeetingRecPhase.paused ||
      _phase == MeetingRecPhase.starting;
  bool get isBusy =>
      _phase != MeetingRecPhase.idle && _phase != MeetingRecPhase.failed;

  String title = '';
  String personalNotes = '';
  double level = 0;

  /// 0..1 while uploading.
  double uploadProgress = 0;
  MeetingFailure? failure;
  String? failureDetail;

  /// Draft being recorded or uploaded.
  String? draftId;
  MeetingTranscriber? live;

  /// The on-device meeting being recorded (its local id), if this one is.
  String? localId;
  bool get isOnDevice => localId != null;

  /// This meeting uses Audar Cloud although "On this Mac" is chosen. Fixed
  /// when it starts, like the engine.
  bool usesCloudFallback = false;

  SystemAudioState systemAudioState = SystemAudioState.off;

  WavFileWriter? _writer;

  /// On-device meetings keep the call apart from the microphone ([_writer]).
  WavFileWriter? _systemWriter;
  bool _heardSystem = false;

  /// System audio was asked for and has not arrived (or been refused) yet.
  bool _systemPending = false;
  TwoTrackMixer? _mixer;
  StreamSubscription<AudioFrame>? _audioSub;
  StreamSubscription<Uint8List>? _systemSub;
  Timer? _ticker;
  Duration _accumulated = Duration.zero;
  DateTime? _runningSince;

  /// Time left before the end reminder stops the recording; null when no
  /// reminder is showing.
  Duration? get autoEndRemaining => end.remaining(_clock());

  Duration get elapsed {
    final since = _runningSince;
    return since == null
        ? _accumulated
        : _accumulated + _clock().difference(since);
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
          // A stub under 45 KB is not worth keeping.
          if (bytes < minRecoverableBytes) {
            await drafts.remove(d.id);
            return;
          }
          await repairWavHeader(d.file, sampleRate: audarSampleRate);
          drafts.put(
            d.copyWith(
              error: 'interrupted',
              durationMs: (bytes - 44) * 1000 ~/ (audarSampleRate * 2),
            ),
          );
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
    final store = local, onDeviceLive = onDeviceTranscriber;
    final onDeviceNow =
        (onDevice?.call() ?? false) && store != null && onDeviceLive != null;
    usesCloudFallback = !onDeviceNow && (cloudFallback?.call() ?? false);
    live?.dispose();
    try {
      if (onDeviceNow) {
        final m = await store.begin(at: now, title: title);
        localId = m.id;
        draftId = null;
        _writer = await WavFileWriter.create(
          store.trackFile(m.id, 'mic'),
          sampleRate: audarSampleRate,
        );
        _systemWriter = await WavFileWriter.create(
          store.trackFile(m.id, 'system'),
          sampleRate: audarSampleRate,
        );
        _heardSystem = false;
        final id = m.id;
        late final MeetingTranscriber t;
        t = onDeviceLive(
          (seg) => store.addSegment(
            id,
            LocalSegment(
              startMs: seg.startMs,
              endMs: seg.endMs ?? seg.startMs,
              text: seg.text,
              speaker: seg.speaker,
              track: seg.track,
            ),
            sides: t.value.sides,
          ),
          () => _systemPending,
        );
        live = t;
      } else {
        localId = null;
        final id = 'm${now.millisecondsSinceEpoch}';
        draftId = id;
        final file = drafts.fileFor(id);
        _writer = await WavFileWriter.create(file, sampleRate: audarSampleRate);
        drafts.put(
          MeetingDraft(
            id: id,
            path: file.path,
            createdAt: now,
            title: title,
            notesLanguage: notesLanguage?.call() ?? 'auto',
          ),
        );
        live = liveTranscriber(() => elapsed.inMilliseconds);
      }
    } catch (e, st) {
      _log.error('cannot create the recording file', e, st);
      if (localId case final id?) await store?.delete(id);
      localId = null;
      _fail(MeetingFailure.microphone, '$e');
      return;
    }
    live!
      ..addListener(_onLiveActivity)
      ..start();
    _openCapture();
    _runningSince = _clock();
    end.start(
      _clock(),
      enabled: autoEndEnabled?.call() ?? false,
      hasMeetingApp: _meetingAppPresent,
    );
    _ticker = Timer.periodic(tickEvery, (_) => _tick());
    _log.info(
      'meeting recording ${localId ?? draftId} started${isOnDevice ? ' (on this Mac)' : ''}',
    );
    _set(MeetingRecPhase.recording);
  }

  void _tick() {
    if (_phase != MeetingRecPhase.recording &&
        _phase != MeetingRecPhase.paused) {
      notifyListeners();
      return;
    }
    final now = _clock();
    final action = end.tick(
      now,
      recording: _phase == MeetingRecPhase.recording,
      // Only judge silence while the live transcript can actually hear speech.
      listening: live?.value.status == LiveStatus.live,
      snoozed: snoozedUntil?.call()?.isAfter(now) ?? false,
    );
    switch (action) {
      case MeetingEndAction.remind:
        _log.info('end reminder (${end.reason?.name})');
      case MeetingEndAction.stop:
        _log.info('end reminder ran out, stopping the meeting');
        _autoStopped.add(null);
        unawaited(stop());
        return;
      case MeetingEndAction.none:
        break;
    }
    notifyListeners();
  }

  /// Fed by the meeting detector: does a meeting app (held ≥ 5 s) have the mic?
  void meetingAppsChanged(bool present) {
    _meetingAppPresent = present;
    if (!isActive) return;
    final was = end.showing;
    end.meetingApps(_clock(), present);
    if (was != end.showing) notifyListeners();
  }

  /// The pointer is over the end reminder: its countdown waits.
  void endReminderHovered(bool on) => end.hovered(_clock(), on);

  /// "Mute meeting-end reminders for" [minutes], then keep recording.
  void snoozeEndReminders(int minutes) {
    setSnoozedUntil?.call(_clock().add(Duration(minutes: minutes)));
    keepRecording();
  }

  String _lastLiveText = '';

  void _onLiveActivity() {
    final v = live?.value;
    if (v == null) return;
    final text = '${v.segments.length}:${v.partial}';
    if (text == _lastLiveText) return;
    _lastLiveText = text;
    final was = end.showing;
    end.activity(_clock());
    if (was) notifyListeners();
  }

  /// "Keep recording" on the end reminder: ask again after another idle period.
  void keepRecording() {
    end.keepRecording(_clock());
    notifyListeners();
  }

  void _openCapture() {
    final mixer = _mixer = TwoTrackMixer(micRate: inputSampleRate);
    _openSystemAudio(mixer);
    _audioSub = capture
        .start(deviceId: microphoneId?.call())
        .listen(
          (f) {
            final audio = mixer.addMic(f.data);
            if (audio.system != null) _systemPending = false;
            if (_systemWriter case final sys?) {
              // On this Mac: the two tracks stay apart, sample-aligned.
              _writer?.add(audio.mic);
              sys.add(audio.system ?? Uint8List(audio.mic.length));
              if (audio.system != null) _heardSystem = true;
            } else {
              _writer?.add(audio.mix);
            }
            live?.addAudio(audio);
            level = f.level;
          },
          onError: (Object e, StackTrace st) {
            _log.error('capture failed', e, st);
            // Keep what was recorded: stop and upload it if there is any.
            if (_phase == MeetingRecPhase.recording) {
              unawaited(stop(captureError: e));
            }
          },
        );
  }

  /// Adds what the Mac plays to the recording, when the setting is on and
  /// macOS allows it. The microphone carries on alone otherwise.
  void _openSystemAudio(TwoTrackMixer mixer) {
    _systemPending = false;
    if (!(recordSystemAudio?.call() ?? false)) {
      systemAudioState = SystemAudioState.off;
      return;
    }
    if (!systemAudio.supported) {
      systemAudioState = SystemAudioState.unsupported;
      return;
    }
    _systemPending = true;
    unawaited(() async {
      final allowed = await (systemAudioAllowed?.call() ?? Future.value(true))
          .catchError((_) => false);
      // The recording may have paused or stopped meanwhile.
      if (!identical(_mixer, mixer) || _audioSub == null) return;
      if (!allowed) {
        _systemPending = false;
        systemAudioState = SystemAudioState.notAllowed;
        notifyListeners();
        return;
      }
      systemAudioState = SystemAudioState.capturing;
      _systemSub = systemAudio.start().listen(
        mixer.addSystem,
        onError: (Object e, StackTrace st) {
          _log.warn(
            'system audio stopped; continuing with the microphone',
            e,
            st,
          );
          mixer.dropSystem();
          unawaited(_systemSub?.cancel());
          _systemSub = null;
          _systemPending = false;
          systemAudioState = SystemAudioState.failed;
          notifyListeners();
        },
      );
      notifyListeners();
    }());
  }

  void _closeCapture() {
    _systemPending = false;
    unawaited(_audioSub?.cancel());
    _audioSub = null;
    unawaited(capture.stop());
    if (_systemSub != null) {
      unawaited(_systemSub!.cancel());
      _systemSub = null;
      unawaited(systemAudio.stop());
    }
    _mixer?.dropSystem();
    _mixer = null;
    level = 0;
  }

  void pause() {
    if (_phase != MeetingRecPhase.recording) return;
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    end.paused(_clock());
    live?.pause();
    _set(MeetingRecPhase.paused);
  }

  void resume() {
    if (_phase != MeetingRecPhase.paused) return;
    _runningSince = _clock();
    end.resumed(_clock());
    live?.resume();
    _openCapture();
    _set(MeetingRecPhase.recording);
  }

  /// Ends the recording and uploads it.
  Future<void> stop({Object? captureError}) async {
    if (_phase != MeetingRecPhase.recording &&
        _phase != MeetingRecPhase.paused) {
      return;
    }
    _ticker?.cancel();
    end.stop();
    _closeCapture();
    _accumulated = elapsed;
    _runningSince = null;
    _set(MeetingRecPhase.saving);
    await live?.stop();
    final writer = _writer!;
    _writer = null;
    await writer.close();
    final sys = _systemWriter;
    _systemWriter = null;
    if (sys != null) {
      await sys.close();
      if (!_heardSystem) {
        await sys.file.delete().catchError((Object _) => sys.file);
      }
    }
    if (localId case final id?) {
      await _finishLocal(id, writer, captureError);
      return;
    }
    final id = draftId!;
    final transcript = live?.value.segments.map((s) => s.text).join('\n') ?? '';
    var draft = drafts
        .byId(id)!
        .copyWith(
          title: title.trim(),
          personalNotes: personalNotes,
          durationMs: writer.duration.inMilliseconds,
          liveTranscript: transcript,
        );
    _log.info(
      'meeting recording $id stopped: ${writer.dataBytes} bytes, ${writer.duration.inSeconds}s',
    );
    if (writer.dataBytes < audarSampleRate * 2) {
      // Under a second: nothing worth transcribing.
      await drafts.remove(id);
      _fail(
        captureError != null
            ? MeetingFailure.microphone
            : MeetingFailure.noAudio,
        captureError?.toString(),
      );
      return;
    }
    drafts.put(draft = draft.copyWith(error: 'pending'));
    await _upload(draft);
  }

  /// Saves an on-device meeting; there is nothing to upload.
  Future<void> _finishLocal(
    String id,
    WavFileWriter writer,
    Object? captureError,
  ) async {
    final store = local!;
    _log.info(
      'on-device meeting $id stopped: ${writer.duration.inSeconds}s, ${live?.value.segments.length ?? 0} lines',
    );
    if (writer.dataBytes < audarSampleRate * 2) {
      await store.delete(id);
      localId = null;
      _fail(
        captureError != null
            ? MeetingFailure.microphone
            : MeetingFailure.noAudio,
        captureError?.toString(),
      );
      return;
    }
    await store.finish(
      id,
      durationMs: writer.duration.inMilliseconds,
      title: title.trim(),
      personalNotes: personalNotes,
      sides: live?.value.sides,
    );
    localId = null;
    live?.dispose();
    live = null;
    _set(MeetingRecPhase.idle);
    _created.add('$localMeetingPrefix$id');
    onLocalSaved?.call(id);
  }

  /// Throws the recording away.
  Future<void> discard() async {
    if (!isActive) return;
    _ticker?.cancel();
    end.stop();
    _closeCapture();
    _runningSince = null;
    live?.dispose();
    live = null;
    await _writer?.close();
    _writer = null;
    await _systemWriter?.close();
    _systemWriter = null;
    if (draftId case final id?) await drafts.remove(id);
    if (localId case final id?) await local?.delete(id);
    draftId = null;
    localId = null;
    _set(MeetingRecPhase.idle);
  }

  // ---------------------------------------------------------------- upload

  /// Uploads a draft left by a failed upload or an interrupted recording (or
  /// handed over by Live Translation); completes with the meeting id, or null
  /// when it did not go through.
  Future<String?> retry(String id) async {
    if (isBusy) return null;
    final d = drafts.byId(id);
    if (d == null) return null;
    failure = null;
    failureDetail = null;
    draftId = id;
    title = d.title;
    _accumulated = Duration(milliseconds: d.durationMs);
    return _upload(d);
  }

  Future<String?> _upload(MeetingDraft draft) async {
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
          return null;
        }
        try {
          await api.upload(
            ticket,
            draft.file,
            contentType: 'audio/wav',
            onProgress: (sent, total) {
              uploadProgress = total == 0 ? 0 : sent / total;
              notifyListeners();
            },
          );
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
      return meetingId;
    } catch (e, st) {
      _log.error('upload of ${draft.id} failed', e, st);
      drafts.put(draft.copyWith(error: '$e'));
      _fail(_failureOf(e), '$e');
      return null;
    }
  }

  static MeetingFailure _failureOf(Object e) => switch (e) {
    SttError(code: ErrorCode.authExpired || ErrorCode.authInvalidCredentials) =>
      MeetingFailure.auth,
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
    if (isActive) _closeCapture();
    unawaited(_writer?.close());
    live?.dispose();
    unawaited(_created.close());
    unawaited(_autoStopped.close());
    super.dispose();
  }
}
