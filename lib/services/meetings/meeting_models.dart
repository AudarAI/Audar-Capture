import 'package:flutter/foundation.dart' show immutable;

/// Shapes of the Audar Meeting Notes API (`/v1/speech/meetings`). Parsing is
/// lenient: a missing or mistyped field falls back to an empty value rather
/// than failing the whole screen.

String _str(Object? v) => v is String ? v : '';
String? _optStr(Object? v) => v is String && v.isNotEmpty ? v : null;
int _int(Object? v) => switch (v) {
  num n => n.toInt(),
  String s => int.tryParse(s) ?? 0,
  _ => 0,
};
double? _real(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};
DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
List<Map<String, Object?>> _maps(Object? v) => v is List
    ? [
        for (final e in v)
          if (e is Map) e.cast<String, Object?>(),
      ]
    : const [];

/// Pipeline stage of a meeting. The server sends free-form strings
/// (`uploading`, `transcribing`, `summarising`, `done`, `failed`, …); anything
/// unknown counts as still processing.
enum MeetingStage { uploading, processing, done, failed }

MeetingStage meetingStageOf(String status) => switch (status.toLowerCase()) {
  'created' || 'uploading' || 'pending_upload' => MeetingStage.uploading,
  'done' || 'ready' || 'completed' || 'succeeded' => MeetingStage.done,
  'failed' || 'error' => MeetingStage.failed,
  _ => MeetingStage.processing,
};

/// One row of `GET /meetings` (no transcript).
@immutable
class MeetingSummary {
  const MeetingSummary({
    required this.id,
    required this.title,
    required this.status,
    this.sourceType = 'recording',
    this.durationSeconds,
    this.transcriptLanguage,
    this.notesLanguage = 'auto',
    this.errorCode,
    this.createdAt,
    this.updatedAt,
  });

  factory MeetingSummary.fromJson(Map<String, Object?> j) => MeetingSummary(
    id: _str(j['id']),
    title: _str(j['title']),
    status: _str(j['status']),
    sourceType: _str(j['source_type']).isEmpty
        ? 'recording'
        : _str(j['source_type']),
    durationSeconds: _real(j['duration_seconds']),
    transcriptLanguage: _optStr(j['transcript_language']),
    notesLanguage: _str(j['notes_language']).isEmpty
        ? 'auto'
        : _str(j['notes_language']),
    errorCode: _optStr(j['error_code']),
    createdAt: _date(j['created_at']),
    updatedAt: _date(j['updated_at']),
  );

  final String id;
  final String title;
  final String status;

  /// `recording` or `upload`.
  final String sourceType;
  final double? durationSeconds;
  final String? transcriptLanguage;
  final String notesLanguage;
  final String? errorCode;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  MeetingStage get stage => meetingStageOf(status);
}

/// A finished transcript line with diarization label and timing.
@immutable
class MeetingSegment {
  const MeetingSegment({
    required this.idx,
    required this.speaker,
    required this.startMs,
    required this.endMs,
    required this.text,
    this.track,
  });

  factory MeetingSegment.fromJson(Map<String, Object?> j) => MeetingSegment(
    idx: _int(j['idx']),
    speaker: _str(j['speaker']),
    startMs: _int(j['start_ms']),
    endMs: _int(j['end_ms']),
    text: _str(j['text']),
  );

  final int idx;
  final String speaker;
  final int startMs;
  final int endMs;
  final String text;

  /// On-device meetings: the recording the line is in (`mic` / `system`).
  final String? track;
}

@immutable
class MeetingKeyPoint {
  const MeetingKeyPoint({required this.title, this.points = const []});
  final String title;
  final List<String> points;
}

/// One version of the AI notes.
@immutable
class MeetingNote {
  const MeetingNote({
    required this.version,
    this.overview,
    this.keyPoints = const [],
    this.nextSteps,
    this.summaryMd = '',
    this.actionItems = const [],
    this.decisions = const [],
    this.notesLanguage,
    this.editedByUser = false,
    this.createdAt,
  });

  factory MeetingNote.fromJson(Map<String, Object?> j) => MeetingNote(
    version: _int(j['version']),
    overview: _optStr(j['overview']),
    keyPoints: [
      for (final k in _maps(j['key_points']))
        MeetingKeyPoint(
          title: _str(k['title']),
          points: k['points'] is List
              ? (k['points'] as List).whereType<String>().toList()
              : const [],
        ),
    ],
    nextSteps: _optStr(j['next_steps']),
    summaryMd: _str(j['summary_md']),
    actionItems: [for (final a in _maps(j['action_items'])) actionItemText(a)]
        .where((s) => s.isNotEmpty)
        .toList(),
    decisions: j['decisions'] is List
        ? [
            for (final d in j['decisions'] as List)
              d is Map ? actionItemText(d.cast()) : '$d',
          ].where((s) => s.isNotEmpty).toList()
        : const [],
    notesLanguage: _optStr(j['notes_language']),
    editedByUser: j['edited_by_user'] == true,
    createdAt: _date(j['created_at']),
  );

  final int version;
  final String? overview;
  final List<MeetingKeyPoint> keyPoints;
  final String? nextSteps;

  /// The whole note as Markdown; what the detail screen renders and edits.
  final String summaryMd;
  final List<String> actionItems;
  final List<String> decisions;
  final String? notesLanguage;
  final bool editedByUser;
  final DateTime? createdAt;

