import 'blacklist.dart';
import 'keyboard.dart';

const defaultMaxBindings = 3;
const customInstructionPrefix = 'custom_instruction_';

class HotkeyFeature {
  const HotkeyFeature({
    required this.id,
    required this.bindingsKey,
    required this.legacyKey,
    this.legacyMouseKey,
    required this.nativeIdPrefix,
    required this.i18nKey,
  });

  final String id;
  final String bindingsKey;
  final String legacyKey;
  final String? legacyMouseKey;
  final String nativeIdPrefix;
  final String i18nKey;
  int get maxBindings => defaultMaxBindings;
  bool get supportsMouse => true;
}

/// Registry order matters: the first conflicting feature is reported (SPEC H-4).
const hotkeyFeatures = <HotkeyFeature>[
  HotkeyFeature(
      id: 'dictation',
      bindingsKey: 'dictationBindings',
      legacyKey: 'dictationShortcut',
      nativeIdPrefix: 'voicemode:dictation',
      i18nKey: 'settings.shortcuts.voiceTrigger.title'),
  HotkeyFeature(
      id: 'handsFree',
      bindingsKey: 'handsFreeBindings',
      legacyKey: 'handsFree',
      nativeIdPrefix: 'voicemode:hands-free',
      i18nKey: 'settings.shortcuts.voiceTrigger.agentMode'),
  HotkeyFeature(
      id: 'handsFreeNoWake',
      bindingsKey: 'handsFreeNoWakeBindings',
      legacyKey: 'handsFreeNoWake',
      legacyMouseKey: 'handsFreeMouseButtons',
      nativeIdPrefix: 'voicemode:hands-free-no-wake',
      i18nKey: 'settings.shortcuts.voiceTrigger.handsFreeNoWakeMode'),
  HotkeyFeature(
      id: 'screenQuery',
      bindingsKey: 'screenQueryBindings',
      legacyKey: 'screenQueryShortcut',
      nativeIdPrefix: 'voicemode:screen-query',
      i18nKey: 'settings.shortcuts.screenQuery.title'),
  HotkeyFeature(
      id: 'clipboardPanel',
      bindingsKey: 'clipboardPanelBindings',
      legacyKey: 'clipboardPanelShortcut',
      nativeIdPrefix: 'clipboardManager:togglePanel',
      i18nKey: 'settings.clipboard.title'),
  HotkeyFeature(
      id: 'clipboardScreenshot',
      bindingsKey: 'screenshotBindings',
      legacyKey: 'screenshotShortcut',
      nativeIdPrefix: 'clipboardManager:screenshot',
      i18nKey: 'settings.clipboard.screenshotHotkey.title'),
  HotkeyFeature(
      id: 'clipboardScrollCapture',
      bindingsKey: 'scrollCaptureBindings',
      legacyKey: 'scrollCaptureShortcut',
      nativeIdPrefix: 'clipboardManager:scrollCapture',
      i18nKey: 'settings.clipboard.scrollCaptureHotkey.title'),
  HotkeyFeature(
      id: 'clipboardScreenRecording',
      bindingsKey: 'screenRecordingBindings',
      legacyKey: 'screenRecordingShortcut',
      nativeIdPrefix: 'clipboardManager:screenRecording',
      i18nKey: 'settings.clipboard.recordingHotkey.title'),
  HotkeyFeature(
      id: 'selectionTranslatePopup',
      bindingsKey: 'selectionTranslatePopupBindings',
      legacyKey: 'selectionTranslatePopupShortcut',
      nativeIdPrefix: 'translation:popupTranslate',
      i18nKey: 'settings.translation.popupHotkey'),
  HotkeyFeature(
      id: 'selectionTranslateReplace',
      bindingsKey: 'selectionTranslateReplaceBindings',
      legacyKey: 'selectionTranslateReplaceShortcut',
      nativeIdPrefix: 'translation:replaceTranslate',
      i18nKey: 'settings.translation.replaceHotkey'),
];

HotkeyFeature? hotkeyFeature(String id) {
  for (final f in hotkeyFeatures) {
    if (f.id == id) return f;
  }
  return null;
}

HotkeyFeature? featureByNativePrefix(String prefix) {
  for (final f in hotkeyFeatures) {
    if (f.nativeIdPrefix == prefix) return f;
  }
  return null;
}

/// Seed key codes used when nothing is stored for a feature.
List<int> defaultKeyCodes(String featureId, HotkeyPlatform p) {
  final mac = p == HotkeyPlatform.mac;
  final win = p == HotkeyPlatform.windows;
  List<int> clip(int macKey, int winKey) => mac
      ? [MacKey.leftShift, MacKey.leftCommand, macKey]
      : [WinKey.leftShift, WinKey.leftControl, winKey];
  return switch (featureId) {
    'dictation' => mac ? [MacKey.fn] : (win ? [WinKey.rightAlt] : [WinKey.leftControl]),
    'screenQuery' => mac ? [MacKey.leftControl, MacKey.leftOption] : const [],
    'clipboardPanel' => clip(MacKey.v, WinKey.v),
    'clipboardScreenshot' => clip(MacKey.a, WinKey.a),
    'clipboardScrollCapture' => clip(MacKey.s, WinKey.s),
    'clipboardScreenRecording' => clip(15 /* R */, WinKey.r),
    _ => const [],
  };
}

/// Opt+1…9 on mac, RCtrl+1…9 on Windows, for custom-instruction presets.
const _macDigitKeys = {
  1: MacKey.num1,
  2: MacKey.num2,
  3: MacKey.num3,
  4: MacKey.num4,
  5: MacKey.num5,
  6: MacKey.num6,
  7: MacKey.num7,
  8: MacKey.num8,
  9: MacKey.num9,
};

({List<int> keyCodes, String display})? presetHotkeyInfo(String code, HotkeyPlatform p) {
  final m = RegExp(r'^option_([1-9])$').firstMatch(code);
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  return p == HotkeyPlatform.mac
      ? (keyCodes: [MacKey.leftOption, _macDigitKeys[n]!], display: 'Opt + $n')
      : (keyCodes: [WinKey.rightControl, WinKey.digit(n)], display: 'RCtrl + $n');
}
