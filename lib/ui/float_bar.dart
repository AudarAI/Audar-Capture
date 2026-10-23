import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/dictation/dictation_controller.dart';
import 'strings.dart';
import 'theme/tokens.dart';

/// The recording capsule shown while dictating (mirrors the original FloatBar:
/// a dark 36 px capsule with a white waveform, "thinking" state and status text).
class FloatBar extends StatelessWidget {
  const FloatBar({super.key, required this.status});
  final DictationStatus status;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    final label = floatBarLabel(l, status);
    final recording = status.phase == DictationPhase.recording;
    final (IconData? icon, Color tint) = switch (status.phase) {
      DictationPhase.idle => (null, SpeaklyTokens.hudInk),
      DictationPhase.opening => (Icons.mic_none_rounded, SpeaklyTokens.hudInk),
      DictationPhase.recording => (null, SpeaklyTokens.hudInk),
      DictationPhase.thinking => (Icons.auto_awesome_rounded, SpeaklyTokens.hudInk),
      DictationPhase.done => (Icons.check_rounded, c.ok),
      DictationPhase.popup => (Icons.content_paste_rounded, SpeaklyTokens.hudInk),
      DictationPhase.cancelled => (Icons.close_rounded, SpeaklyTokens.hudMuted),
      DictationPhase.error => (Icons.error_outline_rounded, const Color(0xFFFF8A65)),
    };
    return Semantics(
      label: l.floatBarSemantics(label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: const Cubic(.22, 1, .36, 1),
        height: 36,
        padding: EdgeInsets.only(left: recording ? 10 : 14, right: 16),
        decoration: BoxDecoration(
          color: SpeaklyTokens.hudBg,
          border: Border.all(color: SpeaklyTokens.hudBorder),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(color: Color(0x2E000000), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -8),
            BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (recording) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: c.rec, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Waveform(level: status.level),
              const SizedBox(width: 10),
            ] else if (status.phase == DictationPhase.idle) ...[
              const Waveform(level: 0),
              const SizedBox(width: 10),
            ] else if (icon != null) ...[
              Icon(icon, size: 16, color: tint),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                key: const Key('floatbar-label'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xEBFFFFFF),
                  fontSize: SpeaklyTokens.fsBase,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ],
        ),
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

/// Nine 3 px white bars whose heights follow the input level, tallest just
/// right of centre; each bar eases to its new height like the original
/// (`.wave-bar { transition: height .15s }`).
class Waveform extends StatelessWidget {
  const Waveform({super.key, required this.level, this.color = SpeaklyTokens.hudInk});
  final double level;
  final Color color;

  static const _shape = [0.30, 0.52, 0.78, 0.95, 1.0, 0.86, 0.64, 0.44, 0.26];
  static const maxHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    final v = level.clamp(0.0, 1.0);
    return SizedBox(
      height: maxHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, s) in _shape.indexed)
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              width: 3,
              height: 2 + (maxHeight - 2) * v * s,
              margin: EdgeInsets.only(left: i == 0 ? 0 : 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: v == 0 ? 0.55 : 1),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }
}
