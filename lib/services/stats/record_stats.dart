import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/config/user_config.dart';
import '../../core/log/logger.dart';
import '../../core/text/word_count.dart';
import '../dictation/dictation_controller.dart';

const _log = Logger('stats');

/// Lifetime voice usage behind the tray's "Time Saved" and "Word Count" items
/// (original `RecordStatsService`, local accumulation only). Persisted in the
/// `stats` section of user-config.
class RecordStats extends ChangeNotifier {
  RecordStats(this._store, Stream<DictationResult> results) {
    _sub = results.listen((r) => record(r.text, r.durationMs));
  }

  static const _section = 'stats';
  final UserConfigStore _store;
  late final StreamSubscription<DictationResult> _sub;

  int get totalWords => _store.getInt(_section, 'totalWords', 0);

  /// Seconds spent recording.
  double get totalDurationSec => _store.getFloat(_section, 'totalDuration', 0);
  int get sessionCount => _store.getInt(_section, 'sessionCount', 0);
  int get timeSaved => timeSavedMinutes(totalWords: totalWords, totalDurationSec: totalDurationSec);

  /// Adds one session; the original only counts sessions with text and a duration.
  void record(String text, int durationMs) {
    if (text.isEmpty || durationMs <= 0) return;
    final words = countWords(text);
    _store.set(_section, 'totalWords', totalWords + words);
    _store.set(_section, 'totalDuration', totalDurationSec + durationMs / 1000);
    _store.set(_section, 'sessionCount', sessionCount + 1);
    _log.info('session: $words words, ${durationMs}ms; total $totalWords words, saved ${timeSaved}min');
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}
