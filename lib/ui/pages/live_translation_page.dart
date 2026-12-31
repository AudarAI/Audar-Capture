import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth/audar_auth.dart';
import '../../services/live_translate/live_translate_session.dart';
import '../../services/live_translate/lt_models.dart';
import '../live_translate/history_view.dart';
import '../live_translate/lt_widgets.dart';
import '../live_translate/working_view.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Live Translation: the landing (mode,
/// source, target, Start, History), the running session, and a saved
/// session. Ending a session opens what was saved; an empty one returns to
/// the landing.
class LiveTranslationPage extends StatefulWidget {
  const LiveTranslationPage({
    super.key,
    required this.services,
    required this.onOpenMeeting,
  });
  final AppServices services;

  /// Opens a meeting (the AI notes of a session) in Meeting Notes.
  final ValueChanged<String> onOpenMeeting;

  @override
  State<LiveTranslationPage> createState() => _LiveTranslationPageState();
}

class _LiveTranslationPageState extends State<LiveTranslationPage> {
  String? _detailId;
  bool _subtitleMode = false;
  StreamSubscription<({String? recordId, bool notes})>? _ended;

  LiveTranslateSession get _session => widget.services.liveTranslate;
  AudarAuth get _auth => widget.services.audarAuth;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
    _ended = _session.ended.listen((e) {
      if (!mounted) return;
      if (e.recordId case final id?) {
        setState(() => _detailId = id);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).ltEmptySessionToast),
          ),
        );
      }
    });
  }

  void _onSession() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    unawaited(_ended?.cancel());
    super.dispose();
  }

  Future<void> _start() async {
    final s = widget.services;
    if (s.meetingRecorder.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).ltBlockedByMeeting),
        ),
      );
      return;
    }
    setState(() => _detailId = null);
    await _session.start(
      targetLanguage: s.settings.liveTranslateTarget,
      subtitles: _subtitleMode && s.subtitlePresenter.panel.supported,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final fontSize = LtFontSize.parse(s.settings.transcriptFontSize);
    if (_session.isActive) {
      return LtWorkingView(
        session: _session,
        fontSize: fontSize,
        onFontSize: (v) =>
            setState(() => s.settings.transcriptFontSize = v.name),
        onTargetChanged: (v) => s.settings.liveTranslateTarget = v,
        subtitlesSupported: s.subtitlePresenter.panel.supported,
        showEndCard: !s.meetingDetector.platform.hasNativePopups,
        endPending: s.subtitlePresenter.endPending,
        onEndPendingHandled: () => s.subtitlePresenter.endPending = false,
      );
    }
    if (_detailId case final id? when s.liveTranslateHistory.byId(id) != null) {
      return LtHistoryDetail(
        history: s.liveTranslateHistory,
        id: id,
        fontSize: fontSize,
        uploading: _session.notesUploading.contains,
        onBack: () => setState(() => _detailId = null),
        onOpenNotes: widget.onOpenMeeting,
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([_auth, s.settings]),
      builder: (context, _) => _landing(context),
    );
  }

  Widget _landing(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final s = widget.services;
    final signedIn = _auth.status == AudarAuthStatus.signedIn;
    final subtitles = s.subtitlePresenter.panel.supported;
    return AudarPage(
      title: l.navLiveTranslation,
      subtitle: Text(l.ltSubtitle),
      children: [
        if (!signedIn)
          Container(
            key: const Key('lt-signed-out'),
            margin: const EdgeInsets.only(bottom: 24),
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
                    l.ltSignInRequired,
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
        Row(
          children: [
            Expanded(
              child: _ModeCard(
                key: const Key('lt-mode-transcript'),
                selected: !_subtitleMode,
                icon: Icons.notes_rounded,
                title: l.ltTranscriptTitle,
                description: l.ltTranscriptDesc,
                onTap: () => setState(() => _subtitleMode = false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ModeCard(
                key: const Key('lt-mode-subtitle'),
                selected: _subtitleMode && subtitles,
                enabled: subtitles,
                icon: Icons.subtitles_outlined,
                title: l.ltSubtitleTitle,
                description: subtitles
                    ? l.ltSubtitleDesc
                    : l.ltSubtitleUnsupported,
                onTap: () => setState(() => _subtitleMode = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        SettingsCard(
          margin: const EdgeInsets.only(bottom: AudarTokens.s3),
          children: [
            SettingsRow(
              title: l.ltSourceLabel,
              control: AudarDropdown<String>(
                value: 'mic',
                onChanged: (_) {},
                items: [
                  DropdownMenuItem(value: 'mic', child: Text(l.ltMicrophone)),
                ],
              ),
            ),
            SettingsRow(
              title: l.ltTranslateTo,
              control: LtLanguageChip(
                key: const Key('lt-target'),
                value: s.settings.liveTranslateTarget,
                onChanged: (v) => s.settings.liveTranslateTarget = v,
              ),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            key: const Key('lt-start'),
            onPressed: signedIn ? () => unawaited(_start()) : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
            ),
            icon: const Icon(Icons.mic_none_rounded, size: 17),
            label: Text(l.ltStartSession),
          ),
        ),
        const SizedBox(height: AudarTokens.s8),
        LtHistoryList(
          history: s.liveTranslateHistory,
          onOpen: (id) => setState(() => _detailId = id),
        ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    this.enabled = true,
  });
  final bool selected;
  final bool enabled;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        // Filled like every card; the chosen mode gets an ink ring.
        color: c.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          side: BorderSide(
            color: selected ? c.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          hoverColor: c.panelHover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: selected ? c.accent : c.panel2,
                    borderRadius: BorderRadius.circular(
                      AudarTokens.radiusChip + 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: selected ? c.onAccent : c.ink2,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AudarTokens.fsMd,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        description,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AudarTokens.fsSm,
                          color: c.muted,
                        ),
                      ),
                    ],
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
