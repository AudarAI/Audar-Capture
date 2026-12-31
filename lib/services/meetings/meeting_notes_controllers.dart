import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';
import '../stt/audar_stt_session.dart' show AudarApiException;
import 'local_meetings.dart';
import 'meeting_drafts.dart';
import 'meeting_models.dart';
import 'meeting_recorder.dart';
import 'meetings_api.dart';

const _log = Logger('meeting-notes');

/// MIME type for an imported file, by extension.
String audioContentType(String path) {
  final ext = path.contains('.')
      ? path.substring(path.lastIndexOf('.') + 1).toLowerCase()
      : '';
  return switch (ext) {
    'wav' => 'audio/wav',
    'mp3' => 'audio/mpeg',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'ogg' || 'opus' => 'audio/ogg',
    'flac' => 'audio/flac',
    'webm' => 'audio/webm',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'mkv' => 'video/x-matroska',
    'avi' => 'video/x-msvideo',
    _ => 'application/octet-stream',
  };
}

/// Extensions offered by the import dialog.
const importableExtensions = [
  'm4a',
  'mp3',
  'mp4',
  'wav',
  'ogg',
  'opus',
  'flac',
  'aac',
  'mov',
  'avi',
  'mkv',
  'webm',
];

/// Imported files are refused above 1 GB.
const maxImportBytes = 1024 * 1024 * 1024;

enum ImportStage { uploading, creating, failed }

/// An audio/video file being handed to the server.
class MeetingImport {
  MeetingImport(this.path);
  final String path;
  ImportStage stage = ImportStage.creating;
  double progress = 0;
  String? error;
  bool tooLarge = false;

  String get name => path.split(Platform.pathSeparator).last;
}

/// The notes list: server meetings, meetings recorded on this Mac, local
/// drafts and imports in progress. Polls every [processingPoll] while a
/// meeting is still being processed and refreshes quietly every [idlePoll]
/// otherwise.
class MeetingListController extends ChangeNotifier {
  MeetingListController({
    required this.api,
    required this.drafts,
    required this.recorder,
    this.local,
    this.pageSize = 30,
    this.processingPoll = const Duration(seconds: 5),
    this.idlePoll = const Duration(seconds: 30),
    this.searchDebounce = const Duration(milliseconds: 300),
  }) {
    drafts.addListener(notifyListeners);
    recorder.addListener(notifyListeners);
    local?.addListener(notifyListeners);
    _created = recorder.created.listen((_) => unawaited(refresh(silent: true)));
  }

  final MeetingsApi api;
  final MeetingDraftStore drafts;
  final MeetingRecorder recorder;
  final LocalMeetingStore? local;
  final int pageSize;
  final Duration processingPoll;
  final Duration idlePoll;
  final Duration searchDebounce;

  late final StreamSubscription<String> _created;
  List<MeetingSummary> meetings = const [];
  int total = 0;
  bool loading = false;
  bool loadingMore = false;

  /// The last fetch failed (drafts are still shown).
  bool fetchFailed = false;

  /// When the last fetch failed because the server answered with an error,
  /// its reason (e.g. "Account pending approval"); null when the server could
  /// not be reached or the fetch did not fail.
  String? fetchRefusal;
  String query = '';
  final List<MeetingImport> imports = [];

  Timer? _poll, _debounce;
  int _generation = 0;
  bool _disposed = false;

  bool get hasMore => meetings.length < total;
  bool get anyProcessing => meetings.any(
    (m) =>
        m.stage == MeetingStage.processing || m.stage == MeetingStage.uploading,
  );

  /// Drafts not currently being recorded (those show on the recording screen).
  List<MeetingDraft> get visibleDrafts => drafts.drafts
      .where((d) => !(recorder.isActive && d.id == recorder.draftId))
      .toList();

  /// Meetings recorded on this Mac that match [query] (title or transcript),
  /// except the one being recorded now.
  List<MeetingSummary> get localMeetings {
    final store = local;
    if (store == null) return const [];
    final q = query.trim().toLowerCase();
    return [
      for (final m in store.meetings)
        if (!m.recording &&
            (q.isEmpty ||
                m.title.toLowerCase().contains(q) ||
                m.segments.any((s) => s.text.toLowerCase().contains(q))))
          m.toSummary(),
    ];
  }

