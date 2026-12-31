import '../js_compat.dart';

String _escape(String s) =>
    s.replaceAll('\n', r'\n').replaceAll('\t', r'\t').replaceAll('\r', r'\r');

String _truncate(Object? text, int max) {
  if (!jsTruthy(text)) return 'null';
  final trimmed = jsTrim(text.toString());
  if (trimmed.isEmpty) return 'null';
  final escaped = _escape(trimmed);
  return escaped.length <= max ? escaped : '${escaped.substring(0, max)}...';
}

String _triState(Object? v) => v == true ? 'Yes' : (v == false ? 'No' : 'null');

String _orNull(Object? v) => jsTruthy(v) ? jsString(v) : 'null';

String _nullish(Object? v) =>
    (v == null || v is JsUndefined) ? 'null' : jsString(v);

/// Human-readable dump of a captured dictation context (debug tip / logs)
/// (SPEC M-3). [context] is the JSON-shaped context object.
String formatContextForDisplay(
  Map<String, Object?> context,
  Object? sessionId,
) {
  final lines = <String>[];
  final sid = jsTruthy(context['sessionId']) ? context['sessionId'] : sessionId;
  if (jsTruthy(sid)) lines.add('Session ID: ${jsString(sid)}');
  lines
    ..add('App: ${_orNull(context['appName'])}')
    ..add('Bundle ID: ${_orNull(context['appBundleId'])}');
  final cs = context['cursorState'];
  if (jsTruthy(cs) && cs is Map) {
    lines
      ..add('Editable: ${_triState(cs['isEditable'])}')
      ..add('Has Cursor: ${_triState(cs['hasCursor'])}')
      ..add('Has Selection: ${_triState(cs['hasSelection'])}')
      ..add('Selected: ${_truncate(cs['selectedText'], 50)}')
      ..add('Before: ${_truncate(cs['beforeText'], 50)}')
      ..add('After: ${_truncate(cs['afterText'], 50)}')
      ..add(
        'Window Center: (${_nullish(cs['windowCenterX'])}, ${_nullish(cs['windowCenterY'])})',
      );
    if (jsTruthy(cs['debugInfo'])) lines.add(jsString(cs['debugInfo']));
  } else {
    lines.add('Cursor State: null');
  }
  final tx = context['transcriptionText'];
  if (jsTruthy(tx)) {
    lines.add(
      '\nTranscription (len=${tx.toString().length}): ${_truncate(tx, 200)}',
    );
  }
  final fin = context['finalInsertedText'];
  if (jsTruthy(fin)) {
    lines.add(
      '\nFinal Insert (len=${fin.toString().length}): ${_truncate(fin, 200)}',
    );
  }
  return lines.join('\n');
}
