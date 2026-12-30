import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/live_translate/live_translate_session.dart';
import '../../services/live_translate/lt_models.dart';
import '../theme/tokens.dart';

/// One sentence: the original as the small gray
/// top line, the translation as the large bottom line. Without a
/// translation the original takes the large line; while one is on its way
/// (or the sentence is still being spoken) the bottom line is a blinking
/// " ••".
class LtBilingualBlock extends StatelessWidget {
  const LtBilingualBlock({
    super.key,
    required this.original,
    this.translation,
    this.pending = false,
    this.streaming = false,
    required this.showOriginal,
    required this.showTranslation,
    required this.fontSize,
  });

  final String original;
  final String? translation;

  /// A translation is expected but has not arrived.
  final bool pending;

  /// Still being spoken: the caret follows the text.
  final bool streaming;
  final bool showOriginal;
  final bool showTranslation;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final hasTranslation =
        showTranslation && (translation?.isNotEmpty ?? false);
    final awaiting = showTranslation && pending && !hasTranslation;
    final String? top;
    final String primary;
    if (hasTranslation) {
      top = showOriginal ? original : null;
      primary = translation!;
    } else if (awaiting) {
      top = showOriginal ? original : null;
      primary = '';
    } else {
      top = null;
      primary = original;
    }
    final primaryStyle = TextStyle(
      fontSize: fontSize,
      color: c.ink,
      height: 1.55,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (top != null && top.isNotEmpty) ...[
          Text(
            top,
            style: TextStyle(
              fontSize: fontSize * ltOriginalRatio,
              color: c.muted2,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (primary.isNotEmpty || awaiting || streaming)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: primary),
                if (awaiting || streaming)
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: LtCaret(),
                  ),
              ],
            ),
            style: primaryStyle,
          ),
      ],
    );
  }
}

/// Blinking " ••" streaming suffix.
class LtCaret extends StatefulWidget {
  const LtCaret({super.key});

  @override
  State<LtCaret> createState() => _LtCaretState();
}

class _LtCaretState extends State<LtCaret> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _c,
    child: Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        '••',
        style: TextStyle(color: AudarColors.of(context).muted2),
      ),
    ),
  );
}

class LtPulseDot extends StatefulWidget {
  const LtPulseDot({super.key, required this.color, this.animate = true});
  final Color color;
  final bool animate;

  @override
  State<LtPulseDot> createState() => _LtPulseDotState();
}

class _LtPulseDotState extends State<LtPulseDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(LtPulseDot old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.animate) _c.value = 0;
    if (!widget.animate) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 1.0, end: 0.35).animate(_c),
    child: Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    ),
  );
}

/// Pill dropdown of translation targets (Off first).
class LtLanguageChip extends StatelessWidget {
  const LtLanguageChip({
    super.key,
    required this.value,
    required this.onChanged,
    this.prefix = '',
  });
  final String value;
  final ValueChanged<String> onChanged;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final items = [('', l.ltLanguageOff), ...ltTargetLanguages];
    // A value from an older preference may not be in the list.
    final current = items.any((e) => e.$1 == value)
        ? value
        : items
                  .where((e) => e.$1.split('-').first == value.split('-').first)
                  .firstOrNull
                  ?.$1 ??
              '';
    return PopupMenuButton<String>(
      tooltip: '',
      initialValue: current,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final (code, name) in items)
          PopupMenuItem(
            value: code,
            height: 32,
            child: Text(
              name,
              style: const TextStyle(fontSize: AudarTokens.fsBase),
            ),
          ),
      ],
      // Drawn like AudarDropdown so every select on the page matches.
      child: Container(
        height: AudarTokens.control - 2,
        padding: const EdgeInsets.only(left: 11, right: 7),
        decoration: BoxDecoration(
          color: c.bg,
          border: Border.all(color: c.hairlineStrong),
          borderRadius: BorderRadius.circular(AudarTokens.radiusChip + 1),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: c.shadow.a * 0.4),
              blurRadius: 1,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$prefix${current.isEmpty ? l.ltLanguageOff : ltLanguageName(current)}',
              style: TextStyle(
                fontSize: AudarTokens.fsBase,
                color: c.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.unfold_more_rounded, size: 15, color: c.muted),
          ],
        ),
      ),
    );
  }
}

/// Five-bar level meter over "Listening…" / "Translating…".
class LtListeningIndicator extends StatelessWidget {
  const LtListeningIndicator({
    super.key,
    required this.level,
    required this.translating,
  });
  final double level;
  final bool translating;

