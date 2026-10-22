/// English strings for the i18n keys the app displays. Missing keys fall back
/// to the key itself, like the original's `t()`.
const Map<String, String> _en = {
  'settings.shortcuts.voiceTrigger.title': 'Dictation',
  'settings.shortcuts.voiceTrigger.agentMode': 'Hands-free mode',
  'settings.shortcuts.voiceTrigger.handsFreeNoWakeMode': 'Hands-free (no wake)',
  'settings.shortcuts.screenQuery.title': 'Screen query',
  'settings.clipboard.title': 'Clipboard panel',
  'settings.clipboard.screenshotHotkey.title': 'Screenshot',
  'settings.clipboard.scrollCaptureHotkey.title': 'Scrolling capture',
  'settings.clipboard.recordingHotkey.title': 'Screen recording',
  'settings.translation.popupHotkey': 'Translate selection (popup)',
  'settings.translation.replaceHotkey': 'Translate selection (replace)',
  'settings.shortcuts.mouseTrigger.left': 'Left click',
  'settings.shortcuts.mouseTrigger.right': 'Right click',
  'settings.shortcuts.mouseTrigger.middle': 'Middle click',
  'settings.shortcuts.mouseTrigger.back': 'Mouse back',
  'settings.shortcuts.mouseTrigger.forward': 'Mouse forward',
  'shortcuts.validation.emptyShortcut': 'Please press at least one key',
  'shortcuts.validation.systemConflict': 'This shortcut conflicts with system shortcuts or is reserved',
  'shortcuts.validation.internalConflict': 'This shortcut conflicts with [{{mode}}]',
};

String tr(String key, [Map<String, String> params = const {}]) {
  final s = _en[key] ?? key;
  return s.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) => params[m.group(1)] ?? m.group(0)!);
}
