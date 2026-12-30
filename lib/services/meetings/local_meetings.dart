import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';
import 'meeting_drafts.dart' show repairWavHeader;
import 'meeting_models.dart';

const _log = Logger('local-meetings');

/// Ids of meetings stored on this Mac carry this prefix wherever they meet
/// server meeting ids (list rows, the detail page, `created` events).
const localMeetingPrefix = 'local:';

bool isLocalMeetingId(String id) => id.startsWith(localMeetingPrefix);

/// One line of an on-device transcript.
@immutable
class LocalSegment {
  const LocalSegment({
    required this.startMs,
    required this.endMs,
    required this.text,
    this.speaker,
    this.track,
    this.polished = false,
  });

  factory LocalSegment.fromJson(Map<String, Object?> j) => LocalSegment(
    startMs: (j['start_ms'] as num?)?.toInt() ?? 0,
    endMs: (j['end_ms'] as num?)?.toInt() ?? 0,
    text: j['text'] as String? ?? '',
    speaker: j['speaker'] as String?,
    track: j['track'] as String?,
    polished: j['polished'] == true,
  );

  final int startMs;
  final int endMs;
  final String text;
  final String? speaker;

  /// The recording it came from: `mic`, `system`, or null for meetings saved
  /// before the tracks were kept apart (their single `audio.wav`).
  final String? track;

  /// Re-transcribed at full quality after the meeting.
  final bool polished;

  Map<String, Object?> toJson() => {
    'start_ms': startMs,
    'end_ms': endMs,
    'text': text,
    if (speaker != null) 'speaker': speaker,
    if (track != null) 'track': track,
    if (polished) 'polished': true,
  };

  LocalSegment copyWith({String? text, bool? polished}) => LocalSegment(
    startMs: startMs,
    endMs: endMs,
    text: text ?? this.text,
    speaker: speaker,
    track: track,
    polished: polished ?? this.polished,
  );
}

/// A meeting recorded and transcribed on this Mac.
@immutable
class LocalMeeting {
  const LocalMeeting({
    required this.id,
    required this.createdAt,
    this.title = '',
    this.durationMs = 0,
    this.recording = false,
    this.interrupted = false,
    this.segments = const [],
    this.names = const {},
    this.sides = const {},
    this.personalNotes = '',
  });

