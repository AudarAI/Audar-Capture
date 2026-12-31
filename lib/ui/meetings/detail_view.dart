import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/text/transcript_text.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../../services/meetings/meeting_models.dart';
import '../../platform/clip_player.dart';
import '../../services/meetings/local_meetings.dart';
import '../../services/meetings/meeting_notes_controllers.dart';
import '../../services/meetings/meetings_api.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';
import '../widgets/markdown_text.dart';
import 'meeting_format.dart';
import 'transcript_view.dart';

/// One meeting: the AI notes and the transcript, polled until ready.
class MeetingDetailView extends StatefulWidget {
  const MeetingDetailView({
    super.key,
    required this.api,
    required this.id,
    required this.fileDialogs,
    required this.onBack,
    required this.onDelete,
    this.defaultNotesLanguage = 'auto',
    this.local,
    this.polishing,
    this.youName,
    this.clipPlayer,
  });
  final MeetingsApi api;
  final String id;

  /// Meetings recorded on this Mac (ids with [localMeetingPrefix]).
  final LocalMeetingStore? local;

  /// Whether on-device lines are being re-transcribed at full quality.
  final bool Function()? polishing;

  /// The signed-in person's name, shown as "Name (You)".
  final String? youName;

  /// Plays a line of an on-device meeting from its recording.
  final ClipPlayer? clipPlayer;
  final FileDialogs fileDialogs;
  final VoidCallback onBack;

  /// Asks for confirmation and deletes; returns to the list on success.
  final Future<void> Function(String id) onDelete;
  final String defaultNotesLanguage;

  @override
  State<MeetingDetailView> createState() => _MeetingDetailViewState();
}

enum _Tab { notes, transcript }

/// Content width (at 1× text size) from which the transcript and the notes
/// sit side by side; below it they are Transcript / Notes tabs. Two columns
/// of about 440 px each with their gutters; it grows with the text size, so
/// at 200 % the page switches to tabs rather than squeezing either column.
const meetingSideBySideMinWidth = 960.0;

class _MeetingDetailViewState extends State<MeetingDetailView> {
  late final MeetingDetailController _ctl = MeetingDetailController(
    api: widget.api,
    id: widget.id,
    local: widget.local,
  );
  final _title = TextEditingController();
  final _note = TextEditingController();

  /// The transcript keeps its scroll position (and search) across tab
  /// switches, layout changes and whatever happens to the notes.
  final _transcriptScroll = ScrollController();
  final _transcriptPane = GlobalKey(debugLabel: 'transcript-pane');
  final _notesPane = GlobalKey(debugLabel: 'notes-pane');

