import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../services/live_translate/lt_models.dart';
import '../meetings/meeting_format.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';
import 'lt_widgets.dart';

/// "Microphone → English".
String ltCaptureLabel(AppLocalizations l, String target) => target.isEmpty
    ? l.ltMicrophone
    : '${l.ltMicrophone} → ${ltLanguageName(target)}';

/// The History block under the landing.
class LtHistoryList extends StatelessWidget {
  const LtHistoryList({super.key, required this.history, required this.onOpen});
  final LtHistoryStore history;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) {
        final records = history.records;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.ltHistory,
              style: TextStyle(
                fontSize: AudarTokens.fsLg,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 12),
            if (records.isEmpty)
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: c.hairline),
                  borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
                ),
                child: EmptyState(
                  icon: Icons.translate_rounded,
                  message: l.ltHistoryEmpty,
                  messageKey: const Key('lt-history-empty'),
                ),
              )
            else
              for (final r in records)
                InkWell(
                  key: Key('lt-history-${r.id}'),
                  borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
                  hoverColor: c.panelHover,
                  onTap: () => onOpen(r.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c.panel2,
                            borderRadius: BorderRadius.circular(
                              AudarTokens.radiusChip,
                            ),
                          ),
                          child: Icon(
                            Icons.translate_rounded,
                            size: 17,
                            color: c.ink2,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.preview,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AudarTokens.fsMd,
                                  fontWeight: FontWeight.w600,
                                  color: c.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${formatListTime(context, r.createdAt)} · ${formatRecordingTime(Duration(milliseconds: r.durationMs))} · ${ltCaptureLabel(l, r.targetLanguage)}',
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
                        if (r.meetingId != null) ...[
                          const SizedBox(width: 8),
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 16,
                            color: c.muted2,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}

/// A saved session: the bilingual transcript, copy, delete, and a link to
/// its AI notes when there are some.
class LtHistoryDetail extends StatelessWidget {
  const LtHistoryDetail({
    super.key,
    required this.history,
    required this.id,
    required this.fontSize,
    required this.uploading,
    required this.onBack,
    required this.onOpenNotes,
  });

  final LtHistoryStore history;
  final String id;
  final LtFontSize fontSize;

  /// Its recording is still on its way to Meeting Notes.
  final bool Function(String id) uploading;
  final VoidCallback onBack;
  final ValueChanged<String> onOpenNotes;

  Future<void> _delete(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    // Its recording became a meeting of its own (or is becoming one).
    final hasMeeting = history.byId(id)?.meetingId != null || uploading(id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.mnDeleteConfirmTitle),
        content: SizedBox(
          width: 360,
          child: Text(
            [
              l.ltDeleteConfirm,
              if (hasMeeting) l.ltDeleteKeepsMeeting,
            ].join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('lt-confirm-delete'),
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
    if (ok != true) return;
    onBack();
    await history.delete(id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) {
        final r = history.byId(id);
        if (r == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('lt-detail-back'),
                    tooltip: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    onPressed: onBack,
                  ),
                  const Spacer(),
                  if (r.meetingId case final m?)
                    TextButton.icon(
                      key: const Key('lt-open-notes'),
                      onPressed: () => onOpenNotes(m),
                      icon: const Icon(Icons.sticky_note_2_outlined, size: 16),
                      label: Text(l.ltOpenNotes),
                    )
                  else if (uploading(r.id))
                    Row(
                      children: [
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.6),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l.ltNotesUploading,
                          style: TextStyle(
                            fontSize: AudarTokens.fsSm,
                            color: c.muted,
                          ),
                        ),
                      ],
                    ),
                  IconButton(
                    key: const Key('lt-copy'),
                    tooltip: l.copy,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () {
                      unawaited(
                        Clipboard.setData(ClipboardData(text: r.toText())),
                      );
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(l.ltCopied)));
                    },
                  ),
                  IconButton(
                    key: const Key('lt-delete'),
                    tooltip: l.mnDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    onPressed: () => unawaited(_delete(context)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = math.max(28.0, (box.maxWidth - 820) / 2);
                  return SelectionArea(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(side, 8, side, 48),
                      children: [
                        Text(
                          formatNoteDate(context, r.createdAt),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: c.ink,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${formatRecordingTime(Duration(milliseconds: r.durationMs))} · ${ltCaptureLabel(l, r.targetLanguage)}',
                          style: TextStyle(
                            fontSize: AudarTokens.fsBase,
                            color: c.muted,
                          ),
                        ),
                        const SizedBox(height: 24),
                        for (final row in r.rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 52,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      formatRecordingTime(
                                        Duration(milliseconds: row.startMs),
                                      ),
                                      style: TextStyle(
                                        fontSize: AudarTokens.fsSm,
                                        color: c.muted2,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: LtBilingualBlock(
                                    original: row.text,
                                    translation: row.translation,
                                    showOriginal: true,
                                    showTranslation: true,
                                    fontSize: fontSize.px,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