  factory LocalMeeting.fromJson(String id, Map<String, Object?> j) =>
      LocalMeeting(
        id: id,
        createdAt:
            DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ??
            DateTime.fromMillisecondsSinceEpoch(0),
        title: j['title'] as String? ?? '',
        durationMs: (j['duration_ms'] as num?)?.toInt() ?? 0,
        recording: j['status'] == 'recording',
        interrupted: j['interrupted'] == true,
        segments: [
          for (final s in (j['segments'] as List? ?? const []))
            if (s is Map) LocalSegment.fromJson(s.cast()),
        ],
        names: {
          for (final e in ((j['names'] as Map?) ?? const {}).entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
        },
        sides: {
          for (final e in ((j['sides'] as Map?) ?? const {}).entries)
            if (e.key is String &&
                SpeakerSide.values.any((v) => v.name == e.value))
              e.key as String: SpeakerSide.values.byName(e.value as String),
        },
        personalNotes: j['personal_notes'] as String? ?? '',
      );

  final String id;
  final DateTime createdAt;
  final String title;
  final int durationMs;

  /// Still being recorded (or the app quit while it was).
  final bool recording;

  /// The app stopped while recording; what was saved is kept.
  final bool interrupted;
  final List<LocalSegment> segments;

  /// Speaker label → name the user gave it.
  final Map<String, String> names;

  /// Speaker label → where their voice came from.
  final Map<String, SpeakerSide> sides;
  final String personalNotes;

  String get listId => '$localMeetingPrefix$id';

  /// Lines still waiting for the full-quality pass.
  int get unpolished => segments.where((s) => !s.polished).length;

  Map<String, Object?> toJson() => {
    'version': 1,
    'created_at': createdAt.toUtc().toIso8601String(),
    'title': title,
    'duration_ms': durationMs,
    'status': recording ? 'recording' : 'done',
    if (interrupted) 'interrupted': true,
    'segments': [for (final s in segments) s.toJson()],
    'names': names,
    'sides': {for (final e in sides.entries) e.key: e.value.name},
    'personal_notes': personalNotes,
    'engine': 'on-device',
  };

  LocalMeeting copyWith({
    String? title,
    int? durationMs,
    bool? recording,
    bool? interrupted,
    List<LocalSegment>? segments,
    Map<String, String>? names,
    Map<String, SpeakerSide>? sides,
    String? personalNotes,
  }) => LocalMeeting(
    id: id,
    createdAt: createdAt,
    title: title ?? this.title,
    durationMs: durationMs ?? this.durationMs,
    recording: recording ?? this.recording,
    interrupted: interrupted ?? this.interrupted,
    segments: segments ?? this.segments,
    names: names ?? this.names,
    sides: sides ?? this.sides,
    personalNotes: personalNotes ?? this.personalNotes,
  );

  /// The list row, in the shape server meetings use.
  MeetingSummary toSummary() => MeetingSummary(
    id: listId,
    title: title,
    status: recording ? 'recording' : 'done',
    sourceType: 'on-device',
    durationSeconds: durationMs / 1000,
    createdAt: createdAt,
    updatedAt: createdAt,
  );

  /// The detail page, in the shape server meetings use. There are no AI
  /// notes: those are written by Audar Cloud.
  MeetingDetail toDetail() => MeetingDetail(
    summary: toSummary(),
    personalNotes: personalNotes.trim().isEmpty ? null : personalNotes,
    hasAudio: true,
    segments: [
      for (var i = 0; i < segments.length; i++)
        if (segments[i].text.trim().isNotEmpty)
          MeetingSegment(
            idx: i,
            speaker: segments[i].speaker ?? '',
            startMs: segments[i].startMs,
            endMs: segments[i].endMs,
            text: segments[i].text,
            track: segments[i].track,
          ),
    ],
    speakers: names,
    sides: sides,
    onDevice: true,
  );
}

/// Meetings recorded on this Mac, one folder each under [dir]:
/// `<id>/meeting.json`, `<id>/mic.wav` (your microphone) and, when the call
/// was captured, `<id>/system.wav` (16 kHz mono, sample-aligned). Older
/// meetings have one mixed `<id>/audio.wav`.
class LocalMeetingStore extends ChangeNotifier {
  LocalMeetingStore(
    this.dir, {
    this.saveDelay = const Duration(milliseconds: 500),
  });

  final Directory dir;

  /// Lines added while recording are written at most this often.
  final Duration saveDelay;

  final Map<String, LocalMeeting> _meetings = {};
  final Map<String, Timer> _pendingSaves = {};
  final Map<String, Future<void>> _writes = {};
  bool _loaded = false;
  bool _disposed = false;

  bool get loaded => _loaded;

  /// Newest first.
  List<LocalMeeting> get meetings =>
      _meetings.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  LocalMeeting? byId(String id) =>
      _meetings[id.startsWith(localMeetingPrefix)
          ? id.substring(localMeetingPrefix.length)
          : id];