  // An on-device meeting has a transcript and no AI notes: open on it.
  late _Tab _tab = isLocalMeetingId(widget.id) ? _Tab.transcript : _Tab.notes;
  bool _editing = false;
  bool _titleSeeded = false;
  late String _notesLanguage = widget.defaultNotesLanguage;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(_seed);
    unawaited(_ctl.load());
  }

  void _seed() {
    final d = _ctl.detail;
    if (d == null || _titleSeeded) return;
    _titleSeeded = true;
    _title.text = d.title;
  }

  @override
  void dispose() {
    _ctl.removeListener(_seed);
    _ctl.dispose();
    _title.dispose();
    _note.dispose();
    _transcriptScroll.dispose();
    super.dispose();
  }

  void _snack(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text), action: action));
  }

  void _toggleEditing() {
    final note = _ctl.detail?.note;
    if (note == null) return;
    if (_editing) {
      unawaited(_ctl.flushNote());
    } else {
      _note.text = noteMarkdown(AppLocalizations.of(context), note);
    }
    setState(() => _editing = !_editing);
  }

  /// Generate, regenerate and retry: only the notes request runs again.
  Future<void> _regenerate() async {
    final hadNotes = _ctl.detail?.note?.hasContent ?? false;
    final result = await _ctl.generateNotes(
      notesLanguage: _notesLanguage == 'auto' ? null : _notesLanguage,
    );
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    switch (result) {
      case NotesResult.ready:
        setState(() => _editing = false);
      case NotesResult.empty:
        // Notes with content are kept; without them the notes side says so.
        if (hadNotes) _snack(l.mnRegenerateEmptyKept);
      case NotesResult.failed:
        if (hadNotes) _snack(l.mnRegenerateFailed);
      case NotesResult.skipped:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _ctl,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final wide =
              box.maxWidth >=
              MediaQuery.textScalerOf(context).scale(meetingSideBySideMinWidth);
          final d = _ctl.detail;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, d, wide: wide),
              Expanded(child: _body(context, d, wide: wide)),
            ],
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context, MeetingDetail? d, {required bool wide}) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final save = _saveLabel(l);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          IconButton(
            key: const Key('meeting-detail-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            onPressed: () {
              unawaited(_ctl.flushTitle());
              unawaited(_ctl.flushNote());
              widget.onBack();
            },
          ),
          const SizedBox(width: 8),
          if (wide)
            const Spacer()
          else
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedPills<_Tab>(
                    key: const Key('meeting-detail-tabs'),
                    segments: [
                      (_Tab.transcript, l.mnTranscriptTab),
                      (_Tab.notes, l.mnNotesTab),
                    ],
                    selected: _tab,
                    onChanged: (t) => setState(() => _tab = t),
                  ),
                ),
              ),
            ),
          if (save != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: Text(
                  save,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AudarTokens.fsSm,
                    color: _ctl.saveState == SaveState.failed
                        ? c.danger
                        : c.muted,
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('meeting-export'),
            tooltip: l.mnExport,
            icon: const Icon(Icons.ios_share_rounded, size: 19),
            onPressed: d == null ? null : () => unawaited(_export(d)),
          ),
          PopupMenuButton<String>(
            key: const Key('meeting-detail-menu'),
            tooltip: l.mnMore,
            icon: const Icon(Icons.more_horiz_rounded, size: 20),
            onSelected: (v) {
              switch (v) {
                case 'regenerate':
                  unawaited(_regenerate());
                case 'copy':
                  unawaited(_copyNotes(d));
                case 'delete':
                  unawaited(widget.onDelete(widget.id));
              }
            },
            itemBuilder: (context) => [
              if (d?.stage == MeetingStage.done &&
                  !d!.onDevice &&
                  d.segments.isNotEmpty)
                PopupMenuItem(
                  height: 32,
                  value: 'regenerate',
                  enabled: !_ctl.generating,
                  child: Text(l.mnRegenerateNotes),
                ),
              if (d?.note?.hasContent ?? false)
                PopupMenuItem(height: 32, value: 'copy', child: Text(l.copy)),
              PopupMenuItem(
                height: 32,
                value: 'delete',
                child: Text(l.mnDelete, style: TextStyle(color: c.danger)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _saveLabel(AppLocalizations l) => switch (_ctl.saveState) {
    SaveState.saving => l.mnSaving,
    SaveState.saved => l.mnSaved,
    SaveState.failed => l.mnSaveFailed,
    SaveState.idle => null,
  };

  Widget _body(BuildContext context, MeetingDetail? d, {required bool wide}) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    if (d == null) {
      if (_ctl.loading) {
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.mnFailedToLoad, style: TextStyle(color: c.danger)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => unawaited(_ctl.load()),
              child: Text(l.mnRetry),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        if (wide) {
          const pad = EdgeInsets.fromLTRB(24, 4, 24, 48);
          Widget column(String heading, Widget child) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  heading,
                  style: TextStyle(
                    fontSize: AudarTokens.fsLg,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          );
          return Row(
            key: const Key('meeting-detail-side-by-side'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: column(l.mnTranscriptTab, _transcript(context, d, pad)),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: column(
                  l.mnNotesTab,
                  _notes(context, d, pad, withLocalStatus: false),
                ),
              ),
            ],
          );
        }
        final side = math.max(
          28.0,
          (box.maxWidth - AudarTokens.contentMaxWidth) / 2,
        );
        final pad = EdgeInsets.fromLTRB(side, 8, side, 120);
        // Both stay mounted, so the transcript keeps its place while the
        // Notes tab is open (and the notes keep their editor).
        return IndexedStack(
          key: const Key('meeting-detail-tabbed'),
          index: _tab == _Tab.transcript ? 0 : 1,
          sizing: StackFit.expand,
          children: [
            _transcript(context, d, pad),
            _notes(context, d, pad, withLocalStatus: true),
          ],
        );
      },
    );
  }

  // ----------------------------------------------------------------- notes

  Widget _notes(
    BuildContext context,
    MeetingDetail d,
    EdgeInsets pad, {
    required bool withLocalStatus,
  }) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final created = d.summary.createdAt;
    final duration = d.summary.durationSeconds;
    final meta = [
      if (created != null) formatNoteDate(context, created),
      if (duration != null && duration > 0)
        formatRecordingTime(Duration(seconds: duration.round())),
    ].join(' · ');
    final status = _ctl.notesStatus;
    final announce = switch (status) {
      NotesStatus.processing => l.mnSummarizing,
      NotesStatus.generating => l.mnGenerating,
      NotesStatus.ready => l.mnNotesReady,
      NotesStatus.empty => l.mnNotesEmptyTitle,
      NotesStatus.failed => l.mnNotesFailedTitle,
      NotesStatus.processingFailed => l.mnProcessingFailed,
      NotesStatus.missing || NotesStatus.unavailable => null,
    };
    final body = Column(
      key: ValueKey('meeting-notes-state-${status.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _noteBody(context, d, status),
    );
    return KeyedSubtree(
      key: _notesPane,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: l.mnNotesTab,
        child: ListView(
          key: const Key('meeting-notes-pane'),
          padding: pad,
          children: [
            TextField(
              key: const Key('meeting-detail-title'),
              controller: _title,
              onChanged: _ctl.editTitle,
              onSubmitted: (_) => unawaited(_ctl.flushTitle()),
              maxLength: 200,
              maxLines: null,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: c.ink,
                letterSpacing: -0.4,
              ),
              decoration: InputDecoration(
                hintText: l.mnUntitled,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                counterText: '',
                contentPadding: EdgeInsets.zero,
                hintStyle: TextStyle(color: c.muted2),
              ),
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                meta,
                style: TextStyle(fontSize: AudarTokens.fsBase, color: c.muted),
              ),
            ],
            if (withLocalStatus) ..._localStatus(context),
            if (!d.onDevice) ...[
              const SizedBox(height: 12),
              _CloudLabel(label: l.mnNotesCloudLabel, hint: l.mnNotesCloudHint),
            ],
            const SizedBox(height: 20),
            // Announces each change of state once (not the spinner's ticks).
            if (announce == null)
              body
            else
              Semantics(
                container: true,
                liveRegion: true,
                label: announce,
                child: body,
              ),
            if (d.personalNotes case final notes?) ...[
              const SizedBox(height: 32),
              Text(l.mnMyNotes.toUpperCase(), style: monoCaps(c)),
              const SizedBox(height: 10),
              MarkdownText(notes, key: const Key('meeting-personal-notes')),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _noteBody(
    BuildContext context,
    MeetingDetail d,
    NotesStatus status,
  ) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    switch (status) {
      case NotesStatus.processingFailed:
        return [
          AudarNotice(
            key: const Key('meeting-detail-failed'),
            tone: NoticeTone.danger,
            icon: Icons.error_outline_rounded,
            message: [l.mnProcessingFailed, ?d.errorDetail].join(' — '),
            actions: [
              FilledButton(
                onPressed: () => unawaited(_ctl.retryProcessing()),
                child: Text(l.mnRetry),
              ),
            ],
          ),
        ];
      case NotesStatus.processing:
        return [
          _GeneratingPlaceholder(
            title: l.mnSummarizing,
            subtitle: l.mnSummarizingSubtitle,
          ),
        ];
      case NotesStatus.generating:
        return [
          _GeneratingPlaceholder(
            title: l.mnGenerating,
            subtitle:
                '${l.mnNotesGeneratingCloud}\n${notesLanguageLabel(l, _notesLanguage)} · ${l.mnApproxSeconds}',
          ),
        ];
      case NotesStatus.unavailable:
        return [
          AudarNotice(
            key: const Key('meeting-on-device-notes'),
            tone: NoticeTone.info,
            icon: Icons.laptop_mac_outlined,
            message: l.mnOnDeviceNoNotes,
          ),
        ];
      case NotesStatus.missing:
        return [_transcriptOnly(context, d)];
      case NotesStatus.empty:
        return [
          _NotesProblem(
            key: const Key('meeting-notes-empty'),
            tone: NoticeTone.warning,
            icon: Icons.notes_rounded,
            title: l.mnNotesEmptyTitle,
            message: '${l.mnNotesEmptyBody}\n${l.mnNotesTranscriptSafe}',
            actions: [
              FilledButton.icon(
                key: const Key('meeting-notes-regenerate'),
                onPressed: () => unawaited(_regenerate()),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l.mnRegenerateNotes),
              ),
              _languagePicker(context),
            ],
          ),
        ];
      case NotesStatus.failed:
        final reason = _ctl.notesFailureReason;
        final why = reason != null
            ? l.mnNotesFailedReason(reason)
            : _ctl.notesFailureOffline
            ? l.mnNotesFailedOffline
            : l.mnNotesFailedGeneric;
        return [
          _NotesProblem(
            key: const Key('meeting-notes-failed'),
            tone: NoticeTone.danger,
            icon: Icons.cloud_off_rounded,
            title: l.mnNotesFailedTitle,
            message: '$why\n${l.mnNotesTranscriptSafe}',
            messageKey: const Key('meeting-notes-failed-message'),
            actions: [
              FilledButton.icon(
                key: const Key('meeting-notes-retry'),
                onPressed: () => unawaited(_regenerate()),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(l.mnRetry),
              ),
            ],
          ),
        ];
      case NotesStatus.ready:
        final note = d.note!;
        return [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const Key('meeting-edit-notes'),
              onPressed: _toggleEditing,
              icon: Icon(
                _editing ? Icons.check_rounded : Icons.edit_outlined,
                size: 16,
              ),
              label: Text(_editing ? l.mnDoneEditing : l.mnEditNotes),
            ),
          ),
          if (_editing)
            TextField(
              key: const Key('meeting-note-editor'),
              controller: _note,
              onChanged: _ctl.editNote,
              maxLines: null,
              minLines: 12,
              style: TextStyle(
                fontFamily: AudarTokens.mono,
                fontFamilyFallback: AudarTokens.monoFallback,
                fontSize: AudarTokens.fsBase,
                height: 1.6,
                color: c.ink2,
              ),
              decoration: const InputDecoration(),
            )
          else
            MarkdownText(
              noteMarkdown(l, note),
              key: const Key('meeting-summary'),
            ),
        ];
    }
  }

  /// Notes language for the next request.
  Widget _languagePicker(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l.mnNotesWillBeIn,
          style: TextStyle(color: c.muted, fontSize: AudarTokens.fsBase),
        ),
        AudarDropdown<String>(
          value: _notesLanguage,
          onChanged: (v) => setState(() => _notesLanguage = v ?? 'auto'),
          items: [
            for (final (code, _) in notesLanguages)
              DropdownMenuItem(
                value: code,
                child: Text(notesLanguageLabel(l, code)),
              ),
          ],
        ),
      ],
    );
  }

  /// On-device meetings: interrupted recording, full-quality pass progress.
  List<Widget> _localStatus(BuildContext context) {
    final m = _ctl.localMeeting;
    if (m == null) return const [];
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final total = m.segments.length;
    final waiting = m.unpolished;
    return [
      if (m.interrupted) ...[
        const SizedBox(height: 12),
        AudarNotice(
          key: const Key('meeting-interrupted'),
          tone: NoticeTone.warning,
          icon: Icons.info_outline_rounded,
          message: l.mnInterrupted,
        ),
      ],
      if (waiting > 0 && (widget.polishing?.call() ?? false)) ...[
        const SizedBox(height: 10),
        Row(
          key: const Key('meeting-polishing'),
          children: [
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.6),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l.mnPolishing(total - waiting, total),
                style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
              ),
            ),
          ],
        ),
      ],
    ];
  }

  /// Default names for an on-device meeting's speakers.
  static Map<String, DefaultSpeakerName> _defaults(MeetingDetail d) =>
      d.onDevice
      ? defaultSpeakerNames([for (final s in d.segments) s.speaker], d.sides)
      : const {};

  /// Transcript but no notes: offer to generate them.
  Widget _transcriptOnly(BuildContext context, MeetingDetail d) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    if (d.segments.isEmpty) {
      return Text(
        l.mnSummaryPlaceholder,
        style: TextStyle(color: c.muted2, fontSize: AudarTokens.fsMd),
      );
    }
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 24),
          Text(
            l.mnTranscriptOnlyHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted, fontSize: AudarTokens.fsMd),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('meeting-generate-notes'),
            onPressed: () => unawaited(_regenerate()),
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: Text(l.mnGenerateNotes),
          ),
          const SizedBox(height: 12),
          _languagePicker(context),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ transcript

  Widget _transcript(BuildContext context, MeetingDetail d, EdgeInsets pad) {
    final l = AppLocalizations.of(context);
    return KeyedSubtree(
      key: _transcriptPane,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: l.mnTranscriptTab,
        child: KeyedSubtree(
          key: const Key('meeting-transcript-pane'),
          child: _transcriptBody(context, d, pad),
        ),
      ),
    );
  }

  Widget _transcriptBody(
    BuildContext context,
    MeetingDetail d,
    EdgeInsets pad,
  ) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    if (d.segments.isEmpty) {
      final processing =
          d.stage == MeetingStage.processing ||
          d.stage == MeetingStage.uploading;
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad.left),
          child: Text(
            processing ? l.mnTranscriptGenerating : l.mnNoTranscript,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted, fontSize: AudarTokens.fsMd),
          ),
        ),
      );
    }
    final defaults = _defaults(d);
    final lines = [
      for (final s in d.segments)
        TranscriptLine(
          speaker: s.speaker,
          text: s.text,
          startMs: s.startMs,
          endMs: s.endMs,
          track: s.track,
        ),
    ];
    final styles = speakerStyles(
      context,
      labelsInOrder: [
        for (final x in lines)
          if (x.speaker.isNotEmpty) x.speaker,
      ],
      names: d.speakers,
      defaults: defaults,
      youName: widget.youName,
    );
    final duration = d.summary.durationSeconds;
    final local = _ctl.localMeeting;
    final player = widget.clipPlayer;
    final status = _localStatus(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(pad.left, 0, pad.right, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: status,
            ),
          ),
        Expanded(
          child: TranscriptView(
            lines: lines,
            styles: styles,
            controller: _transcriptScroll,
            startedAt: d.summary.createdAt,
            durationLabel: duration == null || duration <= 0
                ? null
                : formatRecordingTime(Duration(seconds: duration.round())),
            padding: EdgeInsets.fromLTRB(
              pad.left,
              pad.top,
              pad.right,
              pad.bottom,
            ),
            onRename: (label) => unawaited(_editSpeaker(label, d)),
            playing: player?.playing,
            onPlay: local == null || player == null
                ? null
                : (first, last) async {
                    if (player.playing.value == first.startMs) {
                      return player.stop();
                    }
                    final file = widget.local!.trackFile(local.id, first.track);
                    if (!await file.exists()) return;
                    await player.play(
                      first.startMs,
                      file,
                      startMs: first.startMs,
                      endMs: last.endMs,
                    );
                  },
          ),
        ),
      ],
    );
  }

  Future<void> _editSpeaker(String label, MeetingDetail d) async {
    final l = AppLocalizations.of(context);
    final current = speakerName(l, label, d.speakers, _defaults(d));
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _SpeakerDialog(initial: current),
    );
    if (name == null || !mounted) return;
    final ok = await _ctl.renameSpeaker(label, name);
    _snack(ok ? l.mnSpeakerUpdated : l.mnSpeakerUpdateFailed);
  }

  Future<void> _copyNotes(MeetingDetail? d) async {
    final note = d?.note;
    if (note == null || note.isEmpty) return;
    await ClipboardHelper.copy(
      noteMarkdown(AppLocalizations.of(context), note),
    );
    if (mounted) _snack(AppLocalizations.of(context).copied);
  }

  // ---------------------------------------------------------------- export

  Future<void> _export(MeetingDetail d) async {
    final choice = await showDialog<_ExportChoice>(
      context: context,
      builder: (context) => _ExportDialog(
        hasNotes: d.note?.hasContent ?? false,
        hasTranscript: _exportSegments(d).isNotEmpty,
      ),
    );
    if (choice == null || !mounted) return;
    final l = AppLocalizations.of(context);
    String content;
    String name;
    final title = _title.text.trim().isEmpty ? d.title : _title.text.trim();
    if (choice.notes) {
      try {
        content = await _ctl.exportNotes(choice.format == 'md' ? 'md' : 'txt');
      } catch (_) {
        _snack(l.mnExportServerError);
        return;
      }
      if (content.trim().isEmpty) {
        _snack(l.mnExportEmpty);
        return;
      }
      name = '${sanitizeFilename(title, 'meeting_notes')}.${choice.format}';
    } else {
      final segments = _exportSegments(d);
      if (!hasExportableTranscript(segments)) {
        _snack(l.mnExportNoTranscript);
        return;
      }
      final defaults = _defaults(d);
      final aliases = {
        for (final s in d.segments)
          s.speaker: speakerName(l, s.speaker, d.speakers, defaults),
      };
      content = choice.format == 'srt'
          ? buildTranscriptSrt(segments, aliases, withSpeakers: true)
          : buildTranscriptTxt(
              segments,
              aliases,
              withTimestamps: choice.timestamps,
              withSpeakers: true,
            );
      name =
          '${sanitizeFilename(title, 'recording')}-transcript.${choice.format}';
    }
    final path = await widget.fileDialogs.saveLocation(
      suggestedName: name,
      title: l.mnExportDialogTitle,
    );
    if (path == null) return;
    try {
      await File(path).writeAsString(content);
    } catch (_) {
      _snack(l.mnExportSaveError);
      return;
    }
    _snack(
      choice.notes ? l.mnExportNotesSuccess : l.mnExportSuccess,
      action: Platform.isMacOS
          ? SnackBarAction(
              label: l.mnShowInFolder,
              onPressed: () => unawaited(Process.run('open', ['-R', path])),
            )
          : null,
    );
  }

  static List<TranscriptSegment> _exportSegments(MeetingDetail d) => [
    for (final s in d.segments)
      TranscriptSegment(
        speaker: s.speaker,
        text: s.text,
        start: s.startMs,
        end: s.endMs,
      ),
  ];
}

