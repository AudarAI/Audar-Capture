import '../js_compat.dart';

/// Speaker label the ASR uses for hallucinated segments; never exported.
const hallucinationSpeaker = 'Hallucination';

/// A meeting transcript segment. Fields stay loosely typed: the exporter
/// coerces timestamps leniently (numeric strings accepted).
class TranscriptSegment {
  const TranscriptSegment({this.speaker, this.text, this.start, this.end});
  final String? speaker;
  final String? text;
  final Object? start;
  final Object? end;
}

int _coerceMs(Object? ms) {
  final v = ms is num ? ms.toDouble() : jsNumber(ms);
  if (!v.isFinite) return 0;
  final t = v.truncate();
  return t < 0 ? 0 : t;
}

String _pad(int n, [int w = 2]) => n.toString().padLeft(w, '0');

String _hms(int totalSec) =>
    '${_pad(totalSec ~/ 3600)}:${_pad(totalSec % 3600 ~/ 60)}:${_pad(totalSec % 60)}';

/// TXT rounds half-up to whole seconds.
String _txtTimestamp(Object? ms) => _hms((_coerceMs(ms) + 500) ~/ 1000);

/// SRT floors to seconds and keeps milliseconds.
String _srtClock(Object? ms) {
  final v = _coerceMs(ms);
  return '${_hms(v ~/ 1000)},${_pad(v % 1000, 3)}';
}

/// Alias lookup: per-index alias first, then per-label alias, else the raw label.
String resolveSegmentSpeaker(
  String? raw,
  int index,
  Map<String, Object?>? aliasMap,
) {
  final label = raw ?? '';
  final map = aliasMap ?? const {};
  for (final key in ['__index__$index', label]) {
    final v = map[key];
    final alias = jsTrim(v is String ? v : '');
    if (alias.isNotEmpty) return alias;
  }
  return label;
}

bool _isExportable(TranscriptSegment? s) {
  if (s == null) return false;
  if (jsTrim(s.speaker ?? '') == hallucinationSpeaker) return false;
  return jsTrim(s.text ?? '').isNotEmpty;
}

bool hasExportableTranscript(List<TranscriptSegment?>? segments) =>
    (segments ?? const []).any(_isExportable);

String buildTranscriptTxt(
  List<TranscriptSegment?>? segments,
  Map<String, Object?>? aliasMap, {
  required bool withTimestamps,
  required bool withSpeakers,
}) {
  final lines = <String>[];
  final list = segments ?? const [];
  for (var i = 0; i < list.length; i++) {
    final s = list[i];
    if (!_isExportable(s)) continue;
    final sb = StringBuffer();
    if (withTimestamps) sb.write('[${_txtTimestamp(s!.start)}] ');
    final name = resolveSegmentSpeaker(s!.speaker, i, aliasMap);
    if (withSpeakers && name.isNotEmpty) sb.write('$name: ');
    sb.write(jsTrim(s.text ?? ''));
    lines.add(sb.toString());
  }
  return jsTrimEnd(lines.join('\n'));
}

String buildTranscriptSrt(
  List<TranscriptSegment?>? segments,
  Map<String, Object?>? aliasMap, {
  required bool withSpeakers,
}) {
  final blocks = <String>[];
  final list = segments ?? const [];
  var cue = 1;
  for (var i = 0; i < list.length; i++) {
    final s = list[i];
    if (!_isExportable(s)) continue;
    final text = jsTrim(s!.text ?? '');
    final name = resolveSegmentSpeaker(s.speaker, i, aliasMap);
    final body = withSpeakers && name.isNotEmpty ? '$name: $text' : text;
    blocks.add(
      '${cue++}\n${_srtClock(s.start)} --> ${_srtClock(s.end)}\n$body\n',
    );
  }
  return jsTrimEnd(blocks.join('\n'));
}
