import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';
import '../stt/audar_stt_session.dart' show AudarApiException;
import 'meeting_drafts.dart';
import 'meeting_models.dart';
import 'meeting_recorder.dart';
import 'meetings_api.dart';

const _log = Logger('meeting-notes');

/// MIME type for an imported file, by extension.
String audioContentType(String path) {
  final ext = path.contains('.') ? path.substring(path.lastIndexOf('.') + 1).toLowerCase() : '';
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
const importableExtensions = ['m4a', 'mp3', 'mp4', 'wav', 'ogg', 'opus', 'flac', 'aac', 'mov', 'avi', 'mkv', 'webm'];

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

/// The notes list: server meetings, local drafts and imports in progress.
/// Polls every [processingPoll] while a meeting is still being processed and
/// refreshes quietly every [idlePoll] otherwise.
class MeetingListController extends ChangeNotifier {
  MeetingListController({
    required this.api,
    required this.drafts,
    required this.recorder,
    this.pageSize = 30,
    this.processingPoll = const Duration(seconds: 5),
    this.idlePoll = const Duration(seconds: 30),
    this.searchDebounce = const Duration(milliseconds: 300),
  }) {
    drafts.addListener(notifyListeners);
    recorder.addListener(notifyListeners);
    _created = recorder.created.listen((_) => unawaited(refresh(silent: true)));
  }

  final MeetingsApi api;
  final MeetingDraftStore drafts;
  final MeetingRecorder recorder;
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
  bool get anyProcessing =>
      meetings.any((m) => m.stage == MeetingStage.processing || m.stage == MeetingStage.uploading);

  /// Drafts not currently being recorded (those show on the recording screen).
  List<MeetingDraft> get visibleDrafts =>
      drafts.drafts.where((d) => !(recorder.isActive && d.id == recorder.draftId)).toList();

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
      final r = await api.list(query: query, limit: meetings.length > pageSize ? meetings.length : pageSize);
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
      final r = await api.list(query: query, limit: pageSize, offset: meetings.length);
      if (gen != _generation || _disposed) return;
      final known = {for (final m in meetings) m.id};
      meetings = [...meetings, ...r.meetings.where((m) => !known.contains(m.id))];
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
    _poll = Timer(anyProcessing ? processingPoll : idlePoll, () => unawaited(refresh(silent: true)));
  }

  /// Removes the row at once, then deletes on the server (refetching on failure).
  Future<bool> delete(String id) async {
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
        title: name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name,
      );
      if (ticket.maxBytes > 0 && size > ticket.maxBytes) {
        job.tooLarge = true;
        unawaited(api.delete(ticket.meetingId).catchError((_) {}));
        throw AudarApiException(413, message: 'file too large');
      }
      job.stage = ImportStage.uploading;
      _notify();
      try {
        await api.upload(ticket, file, contentType: audioContentType(path), onProgress: (sent, total) {
          job.progress = total == 0 ? 0 : sent / total;
          _notify();
        });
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
    super.dispose();
  }
}

enum SaveState { idle, saving, saved, failed }

/// One meeting's detail page: polls every [poll] until the server has
/// finished, and saves title / note edits after [saveDebounce] of quiet.
class MeetingDetailController extends ChangeNotifier {
  MeetingDetailController({
    required this.api,
    required this.id,
    this.poll = const Duration(seconds: 2),
    this.saveDebounce = const Duration(seconds: 1),
  });

  final MeetingsApi api;
  final String id;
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

  bool get isFinished => detail != null && (detail!.stage == MeetingStage.done || detail!.stage == MeetingStage.failed);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    _poll?.cancel();
    if (detail == null) {
      loading = true;
      error = null;
      _notify();
    }
    try {
      final d = await api.get(id);
      if (_disposed) return;
      // Keep local edits that have not been saved yet.
      detail = _pendingTitle == null ? d : d.copyWith(summary: _withTitle(d.summary, _pendingTitle!));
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

  static MeetingSummary _withTitle(MeetingSummary s, String title) => MeetingSummary(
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
    if (detail != null) detail = detail!.copyWith(summary: _withTitle(detail!.summary, t));
    _pendingTitle = t;
    _titleTimer?.cancel();
    _titleTimer = Timer(saveDebounce, () => unawaited(flushTitle()));
  }

  Future<void> flushTitle() async {
    _titleTimer?.cancel();
    final t = _pendingTitle;
    if (t == null || t.trim().isEmpty) return;
    await _save(() => api.patch(id, title: t.trim()));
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
    await _save(() async {
      final saved = await api.editNote(id, note.version, summaryMd: md);
      if (!_disposed && detail != null) detail = detail!.copyWith(note: saved);
    });
  }

  Future<void> _save(Future<void> Function() op) async {
    saveState = SaveState.saving;
    _notify();
    try {
      await op();
      saveState = SaveState.saved;
      _savedTimer?.cancel();
      if (_disposed) return;
      _savedTimer = Timer(const Duration(seconds: 3), () {
        if (saveState == SaveState.saved) {
          saveState = SaveState.idle;
          _notify();
        }
      });
    } catch (e) {
      _log.warn('save failed: $e');
      saveState = SaveState.failed;
    }
    _notify();
  }

  /// Writes the notes again (or for the first time) from the transcript.
  Future<bool> generateNotes({String? notesLanguage}) async {
    generating = true;
    generateError = null;
    _notify();
    try {
      final note = await api.regenerateNotes(id, notesLanguage: notesLanguage);
      if (!_disposed && detail != null) detail = detail!.copyWith(note: note);
      return true;
    } catch (e) {
      _log.warn('notes for $id failed: $e');
      generateError = e;
      return false;
    } finally {
      generating = false;
      _notify();
    }
  }

  Future<bool> renameSpeaker(String label, String name) async {
    try {
      await api.renameSpeaker(id, label, name);
      if (!_disposed && detail != null) detail = detail!.copyWith(speakers: {...detail!.speakers, label: name});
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
    _poll?.cancel();
    _savedTimer?.cancel();
    // Save edits made in the last second before leaving.
    if (_titleTimer?.isActive ?? false) unawaited(flushTitle());
    if (_noteTimer?.isActive ?? false) unawaited(flushNote());
    super.dispose();
  }
}