  /// Server and on-device meetings together, newest first.
  List<MeetingSummary> get allMeetings {
    final mine = localMeetings;
    if (mine.isEmpty) return meetings;
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return [...meetings, ...mine]
      ..sort((a, b) => (b.createdAt ?? epoch).compareTo(a.createdAt ?? epoch));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh({bool silent = false}) async {
    final gen = ++_generation;
    if (!silent) {
      loading = true;
      _notify();
    }
    try {
      final r = await api.list(
        query: query,
        limit: meetings.length > pageSize ? meetings.length : pageSize,
      );
      if (gen != _generation || _disposed) return;
      meetings = r.meetings;
      total = r.total;
      fetchFailed = false;
      fetchRefusal = null;
    } catch (e) {
      if (gen != _generation || _disposed) return;
      _log.warn('list failed: $e');
      fetchFailed = true;
      // Status 0 is MeetingsApi's "no answer" (network or transport failure).
      fetchRefusal = e is AudarApiException && e.status != 0
          ? (e.message.isNotEmpty ? e.message : 'HTTP ${e.status}')
          : null;
    } finally {
      if (gen == _generation && !_disposed) {
        loading = false;
        _notify();
        _schedulePoll();
      }
    }
  }

  Future<void> loadMore() async {
    if (loadingMore || loading || !hasMore) return;
    loadingMore = true;
    _notify();
    final gen = _generation;
    try {
      final r = await api.list(
        query: query,
        limit: pageSize,
        offset: meetings.length,
      );
      if (gen != _generation || _disposed) return;
      final known = {for (final m in meetings) m.id};
      meetings = [
        ...meetings,
        ...r.meetings.where((m) => !known.contains(m.id)),
      ];
      total = r.total;
    } catch (e) {
      _log.warn('load more failed: $e');
    } finally {
      loadingMore = false;
      _notify();
    }
  }

  void setQuery(String q) {
    if (q == query) return;
    query = q;
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, () => unawaited(refresh()));
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (_disposed) return;
    _poll = Timer(
      anyProcessing ? processingPoll : idlePoll,
      () => unawaited(refresh(silent: true)),
    );
  }

  /// Removes the row at once, then deletes on the server (refetching on failure).
  Future<bool> delete(String id) async {
    if (isLocalMeetingId(id)) {
      final m = local?.byId(id);
      if (m != null) await local!.delete(m.id);
      return true;
    }
    final before = meetings;
    meetings = meetings.where((m) => m.id != id).toList();
    total = total > 0 ? total - 1 : 0;
    _notify();
    try {
      await api.delete(id);
      return true;
    } catch (e) {
      _log.warn('delete $id failed: $e');
      meetings = before;
      _notify();
      unawaited(refresh(silent: true));
      return false;
    }
  }

  Future<void> discardDraft(String id) => drafts.remove(id);

  Future<void> retryDraft(String id) => recorder.retry(id);

  /// Uploads an existing audio/video file as a new meeting.
  Future<void> importFile(String path, {String notesLanguage = 'auto'}) async {
    final job = MeetingImport(path);
    imports.insert(0, job);
    _notify();
    try {
      final file = File(path);
      final size = await file.length();
      if (size > maxImportBytes) {
        job.tooLarge = true;
        throw AudarApiException(413, message: 'file too large');
      }
      final name = job.name;
      final ticket = await api.create(
        filename: name,
        contentType: audioContentType(path),
        sourceType: 'upload',
        notesLanguage: notesLanguage,
        title: name.contains('.')
            ? name.substring(0, name.lastIndexOf('.'))
            : name,
      );
      if (ticket.maxBytes > 0 && size > ticket.maxBytes) {
        job.tooLarge = true;
        unawaited(api.delete(ticket.meetingId).catchError((_) {}));
        throw AudarApiException(413, message: 'file too large');
      }
      job.stage = ImportStage.uploading;
      _notify();
      try {
        await api.upload(
          ticket,
          file,
          contentType: audioContentType(path),
          onProgress: (sent, total) {
            job.progress = total == 0 ? 0 : sent / total;
            _notify();
          },
        );
      } catch (_) {
        unawaited(api.delete(ticket.meetingId).catchError((_) {}));
        rethrow;
      }
      job.stage = ImportStage.creating;
      _notify();
      await api.start(ticket.meetingId);
      imports.remove(job);
      _notify();
      await refresh(silent: true);
    } catch (e) {
      _log.warn('import of $path failed: $e');
      job
        ..stage = ImportStage.failed
        ..error = '$e';
      _notify();
    }
  }

  void dismissImport(MeetingImport job) {
    imports.remove(job);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _debounce?.cancel();
    unawaited(_created.cancel());
    drafts.removeListener(notifyListeners);
    recorder.removeListener(notifyListeners);
    local?.removeListener(notifyListeners);
    super.dispose();
  }
}

enum SaveState { idle, saving, saved, failed }

/// What the notes side of a meeting's detail page shows. The transcript is
/// independent of all of these: it stays readable and exportable whatever
/// happens to the notes.
enum NotesStatus {
  /// Recorded on this Mac: Audar Cloud has no copy to write notes from.
  unavailable,

  /// The server is still uploading, transcribing or summarising.
  processing,

