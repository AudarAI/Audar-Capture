import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../core/permissions/permission_rules.dart' show PermissionKind;
import '../../l10n/app_localizations.dart';
import '../../services/auth/audar_auth.dart';
import '../../services/meetings/meeting_drafts.dart';
import '../../services/meetings/meeting_models.dart';
import '../../services/meetings/meeting_notes_controllers.dart';
import '../../services/meetings/meeting_recorder.dart';
import '../meetings/detail_view.dart';
import '../meetings/meeting_format.dart';
import '../meetings/recording_view.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// What Meeting Notes can be asked to start from elsewhere (Home).
enum MeetingAction { newMeeting, importFile }

/// Meeting Notes: the notes list, the recording screen and a note's detail.
class MeetingNotesPage extends StatefulWidget {
  const MeetingNotesPage({
    super.key,
    required this.services,
    this.actionRequests,
  });
  final AppServices services;

  /// An action to run through the page's own New Note / Import File flow
  /// when it opens or while it is shown; cleared once taken.
  final ValueNotifier<MeetingAction?>? actionRequests;

  @override
  State<MeetingNotesPage> createState() => _MeetingNotesPageState();
}

enum _View { list, recording, detail }

class _MeetingNotesPageState extends State<MeetingNotesPage> {
  late final MeetingListController _list = MeetingListController(
    api: widget.services.meetingsApi,
    drafts: widget.services.meetingDrafts,
    recorder: _recorder,
    local: widget.services.localMeetings,
  );
  late _View _view = _recorder.isBusy ? _View.recording : _View.list;
  String? _detailId;
  StreamSubscription<String>? _created;

  MeetingRecorder get _recorder => widget.services.meetingRecorder;
  AudarAuth get _auth => widget.services.audarAuth;

  /// Last auth status seen by [_onAuth], to tell a sign-in from a token refresh.
  late bool _wasSignedIn = _auth.status == AudarAuthStatus.signedIn;

  @override
  void initState() {
    super.initState();
    if (_wasSignedIn) unawaited(_list.refresh());
    _auth.addListener(_onAuth);
    _recorder.addListener(_onRecorder);
    // A finished upload goes back to the list, where the note shows as processing.
    _created = _recorder.created.listen((_) {
      if (mounted && _view == _View.recording) {
        setState(() => _view = _View.list);
      }
    });
    widget.services.meetingToOpen.addListener(_openRequested);
    _openRequested();
    widget.actionRequests?.addListener(_actionRequested);
    _actionRequested();
  }

