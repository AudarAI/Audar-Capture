import 'keyboard.dart';

enum HotkeyPlatform { mac, windows, linux }

class BlacklistEntry {
  const BlacklistEntry(this.keyCodes, this.reason);
  final List<int> keyCodes;
  final String reason;
}

const _cmd = MacKey.leftCommand, _shift = MacKey.leftShift;

/// System shortcuts that may not be used as triggers on macOS (SPEC H-3).
const macBlacklist = <BlacklistEntry>[
  BlacklistEntry([_shift], 'System modifier key'),
  BlacklistEntry([_cmd, MacKey.space], 'Spotlight Search'),
  BlacklistEntry([_cmd, _shift, MacKey.num4], 'Screenshot (Selection)'),
  BlacklistEntry([_cmd, _shift, MacKey.num3], 'Screenshot (Full Screen)'),
  BlacklistEntry([_cmd, _shift, MacKey.num5], 'Screenshot & Recording Options'),
  BlacklistEntry([_cmd, MacKey.tab], 'App Switcher'),
  BlacklistEntry([_cmd, MacKey.q], 'Quit App'),
  BlacklistEntry([_cmd, MacKey.m], 'Minimize Window'),
  BlacklistEntry([_cmd, MacKey.w], 'Close Window'),
  BlacklistEntry([_cmd, MacKey.leftOption, MacKey.esc], 'Force Quit'),
  BlacklistEntry([_cmd, MacKey.c], 'Copy'),
  BlacklistEntry([_cmd, MacKey.v], 'Paste'),
  BlacklistEntry([_cmd, MacKey.x], 'Cut'),
  BlacklistEntry([_cmd, MacKey.z], 'Undo'),
  BlacklistEntry([_cmd, _shift, MacKey.z], 'Redo'),
  BlacklistEntry([_cmd, MacKey.a], 'Select All'),
  BlacklistEntry([_cmd, MacKey.s], 'Save'),
  BlacklistEntry([_cmd, MacKey.o], 'Open'),
  BlacklistEntry([_cmd, MacKey.n], 'New'),
  BlacklistEntry([_cmd, MacKey.p], 'Print'),
  BlacklistEntry([_cmd, MacKey.f], 'Find'),
  BlacklistEntry([MacKey.leftControl, MacKey.up], 'Mission Control'),
  BlacklistEntry([MacKey.leftControl, MacKey.down], 'Application Windows'),
];

const _ctrl = WinKey.leftControl, _win = WinKey.leftWin, _alt = WinKey.leftAlt;

/// Windows equivalents. A bare Win key is intentionally *not* listed.
const windowsBlacklist = <BlacklistEntry>[
  BlacklistEntry([_ctrl], 'System modifier key'),
  BlacklistEntry([WinKey.leftShift], 'System modifier key'),
  BlacklistEntry([_alt], 'System modifier key'),
  BlacklistEntry([_win, WinKey.d], 'Show Desktop'),
  BlacklistEntry([_win, WinKey.e], 'File Explorer'),
  BlacklistEntry([_win, WinKey.l], 'Lock Screen'),
  BlacklistEntry([_win, WinKey.r], 'Run Dialog'),
  BlacklistEntry([_win, WinKey.x], 'Quick Link Menu'),
  BlacklistEntry([_win, WinKey.tab], 'Task View'),
  BlacklistEntry([_alt, WinKey.tab], 'Window Switcher'),
  BlacklistEntry([_alt, WinKey.f4], 'Close Window'),
  BlacklistEntry([_ctrl, WinKey.esc], 'Start Menu'),
  BlacklistEntry([_ctrl, WinKey.leftShift, WinKey.esc], 'Task Manager'),
  BlacklistEntry([_ctrl, WinKey.c], 'Copy'),
  BlacklistEntry([_ctrl, WinKey.v], 'Paste'),
  BlacklistEntry([_ctrl, WinKey.x], 'Cut'),
  BlacklistEntry([_ctrl, WinKey.z], 'Undo'),
  BlacklistEntry([_ctrl, WinKey.y], 'Redo'),
  BlacklistEntry([_ctrl, WinKey.a], 'Select All'),
  BlacklistEntry([_ctrl, WinKey.s], 'Save'),
  BlacklistEntry([_ctrl, WinKey.o], 'Open'),
  BlacklistEntry([_ctrl, WinKey.n], 'New'),
  BlacklistEntry([_ctrl, WinKey.p], 'Print'),
  BlacklistEntry([_ctrl, WinKey.f], 'Find'),
];

List<BlacklistEntry> blacklistFor(HotkeyPlatform p) => switch (p) {
      HotkeyPlatform.mac => macBlacklist,
      HotkeyPlatform.windows => windowsBlacklist,
      HotkeyPlatform.linux => const [],
    };

/// Sorted, length-sensitive comparison (no de-duplication).
bool areKeyCodesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  final sa = [...a]..sort();
  final sb = [...b]..sort();
  for (var i = 0; i < sa.length; i++) {
    if (sa[i] != sb[i]) return false;
  }
  return true;
}

/// Exact-set match against the platform blacklist; subsets/supersets pass.
BlacklistEntry? checkHotkeyBlacklist(List<int> codes, HotkeyPlatform p) {
  for (final e in blacklistFor(p)) {
    if (areKeyCodesEqual(codes, e.keyCodes)) return e;
  }
  return null;
}

/// A bare blacklisted modifier is allowed when combined with a mouse button.
BlacklistEntry? blacklistEntryForBinding(List<int> keyCodes, List<int> mouseButtons, HotkeyPlatform p) {
  if (keyCodes.isEmpty) return null;
  final hit = checkHotkeyBlacklist(keyCodes, p);
  if (hit == null) return null;
  if (hit.keyCodes.length == 1 && mouseButtons.isNotEmpty) return null;
  return hit;
}