  /// The server's pipeline failed as a whole (retry re-runs it).
  processingFailed,

  /// A notes request is running (generate, regenerate or retry).
  generating,

  /// Notes with content.
  ready,

  /// The server answered with a note that has nothing in it
  /// ([MeetingNote.isEmpty]): offer Regenerate.
  empty,

  /// The last notes request failed and there are no notes to show: offer
  /// Retry with the reason when the server gave one.
  failed,

  /// A transcript and no note yet: offer Generate.
  missing,
}

/// How a notes request ended.
enum NotesResult { ready, empty, failed, skipped }

/// One meeting's detail page: polls every [poll] until the server has
/// finished, and saves title / note edits after [saveDebounce] of quiet.
///
/// A meeting recorded on this Mac ([isLocalMeetingId]) is read from and
/// saved to [local] instead, and follows it as its lines are polished.
class MeetingDetailController extends ChangeNotifier {
  MeetingDetailController({
    required this.api,
    required this.id,
    this.local,
    this.poll = const Duration(seconds: 2),
    this.saveDebounce = const Duration(seconds: 1),
  }) {
    if (isLocal) local!.addListener(_onLocal);
  }

  final MeetingsApi api;
  final String id;
  final LocalMeetingStore? local;

  bool get isLocal => local != null && isLocalMeetingId(id);

  /// The stored meeting, for an on-device one.
  LocalMeeting? get localMeeting => isLocal ? local!.byId(id) : null;
  final Duration poll;
  final Duration saveDebounce;

  MeetingDetail? detail;
  bool loading = true;
  Object? error;
  SaveState saveState = SaveState.idle;
  bool generating = false;
  Object? generateError;

  Timer? _poll, _titleTimer, _noteTimer, _savedTimer;
  String? _pendingTitle, _pendingNote;
  bool _disposed = false;

  bool get isFinished =>
      detail != null &&
      (detail!.stage == MeetingStage.done ||
          detail!.stage == MeetingStage.failed);

  /// The state of the AI notes, derived from the meeting, the note the server
  /// sent and the last notes request.
  NotesStatus get notesStatus {
    final d = detail;
    if (d == null) return NotesStatus.processing;
    if (d.onDevice) return NotesStatus.unavailable;
    switch (d.stage) {
      case MeetingStage.uploading || MeetingStage.processing:
        return NotesStatus.processing;
      case MeetingStage.failed:
        return NotesStatus.processingFailed;
      case MeetingStage.done:
        break;
    }
    if (generating) return NotesStatus.generating;
    final note = d.note;
    if (note != null && note.hasContent) return NotesStatus.ready;
    if (generateError != null) return NotesStatus.failed;
    if (note != null) return NotesStatus.empty;
    return NotesStatus.missing;
  }

  /// Why the last notes request failed, as the server put it; null when it
  /// gave no reason, could not be reached or nothing failed.
  String? get notesFailureReason {
    final e = generateError;
    if (e is! AudarApiException || e.status == 0) return null;
    final m = e.message.trim();
    return m.isEmpty ? null : m;
  }

