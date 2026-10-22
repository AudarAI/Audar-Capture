import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/dictation/middle_result_gate.dart';
import '../../core/hotkeys/hotkey_features.dart';
import '../../services/dictation/dictation_controller.dart';
import '../float_bar.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final dictation = services.dictation;
    final binding = services.hotkeys.getFeatureBindings('dictation').firstOrNull;
    final keyLabel = binding == null ? 'Fn' : services.hotkeys.displayLabel(binding);
    return ValueListenableBuilder<DictationStatus>(
      valueListenable: dictation,
      builder: (context, status, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Dictation', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('Hold $keyLabel (or the button below) to dictate; release to insert.',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 24),
          Center(child: FloatBar(status: status)),
          if (status.partial.isNotEmpty && status.phase == DictationPhase.recording)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(status.partial, key: const Key('partial-text'), textAlign: TextAlign.center),
            ),
          const SizedBox(height: 24),
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
            _HoldToTalkButton(controller: dictation),
            OutlinedButton.icon(
              key: const Key('hands-free'),
              onPressed: status.phase == DictationPhase.thinking
                  ? null
                  : () => dictation.togglePressed(VoiceMode.handsFree),
              icon: const Icon(Icons.record_voice_over),
              label: Text(dictation.isRecording ? 'Stop hands-free' : 'Hands-free'),
            ),
            if (dictation.isRecording)
              TextButton(onPressed: dictation.cancel, child: const Text('Cancel')),
          ]),
          if (status.text != null && status.phase == DictationPhase.popup) ...[
            const SizedBox(height: 24),
            Card(
              key: const Key('result-card'),
              child: ListTile(
                leading: const Icon(Icons.content_paste),
                title: SelectableText(status.text!),
                subtitle: const Text('Could not type into the focused app; the text is on your clipboard.'),
              ),
            ),
          ],
          const SizedBox(height: 32),
          Text('History', style: Theme.of(context).textTheme.titleMedium),
          if (dictation.history.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Nothing dictated yet.')),
          for (final h in dictation.history.take(20))
            ListTile(
              dense: true,
              title: Text(h.text),
              subtitle: Text(TimeOfDay.fromDateTime(h.at).format(context)),
            ),
          const SizedBox(height: 16),
          Text('Native hotkey prefix: ${hotkeyFeature('dictation')!.nativeIdPrefix}#0',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _HoldToTalkButton extends StatelessWidget {
  const _HoldToTalkButton({required this.controller});
  final DictationController controller;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => controller.dictationPressed(),
        onPointerUp: (_) => controller.dictationReleased(),
        onPointerCancel: (_) => controller.dictationReleased(),
        child: FilledButton.icon(
          key: const Key('hold-to-talk'),
          onPressed: () {},
          icon: const Icon(Icons.mic),
          label: const Text('Hold to talk'),
        ),
      );
}
