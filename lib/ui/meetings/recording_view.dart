import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/meetings/live_transcriber.dart';
import '../../services/meetings/meeting_models.dart';
import '../../services/meetings/meeting_recorder.dart';
import '../../core/errors/error_code.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';
import 'meeting_format.dart';
import 'transcript_view.dart';

/// "New Note" screen: title and personal notes on top, the live transcript
/// and the recording toolbar at the bottom, then the processing overlay
/// while the recording uploads.
class MeetingRecordingView extends StatefulWidget {
  const MeetingRecordingView({
    super.key,
    required this.recorder,
    required this.onExit,
    this.showEndCard = true,
    this.onOpenSystemAudioSettings,
    this.youName,
  });
  final MeetingRecorder recorder;

  /// Opens System Settings at System Audio Recording.
  final VoidCallback? onOpenSystemAudioSettings;

  /// The signed-in person's name, shown as "Name (You)".
  final String? youName;

  /// Show the end reminder here (when there is no floating card for it).
  final bool showEndCard;

  /// Back to the list (the upload, if any, carries on).
  final VoidCallback onExit;

  @override
  State<MeetingRecordingView> createState() => _MeetingRecordingViewState();
}

class _MeetingRecordingViewState extends State<MeetingRecordingView> {
  late final _title = TextEditingController(text: widget.recorder.title);
  late final _notes = TextEditingController(
    text: widget.recorder.personalNotes,
  );
  bool _showTranscript = true;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _back() {
    final r = widget.recorder;
    // Leaving a live recording ends it.
    if (r.phase == MeetingRecPhase.recording ||
        r.phase == MeetingRecPhase.paused) {
      unawaited(r.stop());
      return;
    }
    if (r.phase == MeetingRecPhase.failed) r.acknowledge();
    widget.onExit();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final r = widget.recorder;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final busy =
            r.phase == MeetingRecPhase.saving ||
            r.phase == MeetingRecPhase.uploading;
        final failed = r.phase == MeetingRecPhase.failed;
        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(onBack: _back),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final side = math.max(
                        28.0,
                        (box.maxWidth - AudarTokens.contentMaxWidth) / 2,
                      );
                      return ListView(
                        padding: EdgeInsets.fromLTRB(side, 8, side, 260),
                        children: [
                          TextField(
                            key: const Key('meeting-title'),
                            controller: _title,
                            onChanged: (v) => r.title = v,
                            maxLength: 200,
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: c.ink,
                              letterSpacing: -0.4,
                            ),
                            decoration: InputDecoration(
                              hintText: l.mnNewNote,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              counterText: '',
                              contentPadding: EdgeInsets.zero,
                              hintStyle: TextStyle(color: c.muted2),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('meeting-notes'),
                            controller: _notes,
                            onChanged: (v) => r.personalNotes = v,
                            maxLines: null,
                            minLines: 8,
                            maxLength: 20000,
                            style: TextStyle(
                              fontSize: AudarTokens.fsLg,
                              height: 1.6,
                              color: c.ink2,
                            ),
                            decoration: InputDecoration(
                              hintText: l.mnNotesPlaceholder,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              counterText: '',
                              contentPadding: EdgeInsets.zero,
                              hintStyle: TextStyle(color: c.muted2),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
            if (!busy && !failed)
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (r.autoEndRemaining case final left?
                        when widget.showEndCard) ...[
                      _AutoEndCard(
                        seconds: (left.inMilliseconds / 1000).ceil(),
                        onStop: () => unawaited(r.stop()),
                        onKeep: r.keepRecording,
                        onSnooze: r.snoozeEndReminders,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_showTranscript && r.live != null) ...[
                      _TranscriptPanel(
                        live: r.live!,
                        recorder: r,
                        onOpenSystemAudioSettings:
                            widget.onOpenSystemAudioSettings,
                        youName: widget.youName,
                        onClose: () => setState(() => _showTranscript = false),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _Toolbar(
                      recorder: r,
                      transcriptOpen: _showTranscript,
                      onToggleTranscript: () =>
                          setState(() => _showTranscript = !_showTranscript),
                    ),
                  ],
                ),
              ),
            if (busy) _ProcessingOverlay(recorder: r, onBack: widget.onExit),
            if (failed)
              _FailureOverlay(
                recorder: r,
                onBack: () {
                  r.acknowledge();
                  widget.onExit();
                },
              ),
          ],
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Row(
      children: [
        IconButton(
          key: const Key('meeting-back'),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
          onPressed: onBack,
        ),
      ],
    ),
  );
}

/// Five-bar level meter + caption, then the timer / pause / end pill.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.recorder,
    required this.transcriptOpen,
    required this.onToggleTranscript,
  });
  final MeetingRecorder recorder;
  final bool transcriptOpen;
  final VoidCallback onToggleTranscript;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final r = recorder;
    final paused = r.phase == MeetingRecPhase.paused;
    final starting = r.phase == MeetingRecPhase.starting;
    final streaming = r.live?.value.partial.isNotEmpty ?? false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: paused ? 0 : 1,
          child: Column(
            children: [
              _LevelBars(level: r.level, color: c.ink),
              if (!transcriptOpen) ...[
                const SizedBox(height: 4),
                Text(
                  streaming ? l.mnTranscribing : l.mnListening,
                  style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: c.bg,
                border: Border.all(color: c.hairlineStrong),
                borderRadius: BorderRadius.circular(999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F000000),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: paused ? c.muted2 : c.rec,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatRecordingTime(r.elapsed),
                    key: const Key('meeting-timer'),
                    style: TextStyle(
                      fontSize: AudarTokens.fsMd,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton.icon(
                    key: const Key('meeting-pause'),
                    onPressed: starting ? null : (paused ? r.resume : r.pause),
                    icon: Icon(
                      paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 18,
                    ),
                    label: Text(paused ? l.mnResume : l.mnPause),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    key: const Key('meeting-end'),
                    onPressed: starting ? null : () => unawaited(r.stop()),
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    icon: Icon(Icons.stop_rounded, size: 18, color: c.rec),
                    label: Text(l.mnEnd),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Tooltip(
              message: l.mnTranscript,
              child: Material(
                color: transcriptOpen ? c.ink : c.bg,
                shape: CircleBorder(side: BorderSide(color: c.hairlineStrong)),
                child: InkWell(
                  key: const Key('meeting-transcript-toggle'),
                  customBorder: const CircleBorder(),
                  onTap: onToggleTranscript,
                  child: SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(
                      Icons.subject_rounded,
                      size: 18,
                      color: transcriptOpen ? c.bg : c.ink2,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LevelBars extends StatelessWidget {
  const _LevelBars({required this.level, required this.color});
  final double level;
  final Color color;

  static const _envelope = [0.75, 0.9, 1.0, 0.9, 0.75];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 16,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (final (i, e) in _envelope.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            width: 2,
            height: 2 + level.clamp(0.0, 1.0) * 12 * e,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Live transcript popup: finished sentences plus the one being spoken.
class _TranscriptPanel extends StatefulWidget {
  const _TranscriptPanel({
    required this.live,
    required this.recorder,
    required this.onClose,
    this.onOpenSystemAudioSettings,
    this.youName,
  });
  final MeetingTranscriber live;
  final MeetingRecorder recorder;
  final VoidCallback onClose;
  final VoidCallback? onOpenSystemAudioSettings;
  final String? youName;

  @override
  State<_TranscriptPanel> createState() => _TranscriptPanelState();
}

class _TranscriptPanelState extends State<_TranscriptPanel> {
  final _scroll = ScrollController();
  bool _follow = true;
  late final DateTime _startedAt = DateTime.now().subtract(
    widget.recorder.elapsed,
  );

  @override
  void initState() {
    super.initState();
    widget.live.addListener(_onChange);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final atEnd =
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 24;
      if (atEnd != _follow) setState(() => _follow = atEnd);
    });
  }

  @override
  void didUpdateWidget(_TranscriptPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.live, widget.live)) {
      old.live.removeListener(_onChange);
      widget.live.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.live.removeListener(_onChange);
    _scroll.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!_follow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _backToLive() {
    setState(() => _follow = true);
    if (_scroll.hasClients) {
      unawaited(
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final size = MediaQuery.sizeOf(context);
    return Container(
      width: math.min(size.width - 120, 900),
      height: math.min(size.height * 0.62, 620),
      decoration: BoxDecoration(
        color: c.bg,
        border: Border.all(color: c.hairlineStrong),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ValueListenableBuilder<LiveTranscript>(
        valueListenable: widget.live,
        builder: (context, t, _) {
          final r = widget.recorder;
          final onDevice = r.isOnDevice;
          final notices = <(String, Color, Key, Widget?)>[
            if (r.usesCloudFallback)
              (
                l.mnCloudFallback,
                c.warn,
                const Key('cloud-fallback-notice'),
                null,
              ),
            if (t.status == LiveStatus.reconnecting)
              (
                onDevice ? l.edgeErrServer : l.mnLiveNetwork,
                c.warn,
                const Key('live-notice'),
                null,
              ),
            if (t.status == LiveStatus.unavailable)
              (
                switch (t.errorCode) {
                  ErrorCode.quotaExceeded => l.mnLiveCredits,
                  ErrorCode.authInvalidCredentials ||
                  ErrorCode.authExpired => l.mnLiveAuth,
                  _ => l.mnLiveGeneric,
                },
                c.danger,
                const Key('live-notice'),
                null,
              ),
            if (r.systemAudioState == SystemAudioState.notAllowed)
              (
                l.mnSystemAudioNotAllowed,
                c.warn,
                const Key('system-audio-notice'),
                widget.onOpenSystemAudioSettings == null
                    ? null
                    : CompactButton(
                        key: const Key('system-audio-settings'),
                        label: l.mnOpenSettings,
                        onPressed: widget.onOpenSystemAudioSettings!,
                      ),
              ),
            if (r.systemAudioState == SystemAudioState.failed)
              (
                l.mnSystemAudioFailed,
                c.warn,
                const Key('system-audio-notice'),
                null,
              ),
            if (r.systemAudioState == SystemAudioState.unsupported)
              (
                l.mnSystemAudioUnsupported,
                c.muted,
                const Key('system-audio-notice'),
                null,
              ),
            if (onDevice && t.labels == SpeakerLabels.loading)
              (
                l.mnSpeakersLoading,
                c.muted,
                const Key('speakers-notice'),
                null,
              ),
            if (onDevice && t.labels == SpeakerLabels.youAndOthers)
              (
                t.speakerModelFailed
                    ? l.mnSpeakersFallback
                    : l.mnSpeakersNotInstalled,
                c.muted,
                const Key('speakers-notice'),
                null,
              ),
          ];
          final lines = [
            for (final s in t.segments)
              TranscriptLine(
                speaker: s.speaker ?? '',
                text: s.text,
                startMs: s.startMs,
                endMs: s.endMs,
                track: s.track,
              ),
            if (t.partial.isNotEmpty)
              TranscriptLine(
                speaker: t.partialSpeaker ?? '',
                text: t.partial,
                startMs: t.partialStartMs ?? 0,
                partial: true,
              ),
          ];
          final order = [for (final x in lines) x.speaker];
          final styles = speakerStyles(
            context,
            labelsInOrder: order.where((x) => x.isNotEmpty).toList(),
            names: const {},
            defaults: defaultSpeakerNames(
              order.where((x) => x.isNotEmpty),
              t.sides,
            ),
            youName: widget.youName,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 8, 2),
                child: Row(
                  children: [
                    Text(
                      l.mnTranscript,
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    if (onDevice) ...[
                      const SizedBox(width: 8),
                      Container(
                        key: const Key('on-device-chip'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.panel,
                          border: Border.all(color: c.hairline),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          l.mnOnThisMac,
                          style: TextStyle(
                            fontSize: AudarTokens.fsXs,
                            color: c.muted,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      iconSize: 16,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              for (final (text, color, key, action) in notices)
                Container(
                  key: key,
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          text,
                          style: TextStyle(
                            fontSize: AudarTokens.fsSm,
                            color: color,
                            height: 1.4,
                          ),
                        ),
                      ),
                      if (action != null) ...[const SizedBox(width: 8), action],
                    ],
                  ),
                ),
              Expanded(
                child: Stack(
                  children: [
                    TranscriptView(
                      lines: lines,
                      styles: styles,
                      startedAt: _startedAt,
                      durationLabel:
                          '${l.mnLive.toUpperCase()} ${formatRecordingTime(r.elapsed)}',
                      live: true,
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      empty: Text(
                        l.mnTranscriptEmpty,
                        style: TextStyle(
                          fontSize: AudarTokens.fsMd,
                          color: c.muted2,
                        ),
                      ),
                    ),
                    if (!_follow && lines.isNotEmpty)
                      Positioned(
                        bottom: 10,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: ActionChip(
                            label: Text(l.mnBackToLive),
                            avatar: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 14,
                            ),
                            onPressed: _backToLive,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// No speech for a while: count down, then stop.
class _AutoEndCard extends StatelessWidget {
  const _AutoEndCard({
    required this.seconds,
    required this.onStop,
    required this.onKeep,
    required this.onSnooze,
  });
  final int seconds;
  final VoidCallback onStop;
  final VoidCallback onKeep;
  final ValueChanged<int> onSnooze;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      key: const Key('meeting-auto-end'),
      width: 420,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.bg,
        border: Border.all(color: c.hairlineStrong),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l.mnHardStopTitle,
                  style: TextStyle(
                    fontSize: AudarTokens.fsLg,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
              Text(
                l.mnAutoStopIn(seconds),
                style: TextStyle(
                  fontSize: AudarTokens.fsSm,
                  color: c.rec,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l.mnHardStopSubtitle,
            style: TextStyle(fontSize: AudarTokens.fsBase, color: c.muted),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onStop, child: Text(l.mnStopNow)),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('meeting-keep-recording'),
                onPressed: onKeep,
                child: Text(l.mnKeepRecording),
              ),
              PopupMenuButton<int>(
                key: const Key('meeting-snooze'),
                tooltip: l.mnSnoozeTitle,
                icon: const Icon(Icons.expand_more_rounded, size: 18),
                onSelected: onSnooze,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    height: 32,
                    enabled: false,
                    child: Text(l.mnSnoozeTitle),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    height: 32,
                    value: 15,
                    child: Text(l.mnSnoozeMinutes(15)),
                  ),
                  PopupMenuItem(
                    height: 32,
                    value: 30,
                    child: Text(l.mnSnoozeMinutes(30)),
                  ),
                  PopupMenuItem(
                    height: 32,
                    value: 60,
                    child: Text(l.mnSnoozeHour),
                  ),
                  PopupMenuItem(
                    height: 32,
                    value: 24 * 60,
                    child: Text(l.mnSnoozeDay),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProcessingOverlay extends StatelessWidget {
  const _ProcessingOverlay({required this.recorder, required this.onBack});
  final MeetingRecorder recorder;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final uploading = recorder.phase == MeetingRecPhase.uploading;
    return Positioned.fill(
      child: ColoredBox(
        color: c.bg.withValues(alpha: 0.95),
        child: Stack(
          children: [
            Positioned(top: 14, left: 16, child: _TopBar(onBack: onBack)),
            Center(
              child: Column(
                key: const Key('meeting-processing'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    l.mnFinishing,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 280,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: uploading && recorder.uploadProgress > 0
                          ? recorder.uploadProgress
                          : null,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    recorder.isOnDevice
                        ? l.mnFinishingOnDevice
                        : l.mnFinishingSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: AudarTokens.fsMd,
                      color: c.muted,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailureOverlay extends StatelessWidget {
  const _FailureOverlay({required this.recorder, required this.onBack});
  final MeetingRecorder recorder;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final draft = recorder.draftId == null
        ? null
        : recorder.drafts.byId(recorder.draftId!);
    return Positioned.fill(
      child: ColoredBox(
        color: c.bg.withValues(alpha: 0.95),
        child: Center(
          child: Container(
            key: const Key('meeting-failed'),
            width: 400,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: c.bg,
              border: Border.all(color: c.hairlineStrong),
              borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline_rounded, color: c.danger),
                const SizedBox(height: 10),
                Text(
                  meetingFailureText(l, recorder.failure),
                  style: TextStyle(
                    fontSize: AudarTokens.fsMd,
                    color: c.ink,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: onBack, child: Text(l.mnBackToList)),
                    if (draft != null &&
                        recorder.failure != MeetingFailure.tooLarge) ...[
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const Key('meeting-retry'),
                        onPressed: () {
                          final id = draft.id;
                          recorder.acknowledge();
                          unawaited(recorder.retry(id));
                        },
                        child: Text(l.mnRetry),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
