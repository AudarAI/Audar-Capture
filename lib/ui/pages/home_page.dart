import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';
import '../home/home_model.dart';
import '../meetings/meeting_format.dart' show transcriptDirection;
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Home: the capture deck with the configured shortcut, input and engine,
/// the New meeting and Import file actions, the last failure or result that
/// still needs attention, and the recent dictations.
///
/// State lives in [HomeModel] (kept by the shell) and the dictation
/// controller; the page only lays it out and forwards actions.
class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.model,
    this.onNewMeeting,
    this.onImportFile,
    this.onPractice,
    this.onOpenShortcuts,
    this.onFixShortcut,
  });

  final HomeModel model;

  /// Opens Meeting Notes and starts its new-meeting flow.
  final VoidCallback? onNewMeeting;

  /// Opens Meeting Notes and starts its import flow.
  final VoidCallback? onImportFile;

  /// The empty list's practice action.
  final VoidCallback? onPractice;

  /// Opens the Shortcuts page (no dictation shortcut set).
  final VoidCallback? onOpenShortcuts;

  /// Fixes an inactive shortcut (opens the Accessibility settings).
  final VoidCallback? onFixShortcut;

  /// Most recent dictations listed on the page.
  static const recentLimit = HomeModel.recentLimit;

  /// Content narrower than this (scaled with the text size) stacks the
  /// controls instead of laying them out in a row.
  static const compactWidth = 560.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = box.maxWidth < 480
          ? AudarTokens.s4
          : contentSidePadding(box.maxWidth);
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final compact =
          box.maxWidth - 2 * side < compactWidth * scale.clamp(1.0, 3.0);
      return ListenableBuilder(
        listenable: model,
        builder: (context, _) =>
            _content(context, side: side, compact: compact),
      );
    },
  );

  Widget _content(
    BuildContext context, {
    required double side,
    required bool compact,
  }) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final binding = model.dictationBinding;
    final keyLabel = binding == null
        ? null
        : model.hotkeys.displayLabel(
            binding,
            mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key),
          );
    final recent = model.recent;
    final failure = model.failure;
    final result = model.lastResult;
    final recoverable = model.recoverableText;
    final head = <Widget>[
      const _Hero(),
      if (model.shortcutInactive)
        Padding(
          padding: const EdgeInsets.only(top: AudarTokens.s6),
          child: AudarNotice(
            key: const Key('home-shortcut-inactive'),
            tone: NoticeTone.warning,
            icon: LucideIcons.keyboard,
            title: l.homeShortcutInactiveTitle,
            message: l.homeHotkeyInactive,
            messageKey: const Key('hotkey-inactive'),
            actionsBelow: compact,
            actions: [
              if (onFixShortcut != null)
                CompactButton(
                  key: const Key('hotkey-fix'),
                  label: l.bannerOpenSettings,
                  onPressed: onFixShortcut,
                ),
            ],
          ),
        ),
      const SizedBox(height: AudarTokens.s6),
      _VoicePanel(
        controller: model.dictation,
        keyLabel: keyLabel,
        input: model.microphoneLabel ?? l.homeInputDefault,
        engine: model.onDevice
            ? l.homeEngineLocal
            : model.usesCloudFallback
            ? l.homeEngineFallback
            : l.homeEngineCloud,
        onDevice: model.onDevice,
        compact: compact,
        onOpenShortcuts: onOpenShortcuts,
      ),
      const SizedBox(height: AudarTokens.s3),
      Wrap(
        spacing: AudarTokens.s2,
        runSpacing: AudarTokens.s2,
        children: [
          _ActionButton(
            key: const Key('home-new-meeting'),
            icon: LucideIcons.notebookPen,
            label: l.homeNewMeeting,
            onPressed: onNewMeeting,
          ),
          _ActionButton(
            key: const Key('home-import-file'),
            icon: LucideIcons.fileUp,
            label: l.homeImportFile,
            onPressed: onImportFile,
          ),
        ],
      ),
      if (failure != null)
        Padding(
          padding: const EdgeInsets.only(top: AudarTokens.s4),
          child: AudarNotice(
            key: const Key('home-failure'),
            tone: NoticeTone.danger,
            icon: LucideIcons.circleAlert,
            title: l.homeFailureTitle,
            message: localizedError(l, failure),
            actionsBelow: compact,
            actions: [
              CompactButton(
                key: const Key('home-retry'),
                label: l.homeRetry,
                primary: true,
                onPressed: model.busy ? null : model.startCapture,
              ),
              if (recoverable != null)
                CompactButton(
                  key: const Key('home-copy-last'),
                  label: l.homeCopyLast,
                  onPressed: () => unawaited(_copy(context, recoverable)),
                ),
              IconButton(
                key: const Key('home-failure-dismiss'),
                tooltip: l.homeDismiss,
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: const Icon(LucideIcons.x),
                onPressed: model.dismissFailure,
              ),
            ],
          ),
        ),
      if (result != null && !result.inserted)
        Padding(
          padding: const EdgeInsets.only(top: AudarTokens.s4),
          child: _ResultCard(
            text: result.text,
            onCopy: () => unawaited(_copy(context, result.text)),
            onDismiss: model.dismissResult,
          ),
        ),
      const SizedBox(height: AudarTokens.s10),
      Padding(
        padding: const EdgeInsets.only(bottom: AudarTokens.s2),
        child: Row(
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  l.homeRecentDictations,
                  key: const Key('home-recent-title'),
                  style: TextStyle(
                    fontFamily: AudarTokens.display,
                    fontSize: AudarTokens.fsLg + 1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: c.ink,
                  ),
                ),
              ),
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(width: AudarTokens.s2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: c.panel2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${model.historyCount}',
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
    ];
    return ListView.builder(
      key: const Key('home-list'),
      padding: EdgeInsets.fromLTRB(
        side,
        AudarTokens.s2,
        side,
        AudarTokens.s10 + AudarTokens.s4,
      ),
      itemCount: head.length + (recent.isEmpty ? 1 : recent.length),
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        if (recent.isEmpty) {
          return _EmptyHistory(onPractice: model.busy ? null : onPractice);
        }
        final n = i - head.length;
        final h = recent[n];
        return _EntryRow(
          text: h.text,
          at: h.at,
          first: n == 0,
          last: n == recent.length - 1,
          compact: compact,
        );
      },
    );
  }
}

