import '../js_compat.dart';

/// Word count used for usage statistics: the original's
/// `XWordsCount({ignorePunctuation: true})` from `du-node-utils` (SPEC T-3).
///
/// Every CJK character (ideographs, kana, Hangul) is one word; CJK
/// punctuation is skipped. The rest is split on whitespace and each token
/// that still has a word character after stripping punctuation is one word.
int countWords(String text) {
  if (jsTrim(text).isEmpty) return 0;
  var cjk = 0;
  final rest = StringBuffer();
  for (final rune in text.runes) {
    if (_isCjk(rune)) {
      if (!_isCjkPunctuation(rune)) cjk++;
      rest.write(' ');
    } else {
      rest.writeCharCode(rune);
    }
  }
  var words = 0;
  for (final token in rest.toString().split(_ws)) {
    if (token.isNotEmpty && token.replaceAll(_nonWord, '').isNotEmpty) words++;
  }
  return cjk + words;
}

final _ws = RegExp(r'\s+');

/// Same class as the original (no `u` flag, so it works on UTF-16 units).
final _nonWord = RegExp(
    r'[^\wÀ-ɏͰ-ϿЀ-ӿ֐-׿؀-ۿݐ-ݿࢠ-ࣿ'
    r'ऀ-ॿ฀-๿ﭐ-﷿ﹰ-﻿]');

bool _isCjkPunctuation(int c) =>
    (c >= 0x3000 && c <= 0x303F) ||
    (c >= 0xFF01 && c <= 0xFF0F) ||
    (c >= 0xFF1A && c <= 0xFF20) ||
    (c >= 0xFF3B && c <= 0xFF40) ||
    (c >= 0xFF5B && c <= 0xFF65) ||
    (c >= 0xFE30 && c <= 0xFE4F);

bool _isCjk(int c) =>
    (c >= 0x4E00 && c <= 0x9FFF) ||
    (c >= 0x3400 && c <= 0x4DBF) ||
    (c >= 0x20000 && c <= 0x2A6DF) ||
    (c >= 0x2A700 && c <= 0x2B73F) ||
    (c >= 0x2B740 && c <= 0x2B81F) ||
    (c >= 0xF900 && c <= 0xFAFF) ||
    (c >= 0x2F800 && c <= 0x2FA1F) ||
    (c >= 0x3000 && c <= 0x303F) ||
    (c >= 0x3040 && c <= 0x309F) ||
    (c >= 0x30A0 && c <= 0x30FF) ||
    (c >= 0xAC00 && c <= 0xD7AF);

/// Typing speed the original compares dictation against.
const typingSpeedWpm = 40;

/// "Time saved" in whole minutes: typing time at 40 wpm minus the time spent
/// speaking, rounded half-up, never negative (`RecordStatsService.getStats`).
int timeSavedMinutes({required num totalWords, required num totalDurationSec}) {
  final saved = jsRound(totalWords / typingSpeedWpm - totalDurationSec / 60).toInt();
  return saved < 0 ? 0 : saved;
}
