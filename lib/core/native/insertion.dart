import 'text_operation_rules.dart';

/// Keystroke chunking for `insertMethod: keyboard` (evidence 04 §2.4).
const keyboardChunkUnits = 250;
const keyboardChunkGap = Duration(milliseconds: 5);

/// Clipboard paste timings (evidence 04 §2.5).
const pasteModifierLead = Duration(milliseconds: 10);
const pasteRestoreDelay = Duration(milliseconds: 200);
const verifyRereadDelay = Duration(milliseconds: 50);
const selectionReadMaxUnits = 2048;

/// Splits into 250-UTF-16-unit chunks exactly like the native helper, which
/// does not respect surrogate pairs (an emoji can straddle two chunks).
List<String> keyboardChunks(String text) => [
      for (var i = 0; i < text.length; i += keyboardChunkUnits)
        text.substring(i, i + keyboardChunkUnits > text.length ? text.length : i + keyboardChunkUnits),
    ];

/// One step the platform layer performs to paste via the clipboard.
sealed class PasteStep {
  const PasteStep();
}

class SavePasteboard extends PasteStep {
  const SavePasteboard();
}

class SetPasteboardString extends PasteStep {
  const SetPasteboardString(this.text);
  final String text;
}

class KeyEventStep extends PasteStep {
  const KeyEventStep(this.keyCode, {required this.down, this.commandFlag = false});
  final int keyCode;
  final bool down;
  final bool commandFlag;
}

class WaitStep extends PasteStep {
  const WaitStep(this.duration);
  final Duration duration;
}

class RestorePasteboard extends PasteStep {
  const RestorePasteboard();
}

const _macKeyV = 9, _macKeyCommand = 55;

/// Save → set string → Cmd↓, 10 ms, V↓, V↑, Cmd↑ → 200 ms → restore.
/// The original restores every saved type into ONE item, so multi-item
/// clipboards come back merged; platform implementations should note that.
List<PasteStep> clipboardPastePlan(String text) => [
      const SavePasteboard(),
      SetPasteboardString(text),
      const KeyEventStep(_macKeyCommand, down: true, commandFlag: true),
      const WaitStep(pasteModifierLead),
      const KeyEventStep(_macKeyV, down: true, commandFlag: true),
      const KeyEventStep(_macKeyV, down: false, commandFlag: true),
      const KeyEventStep(_macKeyCommand, down: false),
      const WaitStep(pasteRestoreDelay),
      const RestorePasteboard(),
    ];

/// Whether the original selection is captured for post-insert verification.
/// Verification is skipped for `skip`, and for AX-editable targets unless the
/// (native-only) `force` mode is used.
bool shouldVerifyInsertion({required String verifyMode, required bool elementEditable}) {
  if (verifyMode == 'skip') return false;
  if (elementEditable && verifyMode != 'force') return false;
  return true;
}

enum VerifyVerdict { pass, fail }

class VerifyResult {
  const VerifyResult(this.verdict, this.reason);
  final VerifyVerdict verdict;
  final String reason;
  bool get passed => verdict == VerifyVerdict.pass;
}

/// Post-insert verification decision (evidence 04 §2.4 step 5).
///
/// Note the original's mismatch, preserved here: only the exact string
/// `"failure"` makes an undetermined result fail, while the JS validator only
/// accepts `"fail"`; so a configured `"fail"` behaves like `"success"`.
VerifyResult verifyInsertion({
  required String originalSelection,
  required String rereadSelection,
  required String elementRole,
  required String verifyFallback,
}) {
  if (rereadSelection.isNotEmpty && rereadSelection == originalSelection) {
    return const VerifyResult(VerifyVerdict.fail, 'non-editable area (content unchanged)');
  }
  if (originalSelection.isNotEmpty && rereadSelection.isEmpty) {
    return const VerifyResult(VerifyVerdict.pass, 'selection was replaced');
  }
  if (rereadSelection != originalSelection) return const VerifyResult(VerifyVerdict.pass, 'content changed');
  if (elementRole == 'AXWebArea' || elementRole == 'AXStaticText') {
    return VerifyResult(VerifyVerdict.fail, 'undetermined in $elementRole');
  }
  return verifyFallback == 'failure'
      ? const VerifyResult(VerifyVerdict.fail, 'undetermined; fallback failure')
      : const VerifyResult(VerifyVerdict.pass, 'undetermined; assuming success');
}

/// Which concrete insert path the native helper takes for [options].
enum InsertPath { keyboard, accessibility, clipboard }

InsertPath chooseInsertPath(ResolvedTextOperation options, {required bool hasElement}) => switch (options.insertMethod) {
      'keyboard' => InsertPath.keyboard,
      'ax' when hasElement => InsertPath.accessibility,
      _ => InsertPath.clipboard,
    };
