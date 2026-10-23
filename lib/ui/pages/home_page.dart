import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_services.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_features.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    final dictation = services.dictation;
    final binding = services.hotkeys.getFeatureBindings('dictation').firstOrNull;
    final keyLabel = binding == null
        ? 'Fn'
        : services.hotkeys.displayLabel(binding, mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key));
    return ValueListenableBuilder<DictationStatus>(
      valueListenable: dictation,
      builder: (context, status, _) => LayoutBuilder(
        builder: (context, box) {
          final side = math.max(28.0, (box.maxWidth - SpeaklyTokens.contentMaxWidth) / 2);
          return ListView(
            padding: EdgeInsets.fromLTRB(side, 36, side, 48),
            children: [
              _Hero(keyLabel: keyLabel),
              if (services.globalHotkeys case final g?)
                ValueListenableBuilder<bool>(
                  valueListenable: g.active,
                  builder: (context, active, _) => active
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: _Notice(text: l.homeHotkeyInactive, textKey: const Key('hotkey-inactive')),
                        ),
                ),
              const SizedBox(height: 28),
              ListenableBuilder(
                listenable: services.stats,
                builder: (context, _) => Wrap(
                  spacing: 56,
                  runSpacing: 20,
                  children: [
                    _Stat(label: l.statTimeSaved, value: '${services.stats.timeSaved}', unit: l.statUnitMin),
                    _Stat(label: l.statWordCount, value: '${services.stats.totalWords}', unit: l.statUnitWords),
                    _Stat(label: l.statSessions, value: '${services.stats.sessionCount}'),
                  ],
                ),
              ),
              const SizedBox(height: 36),
              _TryItCard(controller: dictation, status: status),
              if (status.text != null && status.phase == DictationPhase.popup) ...[
                const SizedBox(height: 16),
                _ResultCard(text: status.text!),
              ],
              const SizedBox(height: 40),
              BlockHead(
                title: l.history,
                trailing: dictation.history.isEmpty ? null : Text('${dictation.history.length}', style: monoCaps(c)),
              ),
              if (dictation.history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 4),
                  child: Text(
                    l.historyEmpty,
                    style: TextStyle(fontSize: SpeaklyTokens.fsMd, color: c.muted),
                  ),
                ),
              for (final (i, h) in dictation.history.take(20).indexed)
                _EntryRow(text: h.text, at: h.at, last: i == math.min(dictation.history.length, 20) - 1),
              const SizedBox(height: 28),
              Text(
                l.nativeHotkeyPrefix('${hotkeyFeature('dictation')!.nativeIdPrefix}#0'),
                style: monoCaps(c, color: c.muted2).copyWith(letterSpacing: 0),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Big headline with the brand word set in an ink chip (`.qh-title`/`.qh-mark`).
class _Hero extends StatelessWidget {
  const _Hero({required this.keyLabel});
  final String keyLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    final size = MediaQuery.sizeOf(context).width > 1100 ? 52.0 : 40.0;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      letterSpacing: size * -0.02,
      height: 1.1,
      color: c.ink,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 6,
          children: [
            Text('${l.homeHeroLead} ', style: style),
            Container(
              padding: EdgeInsets.fromLTRB(size * .18, 0, size * .18, size * .06),
              decoration: BoxDecoration(
                color: c.ink,
                borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip + 2),
              ),
              child: Text(l.appTitle, style: style.copyWith(color: c.bg, height: 1.15)),
            ),
            Text('.', style: style),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          l.homeHint(keyLabel),
          style: TextStyle(fontSize: SpeaklyTokens.fsMd, height: 1.6, color: c.muted, letterSpacing: -0.07),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.unit});
  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: monoCaps(c)),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w600,
                height: 1,
                letterSpacing: 34 * -0.02,
                color: c.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (unit != null) ...[
              const SizedBox(width: 6),
              Text(
                unit!,
                style: TextStyle(fontSize: SpeaklyTokens.fsBase, fontWeight: FontWeight.w500, color: c.muted),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// In-app playground: the capsule, the live transcript and the talk buttons.
class _TryItCard extends StatelessWidget {
  const _TryItCard({required this.controller, required this.status});
  final DictationController controller;
  final DictationStatus status;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    final showPartial = status.partial.isNotEmpty && status.phase == DictationPhase.recording;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.homeTryIt.toUpperCase(), style: monoCaps(c)),
          const SizedBox(height: 4),
          Text(
            l.homeTryItHint,
            style: TextStyle(fontSize: SpeaklyTokens.fsBase, color: c.muted, height: 1.5),
          ),
          const SizedBox(height: 28),
          Center(child: FloatBar(status: status)),
          AnimatedSize(
            duration: SpeaklyTokens.state,
            alignment: Alignment.topCenter,
            child: showPartial
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      status.partial,
                      key: const Key('partial-text'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: SpeaklyTokens.fsLg, color: c.ink2, height: 1.5),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 28),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              _HoldToTalkButton(controller: controller, label: l.holdToTalk),
              OutlinedButton.icon(
                key: const Key('hands-free'),
                onPressed: status.phase == DictationPhase.thinking
                    ? null
                    : () => controller.togglePressed(VoiceMode.handsFree),
                icon: Icon(controller.isRecording ? Icons.stop_rounded : Icons.graphic_eq_rounded, size: 16),
                label: Text(controller.isRecording ? l.stopHandsFree : l.handsFree),
              ),
              if (controller.isRecording) TextButton(onPressed: controller.cancel, child: Text(l.cancel)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HoldToTalkButton extends StatelessWidget {
  const _HoldToTalkButton({required this.controller, required this.label});
  final DictationController controller;
  final String label;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => controller.dictationPressed(),
    onPointerUp: (_) => controller.dictationReleased(),
    onPointerCancel: (_) => controller.dictationReleased(),
    child: FilledButton.icon(
      key: const Key('hold-to-talk'),
      onPressed: () {},
      style: FilledButton.styleFrom(padding: const EdgeInsets.fromLTRB(14, 10, 18, 10)),
      icon: const Icon(Icons.mic_rounded, size: 16),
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
    final c = SpeaklyColors.of(context);
    return Container(
      key: const Key('result-card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.bg,
        border: Border.all(color: c.hairlineStrong),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(Icons.content_paste_rounded, size: 36),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  text,
                  style: TextStyle(fontSize: SpeaklyTokens.fsMd, color: c.ink, height: 1.5),
                ),
                const SizedBox(height: 4),
                Text(
                  l.resultCardSubtitle,
                  style: TextStyle(fontSize: SpeaklyTokens.fsSm, color: c.muted),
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
    final c = SpeaklyColors.of(context);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(widget.at));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
        decoration: BoxDecoration(
          color: _hover ? c.panel2 : Colors.transparent,
          borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip),
          border: widget.last || _hover ? null : Border(bottom: BorderSide(color: c.hairline)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 76,
              child: Text(
                time,
                style: TextStyle(
                  fontSize: SpeaklyTokens.fsBase,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: SpeaklyTokens.fsMd, fontWeight: FontWeight.w500, color: c.ink),
              ),
            ),
            const SizedBox(width: 12),
            AnimatedOpacity(
              duration: SpeaklyTokens.state,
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
    final c = SpeaklyColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.warnBg,
        border: Border.all(color: c.warnBorder),
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusButton - 2),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c.warn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              key: textKey,
              style: TextStyle(fontSize: SpeaklyTokens.fsBase, color: c.warn, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
