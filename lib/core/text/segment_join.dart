/// Joins finalized transcript segments: no separator around CJK text or
/// full-width punctuation, a single space between other scripts. (The Audar
/// `final.text` joins with spaces everywhere, which is wrong for Chinese.)
String joinSegments(Iterable<String> segments) {
  final sb = StringBuffer();
  for (final raw in segments) {
    final s = raw.trim();
    if (s.isEmpty) continue;
    if (sb.isNotEmpty) {
      final prev = sb.toString();
      if (!_isCjk(prev.runes.last) && !_isCjk(s.runes.first)) sb.write(' ');
    }
    sb.write(s);
  }
  return sb.toString();
}

bool _isCjk(int c) =>
    (c >= 0x3000 && c <= 0x303F) || // CJK symbols & punctuation
    (c >= 0x3040 && c <= 0x30FF) || // Hiragana, Katakana
    (c >= 0x3400 && c <= 0x4DBF) || // CJK Ext A
    (c >= 0x4E00 && c <= 0x9FFF) || // CJK Unified
    (c >= 0xAC00 && c <= 0xD7AF) || // Hangul syllables
    (c >= 0xF900 && c <= 0xFAFF) || // CJK compatibility
    (c >= 0xFF00 && c <= 0xFFEF) || // full-width forms
    (c >= 0x20000 && c <= 0x2FA1F); // CJK Ext B+