  /// Home asked for a new meeting or an import: run the page's own flow.
  void _actionRequested() {
    final requests = widget.actionRequests;
    final action = requests?.value;
    if (requests == null || action == null) return;
    requests.value = null;
    // Called from initState too, before the first build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _auth.status != AudarAuthStatus.signedIn) return;
      switch (action) {
        case MeetingAction.newMeeting:
          _newNote();
        case MeetingAction.importFile:
          unawaited(_import());
      }
    });
  }

  /// Live Translation asked to show a meeting (a session's AI notes).
  void _openRequested() {
    final id = widget.services.meetingToOpen.value;
    if (id == null || _recorder.isActive) return;
    widget.services.meetingToOpen.value = null;
    void open() => setState(() {
      _detailId = id;
      _view = _View.detail;
    });
    if (mounted) {
      // Called from initState too, before the first build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) open();
      });
    }
  }

  /// A recording started elsewhere (the meeting-detected popup) takes over the page.
  void _onRecorder() {
    if (_recorder.phase == MeetingRecPhase.starting &&
        _view != _View.recording &&
        mounted) {
      setState(() => _view = _View.recording);
    }
  }

  /// Reloads the list on sign-in only. AudarAuth also notifies on every token
  /// refresh and profile update; reloading on those restarts any fetch in
  /// flight, and a list call that forces a token refresh (the API answering
  /// 401/403, e.g. an account pending approval) would then loop forever.
  void _onAuth() {
    final signedIn = _auth.status == AudarAuthStatus.signedIn;
    if (signedIn && !_wasSignedIn) unawaited(_list.refresh());
    _wasSignedIn = signedIn;
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuth);
    _recorder.removeListener(_onRecorder);
    widget.services.meetingToOpen.removeListener(_openRequested);
    widget.actionRequests?.removeListener(_actionRequested);
    unawaited(_created?.cancel());
    _list.dispose();
    super.dispose();
  }

  /// The signed-in person's name, for "Name (You)" in transcripts.
  String? get _youName => [
    _auth.account?.displayName,
    _auth.credentials?.displayName,
  ].whereType<String>().where((n) => n.trim().isNotEmpty).firstOrNull;

  void _newNote() {
    if (widget.services.liveTranslate.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).mnBlockedByLiveTranslation,
          ),
        ),
      );
      return;
    }
    if (!_recorder.isBusy) unawaited(_recorder.start());
    setState(() => _view = _View.recording);
  }

  Future<void> _import() async {
    final l = AppLocalizations.of(context);
    final path = await widget.services.fileDialogs.openFile(
      label: l.mnImportDesc,
      extensions: importableExtensions,
    );
    if (path == null) return;
    // With "On this Mac" chosen, an upload is not what people expect.
    if (widget.services.settings.speechEngine == 'edge' &&
        !await _confirmUpload(path)) {
      return;
    }
    if (!mounted) return;
    unawaited(
      _list.importFile(
        path,
        notesLanguage: widget.services.settings.meetingNotesLanguage,
      ),
    );
  }

  Future<bool> _confirmUpload(String path) async {
    if (!mounted) return false;
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.mnImportCloudTitle),
        content: SizedBox(
          width: 360,
          child: Text(l.mnImportCloudMessage(MeetingImport(path).name)),
        ),
        actions: [
          TextButton(
            key: const Key('import-cloud-cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('import-cloud-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.mnImportCloudConfirm),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<bool> _confirm(String message) async {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.mnDeleteConfirmTitle),
        content: SizedBox(width: 360, child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('confirm-delete'),
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.mnDelete),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _deleteMeeting(String id) async {
    if (!await _confirm(AppLocalizations.of(context).mnDeleteConfirmMessage)) {
      return;
    }
    if (_view == _View.detail && mounted) setState(() => _view = _View.list);
    await _list.delete(id);
  }

  Future<void> _discardDraft(String id) async {
    if (!await _confirm(
      AppLocalizations.of(context).mnDiscardRecordingMessage,
    )) {
      return;
    }
    await _list.discardDraft(id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _auth,
    builder: (context, _) {
      if (_auth.status != AudarAuthStatus.signedIn && !_recorder.isBusy) {
        return _signedOut(context);
      }
      return switch (_view) {
        _View.recording => MeetingRecordingView(
          recorder: _recorder,
          // On macOS the end reminder floats over the meeting app instead.
          showEndCard:
              !widget.services.meetingDetector.platform.hasNativePopups,
          onOpenSystemAudioSettings: () => unawaited(
            widget.services.permissions.openSettings(
              PermissionKind.systemAudio,
            ),
          ),
          youName: _youName,
          onExit: () {
            setState(() => _view = _View.list);
            unawaited(_list.refresh(silent: true));
          },
        ),
        _View.detail => MeetingDetailView(
          key: ValueKey(_detailId),
          api: widget.services.meetingsApi,
          local: widget.services.localMeetings,
          polishing: () => widget.services.settings.edgeQuality == 'best',
          youName: _youName,
          clipPlayer: widget.services.clipPlayer,
          id: _detailId!,
          fileDialogs: widget.services.fileDialogs,
          defaultNotesLanguage: widget.services.settings.meetingNotesLanguage,
          onBack: () {
            setState(() => _view = _View.list);
            unawaited(_list.refresh(silent: true));
          },
          onDelete: _deleteMeeting,
        ),
        _View.list => _listView(context),
      };
    },
  );

  Widget _signedOut(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return AudarPage(
      title: l.navMeetingNotes,
      subtitle: Text(l.mnSubtitle),
      children: [
        Container(
          key: const Key('meetings-signed-out'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.panel,
            border: Border.all(color: c.hairline),
            borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          ),
          child: Row(
            children: [
              const IconTile(Icons.lock_outline_rounded, size: 36),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  l.mnSignInRequired,
                  style: TextStyle(fontSize: AudarTokens.fsMd, color: c.ink),
                ),
              ),
              const SizedBox(width: 14),
              FilledButton(
                onPressed: _auth.status == AudarAuthStatus.signingIn
                    ? null
                    : () => unawaited(_auth.signIn()),
                child: Text(l.audarSignIn),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _listView(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: _list,
      builder: (context, _) {
        final drafts = _list.visibleDrafts;
        final rows = _list.allMeetings;
        final empty = rows.isEmpty && drafts.isEmpty && _list.imports.isEmpty;
        return Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
                  unawaited(_list.loadMore());
                }
                return false;
              },
              child: AudarPage(
                title: l.navMeetingNotes,
                subtitle: Text(l.mnSubtitle),
                children: [
                  if (_recorder.isActive)
                    _ActiveRecordingCard(
                      recorder: _recorder,
                      onOpen: () => setState(() => _view = _View.recording),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: _ActionCard(
                          key: const Key('meeting-new'),
                          icon: Icons.mic_none_rounded,
                          label: l.mnNewNote,
                          description: l.mnNewNoteDesc,
                          onTap: _newNote,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionCard(
                          key: const Key('meeting-import'),
                          icon: Icons.upload_file_rounded,
                          label: l.mnImport,
                          description: l.mnImportDesc,
                          onTap: () => unawaited(_import()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  BlockHead(
                    title: l.mnNotes,
                    trailing: _SearchField(onChanged: _list.setQuery),
                  ),
                  for (final job in _list.imports)
                    _ImportRow(
                      job: job,
                      onDismiss: () => _list.dismissImport(job),
                    ),
                  for (final d in drafts)
                    _DraftRow(
                      draft: d,
                      uploading:
                          _recorder.phase == MeetingRecPhase.uploading &&
                          _recorder.draftId == d.id,
                      progress: _recorder.uploadProgress,
                      onRetry: _recorder.isBusy
                          ? null
                          : () => unawaited(_list.retryDraft(d.id)),
                      onDelete: () => unawaited(_discardDraft(d.id)),
                    ),
                  if (_list.loading && rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else if (empty)
                    EmptyState(
                      icon: _list.query.isEmpty
                          ? Icons.sticky_note_2_outlined
                          : Icons.search_off_rounded,
                      message: _list.query.isEmpty
                          ? l.mnNoNotesYet
                          : l.mnNoMatchingNotes,
                      messageKey: const Key('meetings-empty'),
                    ),
                  for (final m in rows)
                    _NoteRow(
                      meeting: m,
                      onOpen: () => setState(() {
                        _detailId = m.id;
                        _view = _View.detail;
                      }),
                      onDelete: () => unawaited(_deleteMeeting(m.id)),
                    ),
                  if (_list.hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: _list.loadingMore
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : TextButton(
                                onPressed: () => unawaited(_list.loadMore()),
                                child: Text(l.mnLoadMore),
                              ),
                      ),
                    ),
                ],
              ),
            ),
            if (_list.fetchFailed)
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: Center(
                  child: Container(
                    key: const Key('meetings-fetch-failed'),
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                    decoration: BoxDecoration(
                      color: c.bg,
                      border: Border.all(color: c.hairlineStrong),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: AudarTokens.raised(c),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_off_rounded, size: 15, color: c.warn),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            // The server answered: say why, not that it was unreachable.
                            switch (_list.fetchRefusal) {
                              final reason? => l.mnCloudFetchRefused(reason),
                              null => l.mnCloudFetchFailed,
                            },
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.ink2,
                              fontSize: AudarTokens.fsSm + 0.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        CompactButton(
                          label: l.mnRetry,
                          onPressed: () => unawaited(_list.refresh()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Material(
      color: c.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.panelHover,
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconTile(icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AudarTokens.fsSm,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.muted2),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown on the list while a meeting is being recorded.
class _ActiveRecordingCard extends StatelessWidget {
  const _ActiveRecordingCard({required this.recorder, required this.onOpen});
  final MeetingRecorder recorder;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: c.panel,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: c.hairlineStrong),
          borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
        ),
        child: InkWell(
          key: const Key('meeting-active'),
          onTap: onOpen,
          hoverColor: c.panelHover,
          borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.rec,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    recorder.title.trim().isEmpty
                        ? l.mnNewNote
                        : recorder.title.trim(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
                  ),
                ),
                Text(
                  '${l.mnRecordingStatus}  ${formatRecordingTime(recorder.elapsed)}',
                  style: TextStyle(
                    color: c.rec,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _ctl = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _close() {
    _ctl.clear();
    widget.onChanged('');
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    if (!_open) {
      return IconButton(
        key: const Key('meetings-search'),
        tooltip: l.mnSearchPlaceholder,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.search_rounded, size: 18, color: c.muted),
        onPressed: () => setState(() => _open = true),
      );
    }
    return SizedBox(
      width: 260,
      height: 32,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: TextField(
          key: const Key('meetings-search-field'),
          controller: _ctl,
          autofocus: true,
          onChanged: widget.onChanged,
          style: const TextStyle(fontSize: AudarTokens.fsBase),
          decoration: InputDecoration(
            hintText: l.mnSearchPlaceholder,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            prefixIcon: Icon(Icons.search_rounded, size: 16, color: c.muted),
            prefixIconConstraints: const BoxConstraints(minWidth: 32),
            suffixIcon: IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              iconSize: 14,
              icon: const Icon(Icons.close_rounded),
              onPressed: _close,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared row layout (`.note-row`): icon box, title, meta line, actions.
class _RowShell extends StatelessWidget {
  const _RowShell({
    super.key,
    required this.icon,
    required this.title,
    required this.meta,
    this.iconColor,
    this.iconBg,
    this.metaColor,
    this.onTap,
    this.trailing = const [],
    this.dimmed = false,
  });
  final IconData icon;
  final Color? iconColor;
  final Color? iconBg;
  final String title;
  final String meta;
  final Color? metaColor;
  final VoidCallback? onTap;
  final List<Widget> trailing;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Opacity(
      opacity: dimmed ? 0.6 : 1,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.panelHover,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.hairline)),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg ?? c.panel2,
                  borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
                ),
                child: Icon(icon, size: 17, color: iconColor ?? c.ink2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AudarTokens.fsSm,
                        color: metaColor ?? c.muted,
                      ),
                    ),
                  ],
                ),
              ),
              ...trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.meeting,
    required this.onOpen,
    required this.onDelete,
  });
  final MeetingSummary meeting;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final m = meeting;
    final processing =
        m.stage == MeetingStage.processing || m.stage == MeetingStage.uploading;
    final status = switch (m.stage) {
      MeetingStage.uploading => l.mnUploadingStatus,
      MeetingStage.processing => l.mnGeneratingNotes,
      MeetingStage.failed => l.mnProcessingFailed,
      MeetingStage.done => null,
    };
    final onDevice = m.sourceType == 'on-device';
    final meta = [
      if (m.createdAt != null) formatListTime(context, m.createdAt!),
      if (m.durationSeconds case final d? when d > 0)
        formatRecordingTime(Duration(seconds: d.round())),
      if (onDevice) l.mnOnThisMac,
      ?status,
    ].join(' · ');
    return _RowShell(
      key: Key('meeting-row-${m.id}'),
      icon: switch (m.sourceType) {
        'upload' => Icons.audio_file_outlined,
        'on-device' => Icons.laptop_mac_outlined,
        _ => Icons.description_outlined,
      },
      title: m.title.trim().isEmpty ? l.mnNewNote : m.title,
      meta: meta,
      metaColor: m.stage == MeetingStage.failed ? c.danger : null,
      dimmed: processing,
      onTap: onOpen,
      trailing: [
        if (processing)
          const Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else
          PopupMenuButton<String>(
            tooltip: l.mnMore,
            icon: Icon(Icons.more_horiz_rounded, size: 18, color: c.muted),
            onSelected: (_) => onDelete(),
            itemBuilder: (context) => [
              PopupMenuItem(
                height: 32,
                value: 'delete',
                child: Text(l.mnDelete, style: TextStyle(color: c.danger)),
              ),
            ],
          ),
      ],
    );
  }
}

/// A local recording the server does not have yet (red strip).
class _DraftRow extends StatelessWidget {
  const _DraftRow({
    required this.draft,
    required this.uploading,
    required this.progress,
    required this.onRetry,
    required this.onDelete,
  });
  final MeetingDraft draft;
  final bool uploading;
  final double progress;
  final VoidCallback? onRetry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final status = uploading
        ? l.mnImportUploading((progress * 100).round())
        : draft.error == 'interrupted'
        ? l.mnUnfinished
        : l.mnUploadFailed;
    final minutes = math.max(1, (draft.durationMs / 60000).round());
    final meta = [
      formatListTime(context, draft.createdAt),
      status,
      if (draft.durationMs > 0) l.mnApproxDuration(minutes),
    ].join(' · ');
    return _RowShell(
      key: Key('meeting-draft-${draft.id}'),
      icon: uploading
          ? Icons.cloud_upload_outlined
          : Icons.error_outline_rounded,
      iconColor: uploading ? null : c.danger,
      iconBg: uploading ? null : c.dangerBg,
      title: draft.title.trim().isEmpty ? l.mnNewNote : draft.title,
      meta: meta,
      metaColor: uploading ? null : c.danger,
      onTap: uploading ? null : onRetry,
      trailing: [
        if (uploading)
          const Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else ...[
          TextButton.icon(
            key: Key('meeting-draft-retry-${draft.id}'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 15),
            label: Text(l.mnRetry),
          ),
          PopupMenuButton<String>(
            tooltip: l.mnMore,
            icon: Icon(Icons.more_horiz_rounded, size: 18, color: c.muted),
            onSelected: (_) => onDelete(),
            itemBuilder: (context) => [
              PopupMenuItem(
                height: 32,
                value: 'delete',
                child: Text(l.mnDelete, style: TextStyle(color: c.danger)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ImportRow extends StatelessWidget {
  const _ImportRow({required this.job, required this.onDismiss});
  final MeetingImport job;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final failed = job.stage == ImportStage.failed;
    final status = switch (job.stage) {
      ImportStage.uploading => l.mnImportUploading(
        (job.progress * 100).round(),
      ),
      ImportStage.creating => l.mnImportCreating,
      ImportStage.failed =>
        job.tooLarge ? l.mnImportTooLarge : l.mnUploadFailed,
    };
    return _RowShell(
      icon: failed ? Icons.error_outline_rounded : Icons.upload_file_rounded,
      iconColor: failed ? c.danger : null,
      iconBg: failed ? c.dangerBg : null,
      title: job.name,
      meta: status,
      metaColor: failed ? c.danger : null,
      trailing: [
        if (failed)
          TextButton(onPressed: onDismiss, child: Text(l.mnDismiss))
        else
          const Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
      ],
    );
  }
}