/// Clipboard write, kept in one place so tests can see it.
abstract final class ClipboardHelper {
  static Future<void> copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));
}

/// The note as Markdown: the server's `summary_md`, or, when that is blank,
/// one built from the structured fields so a note with content always shows.
String noteMarkdown(AppLocalizations l, MeetingNote n) {
  if (n.summaryMd.trim().isNotEmpty) return n.summaryMd;
  final b = StringBuffer();
  void section(String title, Iterable<String> bullets) {
    final items = [
      for (final x in bullets)
        if (x.trim().isNotEmpty) x.trim(),
    ];
    if (items.isEmpty) return;
    b.write('## $title\n\n');
    for (final x in items) {
      b.write('- $x\n');
    }
    b.write('\n');
  }

  if (n.overview case final o? when o.trim().isNotEmpty) {
    b.write('## ${l.mnNoteOverview}\n\n${o.trim()}\n\n');
  }
  section(l.mnNoteKeyPoints, [
    for (final k in n.keyPoints)
      [
        k.title.trim(),
        ...k.points.map((p) => p.trim()),
      ].where((x) => x.isNotEmpty).join(' — '),
  ]);
  section(l.mnNoteDecisions, n.decisions);
  section(l.mnNoteActionItems, n.actionItems);
  if (n.nextSteps case final s? when s.trim().isNotEmpty) {
    b.write('## ${l.mnNoteNextSteps}\n\n${s.trim()}\n');
  }
  return b.toString().trim();
}

