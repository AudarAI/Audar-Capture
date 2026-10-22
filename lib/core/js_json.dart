import 'js_compat.dart';

/// `JSON.stringify` with JavaScript's exact escaping rules (lower-case `\u00xx`
/// for control characters, escaped lone surrogates, integral doubles without
/// a trailing `.0`, `undefined` members omitted).
String jsJsonStringify(Object? value) {
  final sb = StringBuffer();
  _write(sb, value);
  return sb.toString();
}

void _write(StringBuffer sb, Object? v) {
  if (v == null || v is JsUndefined) {
    sb.write('null');
  } else if (v is bool) {
    sb.write(v);
  } else if (v is num) {
    sb.write(v.isFinite ? jsString(v) : 'null');
  } else if (v is String) {
    _writeString(sb, v);
  } else if (v is List) {
    sb.write('[');
    for (var i = 0; i < v.length; i++) {
      if (i > 0) sb.write(',');
      final e = v[i];
      _write(sb, e is JsUndefined ? null : e);
    }
    sb.write(']');
  } else if (v is Map) {
    sb.write('{');
    var first = true;
    v.forEach((k, e) {
      if (e is JsUndefined) return;
      if (!first) sb.write(',');
      first = false;
      _writeString(sb, k.toString());
      sb.write(':');
      _write(sb, e);
    });
    sb.write('}');
  } else {
    throw ArgumentError('Unsupported JSON value: ${v.runtimeType}');
  }
}

void _writeString(StringBuffer sb, String s) {
  sb.write('"');
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    switch (c) {
      case 0x22:
        sb.write(r'\"');
      case 0x5C:
        sb.write(r'\\');
      case 0x08:
        sb.write(r'\b');
      case 0x0C:
        sb.write(r'\f');
      case 0x0A:
        sb.write(r'\n');
      case 0x0D:
        sb.write(r'\r');
      case 0x09:
        sb.write(r'\t');
      default:
        if (c < 0x20) {
          sb.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
        } else if (c >= 0xD800 && c <= 0xDBFF) {
          final next = i + 1 < s.length ? s.codeUnitAt(i + 1) : 0;
          if (next >= 0xDC00 && next <= 0xDFFF) {
            sb.writeCharCode(c);
            sb.writeCharCode(next);
            i++;
          } else {
            sb.write('\\u${c.toRadixString(16)}');
          }
        } else if (c >= 0xDC00 && c <= 0xDFFF) {
          sb.write('\\u${c.toRadixString(16)}');
        } else {
          sb.writeCharCode(c);
        }
    }
  }
  sb.write('"');
}