Future<void> _copy(BuildContext context, String text) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  await Clipboard.setData(ClipboardData(text: text));
  messenger?.showSnackBar(SnackBar(content: Text(l.copied)));
}

/// One of Home's capture actions next to the deck.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, AudarTokens.control + 4),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 18, 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
      ),
      // The theme's button text (family included).
    ),
    // Icons grow with the text so large text keeps them legible.
    icon: Icon(icon, size: MediaQuery.textScalerOf(context).scale(16)),
    label: Text(label),
  );
}

/// The list with nothing in it yet, and a way to try dictation.
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory({required this.onPractice});
  final VoidCallback? onPractice;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      key: const Key('home-empty'),
      padding: const EdgeInsets.fromLTRB(
        AudarTokens.s4,
        0,
        AudarTokens.s4,
        AudarTokens.s6,
      ),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
      ),
      child: Column(
        children: [
          EmptyState(
            icon: LucideIcons.audioLines,
            message: l.homeEmptyTitle,
            hint: l.homeEmptyHint,
          ),
          FilledButton.icon(
            key: const Key('home-practice'),
            onPressed: onPractice,
            icon: const Icon(LucideIcons.mic, size: 16),
            label: Text(l.homePractice),
          ),
        ],
      ),
    );
  }
}

/// Small icon and label in the deck's status line (input, engine).
class _StatusItem extends StatelessWidget {
  const _StatusItem({super.key, required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: MediaQuery.textScalerOf(context).scale(14),
          color: c.muted,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: AudarTokens.fsBase, color: c.muted),
          ),
        ),
      ],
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