  static const _envelope = [0.75, 0.9, 1.0, 0.9, 0.75];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 14,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, e) in _envelope.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 60),
                  width: 2,
                  height: 2 + level.clamp(0.0, 1.0) * 12 * e,
                  decoration: BoxDecoration(
                    color: c.muted2,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 9),
        Text(
          translating ? l.ltTranslating : l.ltListening,
          key: const Key('lt-indicator'),
          style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted2),
        ),
      ],
    );
  }
}

/// 38 px round toolbar button.
class LtRoundButton extends StatelessWidget {
  const LtRoundButton({
    super.key,
    required this.tooltip,
    this.icon,
    this.label,
    required this.onTap,
    this.active = false,
  });
  final String tooltip;
  final IconData? icon;
  final String? label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.panel2 : c.bg,
        shape: CircleBorder(side: BorderSide(color: c.hairlineStrong)),
        elevation: 0,
        shadowColor: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Center(
              child: label != null
                  ? Text(
                      label!,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    )
                  : Icon(icon, size: 17, color: c.ink2),
            ),
          ),
        ),
      ),
    );
  }
}

String ltFontSizeLabel(AppLocalizations l, LtFontSize s) => switch (s) {
  LtFontSize.xsmall => l.ltFontXsmall,
  LtFontSize.small => l.ltFontSmall,
  LtFontSize.standard => l.ltFontStandard,
  LtFontSize.large => l.ltFontLarge,
  LtFontSize.xlarge => l.ltFontXlarge,
};

/// "Aa": five font steps.
class LtFontSizeButton extends StatelessWidget {
  const LtFontSizeButton({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final LtFontSize value;
  final ValueChanged<LtFontSize> onChanged;

  static const _preview = {
    LtFontSize.xsmall: 11.0,
    LtFontSize.small: 13.0,
    LtFontSize.standard: 16.0,
    LtFontSize.large: 20.0,
    LtFontSize.xlarge: 25.0,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return PopupMenuButton<LtFontSize>(
      key: const Key('lt-font-size'),
      tooltip: l.ltFontSize,
      position: PopupMenuPosition.over,
      offset: const Offset(0, -80),
      onSelected: onChanged,
      itemBuilder: (context) => [
        PopupMenuItem(
          height: 32,
          enabled: false,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in LtFontSize.values)
                InkWell(
                  key: Key('lt-font-${s.name}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    Navigator.pop(context);
                    onChanged(s);
                  },
                  child: Container(
                    width: 64,
                    height: 54,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: s == value ? c.panel2 : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 26,
                          child: Center(
                            child: Text(
                              'Aa',
                              style: TextStyle(
                                fontSize: _preview[s],
                                fontWeight: FontWeight.w600,
                                color: s == value ? c.ink : c.muted,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          ltFontSizeLabel(l, s),
                          style: TextStyle(fontSize: 10, color: c.muted2),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      child: IgnorePointer(
        child: LtRoundButton(tooltip: l.ltFontSize, label: 'Aa', onTap: () {}),
      ),
    );
  }
}

/// Display options: show original / translation.
class LtDisplayButton extends StatelessWidget {
  const LtDisplayButton({super.key, required this.session});
  final LiveTranslateSession session;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopupMenuButton<int>(
      key: const Key('lt-display'),
      tooltip: l.ltSettings,
      position: PopupMenuPosition.over,
      offset: const Offset(0, -110),
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          height: 32,
          key: const Key('lt-show-original'),
          value: 0,
          checked: session.showOriginal,
          child: Text(l.ltShowOriginal),
        ),
        CheckedPopupMenuItem(
          height: 32,
          key: const Key('lt-show-translation'),
          value: 1,
          checked: session.showTranslation,
          child: Text(l.ltShowTranslation),
        ),
      ],
      onSelected: (v) => v == 0
          ? session.setDisplay(original: !session.showOriginal)
          : session.setDisplay(translation: !session.showTranslation),
      child: IgnorePointer(
        child: LtRoundButton(
          tooltip: l.ltSettings,
          icon: Icons.tune_rounded,
          onTap: () {},
        ),
      ),
    );
  }
}

/// The idle end countdown when it cannot float over other apps.
class LtIdleCard extends StatelessWidget {
  const LtIdleCard({
    super.key,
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
      key: const Key('lt-idle-card'),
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
                  l.ltHardStopTitle,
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
            l.ltHardStopSubtitle,
            style: TextStyle(fontSize: AudarTokens.fsBase, color: c.muted),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onStop, child: Text(l.mnStopNow)),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('lt-keep-translating'),
                onPressed: onKeep,
                child: Text(l.ltKeepTranslating),
              ),
              PopupMenuButton<int>(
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
