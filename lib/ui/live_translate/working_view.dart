import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/error_code.dart';
import '../../l10n/app_localizations.dart';
import '../../services/live_translate/live_translate_session.dart';
import '../../services/live_translate/live_translator.dart';
import '../../services/live_translate/lt_models.dart';
import '../meetings/meeting_format.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';
import 'lt_dialogs.dart';
import 'lt_widgets.dart';

/// The running session: header with
/// the language chip, the bilingual transcript, and the floating toolbar
/// (timer, pause, end, font size, display options, subtitles).
class LtWorkingView extends StatefulWidget {
  const LtWorkingView({
    super.key,
    required this.session,
    required this.fontSize,
    required this.onFontSize,
    required this.onTargetChanged,
    required this.subtitlesSupported,
    required this.showEndCard,
    this.endPending = false,
    this.onEndPendingHandled,
  });

  final LiveTranslateSession session;
  final LtFontSize fontSize;
  final ValueChanged<LtFontSize> onFontSize;

  /// The language chip changed (persisted as the next default).
  final ValueChanged<String> onTargetChanged;
  final bool subtitlesSupported;

  /// Show the idle countdown here (no floating card on this platform).
  final bool showEndCard;

  /// End was clicked on the floating subtitles: open the End dialog.
  final bool endPending;
  final VoidCallback? onEndPendingHandled;

  @override
  State<LtWorkingView> createState() => _LtWorkingViewState();
}

class _LtWorkingViewState extends State<LtWorkingView> {
  // The transcript is a reversed list: offset 0 is the live edge, so new text
  // stays in view without chasing maxScrollExtent.
  final _scroll = ScrollController();
  bool _atBottom = true;

  /// While scrolled back, how many blocks (rows, then the partial) are shown.
  /// New blocks would land at index 0 and push the text being read up, so
  /// they wait until the reader is back at the live edge.
  int? _frozen;
  bool _dialogOpen = false;

