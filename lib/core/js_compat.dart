/// Small helpers that reproduce JavaScript semantics where Dart differs.
///
/// The original client is JavaScript; several observable behaviours depend on
/// JS-specific rules (what counts as whitespace, `Number()` coercion,
/// truthiness). Keeping them in one place makes the ports explicit.
library;

/// Marker for a JavaScript `undefined` that must stay distinct from `null`.
class JsUndefined {
  const JsUndefined._();
  @override
  String toString() => 'undefined';
}

const undefined = JsUndefined._();

/// Dart's [RegExp] uses ECMAScript syntax, so `\s` matches the same set as JS.
final RegExp _leadingWs = RegExp(r'^\s+');
final RegExp _trailingWs = RegExp(r'\s+$');
final RegExp _anyWsRun = RegExp(r'\s+');

/// JS `String.prototype.trim`. Unlike Dart's `trim()`, U+0085 is *not* stripped.
String jsTrim(String s) => s.replaceFirst(_leadingWs, '').replaceFirst(_trailingWs, '');

/// JS `String.prototype.trimEnd`.
String jsTrimEnd(String s) => s.replaceFirst(_trailingWs, '');

/// `s.replace(/\s+/g, ' ')`.
String jsCollapseWs(String s) => s.replaceAll(_anyWsRun, ' ');

/// JS truthiness.
bool jsTruthy(Object? v) {
  if (v == null || v is JsUndefined) return false;
  if (v is bool) return v;
  if (v is num) return v != 0 && !v.isNaN;
  if (v is String) return v.isNotEmpty;
  return true;
}

/// `a ?? b` where `undefined` also counts as nullish.
T? jsNullish<T>(Object? v, T? fallback) => (v == null || v is JsUndefined) ? fallback : v as T?;

final RegExp _decimal = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');
final RegExp _radix = RegExp(r'^0([xXoObB])([0-9a-fA-F]+)$');

/// JS `Number(value)` for strings, numbers, booleans and null.
double jsNumber(Object? v) {
  if (v == null) return 0;
  if (v is JsUndefined) return double.nan;
  if (v is bool) return v ? 1 : 0;
  if (v is num) return v.toDouble();
  if (v is! String) return double.nan;
  final s = jsTrim(v);
  if (s.isEmpty) return 0;
  switch (s) {
    case 'Infinity':
    case '+Infinity':
      return double.infinity;
    case '-Infinity':
      return double.negativeInfinity;
  }
  final r = _radix.firstMatch(s);
  if (r != null) {
    final base = switch (r.group(1)!.toLowerCase()) { 'x' => 16, 'o' => 8, _ => 2 };
    final n = BigInt.tryParse(r.group(2)!, radix: base);
    return n == null ? double.nan : n.toDouble();
  }
  if (_decimal.hasMatch(s)) return double.parse(s);
  return double.nan;
}

/// JS `Number.isInteger`.
bool jsIsInteger(Object? v) => v is int || (v is double && v.isFinite && v == v.truncateToDouble());

/// JS `Math.round` (rounds .5 towards +∞).
num jsRound(num v) => (v + 0.5).floorToDouble();

/// JS `String(value)` for the primitive values that reach string templates.
String jsString(Object? v) {
  if (v == null) return 'null';
  if (v is JsUndefined) return 'undefined';
  if (v is double) {
    if (v.isNaN) return 'NaN';
    if (v.isInfinite) return v > 0 ? 'Infinity' : '-Infinity';
    if (v == v.truncateToDouble() && v.abs() < 1e21) return v.toInt().toString();
  }
  return v.toString();
}

/// `typeof v === 'object' && v !== null` (arrays included).
bool jsIsObject(Object? v) => v is Map || v is List;

/// JS `Array.prototype.slice(start, [end])` semantics for strings.
String jsSlice(String s, int start, [int? end]) {
  final len = s.length;
  int norm(int i) => i < 0 ? (len + i).clamp(0, len) : i.clamp(0, len);
  final a = norm(start);
  final b = end == null ? len : norm(end);
  return a >= b ? '' : s.substring(a, b);
}
