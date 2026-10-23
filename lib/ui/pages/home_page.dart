import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_features.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';
import '../strings.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final dictation = services.dictation;
    final binding = services.hotkeys.getFeatureBindings('dictation').firstOrNull;
    final keyLabel = binding == null
        ? 'Fn'
        : services.hotkeys.displayLabel(binding, mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key));
    return ValueListenableBuilder<DictationStatus>(
      valueListenable: dictation,
      builder: (context, status, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(l.homeTitle, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(l.homeHint(keyLabel), style: Theme.of(context).textTheme.bodyMedium),
          if (services.globalHotkeys case final g?)
            ValueListenableBuilder<bool>(
              valueListenable: g.active,
              builder: (context, active, _) => active
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(l.homeHotkeyInactive,
                          key: const Key('hotkey-inactive'),
                          style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
            ),
          const SizedBox(height: 24),
          Center(child: FloatBar(status: status)),
          if (status.partial.isNotEmpty && status.phase == DictationPhase.recording)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(status.partial, key: const Key('partial-text'), textAlign: TextAlign.center),
            ),
          const SizedBox(height: 24),
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
            _HoldToTalkButton(controller: dictation, label: l.holdToTalk),
            OutlinedButton.icon(
              key: const Key('hands-free'),
              onPressed: status.phase == DictationPhase.thinking
                  ? null
                  : () => dictation.togglePressed(VoiceMode.handsFree),
              icon: const Icon(Icons.record_voice_over),
              label: Text(dictation.isRecording ? l.stopHandsFree : l.handsFree),
            ),
            if (dictation.isRecording) TextButton(onPressed: dictation.cancel, child: Text(l.cancel)),
          ]),
          if (status.text != null && status.phase == DictationPhase.popup) ...[
            const SizedBox(height: 24),
            Card(
              key: const Key('result-card'),
              child: ListTile(
                leading: const Icon(Icons.content_paste),
                title: SelectableText(status.text!),
                subtitle: Text(l.resultCardSubtitle),
              ),
            ),
          ],
          const SizedBox(height: 32),
          Text(l.history, style: Theme.of(context).textTheme.titleMedium),
          if (dictation.history.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(l.historyEmpty)),
          for (final h in dictation.history.take(20))
            ListTile(
              dense: true,
              title: Text(h.text),
              subtitle: Text(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(h.at))),
            ),
          const SizedBox(height: 16),
          Text(l.nativeHotkeyPrefix('${hotkeyFeature('dictation')!.nativeIdPrefix}#0'),
              style: Theme.of(context).textTheme.bodySmall),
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
          icon: const Icon(Icons.mic),
          label: Text(label),
        ),
      );
}
