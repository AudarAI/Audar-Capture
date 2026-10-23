import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';

const _log = Logger('live-translate-history');

/// Translation targets (original `LANGUAGE_CATALOG`): the region-qualified
/// value sent to the server and its name in its own script. `''` = Off.
const ltTargetLanguages = [
  ('en-US', 'English'),
  ('zh-CN', '中文'),
  ('ja-JP', '日本語'),
  ('ko-KR', '한국어'),
  ('es-ES', 'Español'),
  ('fr-FR', 'Français'),
  ('de-DE', 'Deutsch'),
  ('ru-RU', 'Русский'),
  ('pt-BR', 'Português'),
];

/// Name of a target; a bare code from an older preference still resolves.
/// Empty for `''` (Off).
String ltLanguageName(String value) {
  if (value.isEmpty) return '';
  final bare = value.split('-').first;
  return ltTargetLanguages.where((e) => e.$1 == value).firstOrNull?.$2 ??
      ltTargetLanguages.where((e) => e.$1.split('-').first == bare).firstOrNull?.$2 ??
      value;
}

/// Transcript font steps and their primary size (original `TRANSCRIPT_FONT_SIZES`).
enum LtFontSize {
  xsmall(12),
  small(14),
  standard(17),
  large(21),
  xlarge(26);

  const LtFontSize(this.px);
  final double px;

  static LtFontSize parse(String v) => values.where((s) => s.name == v).firstOrNull ?? standard;
}

/// The original line is drawn at 14/16 of the translation's size.
const ltOriginalRatio = 14 / 16;

/// A saved session (the Live Translation history).
@immutable
class LtRecord {
  const LtRecord({
    required this.id,
    required this.createdAt,
    required this.durationMs,
    required this.targetLanguage,
    required this.rows,
    this.audioSource = 'mic',
    this.meetingId,
  });

  factory LtRecord.fromJson(Map<String, Object?> j) => LtRecord(
        id: j['id'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch((j['created_at'] as num?)?.toInt() ?? 0),
        durationMs: (j['duration_ms'] as num?)?.toInt() ?? 0,
        targetLanguage: j['target_language'] as String? ?? '',
        audioSource: j['audio_source'] as String? ?? 'mic',
        meetingId: j['meeting_id'] as String?,
        rows: [
          for (final r in (j['rows'] as List? ?? const []))
            if (r is Map)
              (
                startMs: (r['start_ms'] as num?)?.toInt() ?? 0,
                text: r['text'] as String? ?? '',
                translation: r['translation'] as String?,
              ),
        ],
      );

  final String id;
  final DateTime createdAt;
  final int durationMs;

  /// Language at the end of the session (`''` = translation off).
  final String targetLanguage;
  final String audioSource;
  final List<({int startMs, String text, String? translation})> rows;

  /// Meeting created from the recording when AI notes were asked for.
  final String? meetingId;

  /// First words, for the history row.
  String get preview {
    final first = rows.firstOrNull;
    if (first == null) return '';
    return (first.translation ?? first.text).replaceAll('\n', ' ');
  }

  LtRecord withMeeting(String id) => LtRecord(
      id: this.id,
      createdAt: createdAt,
      durationMs: durationMs,
      targetLanguage: targetLanguage,
      audioSource: audioSource,
      rows: rows,
      meetingId: id);

  Map<String, Object?> toJson() => {
        'id': id,
        'created_at': createdAt.millisecondsSinceEpoch,
        'duration_ms': durationMs,
        'target_language': targetLanguage,
        'audio_source': audioSource,
        'meeting_id': ?meetingId,
        'rows': [
          for (final r in rows) {'start_ms': r.startMs, 'text': r.text, 'translation': ?r.translation},
        ],
      };

  /// Plain-text export: the original over its translation, one block per sentence.
  String toText() => rows.map((r) => [r.text, ?r.translation].join('\n')).join('\n\n');
}

/// Saved sessions, one JSON file each in [dir] (newest first).
class LtHistoryStore extends ChangeNotifier {
  LtHistoryStore(this.dir) {
    _load();
  }

  final Directory dir;
  final List<LtRecord> _records = [];

  List<LtRecord> get records => List.unmodifiable(_records);
  LtRecord? byId(String id) => _records.where((r) => r.id == id).firstOrNull;

  File _file(String id) => File('${dir.path}/$id.json');

  void _load() {
    try {
      if (!dir.existsSync()) return;
      for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
        try {
          _records.add(LtRecord.fromJson((jsonDecode(f.readAsStringSync()) as Map).cast()));
        } catch (e) {
          _log.warn('skipping ${f.path}: $e');
        }
      }
      _records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e, st) {
      _log.warn('cannot read history', e, st);
    }
  }

  void put(LtRecord r) {
    try {
      dir.createSync(recursive: true);
      _file(r.id).writeAsStringSync(jsonEncode(r.toJson()));
    } catch (e, st) {
      _log.error('cannot save ${r.id}', e, st);
    }
    _records
      ..removeWhere((x) => x.id == r.id)
      ..add(r)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    notifyListeners();
  }

  Future<void> delete(String id) async {
    _records.removeWhere((r) => r.id == id);
    notifyListeners();
    try {
      final f = _file(id);
      if (await f.exists()) await f.delete();
    } catch (e, st) {
      _log.warn('cannot delete $id', e, st);
    }
  }
}
