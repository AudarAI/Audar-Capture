import '../js_compat.dart';

/// Voice modes recognised by the dictation controller.
abstract final class VoiceMode {
  static const dictation = 'dictation';
  static const handsFree = 'hands-free';
  static const handsFreeNoWake = 'hands-free-no-wake';
  static const customInstruction = 'custom-instruction';
  static const screenQuery = 'screen-query';
}

const middleResultModes = {
  VoiceMode.dictation,
  VoiceMode.handsFreeNoWake,
  VoiceMode.handsFree,
  VoiceMode.customInstruction,
};

/// Wire values for `start.context.wants_partial_results`.
abstract final class WantsPartialResults {
  static const unknown = -1;
  static const off = 0;
  static const on = 1;
}

/// Whether live partial transcripts are shown in the FloatBar (SPEC D-3).
/// Arguments are loosely typed and follow JS truthiness.
bool shouldShowDictationMiddleResult({
  Object? mode,
  Object? screenQueryActive,
  Object? settingEnabled,
}) {
  if (!jsTruthy(settingEnabled)) return false;
  if (jsTruthy(screenQueryActive)) return false;
  return middleResultModes.contains(mode);
}

/// Never returns [WantsPartialResults.unknown]; screen query always wants partials.
int wantsPartialResultsWireValue({
  Object? mode,
  Object? screenQueryActive,
  Object? settingEnabled,
}) {
  if (jsTruthy(screenQueryActive)) return WantsPartialResults.on;
  return shouldShowDictationMiddleResult(
        mode: mode,
        screenQueryActive: screenQueryActive,
        settingEnabled: settingEnabled,
      )
      ? WantsPartialResults.on
      : WantsPartialResults.off;
}
