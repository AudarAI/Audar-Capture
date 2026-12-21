import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';
import '../strings.dart';
import '../theme/tokens.dart';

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
    final binding = services.hotkeys.getFeatureBindings('dictation').firstOrNull;
    final keyLabel = binding == null
        ? 'Fn'
        : services.hotkeys.displayLabel(binding, mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key));
    return ValueListenableBuilder<DictationStatus>(
      valueListenable: dictation,
      builder: (context, status, _) => LayoutBuilder(
        builder: (context, box) {
          final side = math.max(32.0, (box.maxWidth - AudarTokens.contentMaxWidth) / 2);
          final recent = dictation.history.take(recentLimit).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(side, 56, side, 48),
            children: [
              const _Hero(),
              if (services.globalHotkeys case final g?)
                ValueListenableBuilder<bool>(
                  valueListenable: g.active,
                  builder: (context, active, _) => active
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: _Notice(text: l.homeHotkeyInactive, textKey: const Key('hotkey-inactive')),
                        ),
                ),
              const SizedBox(height: 36),
              _VoicePanel(controller: dictation, status: status, keyLabel: keyLabel),
              if (status.text != null && status.phase == DictationPhase.popup) ...[
                const SizedBox(height: 16),
                _ResultCard(text: status.text!),
              ],
              const SizedBox(height: 52),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    l.history,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: c.ink),
                  ),
                  if (recent.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text('${dictation.history.length}', style: TextStyle(fontSize: AudarTokens.fsLg, color: c.muted2)),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(l.historyEmpty, style: TextStyle(fontSize: 15, color: c.muted)),
                ),
              for (final (i, h) in recent.indexed) _EntryRow(text: h.text, at: h.at, last: i == recent.length - 1),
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
    final size = MediaQuery.sizeOf(context).width > 1100 ? 44.0 : 36.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.homeHeadline,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w600,
            letterSpacing: size * -0.025,
            height: 1.1,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l.homeSubtitle,
          style: TextStyle(fontSize: 17, height: 1.5, letterSpacing: -0.1, color: c.muted),
        ),
      ],
    );
  }
}

/// The central voice area: the talk controls, a quiet shortcut hint, and the
/// capsule with the live transcript only while dictation is in progress.
class _VoicePanel extends StatelessWidget {
  const _VoicePanel({required this.controller, required this.status, required this.keyLabel});
  final DictationController controller;
  final DictationStatus status;
  final String keyLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final active = status.phase != DictationPhase.idle;
    final showPartial = status.partial.isNotEmpty && status.phase == DictationPhase.recording;
    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
    const buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w500);
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 32),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: AudarTokens.state,
            alignment: Alignment.topCenter,
            child: active
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Column(
                      children: [
                        Center(child: FloatBar(status: status)),
                        if (showPartial)
                          Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Text(
                              status.partial,
                              key: const Key('partial-text'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 17, color: c.ink2, height: 1.5),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              _HoldToTalkButton(controller: controller, label: l.holdToTalk, shape: pill, textStyle: buttonText),
              OutlinedButton.icon(
                key: const Key('hands-free'),
                onPressed: status.phase == DictationPhase.thinking
                    ? null
                    : () => controller.togglePressed(VoiceMode.handsFree),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.fromLTRB(18, 0, 22, 0),
                  shape: pill,
                  textStyle: buttonText,
                ),
                icon: Icon(controller.isRecording ? Icons.stop_rounded : Icons.graphic_eq_rounded, size: 18),
                label: Text(controller.isRecording ? l.stopHandsFree : l.handsFree),
              ),
              if (controller.isRecording)
                TextButton(
                  onPressed: controller.cancel,
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48), shape: pill, textStyle: buttonText),
                  child: Text(l.cancel),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            l.homeHint(keyLabel),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AudarTokens.fsMd, color: c.muted),
          ),
        ],
      ),
    );
  }
}

class _HoldToTalkButton extends StatelessWidget {
  const _HoldToTalkButton({required this.controller, required this.label, required this.shape, required this.textStyle});
  final DictationController controller;
  final String label;
  final OutlinedBorder shape;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => controller.dictationPressed(),
    onPointerUp: (_) => controller.dictationReleased(),
    onPointerCancel: (_) => controller.dictationReleased(),
    child: FilledButton.icon(
      key: const Key('hold-to-talk'),
      onPressed: () {},
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.fromLTRB(18, 0, 22, 0),
        shape: shape,
        textStyle: textStyle,
      ),
      icon: const Icon(Icons.mic_rounded, size: 18),
      label: Text(label),
    ),
  );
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
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.panel, borderRadius: BorderRadius.circular(18)),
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
                SelectableText(text, style: TextStyle(fontSize: 15, color: c.ink, height: 1.5)),
                const SizedBox(height: 6),
                Text(l.resultCardSubtitle, style: TextStyle(fontSize: AudarTokens.fsMd, color: c.muted)),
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
    final time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(widget.at));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(12, 14, 6, 14),
        decoration: BoxDecoration(
          color: _hover ? c.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: widget.last || _hover ? null : Border(bottom: BorderSide(color: c.hairline)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 72,
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  time,
                  style: TextStyle(
                    fontSize: AudarTokens.fsMd,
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
                style: TextStyle(fontSize: 15, height: 1.45, color: c.ink),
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
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: widget.text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.copied)));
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

/// Inline warning (`--warn` tint).
class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.textKey});
  final String text;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.warnBg,
        border: Border.all(color: c.warnBorder),
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton - 2),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              key: textKey,
              style: TextStyle(fontSize: AudarTokens.fsBase, color: c.warn, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
