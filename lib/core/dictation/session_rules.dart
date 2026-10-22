import 'dart:math' as math;

import '../js_compat.dart';

/// Timing constants of the hold-to-talk controller (evidence 01 §5.3).
abstract final class DictationTiming {
  /// The original's comment says 300 ms; the shipped value is 10 ms.
  static const pressHold = Duration(milliseconds: 10);
  static const secondPress = Duration(milliseconds: 300);
  static const stopDelay = Duration(milliseconds: 200);
  static const minAudio = Duration(milliseconds: 700);
  static const releaseWatchdog = Duration(milliseconds: 500);
  static const finishIdle = Duration(seconds: 30);
  static const finishMax = Duration(seconds: 120);
  static const sentAudioLookback = Duration(seconds: 45);
}

/// SPEC D-2.
bool isAccidentalKeyPress({required int pressedAtMs, required int releasedAtMs, required int sessionLifeMs}) {
  final kp = (pressedAtMs == 0 || releasedAtMs == 0) ? 0 : releasedAtMs - pressedAtMs;
  const t = 700;
  return (kp > 0 && kp < t) || sessionLifeMs < t;
}

/// SPEC S-8: concatenation of all `insert` action values, or null if none.
String? finalInsertedText(Iterable<Map<String, Object?>> actions) {
  String? out;
  for (final a in actions) {
    if (a['type'] != 'insert') continue;
    final v = a['value'];
    out = (out ?? '') + (v is String ? v : '');
  }
  return out;
}

/// `T_conn = max(ping*3 + 2000, 10000)` (SPEC S-3).
int flowConnTimeoutMs(int pingIntervalMs) => math.max(pingIntervalMs * 3 + 2000, 10000);

/// Upper bound of the reconnect delay for attempt [n] (1-based) (SPEC S-4).
/// Attempts 1–3 are a fixed 1000 ms; later ones draw uniformly in [0, ceiling].
int reconnectCeilingMs(int n) => n <= 3 ? 1000 : math.min(1000 * math.pow(2, n - 3).toInt(), 30000);

int reconnectDelayMs(int n, math.Random random) {
  if (n <= 3) return 1000;
  return random.nextInt(reconnectCeilingMs(n) + 1);
}

/// SPEC D-5. The captured text after an insert equals the pre-insert field
/// (or is empty), meaning the app cleared/reset the field.
bool isFieldResetCapture(String before, String after, String captured) {
  String collapse(String s) => jsTrim(jsCollapseWs(s));
  final c = collapse(captured);
  return c.isEmpty || c == collapse(before + after);
}

final RegExp _blank = RegExp('^[\\s\\u0085\\u200B\\u200C\\u200D\\u2060]*\$', unicode: true);

/// Selections made only of whitespace / zero-width characters are ignored.
bool isBlankSelection(String text) => _blank.hasMatch(text);