  LiveTranslateSession get _s => widget.session;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      final bottom =
          _scroll.position.pixels <= _scroll.position.minScrollExtent + 24;
      if (bottom != _atBottom) setState(() => _follow(bottom));
    });
    if (widget.endPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _consumeEndPending());
    }
  }

  @override
  void didUpdateWidget(LtWorkingView old) {
    super.didUpdateWidget(old);
    if (widget.endPending && !old.endPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _consumeEndPending());
    }
  }

  void _follow(bool bottom) {
    _atBottom = bottom;
    final v = _s.live?.value;
    _frozen = bottom || v == null
        ? null
        : v.rows.length + (v.partial.trim().isEmpty ? 0 : 1);
  }

  void _consumeEndPending() {
    if (!mounted) return;
    widget.onEndPendingHandled?.call();
    unawaited(_onEnd());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _onEnd() async {
    if (_dialogOpen || _s.phase == LtPhase.ending || !_s.isActive) return;
    _dialogOpen = true;
    try {
      if (!_s.hasContent) {
        if (await showLtConfirm(
          context,
          message: AppLocalizations.of(context).ltEmptyEndMessage,
        )) {
          await _s.end();
        }
        return;
      }
      final choice = await showLtEndDialog(
        context,
        targetLanguage: _s.targetLanguage,
      );
      if (choice != null) {
        await _s.end(notes: choice.notes, notesLanguage: choice.notesLanguage);
      }
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _onBack() async {
    if (_dialogOpen || _s.phase == LtPhase.ending) return;
    _dialogOpen = true;
    try {
      final l = AppLocalizations.of(context);
      final ok = await showLtConfirm(
        context,
        message: _s.hasContent ? l.ltEndSavedHint : l.ltEmptyEndMessage,
      );
      if (ok) await _s.end();
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_s, ?_s.live]),
      builder: (context, _) {
        final v = _s.live?.value ?? const LiveTranslation();
        final ending = _s.phase == LtPhase.ending;
        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  session: _s,
                  value: v,
                  onBack: _onBack,
                  onTarget: (lang) {
                    _s.setTargetLanguage(lang);
                    widget.onTargetChanged(lang);
                  },
                ),
                if (v.status == LiveStatus.reconnecting ||
                    v.status == LiveStatus.unavailable)
                  _StatusBanner(value: v),
                Expanded(child: _transcript(context, v)),
              ],
            ),
            if (!_atBottom && !v.isEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 158,
                child: Center(
                  child: FilledButton.icon(
                    key: const Key('lt-back-to-live'),
                    onPressed: () {
                      setState(() => _follow(true));
                      _scroll.jumpTo(_scroll.position.minScrollExtent);
                    },
                    icon: const Icon(Icons.arrow_downward_rounded, size: 14),
                    label: Text(AppLocalizations.of(context).ltBackToLive),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_s.autoEndRemaining case final left?
                      when widget.showEndCard) ...[
                    LtIdleCard(
                      seconds: (left.inMilliseconds / 1000).ceil(),
                      onStop: () => unawaited(_s.end()),
                      onKeep: _s.keepTranslating,
                      onSnooze: _s.snoozeReminders,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_s.phase == LtPhase.live)
                    LtListeningIndicator(
                      level: _s.level,
                      translating: v.translating || v.partial.isNotEmpty,
                    ),
                  const SizedBox(height: 12),
                  _Toolbar(
                    session: _s,
                    fontSize: widget.fontSize,
                    onFontSize: widget.onFontSize,
                    onEnd: _onEnd,
                    subtitlesSupported: widget.subtitlesSupported,
                  ),
                ],
              ),
            ),
            if (ending)
              Positioned.fill(
                child: ColoredBox(
                  color: c.bg.withValues(alpha: 0.6),
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _transcript(BuildContext context, LiveTranslation v) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final size = widget.fontSize.px;
    if (v.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 0),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                _s.speechHeard ? l.ltRecognizingHint : l.ltEmptyHint,
                key: const Key('lt-empty-hint'),
                style: TextStyle(fontSize: 15, color: c.muted2, height: 1.6),
              ),
            ),
          ),
        ),
      );
    }
    final translating = v.targetLanguage.isNotEmpty && _s.showTranslation;
    final rows = v.rows;
    final partial = v.partial.trim().isEmpty ? 0 : 1;
    final count = switch (_frozen) {
      final f? when f < rows.length + partial => f,
      _ => rows.length + partial,
    };
    // Newest first; keys keep each row's element (and any selection in it)
    // when a new row shifts every index.
    Map<int, int>? byId;
    return SelectionArea(
      child: ListView.builder(
        key: const Key('lt-transcript'),
        controller: _scroll,
        reverse: true,
        padding: const EdgeInsets.fromLTRB(26, 20, 26, 240),
        itemCount: count,
        findChildIndexCallback: (key) {
          if (key == _partialKey) {
            return partial == 1 && count > rows.length ? 0 : null;
          }
          if (key is! ValueKey<int>) return null;
          byId ??= {for (var j = 0; j < rows.length; j++) rows[j].id: j};
          final j = byId![key.value];
          return j == null || j >= count ? null : count - 1 - j;
        },
        itemBuilder: (context, i) {
          final j = count - 1 - i;
          final Key key;
          final Widget block;
          if (j < rows.length) {
            final r = rows[j];
            key = ValueKey<int>(r.id);
            block = LtBilingualBlock(
              original: r.text,
              translation: r.translation,
              pending: r.pending && _s.showTranslation,
              showOriginal: _s.showOriginal,
              showTranslation: _s.showTranslation,
              fontSize: size,
            );
          } else {
            key = _partialKey;
            block = LtBilingualBlock(
              original: v.partial,
              pending: translating,
              streaming: true,
              showOriginal: _s.showOriginal,
              showTranslation: _s.showTranslation,
              fontSize: size,
            );
          }
          return Center(
            key: key,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: SizedBox(width: double.infinity, child: block),
              ),
            ),
          );
        },
      ),
    );
  }
}