/// "Notes by Audar Cloud": where the notes are written, before, during and
/// after a request.
class _CloudLabel extends StatelessWidget {
  const _CloudLabel({required this.label, required this.hint});
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Tooltip(
        message: hint,
        child: Semantics(
          label: '$label. $hint',
          excludeSemantics: true,
          child: Container(
            key: const Key('meeting-notes-cloud'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.panel,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_outlined, size: 15, color: c.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: AudarTokens.fsSm, color: c.ink2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty or failed notes: what happened, then the next step below it (not
/// beside it, so long reasons and large text never squeeze the buttons).
class _NotesProblem extends StatelessWidget {
  const _NotesProblem({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
    this.messageKey,
  });
  final NoticeTone tone;
  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;
  final Key? messageKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AudarNotice(
          tone: tone,
          icon: icon,
          title: title,
          message: message,
          messageKey: messageKey,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        ),
      ],
    );
  }
}

class _GeneratingPlaceholder extends StatelessWidget {
  const _GeneratingPlaceholder({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      key: const Key('meeting-generating'),
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: c.muted,
            ),
          ),
          const SizedBox(height: 14),
          const SizedBox(
            width: 240,
            child: LinearProgressIndicator(minHeight: 3),
          ),
          const SizedBox(height: 14),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _SpeakerDialog extends StatefulWidget {
  const _SpeakerDialog({required this.initial});
  final String initial;

  @override
  State<_SpeakerDialog> createState() => _SpeakerDialogState();
}

class _SpeakerDialogState extends State<_SpeakerDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  bool get _valid =>
      _ctl.text.trim().isNotEmpty && _ctl.text.trim() != widget.initial;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.mnSpeakerEditTitle),
      content: SizedBox(
        width: 360,
        child: TextField(
          key: const Key('speaker-name'),
          controller: _ctl,
          autofocus: true,
          maxLength: 80,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            if (_valid) Navigator.pop(context, _ctl.text.trim());
          },
          decoration: InputDecoration(
            errorText: _ctl.text.trim().isEmpty
                ? l.mnSpeakerNameRequired
                : null,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('speaker-save'),
          onPressed: _valid
              ? () => Navigator.pop(context, _ctl.text.trim())
              : null,
          child: Text(l.save),
        ),
      ],
    );
  }
}

