import '../js_compat.dart';

const selectionContextMaxCharsPerSide = 1000;

class SelectionContext {
  const SelectionContext({this.before, this.after, this.app, this.url});
  final String? before;
  final String? after;
  final String? app;
  final String? url;
}

String _tail(String s, int max) =>
    s.length <= max ? s : s.substring(s.length - max);
String _head(String s, int max) => s.length <= max ? s : s.substring(0, max);

Map<String, Object?>? _contextBody(SelectionContext? c) {
  if (c == null) return null;
  final before = _tail(c.before ?? '', selectionContextMaxCharsPerSide);
  final after = _head(c.after ?? '', selectionContextMaxCharsPerSide);
  final body = <String, Object?>{
    if (jsTrim(before).isNotEmpty) 'before': before,
    if (jsTrim(after).isNotEmpty) 'after': after,
    if (jsTruthy(c.app)) 'app': c.app,
    if (jsTruthy(c.url)) 'url': c.url,
  };
  return body.isEmpty ? null : body;
}

/// Body of `POST /api/voice-realtime/translate` (SPEC M-12).
Map<String, Object?> buildSelectionTranslateRequest({
  required String text,
  required String targetLang,
  String? fallbackTargetLang,
  SelectionContext? context,
  required String mode,
  required String requestId,
}) {
  final ctx = _contextBody(context);
  return {
    'text': text,
    'target_lang': targetLang,
    'mode': mode,
    'request_id': requestId,
    if (jsTruthy(fallbackTargetLang) && fallbackTargetLang != targetLang)
      'fallback_target_lang': fallbackTargetLang,
    'context': ?ctx,
  };
}

String? parseSelectionTranslateResponse(Object? data) {
  if (data is! Map || data['status'] != 0) return null;
  final t = data['translation'];
  return t is String && jsTrim(t).isNotEmpty ? t : null;
}

({num status, String errorKey, String detail})? parseSelectionTranslateError(
  Object? data,
) {
  if (data is! Map) return null;
  final s = data['status'];
  if (s is! num || s == 0) return null;
  final k = data['error_key'], d = data['detail'];
  return (
    status: s,
    errorKey: k is String ? k : '',
    detail: d is String ? d : '',
  );
}
