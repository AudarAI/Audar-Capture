import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/app_services.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.services});
  final AppServices services;

  /// Most recent captures listed on the page.
  static const recentLimit = 50;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final dictation = services.dictation;
    final binding = services.hotkeys
        .getFeatureBindings('dictation')
        .firstOrNull;
    final keyLabel = binding == null
        ? 'Fn'
        : services.hotkeys.displayLabel(
            binding,
            mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key),
          );
    return ValueListenableBuilder<DictationStatus>(
      valueListenable: dictation,
      builder: (context, status, _) => LayoutBuilder(
        builder: (context, box) {
          final side = contentSidePadding(box.maxWidth);
          final recent = dictation.history.take(recentLimit).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(
              side,
              AudarTokens.s2,
              side,
              AudarTokens.s10 + AudarTokens.s4,
            ),
            children: [
              const _Hero(),
              if (services.globalHotkeys case final g?)
                ValueListenableBuilder<bool>(
                  valueListenable: g.active,
                  builder: (context, active, _) => active
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: AudarTokens.s6),
                          child: AudarNotice(
                            tone: NoticeTone.warning,
                            icon: LucideIcons.keyboard,
                            message: l.homeHotkeyInactive,
                            messageKey: const Key('hotkey-inactive'),
                          ),
                        ),
                ),
              const SizedBox(height: AudarTokens.s6),
              _VoicePanel(
                controller: dictation,
                status: status,
                keyLabel: keyLabel,
              ),
              if (status.text != null &&
                  status.phase == DictationPhase.popup) ...[
                const SizedBox(height: 16),
                _ResultCard(text: status.text!),
              ],
              const SizedBox(height: AudarTokens.s10),
              Padding(
                padding: const EdgeInsets.only(bottom: AudarTokens.s2),
                child: Row(
                  children: [
                    Text(
                      l.history,
                      style: TextStyle(
                        fontFamily: AudarTokens.display,
                        fontSize: AudarTokens.fsLg + 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: c.ink,
                      ),
                    ),
                    if (recent.isNotEmpty) ...[
                      const SizedBox(width: AudarTokens.s2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: c.panel2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${dictation.history.length}',
                          style: TextStyle(
                            fontSize: AudarTokens.fsSm,
                            fontWeight: FontWeight.w600,
                            color: c.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: c.panel,
                  borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
                ),
                clipBehavior: Clip.antiAlias,
                child: recent.isEmpty
                    ? EmptyState(
                        icon: LucideIcons.audioLines,
                        message: l.historyEmpty,
                      )
                    : Column(
                        children: [
                          for (final (i, h) in recent.indexed)
                            _EntryRow(
                              text: h.text,
                              at: h.at,
                              last: i == recent.length - 1,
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

/// Headline and one-line subtitle.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final size = MediaQuery.sizeOf(context).width > 1100
        ? AudarTokens.fsDisplayLg
        : 30.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.homeHeadline,
          style: TextStyle(
            fontFamily: AudarTokens.display,
            fontSize: size,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.9,
            height: 1.1,
            color: c.ink,
          ),
        ),
        const SizedBox(height: AudarTokens.s2),
        Text(
          l.homeSubtitle,
          style: TextStyle(
            fontSize: AudarTokens.fsLg + 1,
            height: 1.5,
            letterSpacing: -0.1,
            color: c.muted,
          ),
        ),
      ],
    );
  }
}

/// The capture deck: a round microphone you hold, its label and hint, and
/// hands-free; the live capsule and transcript appear under it while
/// dictation is in progress.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({
    required this.controller,
    required this.status,
    required this.keyLabel,
  });
  final DictationController controller;
  final DictationStatus status;
  final String keyLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final active = status.phase != DictationPhase.idle;
    final live = status.phase == DictationPhase.recording;
    final showPartial = status.partial.isNotEmpty && live;
    const pill = StadiumBorder();
    const buttonText = TextStyle(
      fontSize: AudarTokens.fsBase,
      fontWeight: FontWeight.w600,
    );
    return AnimatedContainer(
      duration: AudarTokens.slow,
      curve: AudarTokens.ease,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(
          color: live ? c.rec.withValues(alpha: 0.35) : Colors.transparent,
        ),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard + 4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _CaptureOrb(controller: controller, live: live),
              const SizedBox(width: AudarTokens.s5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.holdToTalk,
                      style: TextStyle(
                        fontSize: AudarTokens.fsLg + 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l.homeHint(keyLabel),
                      style: TextStyle(
                        fontSize: AudarTokens.fsBase,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AudarTokens.s3),
              if (controller.isRecording) ...[
                TextButton(
                  onPressed: controller.cancel,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    shape: pill,
                    textStyle: buttonText,
                  ),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: AudarTokens.s2),
              ],
              OutlinedButton.icon(
                key: const Key('hands-free'),
                onPressed: status.phase == DictationPhase.thinking
                    ? null
                    : () => controller.togglePressed(VoiceMode.handsFree),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
                  shape: pill,
                  textStyle: buttonText,
                ),
                icon: Icon(
                  controller.isRecording
                      ? LucideIcons.square
                      : LucideIcons.audioLines,
                  size: 16,
                ),
                label: Text(
                  controller.isRecording ? l.stopHandsFree : l.handsFree,
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: AudarTokens.state,
            curve: AudarTokens.ease,
            alignment: Alignment.topCenter,
            child: active
                ? Padding(
                    padding: const EdgeInsets.only(top: AudarTokens.s5),
                    child: Column(
                      children: [
                        Center(child: FloatBar(status: status)),
                        if (showPartial)
                          Padding(
                            padding: const EdgeInsets.only(top: AudarTokens.s4),
                            child: Text(
                              status.partial,
                              key: const Key('partial-text'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: AudarTokens.fsLg + 1,
                                color: c.ink2,
                                height: 1.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// The round microphone: hold it to dictate. Ink at rest; the live-mic
/// orange with a breathing ring while it records (still when the system asks
/// for reduced motion).
class _CaptureOrb extends StatefulWidget {
  const _CaptureOrb({required this.controller, required this.live});
  final DictationController controller;
  final bool live;

  @override
  State<_CaptureOrb> createState() => _CaptureOrbState();
}

class _CaptureOrbState extends State<_CaptureOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _hover = false;
  bool _down = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_CaptureOrb old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final animate = widget.live && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!animate && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final live = widget.live;
    final fill = live ? c.rec : c.ink;
    const size = 56.0;
    return Semantics(
      button: true,
      label: l.holdToTalk,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Listener(
          key: const Key('hold-to-talk'),
          onPointerDown: (_) {
            setState(() => _down = true);
            widget.controller.dictationPressed();
          },
          onPointerUp: (_) {
            setState(() => _down = false);
            widget.controller.dictationReleased();
          },
          onPointerCancel: (_) {
            setState(() => _down = false);
            widget.controller.dictationReleased();
          },
          child: SizedBox.square(
            dimension: size + 20,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) => CustomPaint(
                painter: _RingPainter(
                  progress: _pulse.value,
                  color: c.rec,
                  visible: live,
                ),
                child: child,
              ),
              child: Center(
                child: AnimatedScale(
                  scale: _down ? 0.94 : (_hover ? 1.04 : 1),
                  duration: AudarTokens.fast,
                  curve: AudarTokens.ease,
                  child: AnimatedContainer(
                    duration: AudarTokens.state,
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: fill.withValues(alpha: live ? 0.45 : 0.18),
                          blurRadius: live ? 18 : 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      LucideIcons.mic,
                      size: 24,
                      color: live ? Colors.white : c.bg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two rings that grow out of the orb and fade, one after the other.
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.visible,
  });
  final double progress;
  final Color color;
  final bool visible;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    final center = size.center(Offset.zero);
    for (final offset in [0.0, 0.5]) {
      final t = (progress + offset) % 1;
      final radius = 28 + 10 * t;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: 0.35 * (1 - t));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.visible != visible || old.color != color;
}

/// Text that could not be inserted and was copied instead.
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      key: const Key('result-card'),
      padding: const EdgeInsets.all(AudarTokens.s4),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.content_paste_rounded, size: 18, color: c.muted),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  text,
                  style: TextStyle(
                    fontSize: AudarTokens.fsMd,
                    color: c.ink,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l.resultCardSubtitle,
                  style: TextStyle(
                    fontSize: AudarTokens.fsSm + 0.5,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One history line (`.entry-row`): time, text, copy action on hover.
class _EntryRow extends StatefulWidget {
  const _EntryRow({required this.text, required this.at, required this.last});
  final String text;
  final DateTime at;
  final bool last;

  @override
  State<_EntryRow> createState() => _EntryRowState();
}

class _EntryRowState extends State<_EntryRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(widget.at));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AudarTokens.fast,
        padding: const EdgeInsets.fromLTRB(20, 16, 10, 16),
        decoration: BoxDecoration(
          color: _hover ? c.panel2.withValues(alpha: 0.6) : Colors.transparent,
          border: widget.last
              ? null
              : Border(
                  bottom: BorderSide(
                    color: c.hairlineStrong.withValues(
                      alpha: c.hairlineStrong.a * 0.6,
                    ),
                  ),
                ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 84,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  time,
                  style: TextStyle(
                    fontSize: AudarTokens.fsSm + 0.5,
                    color: c.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AudarTokens.fsMd,
                  height: 1.55,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            AnimatedOpacity(
              duration: AudarTokens.state,
              opacity: _hover ? 1 : 0,
              child: IconButton(
                tooltip: l.copy,
                visualDensity: VisualDensity.compact,
                iconSize: 15,
                icon: const Icon(LucideIcons.copy),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: widget.text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(l.copied)));
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