/// The capture deck: a round microphone you hold, the shortcut, the input
/// and engine dictation will use, and hands-free; the live capsule and
/// transcript appear under it while dictation is in progress.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({
    required this.controller,
    required this.keyLabel,
    required this.input,
    required this.engine,
    required this.onDevice,
    required this.compact,
    required this.onOpenShortcuts,
  });
  final DictationController controller;

  /// The bound dictation key; null when none is set.
  final String? keyLabel;
  final String input;
  final String engine;
  final bool onDevice;
  final bool compact;
  final VoidCallback? onOpenShortcuts;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DictationStatus>(
    valueListenable: controller,
    builder: (context, status, _) => _build(context, status),
  );

  Widget _build(BuildContext context, DictationStatus status) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final active = status.phase != DictationPhase.idle;
    final live = status.phase == DictationPhase.recording;
    final showPartial = status.partial.isNotEmpty && live;
    const pill = StadiumBorder();
    // From the theme so the platform font family carries over.
    final buttonText = Theme.of(context).textTheme.labelLarge!
        .copyWith(fontSize: AudarTokens.fsBase, fontWeight: FontWeight.w600);
    final title = keyLabel == null
        ? l.holdToTalk
        : l.homeDictateWithKey(keyLabel!);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          key: const Key('home-dictate-title'),
          style: TextStyle(
            fontSize: AudarTokens.fsLg + 1,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
            color: c.ink,
          ),
        ),
        const SizedBox(height: AudarTokens.s1),
        Wrap(
          spacing: AudarTokens.s3,
          runSpacing: 2,
          children: [
            _StatusItem(
              key: const Key('home-input'),
              icon: LucideIcons.mic,
              label: input,
            ),
            _StatusItem(
              key: const Key('home-engine'),
              icon: onDevice ? LucideIcons.laptop : LucideIcons.cloud,
              label: engine,
            ),
          ],
        ),
        if (keyLabel == null) ...[
          const SizedBox(height: AudarTokens.s1),
          Text(
            l.homeNoShortcut,
            style: TextStyle(fontSize: AudarTokens.fsBase, color: c.warn),
          ),
        ],
      ],
    );
    final buttons = <Widget>[
      if (keyLabel == null && onOpenShortcuts != null)
        TextButton(
          key: const Key('home-set-shortcut'),
          onPressed: onOpenShortcuts,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            shape: pill,
            textStyle: buttonText,
          ),
          child: Text(l.homeSetShortcut),
        ),
      if (controller.isRecording)
        TextButton(
          onPressed: controller.cancel,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            shape: pill,
            textStyle: buttonText,
          ),
          child: Text(l.cancel),
        ),
      OutlinedButton.icon(
        key: const Key('hands-free'),
        onPressed: status.phase == DictationPhase.thinking
            ? null
            : () => controller.togglePressed(VoiceMode.handsFree),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 16, 0),
          shape: pill,
          textStyle: buttonText,
        ),
        icon: Icon(
          controller.isRecording ? LucideIcons.square : LucideIcons.audioLines,
          size: 16,
        ),
        label: Text(controller.isRecording ? l.stopHandsFree : l.handsFree),
      ),
    ];
    final orb = _CaptureOrb(controller: controller, live: live, label: title);
    final header = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  orb,
                  const SizedBox(width: AudarTokens.s4),
                  Expanded(child: text),
                ],
              ),
              const SizedBox(height: AudarTokens.s3),
              Wrap(
                spacing: AudarTokens.s2,
                runSpacing: AudarTokens.s2,
                children: buttons,
              ),
            ],
          )
        : Row(
            children: [
              orb,
              const SizedBox(width: AudarTokens.s5),
              Expanded(child: text),
              const SizedBox(width: AudarTokens.s3),
              Wrap(
                spacing: AudarTokens.s2,
                runSpacing: AudarTokens.s2,
                children: buttons,
              ),
            ],
          );
    return AnimatedContainer(
      duration: AudarTokens.slow,
      curve: AudarTokens.ease,
      padding: EdgeInsets.all(compact ? AudarTokens.s4 : AudarTokens.s6),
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
          header,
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
  const _CaptureOrb({
    required this.controller,
    required this.live,
    required this.label,
  });
  final DictationController controller;
  final bool live;
  final String label;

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
    final c = AudarColors.of(context);
    final live = widget.live;
    final fill = live ? c.rec : c.ink;
    const size = 56.0;
    return Semantics(
      button: true,
      label: widget.label,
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
  const _ResultCard({
    required this.text,
    required this.onCopy,
    required this.onDismiss,
  });
  final String text;
  final VoidCallback onCopy;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      key: const Key('result-card'),
      padding: const EdgeInsetsDirectional.fromSTEB(
        AudarTokens.s4,
        AudarTokens.s4,
        AudarTokens.s4,
        AudarTokens.s4,
      ),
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
                  textDirection: transcriptDirection(text),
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
                const SizedBox(height: AudarTokens.s3),
                Wrap(
                  spacing: AudarTokens.s2,
                  runSpacing: AudarTokens.s2,
                  children: [
                    CompactButton(
                      key: const Key('result-copy'),
                      label: l.copy,
                      primary: true,
                      onPressed: onCopy,
                    ),
                    CompactButton(
                      key: const Key('result-dismiss'),
                      label: l.homeDismiss,
                      onPressed: onDismiss,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One dictation in the list: time, text, and a copy action shown on hover
/// or keyboard focus. Rows join into one card.
class _EntryRow extends StatefulWidget {
  const _EntryRow({
    required this.text,
    required this.at,
    required this.first,
    required this.last,
    required this.compact,
  });
  final String text;
  final DateTime at;
  final bool first;
  final bool last;
  final bool compact;

  @override
  State<_EntryRow> createState() => _EntryRowState();
}

class _EntryRowState extends State<_EntryRow> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(widget.at));
    const radius = Radius.circular(AudarTokens.radiusCard);
    final timeText = Text(
      time,
      // Timestamps keep their order in right-to-left layouts.
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontSize: AudarTokens.fsSm + 0.5,
        color: c.muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final body = Text(
      widget.text,
      // Arabic reads right to left whatever the UI language.
      textDirection: transcriptDirection(widget.text),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: AudarTokens.fsMd, height: 1.55, color: c.ink),
    );
    final shown = _hover || _focused;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AudarTokens.fast,
        padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 10, 14),
        decoration: BoxDecoration(
          color: shown
              ? Color.alphaBlend(c.panel2.withValues(alpha: 0.6), c.panel)
              : c.panel,
          borderRadius: BorderRadius.vertical(
            top: widget.first ? radius : Radius.zero,
            bottom: widget.last ? radius : Radius.zero,
          ),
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
            if (widget.compact)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [timeText, const SizedBox(height: 2), body],
                ),
              )
            else ...[
              SizedBox(
                width: 84,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: timeText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: body),
            ],
            const SizedBox(width: 12),
            Focus(
              skipTraversal: true,
              canRequestFocus: false,
              onFocusChange: (f) => setState(() => _focused = f),
              child: AnimatedOpacity(
                duration: AudarTokens.state,
                opacity: shown ? 1 : 0,
                child: IconButton(
                  tooltip: l.copy,
                  visualDensity: VisualDensity.compact,
                  iconSize: 15,
                  icon: const Icon(LucideIcons.copy),
                  onPressed: () => unawaited(_copy(context, widget.text)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
