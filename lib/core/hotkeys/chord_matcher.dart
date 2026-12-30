/// Models the native hotkey tap's exact-set chord matching (SPEC N-4), so the
/// behaviour can be reproduced and tested without a global event tap.
library;

/// macOS keycodes the native tap treats specially.
const fnKeyCode = 63;
const globeKeyCode = 179;

enum HotkeyEdge { pressed, released }

class HotkeyTrigger {
  const HotkeyTrigger(this.hotkeyId, this.edge, this.timestampMs);
  final String hotkeyId;
  final HotkeyEdge edge;
  final int timestampMs;

  @override
  String toString() => '$hotkeyId:${edge.name}';
}

/// Registered chords, keyed by the set of codes (mouse buttons pre-encoded as
/// `0x10000 + button`, matching `onUpdateHotkeys`).
class ChordMatcher {
  ChordMatcher(Map<String, Set<int>> hotkeys)
    : _hotkeys = {
        for (final e in hotkeys.entries) e.key: {...e.value},
      };

  final Map<String, Set<int>> _hotkeys;
  final Set<int> _pressed = {};
  final Set<String> _triggered = {};

  Set<int> get pressedKeys => {..._pressed};
  Set<String> get activeHotkeys => {..._triggered};

  bool _setEquals(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  /// A key/mouse press. On a press edge the current pressed set is matched
  /// exactly (order-independent, no extra keys, no timing window); a newly
  /// matched chord emits one `pressed`.
  List<HotkeyTrigger> press(int code, int timestampMs) {
    _pressed.add(code);
    final out = <HotkeyTrigger>[];
    for (final e in _hotkeys.entries) {
      if (_triggered.contains(e.key)) continue;
      if (_setEquals(_pressed, e.value)) {
        _triggered.add(e.key);
        out.add(HotkeyTrigger(e.key, HotkeyEdge.pressed, timestampMs));
      }
    }
    return out;
  }

  /// A key/mouse release. Any active chord whose set is no longer a subset of
  /// the pressed keys emits `released`.
  List<HotkeyTrigger> release(int code, int timestampMs) {
    _pressed.remove(code);
    final out = <HotkeyTrigger>[];
    for (final id in _triggered.toList()) {
      final set = _hotkeys[id];
      if (set == null || !_pressed.containsAll(set)) {
        _triggered.remove(id);
        out.add(HotkeyTrigger(id, HotkeyEdge.released, timestampMs));
      }
    }
    return out;
  }

  /// Whether [code] belongs to any registered chord (i.e. the tap would
  /// consider swallowing it).
  bool isRelevant(int code) => _hotkeys.values.any((s) => s.contains(code));

  /// The tap swallows an event when it belongs to an active chord or just
  /// triggered one.
  bool shouldSwallow(int code) =>
      _triggered.any((id) => _hotkeys[id]!.contains(code));

  void reset() {
    _pressed.clear();
    _triggered.clear();
  }
}

/// With Fn suppression on, the tap swallows the Fn and globe keys so the
/// system emoji/dictation action never fires.
bool suppressesFnKey(int code, {required bool suppressionEnabled}) =>
    suppressionEnabled && (code == fnKeyCode || code == globeKeyCode);
