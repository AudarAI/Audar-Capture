import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/dictation/dictation_controller.dart';
import 'strings.dart';

/// The recording capsule shown while dictating (mirrors the original FloatBar:
/// a 36 px pill with a level meter, "thinking" state and status text).
class FloatBar extends StatelessWidget {
  const FloatBar({super.key, required this.status});
  final DictationStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    final icon = switch (status.phase) {
      DictationPhase.idle => Icons.mic_none,
      DictationPhase.opening || DictationPhase.recording => Icons.mic,
      DictationPhase.thinking => Icons.auto_awesome,
      DictationPhase.done => Icons.check_circle,
      DictationPhase.popup => Icons.content_paste,
      DictationPhase.cancelled => Icons.close,
      DictationPhase.error => Icons.error_outline,
    };
    final label = floatBarLabel(l, status);
    final active = status.phase == DictationPhase.recording;
    return Semantics(
      label: l.floatBarSemantics(label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: status.phase == DictationPhase.error ? scheme.error : scheme.onSurface),
          const SizedBox(width: 8),
          if (active) _LevelMeter(level: status.level),
          if (active) const SizedBox(width: 8),
          Flexible(child: Text(label, key: const Key('floatbar-label'), overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}

/// Status text of the capsule (also used by the native one over other apps).
String floatBarLabel(AppLocalizations l, DictationStatus status) => switch (status.phase) {
      DictationPhase.idle => l.floatBarReady,
      DictationPhase.opening => l.floatBarOpening,
      DictationPhase.recording => l.floatBarListening,
      DictationPhase.thinking => l.floatBarThinking,
      DictationPhase.done => l.floatBarInserted,
      DictationPhase.popup => l.floatBarCopied,
      DictationPhase.cancelled => l.floatBarCancelled,
      DictationPhase.error => status.error == null ? l.floatBarError : localizedError(l, status.error!),
    };

class _LevelMeter extends StatelessWidget {
  const _LevelMeter({required this.level});
  final double level;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      children: List.generate(5, (i) {
        final h = 6 + 14 * (level.clamp(0, 1)) * (1 - (i - 2).abs() / 3);
        return Container(
            width: 3,
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)));
      }),
    );
  }
}