  /// The last notes request never got an answer (status 0 is MeetingsApi's
  /// "no answer": network or transport failure).
  bool get notesFailureOffline {
    final e = generateError;
    return e is AudarApiException && e.status == 0;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onLocal() {
    final m = localMeeting;
    if (m == null || _disposed) return;
    final d = m.toDetail();
    detail = _pendingTitle == null
        ? d
        : d.copyWith(summary: _withTitle(d.summary, _pendingTitle!));
    _notify();
  }

  Future<void> load() async {
    _poll?.cancel();
    if (isLocal) {
      final m = localMeeting;
      loading = false;
      error = m == null ? StateError('meeting $id is not on this Mac') : null;
      if (m != null) detail = m.toDetail();
      _notify();
      return;
    }
    if (detail == null) {
      loading = true;
      error = null;
      _notify();
    }
    try {
      final d = await api.get(id);
      if (_disposed) return;
      // Keep local edits that have not been saved yet.
      detail = _pendingTitle == null
          ? d
          : d.copyWith(summary: _withTitle(d.summary, _pendingTitle!));
      error = null;
    } catch (e) {
      if (_disposed) return;
      _log.warn('load $id failed: $e');
      if (detail == null) error = e;
    }
    loading = false;
    _notify();
    if (!isFinished && !_disposed) _poll = Timer(poll, () => unawaited(load()));
  }

  static MeetingSummary _withTitle(MeetingSummary s, String title) =>
      MeetingSummary(
        id: s.id,
        title: title,
        status: s.status,
        sourceType: s.sourceType,
        durationSeconds: s.durationSeconds,
        transcriptLanguage: s.transcriptLanguage,
        notesLanguage: s.notesLanguage,
        errorCode: s.errorCode,
        createdAt: s.createdAt,
        updatedAt: s.updatedAt,
      );

  void editTitle(String title) {
    final t = title.replaceAll('\n', ' ');
    if (detail != null) {
      detail = detail!.copyWith(summary: _withTitle(detail!.summary, t));
    }
    _pendingTitle = t;
    _titleTimer?.cancel();
    _titleTimer = Timer(saveDebounce, () => unawaited(flushTitle()));
  }

  Future<void> flushTitle() async {
    _titleTimer?.cancel();
    final t = _pendingTitle;
    if (t == null || t.trim().isEmpty) return;
    if (isLocal) {
      await _save(() async => local!.rename(localMeeting!.id, t.trim()));
    } else {
      await _save(() => api.patch(id, title: t.trim()));
    }
    if (_pendingTitle == t) _pendingTitle = null;
  }

  void editNote(String markdown) {
    _pendingNote = markdown;
    _noteTimer?.cancel();
    _noteTimer = Timer(saveDebounce, () => unawaited(flushNote()));
  }

  Future<void> flushNote() async {
    _noteTimer?.cancel();
    final md = _pendingNote;
    final note = detail?.note;
    if (md == null || note == null) return;
    _pendingNote = null;
    final ok = await _save(() async {
      final saved = await api.editNote(id, note.version, summaryMd: md);
      if (!_disposed && detail != null) detail = detail!.copyWith(note: saved);
    });
    // Keep an edit that could not be saved, unless a newer one replaced it.
    if (!ok) _pendingNote ??= md;
  }

  Future<bool> _save(Future<void> Function() op) async {
    saveState = SaveState.saving;
    _notify();
    try {
      await op();
      saveState = SaveState.saved;
      _savedTimer?.cancel();
      if (_disposed) return true;
      _savedTimer = Timer(const Duration(seconds: 3), () {
        if (saveState == SaveState.saved) {
          saveState = SaveState.idle;
          _notify();
        }
      });
    } catch (e) {
      _log.warn('save failed: $e');
      saveState = SaveState.failed;
      _notify();
      return false;
    }
    _notify();
    return true;
  }

  /// Writes the notes again (or for the first time) from the stored
  /// transcript. This is the only step it repeats: one `POST /notes`, never
  /// an upload, a new meeting or a pipeline restart, and it leaves any
  /// recording alone.
  ///
  /// An edit still waiting to be saved is saved first. A note with nothing in
  /// it never replaces one that has content, so neither an empty answer nor a
  /// failure loses what the user already had. One request runs at a time.
  Future<NotesResult> generateNotes({String? notesLanguage}) async {
    if (isLocal || generating || detail == null) return NotesResult.skipped;
    generating = true;
    generateError = null;
    _notify();
    try {
      if (_pendingNote != null) {
        await flushNote();
        // The edit could not be saved: keep it rather than bury it under a
        // new version.
        if (_pendingNote != null) throw StateError('unsaved note edit');
      }
      final note = await api.regenerateNotes(id, notesLanguage: notesLanguage);
      if (!_disposed && detail != null) {
        final current = detail!.note;
        if (note.hasContent || current == null || current.isEmpty) {
          detail = detail!.copyWith(note: note);
        }
      }
      return note.hasContent ? NotesResult.ready : NotesResult.empty;
    } catch (e) {
      _log.warn('notes for $id failed: $e');
      generateError = e;
      return NotesResult.failed;
    } finally {
      generating = false;
      _notify();
    }
  }

  Future<bool> renameSpeaker(String label, String name) async {
    try {
      if (isLocal) {
        local!.nameSpeaker(localMeeting!.id, label, name);
        return true;
      }
      await api.renameSpeaker(id, label, name);
      if (!_disposed && detail != null) {
        detail = detail!.copyWith(speakers: {...detail!.speakers, label: name});
      }
      _notify();
      return true;
    } catch (e) {
      _log.warn('rename speaker failed: $e');
      return false;
    }
  }

  /// Re-runs the pipeline for a failed meeting.
  Future<void> retryProcessing() async {
    try {
      final s = await api.start(id);
      if (detail != null) detail = detail!.copyWith(summary: s);
      _notify();
    } catch (e) {
      _log.warn('retry $id failed: $e');
    }
    await load();
  }

  Future<String> exportNotes(String format) => api.export(id, format: format);

  @override
  void dispose() {
    _disposed = true;
    if (isLocal) local!.removeListener(_onLocal);
    _poll?.cancel();
    _savedTimer?.cancel();
    // Save edits made in the last second before leaving.
    if (_titleTimer?.isActive ?? false) unawaited(flushTitle());
    if (_noteTimer?.isActive ?? false) unawaited(flushNote());
    super.dispose();
  }
}