const _partialKey = ValueKey<String>('lt-partial');

class _Header extends StatelessWidget {
  const _Header({
    required this.session,
    required this.value,
    required this.onBack,
    required this.onTarget,
  });
  final LiveTranslateSession session;
  final LiveTranslation value;
  final VoidCallback onBack;
  final ValueChanged<String> onTarget;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final live = value.status == LiveStatus.live && !session.isPaused;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 24, 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('lt-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            onPressed: onBack,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              l.navLiveTranslation,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AudarTokens.fsXl,
                fontWeight: FontWeight.w600,
                color: c.ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: live ? c.okBg : c.panel2,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LtPulseDot(color: live ? c.ok : c.muted2, animate: live),
                const SizedBox(width: 6),
                Text(
                  session.isPaused ? l.mnPause : l.ltLive,
                  style: TextStyle(
                    fontSize: AudarTokens.fsSm,
                    fontWeight: FontWeight.w600,
                    color: live ? c.ok : c.muted,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          LtLanguageChip(
            key: const Key('lt-language-chip'),
            value: value.targetLanguage,
            prefix: '${l.ltAuto} → ',
            onChanged: onTarget,
          ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.value});
  final LiveTranslation value;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = switch (value) {
      LiveTranslation(status: LiveStatus.reconnecting) => l.ltReconnecting,
      LiveTranslation(errorCode: ErrorCode.quotaExceeded) =>
        l.ltUnavailableQuota,
      _ => l.ltUnavailableAuth,
    };
    final reconnecting = value.status == LiveStatus.reconnecting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      child: AudarNotice(
        key: const Key('lt-status-banner'),
        tone: reconnecting ? NoticeTone.warning : NoticeTone.danger,
        icon: reconnecting ? Icons.wifi_tethering_error_rounded : null,
        message: text,
      ),
    );
  }
}

/// Timer / pause / end pill, then the Aa, display-options and subtitle buttons.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.session,
    required this.fontSize,
    required this.onFontSize,
    required this.onEnd,
    required this.subtitlesSupported,
  });
  final LiveTranslateSession session;
  final LtFontSize fontSize;
  final ValueChanged<LtFontSize> onFontSize;
  final VoidCallback onEnd;
  final bool subtitlesSupported;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final s = session;
    final paused = s.isPaused;
    final shadow = const [
      BoxShadow(color: Color(0x1F141828), blurRadius: 24, offset: Offset(0, 6)),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: c.bg,
            border: Border.all(color: c.hairlineStrong),
            borderRadius: BorderRadius.circular(999),
            boxShadow: shadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatRecordingTime(s.elapsed),
                key: const Key('lt-timer'),
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  color: c.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const Key('lt-pause'),
                onPressed: s.phase == LtPhase.ending ? null : s.togglePause,
                icon: Icon(
                  paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  size: 16,
                ),
                label: Text(paused ? l.mnResume : l.mnPause),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('lt-end'),
                onPressed: s.phase == LtPhase.ending ? null : onEnd,
                style: OutlinedButton.styleFrom(foregroundColor: c.rec),
                icon: Icon(Icons.stop_rounded, size: 16, color: c.rec),
                label: Text(l.mnEnd),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        LtFontSizeButton(value: fontSize, onChanged: onFontSize),
        const SizedBox(width: 10),
        LtDisplayButton(session: s),
        if (subtitlesSupported) ...[
          const SizedBox(width: 10),
          LtRoundButton(
            key: const Key('lt-subtitles'),
            tooltip: l.ltFloatingWindow,
            icon: Icons.subtitles_outlined,
            onTap: () => s.setSubtitleMode(true),
          ),
        ],
      ],
    );
  }
}
