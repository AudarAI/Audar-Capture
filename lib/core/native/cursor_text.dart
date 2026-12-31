/// Text-window rules of the native `getCursorState` (SPEC N-3).
const cursorContextMaxUnits = 2048;

bool _isHigh(int c) => c >= 0xD800 && c <= 0xDBFF;
bool _isLow(int c) => c >= 0xDC00 && c <= 0xDFFF;

/// Up to 2048 UTF-16 units before the caret; a leading orphan low surrogate
/// (half of a pair cut by the window) is dropped.
String beforeCaretText(
  String value,
  int caret, [
  int max = cursorContextMaxUnits,
]) {
  final loc = caret.clamp(0, value.length);
  final n = loc < max ? loc : max;
  var s = value.substring(loc - n, loc);
  if (s.isNotEmpty && _isLow(s.codeUnitAt(0))) s = s.substring(1);
  return s;
}

/// Up to 2048 units after the selection end; a trailing orphan high surrogate
/// is dropped.
String afterCaretText(
  String value,
  int caret,
  int selectionLength, [
  int max = cursorContextMaxUnits,
]) {
  final start = (caret + selectionLength).clamp(0, value.length);
  final rest = value.length - start;
  var s = value.substring(start, start + (rest < max ? rest : max));
  if (s.isNotEmpty && _isHigh(s.codeUnitAt(s.length - 1))) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// Surrogate-safe truncation used for selection reads (`safeTruncate`).
String safeTruncate(String s, int max) {
  if (s.length <= max) return s;
  var end = max;
  if (end > 0 && _isHigh(s.codeUnitAt(end - 1))) end--;
  return s.substring(0, end);
}

/// Request defaults of `getCursorState` options.
const cursorStateRequestDefaults = {
  'includeEditable': true,
  'includeBeforeText': true,
  'includeAfterText': true,
  'includeUrl': false,
  'includeSelection': true,
  'elementTextMaxChars': 2048,
  'selectedTextMaxChars': 2048,
};

/// Field names of the `getCursorState` response `data`.
const cursorStateFields = [
  'selectedText',
  'beforeText',
  'afterText',
  'startIndex',
  'endIndex',
  'isEditable',
  'hasCursor', //
  'hasSelection',
  'windowCenterX',
  'windowCenterY',
  'appName',
  'appBundleId',
  'url',
  'windowX',
  'windowY',
  'windowWidth',
  'windowHeight',
  'elementX',
  'elementY',
  'elementWidth',
  'elementHeight',
  'elementTitle',
  'elementRole', 'elementDesc', 'elementText', 'debugInfo',
];