class _ExportChoice {
  const _ExportChoice({
    required this.notes,
    required this.format,
    this.timestamps = false,
  });
  final bool notes;

  /// `txt` | `md` for notes; `txt` | `srt` for the transcript.
  final String format;
  final bool timestamps;
}

/// Notes (TXT / Markdown, rendered by the server) or transcript (TXT / SRT,
/// built here) with the timestamps option.
class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.hasNotes, required this.hasTranscript});
  final bool hasNotes;
  final bool hasTranscript;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  bool? _notes;
  String _format = 'txt';
  bool _timestamps = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    Widget row(
      String title,
      String subtitle,
      VoidCallback? onTap, {
      Key? key,
      bool selected = false,
    }) => ListTile(
      key: key,
      enabled: onTap != null,
      selected: selected,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: c.muted, fontSize: AudarTokens.fsSm),
      ),
      trailing: selected ? const Icon(Icons.check_rounded, size: 18) : null,
      onTap: onTap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
      ),
    );
    final notes = _notes;
    return AlertDialog(
      title: Text(switch (notes) {
        true => l.mnExportNotesDescription,
        false => l.mnExportTranscriptDescription,
        null => l.mnExport,
      }),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: switch (notes) {
            null => [
              row(
                l.mnNotesTab,
                l.mnExportNotesRowSubtitle,
                widget.hasNotes ? () => setState(() => _notes = true) : null,
                key: const Key('export-notes'),
              ),
              row(
                l.mnTranscriptTab,
                l.mnExportTranscriptRowSubtitle,
                widget.hasTranscript
                    ? () => setState(() => _notes = false)
                    : null,
                key: const Key('export-transcript'),
              ),
            ],
            true => [
              row(
                'TXT',
                l.mnTxtFormatDesc,
                () => Navigator.pop(
                  context,
                  const _ExportChoice(notes: true, format: 'txt'),
                ),
              ),
              row(
                'Markdown',
                l.mnMarkdownFormatDesc,
                () => Navigator.pop(
                  context,
                  const _ExportChoice(notes: true, format: 'md'),
                ),
                key: const Key('export-notes-md'),
              ),
            ],
            false => [
              row(
                'TXT',
                l.mnTxtFormatDesc,
                () => setState(() => _format = 'txt'),
                selected: _format == 'txt',
                key: const Key('export-transcript-txt'),
              ),
              row(
                'SRT',
                l.mnSrtFormatDesc,
                () => setState(() => _format = 'srt'),
                selected: _format == 'srt',
                key: const Key('export-transcript-srt'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: Text(l.mnTimestamps),
                subtitle: _format == 'srt' ? Text(l.mnSrtHint) : null,
                value: _format == 'srt' || _timestamps,
                onChanged: _format == 'srt'
                    ? null
                    : (v) => setState(() => _timestamps = v),
              ),
            ],
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => notes == null
              ? Navigator.pop(context)
              : setState(() => _notes = null),
          child: Text(
            notes == null
                ? l.cancel
                : MaterialLocalizations.of(context).backButtonTooltip,
          ),
        ),
        if (notes == false)
          FilledButton(
            key: const Key('export-go'),
            onPressed: () => Navigator.pop(
              context,
              _ExportChoice(
                notes: false,
                format: _format,
                timestamps: _timestamps,
              ),
            ),
            child: Text(l.mnExport),
          ),
      ],
    );
  }
}
