import 'package:flutter/services.dart';

import '../core/hotkeys/keyboard.dart';

typedef _Codes = (int mac, int win);

const _letters = [
  (PhysicalKeyboardKey.keyA, 0),
  (PhysicalKeyboardKey.keyB, 11),
  (PhysicalKeyboardKey.keyC, 8), //
  (PhysicalKeyboardKey.keyD, 2),
  (PhysicalKeyboardKey.keyE, 14),
  (PhysicalKeyboardKey.keyF, 3),
  (PhysicalKeyboardKey.keyG, 5),
  (PhysicalKeyboardKey.keyH, 4),
  (PhysicalKeyboardKey.keyI, 34),
  (PhysicalKeyboardKey.keyJ, 38),
  (PhysicalKeyboardKey.keyK, 40),
  (PhysicalKeyboardKey.keyL, 37),
  (PhysicalKeyboardKey.keyM, 46),
  (PhysicalKeyboardKey.keyN, 45),
  (PhysicalKeyboardKey.keyO, 31),
  (PhysicalKeyboardKey.keyP, 35),
  (PhysicalKeyboardKey.keyQ, 12),
  (PhysicalKeyboardKey.keyR, 15),
  (PhysicalKeyboardKey.keyS, 1),
  (PhysicalKeyboardKey.keyT, 17),
  (PhysicalKeyboardKey.keyU, 32),
  (PhysicalKeyboardKey.keyV, 9),
  (PhysicalKeyboardKey.keyW, 13),
  (PhysicalKeyboardKey.keyX, 7),
  (PhysicalKeyboardKey.keyY, 16), (PhysicalKeyboardKey.keyZ, 6),
];

const _digits = [
  (PhysicalKeyboardKey.digit0, 29),
  (PhysicalKeyboardKey.digit1, 18),
  (PhysicalKeyboardKey.digit2, 19), //
  (PhysicalKeyboardKey.digit3, 20),
  (PhysicalKeyboardKey.digit4, 21),
  (PhysicalKeyboardKey.digit5, 23),
  (PhysicalKeyboardKey.digit6, 22),
  (PhysicalKeyboardKey.digit7, 26),
  (PhysicalKeyboardKey.digit8, 28),
  (PhysicalKeyboardKey.digit9, 25),
];

const _fKeys = [
  (PhysicalKeyboardKey.f1, 122),
  (PhysicalKeyboardKey.f2, 120),
  (PhysicalKeyboardKey.f3, 99), //
  (PhysicalKeyboardKey.f4, 118),
  (PhysicalKeyboardKey.f5, 96),
  (PhysicalKeyboardKey.f6, 97),
  (PhysicalKeyboardKey.f7, 98),
  (PhysicalKeyboardKey.f8, 100),
  (PhysicalKeyboardKey.f9, 101),
  (PhysicalKeyboardKey.f10, 109),
  (PhysicalKeyboardKey.f11, 103),
  (PhysicalKeyboardKey.f12, 111),
];

/// Physical key → (mac kVK code, Windows VK code) for the in-app shortcut
/// recorder: modifiers, letters, digits, F1–F12 and common keys.
final Map<PhysicalKeyboardKey, _Codes> _table = {
  PhysicalKeyboardKey.fn: (MacKey.fn, -1),
  PhysicalKeyboardKey.metaLeft: (MacKey.leftCommand, WinKey.leftWin),
  PhysicalKeyboardKey.metaRight: (MacKey.rightCommand, WinKey.rightWin),
  PhysicalKeyboardKey.shiftLeft: (MacKey.leftShift, WinKey.leftShift),
  PhysicalKeyboardKey.shiftRight: (MacKey.rightShift, WinKey.rightShift),
  PhysicalKeyboardKey.altLeft: (MacKey.leftOption, WinKey.leftAlt),
  PhysicalKeyboardKey.altRight: (MacKey.rightOption, WinKey.rightAlt),
  PhysicalKeyboardKey.controlLeft: (MacKey.leftControl, WinKey.leftControl),
  PhysicalKeyboardKey.controlRight: (MacKey.rightControl, WinKey.rightControl),
  PhysicalKeyboardKey.space: (MacKey.space, 32),
  PhysicalKeyboardKey.tab: (MacKey.tab, WinKey.tab),
  PhysicalKeyboardKey.escape: (MacKey.esc, WinKey.esc),
  PhysicalKeyboardKey.enter: (36, 13),
  PhysicalKeyboardKey.backspace: (51, 8),
  PhysicalKeyboardKey.arrowLeft: (123, 37),
  PhysicalKeyboardKey.arrowRight: (124, 39),
  PhysicalKeyboardKey.arrowDown: (MacKey.down, 40),
  PhysicalKeyboardKey.arrowUp: (MacKey.up, 38),
  for (final (i, (k, mac)) in _letters.indexed) k: (mac, 65 + i),
  for (final (i, (k, mac)) in _digits.indexed) k: (mac, 48 + i),
  for (final (i, (k, mac)) in _fKeys.indexed) k: (mac, 112 + i),
};

/// Platform key code for [key], or null when unsupported on that platform.
int? platformKeyCode(PhysicalKeyboardKey key, {required bool isMac}) {
  final r = _table[key];
  if (r == null) return null;
  final code = isMac ? r.$1 : r.$2;
  return code < 0 ? null : code;
}