  /// The server answered with a note that says nothing: the overview, next
  /// steps and `summary_md` are blank, and every key point, action item and
  /// decision is blank or missing (whitespace counts as blank). Metadata —
  /// version, language, dates, `edited_by_user` — does not count as content.
  ///
  /// Seen on meetings that finish `ready` while the notes step produced
  /// nothing (#28). It is a successful request with nothing to show, which
  /// the detail screen treats differently from a request that failed.
  bool get isEmpty =>
      _blank(overview) &&
      _blank(nextSteps) &&
      _blank(summaryMd) &&
      keyPoints.every((k) => _blank(k.title) && k.points.every(_blank)) &&
      actionItems.every(_blank) &&
      decisions.every(_blank);

  /// Opposite of [isEmpty]: there is something to read.
  bool get hasContent => !isEmpty;

  static bool _blank(String? s) => s == null || s.trim().isEmpty;
}

/// Free-form action item object → one display line (`task — owner (due)`).
String actionItemText(Map<String, Object?> a) {
  final task =
      [
        a['task'],
        a['text'],
        a['title'],
        a['description'],
        a['item'],
      ].whereType<String>().firstOrNull ??
      '';
  final owner = [
    a['owner'],
    a['assignee'],
  ].whereType<String>().where((s) => s.isNotEmpty).firstOrNull;
  final due = [
    a['due'],
    a['due_date'],
    a['deadline'],
  ].whereType<String>().where((s) => s.isNotEmpty).firstOrNull;
  final sb = StringBuffer(task.trim());
  if (owner != null) sb.write(' — $owner');
  if (due != null) sb.write(' ($due)');
  return sb.toString().trim();
}

/// Everything the detail screen shows (`GET /meetings/{id}`).
@immutable
class MeetingDetail {
  const MeetingDetail({
    required this.summary,
    this.errorDetail,
    this.personalNotes,
    this.hasAudio = false,
    this.segments = const [],
    this.note,
    this.speakers = const {},
    this.sides = const {},
    this.onDevice = false,
  });

  factory MeetingDetail.fromJson(Map<String, Object?> j) => MeetingDetail(
    summary: MeetingSummary.fromJson(j),
    errorDetail: _optStr(j['error_detail']),
    personalNotes: _optStr(j['personal_notes']),
    hasAudio: j['has_audio'] == true,
    segments: [for (final s in _maps(j['segments'])) MeetingSegment.fromJson(s)]
      ..sort((a, b) => a.idx - b.idx),
    note: j['note'] is Map
        ? MeetingNote.fromJson((j['note'] as Map).cast())
        : null,
    speakers: {
      for (final s in _maps(j['speakers']))
        if (_str(s['speaker_label']).isNotEmpty &&
            _str(s['display_name']).isNotEmpty)
          _str(s['speaker_label']): _str(s['display_name']),
    },
  );

  final MeetingSummary summary;
  final String? errorDetail;
  final String? personalNotes;
  final bool hasAudio;
  final List<MeetingSegment> segments;
  final MeetingNote? note;

  /// Diarization label → name the user gave it.
  final Map<String, String> speakers;

  /// Speaker label → where their voice came from (on-device meetings).
  final Map<String, SpeakerSide> sides;

  /// Recorded and transcribed on this Mac; it has no AI notes.
  final bool onDevice;

  String get id => summary.id;
  String get title => summary.title;
  MeetingStage get stage => summary.stage;

  MeetingDetail copyWith({
    MeetingSummary? summary,
    MeetingNote? note,
    Map<String, String>? speakers,
    List<MeetingSegment>? segments,
  }) => MeetingDetail(
    summary: summary ?? this.summary,
    errorDetail: errorDetail,
    personalNotes: personalNotes,
    hasAudio: hasAudio,
    segments: segments ?? this.segments,
    note: note ?? this.note,
    speakers: speakers ?? this.speakers,
    sides: sides,
    onDevice: onDevice,
  );
}

/// Whether a speaker's voice came from this Mac's microphone (someone in the
/// room) or from what the Mac played (someone on the call).
enum SpeakerSide { room, call }

enum SpeakerNameKind { you, others, numbered }

/// What to call a speaker nobody has named.
typedef DefaultSpeakerName = ({SpeakerNameKind kind, int n});

/// Default names for on-device speaker labels, given in the order they first
/// spoke: `you` / `others` (no speaker model) are "You" / "Others"; the one
/// speaker heard through the microphone is "You" when there is exactly one;
/// everyone else is "Speaker 1", "Speaker 2"… in order of appearance.
Map<String, DefaultSpeakerName> defaultSpeakerNames(
  Iterable<String> labelsInOrder,
  Map<String, SpeakerSide> sides,
) {
  final labels = <String>[];
  for (final l in labelsInOrder) {
    if (!labels.contains(l)) labels.add(l);
  }
  final room = labels
      .where((l) => l != 'you' && l != 'others' && sides[l] == SpeakerSide.room)
      .toList();
  final you = room.length == 1 ? room.single : null;
  final out = <String, DefaultSpeakerName>{};
  var n = 0;
  for (final l in labels) {
    out[l] = switch (l) {
      'you' => (kind: SpeakerNameKind.you, n: 0),
      'others' => (kind: SpeakerNameKind.others, n: 0),
      _ when l == you => (kind: SpeakerNameKind.you, n: 0),
      _ => (kind: SpeakerNameKind.numbered, n: ++n),
    };
  }
  return out;
}

/// `SPEAKER_00` / `speaker_0` → "Speaker 1"; a user-given name wins.
String speakerDisplayName(
  String label,
  Map<String, String> names,
  String Function(int n) numbered,
) {
  final named = names[label]?.trim();
  if (named != null && named.isNotEmpty) return named;
  final m = RegExp(r'(\d+)\s*$').firstMatch(label);
  if (m != null) return numbered(int.parse(m.group(1)!) + 1);
  return label;
}
