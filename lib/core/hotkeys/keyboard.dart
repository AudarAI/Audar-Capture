import '../data/tables.g.dart';

/// macOS virtual key codes (Carbon `kVK_*`) used by defaults and blacklists.
abstract final class MacKey {
  static const a = 0, s = 1, f = 3, z = 6, x = 7, c = 8, v = 9, q = 12, w = 13;
  static const num1 = 18, num2 = 19, num3 = 20, num4 = 21, num6 = 22, num5 = 23;
  static const num9 = 25, num7 = 26, num8 = 28, o = 31, p = 35, n = 45, m = 46;
  static const tab = 48, space = 49, esc = 53;
  static const rightCommand = 54,
      leftCommand = 55,
      leftShift = 56,
      leftOption = 58;
  static const leftControl = 59,
      rightShift = 60,
      rightOption = 61,
      rightControl = 62;
  static const fn = 63;
  static const down = 125, up = 126;
}

/// Windows virtual-key codes (`VK_*`).
abstract final class WinKey {
  static const tab = 9, esc = 27;
  static const leftWin = 91, rightWin = 92;
  static const a = 65,
      c = 67,
      d = 68,
      e = 69,
      f = 70,
      l = 76,
      n = 78,
      o = 79,
      p = 80;
  static const r = 82, s = 83, v = 86, x = 88, y = 89, z = 90;
  static const f4 = 115;
  static const leftShift = 160,
      rightShift = 161,
      leftControl = 162,
      rightControl = 163;
  static const leftAlt = 164, rightAlt = 165;
  static int digit(int n) => 48 + n;
}

const unknownKeyFallbackPrefix = 'Key ';

String keyDisplayNameFor(int code, {required bool isMac}) =>
    (isMac ? macKeyDisplayNames : winKeyDisplayNames)[code] ??
    '$unknownKeyFallbackPrefix$code';

/// Names joined with `' + '` in the given order (no sorting) (SPEC H-2).
String shortcutDisplayName(List<int> codes, {required bool isMac}) =>
    codes.map((c) => keyDisplayNameFor(c, isMac: isMac)).join(' + ');
