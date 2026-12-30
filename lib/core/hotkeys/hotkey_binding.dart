import 'dart:convert';

import '../js_compat.dart';
import '../js_json.dart';

const mouseButtonCodeBase = 0x10000;
const mouseButtonLeft = 0;
const mouseButtonRight = 1;
const mouseButtonMiddle = 2;
const mouseButtonBack = 3;
const mouseButtonForward = 4;
const mouseButtonMax = 31;
const supportedMouseButtons = [
  mouseButtonMiddle,
  mouseButtonBack,
  mouseButtonForward,
];

/// A key chord plus optional mouse buttons that triggers a feature (SPEC H-1).
class HotkeyBinding {
  HotkeyBinding([
    List<int> keyCodes = const [],
    List<int> mouseButtons = const [],
  ]) : keyCodes = List.unmodifiable(keyCodes),
       mouseButtons = List.unmodifiable(mouseButtons);

  final List<int> keyCodes;
  final List<int> mouseButtons;

  bool get isEmpty => keyCodes.isEmpty && mouseButtons.isEmpty;

  Map<String, Object?> toJson() => {
    'keyCodes': keyCodes,
    'mouseButtons': mouseButtons,
  };

  @override
  String toString() => 'HotkeyBinding($keyCodes, $mouseButtons)';
}

int mouseButtonToCode(int button) => mouseButtonCodeBase + button;
int codeToMouseButton(int code) => code - mouseButtonCodeBase;
bool isMouseButtonCode(int code) => code >= mouseButtonCodeBase;

/// i18n key (and params) for a mouse button label.
({String key, Map<String, String>? params}) mouseButtonLabelKey(int button) {
  const named = ['left', 'right', 'middle', 'back', 'forward'];
  if (button >= 0 && button < named.length) {
    return (
      key: 'settings.shortcuts.mouseTrigger.${named[button]}',
      params: null,
    );
  }
  return (
    key: 'settings.shortcuts.bindings.mouseButtonN',
    params: {'index': '${button + 1}'},
  );
}

List<int> _dedup(Iterable<int> codes) {
  final seen = <int>{};
  return [
    for (final c in codes)
      if (seen.add(c)) c,
  ];
}

/// Key codes plus encoded mouse buttons, de-duplicated and sorted ascending.
List<int> bindingCodes(HotkeyBinding b) =>
    _dedup([...b.keyCodes, ...b.mouseButtons.map(mouseButtonToCode)])..sort();

/// Set equality, except that differing *raw* lengths are unequal even when the
/// de-duplicated sets match (`[1,1]` ≠ `[1]`).
bool codeSetsEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  final sa = _dedup(a)..sort();
  final sb = _dedup(b)..sort();
  if (sa.length != sb.length) return false;
  for (var i = 0; i < sa.length; i++) {
    if (sa[i] != sb[i]) return false;
  }
  return true;
}

bool bindingsEqual(HotkeyBinding a, HotkeyBinding b) =>
    codeSetsEqual(bindingCodes(a), bindingCodes(b));

List<int> _sanitizeCodes(Object? v) {
  if (v is! List) return [];
  return _dedup([
    for (final e in v)
      if (e is num && jsIsInteger(e)) e.toInt(),
  ]);
}

/// Accepts arbitrary decoded JSON. Drops malformed, empty and duplicate
/// bindings while keeping order. No length cap is applied here.
List<HotkeyBinding> normalizeBindings(Object? raw) {
  if (raw is! List) return [];
  final out = <HotkeyBinding>[];
  for (final e in raw) {
    final Object? keys;
    final Object? mouse;
    if (e is HotkeyBinding) {
      keys = e.keyCodes;
      mouse = e.mouseButtons;
    } else if (e is Map) {
      keys = e['keyCodes'];
      mouse = e['mouseButtons'];
    } else if (e is List) {
      keys = null;
      mouse = null;
    } else {
      continue;
    }
    final b = HotkeyBinding(_sanitizeCodes(keys), _sanitizeCodes(mouse));
    if (b.isEmpty) continue;
    if (out.any((k) => bindingsEqual(k, b))) continue;
    out.add(b);
  }
  return out;
}

List<HotkeyBinding> parseBindings(String? json) {
  if (json == null || json.isEmpty) return [];
  try {
    return normalizeBindings(jsonDecode(json));
  } catch (_) {
    return [];
  }
}

String serializeBindings(Object? bindings) =>
    jsJsonStringify([for (final b in normalizeBindings(bindings)) b.toJson()]);

List<int> primaryKeyCodes(List<HotkeyBinding> bindings) {
  for (final b in bindings) {
    if (b.keyCodes.isNotEmpty) return [...b.keyCodes];
  }
  return [];
}

/// Mouse buttons of mouse-only bindings, first-seen order.
List<int> allMouseButtons(List<HotkeyBinding> bindings) => _dedup([
  for (final b in bindings)
    if (b.keyCodes.isEmpty) ...b.mouseButtons,
]);

String bindingHotkeyId(String prefix, int index) => '$prefix#$index';

String hotkeyIdPrefix(String id) {
  final i = id.lastIndexOf('#');
  return i < 0 ? id : id.substring(0, i);
}

/// Index after the last `#`, parsed with JS `Number()` rules; 0 when absent or
/// not a non-negative integer (so `'x#'` → 0 and `'x# 2'` → 2).
int hotkeyIdIndex(String id) {
  final i = id.lastIndexOf('#');
  if (i < 0) return 0;
  final n = jsNumber(id.substring(i + 1));
  return jsIsInteger(n) && n >= 0 ? n.toInt() : 0;
}
