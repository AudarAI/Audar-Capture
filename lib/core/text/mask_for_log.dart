import '../js_compat.dart';

/// Shortens user text before it is logged: whitespace is collapsed, then only
/// [head] leading (and optionally [tail] trailing) characters are kept (SPEC M-1).
String maskForLog(Object? text, {int? head, int? tail}) {
  if (!jsTruthy(text)) return '';
  final flat = jsTrim(jsCollapseWs(jsString(text)));
  final h = head ?? 24;
  final t = tail ?? 0;
  if (flat.length <= h + t) return flat;
  if (t > 0) return '${jsSlice(flat, 0, h)}***${jsSlice(flat, -t)}';
  return '${jsSlice(flat, 0, h)}***';
}