  /// The recording a line of [track] is in (see [LocalSegment.track]).
  File trackFile(String id, String? track) => File(
    '${dir.path}/$id/${switch (track) {
      'mic' => 'mic.wav',
      'system' => 'system.wav',
      _ => 'audio.wav',
    }}',
  );
  File _jsonFile(String id) => File('${dir.path}/$id/meeting.json');

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Reads the folder. A meeting left recording by a crash keeps what was
  /// saved and is marked interrupted.
  Future<void> load() async {
    try {
      if (await dir.exists()) {
        await for (final e in dir.list()) {
          if (e is! Directory) continue;
          final id = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
          final f = _jsonFile(id);
          if (!await f.exists()) continue;
          try {
            var m = LocalMeeting.fromJson(
              id,
              (jsonDecode(await f.readAsString()) as Map).cast(),
            );
            if (m.recording) {
              var ms = m.durationMs;
              for (final track in const ['mic', 'system', null]) {
                final audio = trackFile(id, track);
                if (!await audio.exists()) continue;
                await repairWavHeader(audio, sampleRate: 16000);
                ms = math.max(
                  ms,
                  ((await audio.length()) - 44) * 1000 ~/ (16000 * 2),
                );
              }
              m = m.copyWith(
                recording: false,
                interrupted: true,
                durationMs: ms,
              );
              _meetings[id] = m;
              await _write(id);
              _log.warn('recovered interrupted meeting $id');
            } else {
              _meetings[id] = m;
            }
          } catch (e) {
            _log.warn('unreadable meeting $id: $e');
          }
        }
      }
    } catch (e) {
      _log.warn('cannot read ${dir.path}: $e');
    }
    _loaded = true;
    _notify();
  }

  /// Creates the folder for a meeting being recorded now.
  Future<LocalMeeting> begin({required DateTime at, String title = ''}) async {
    final id = 'm${at.millisecondsSinceEpoch}';
    await Directory('${dir.path}/$id').create(recursive: true);
    final m = LocalMeeting(
      id: id,
      createdAt: at,
      title: title,
      recording: true,
    );
    _meetings[id] = m;
    await _write(id);
    _notify();
    return m;
  }

  void _update(
    String id,
    LocalMeeting Function(LocalMeeting m) change, {
    bool soon = false,
  }) {
    final m = _meetings[id];
    if (m == null) return;
    _meetings[id] = change(m);
    _notify();
    if (soon) {
      _pendingSaves[id] ??= Timer(saveDelay, () {
        _pendingSaves.remove(id);
        unawaited(_write(id));
      });
    } else {
      _pendingSaves.remove(id)?.cancel();
      unawaited(_write(id));
    }
  }

  /// A line finished while recording.
  void addSegment(
    String id,
    LocalSegment s, {
    Map<String, SpeakerSide>? sides,
  }) => _update(
    id,
    (m) => m.copyWith(segments: [...m.segments, s], sides: sides),
    soon: true,
  );

  /// The recording ended.
  Future<void> finish(
    String id, {
    required int durationMs,
    String? title,
    String? personalNotes,
    Map<String, SpeakerSide>? sides,
  }) async {
    _update(
      id,
      (m) => m.copyWith(
        recording: false,
        durationMs: durationMs,
        title: title,
        personalNotes: personalNotes,
        sides: sides,
      ),
    );
    await flush(id);
  }

  void rename(String id, String title) =>
      _update(id, (m) => m.copyWith(title: title));

  void nameSpeaker(String id, String label, String name) =>
      _update(id, (m) => m.copyWith(names: {...m.names, label: name}));

  /// Replaces line [index] with its full-quality text; an empty result
  /// removes the line (it was noise).
  void polishSegment(String id, int index, String text) => _update(id, (m) {
    if (index >= m.segments.length) return m;
    final list = [...m.segments];
    if (text.trim().isEmpty) {
      list.removeAt(index);
    } else {
      list[index] = list[index].copyWith(text: text.trim(), polished: true);
    }
    return m.copyWith(segments: list);
  });

  Future<void> delete(String id) async {
    _pendingSaves.remove(id)?.cancel();
    await _writes[id];
    _meetings.remove(id);
    _notify();
    try {
      final d = Directory('${dir.path}/$id');
      if (await d.exists()) await d.delete(recursive: true);
    } catch (e) {
      _log.warn('delete $id failed: $e');
    }
  }

  /// Writes any pending change of [id] now.
  Future<void> flush(String id) async {
    _pendingSaves.remove(id)?.cancel();
    await _write(id);
  }

  /// Serialised per meeting: write to a temporary file, then rename over.
  Future<void> _write(String id) {
    final prev = _writes[id] ?? Future.value();
    final next = prev.then((_) async {
      final m = _meetings[id];
      if (m == null) return;
      final f = _jsonFile(id);
      try {
        await f.parent.create(recursive: true);
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(m.toJson()), flush: true);
        await tmp.rename(f.path);
      } catch (e) {
        _log.error('saving $id failed', e);
      }
    });
    _writes[id] = next;
    return next;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final e in _pendingSaves.entries.toList()) {
      e.value.cancel();
      unawaited(_write(e.key));
    }
    _pendingSaves.clear();
    super.dispose();
  }
}
