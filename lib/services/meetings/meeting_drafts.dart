import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/log/logger.dart';

const _log = Logger('meeting-drafts');

/// 44-byte RIFF/WAVE header for [dataBytes] of s16le PCM.
Uint8List wavHeader({required int dataBytes, required int sampleRate, int channels = 1}) {
  final out = Uint8List(44);
  final v = ByteData.sublistView(out);
  void tag(int at, String s) => out.setRange(at, at + 4, ascii.encode(s));
  tag(0, 'RIFF');
  v.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  v
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * channels * 2, Endian.little)
    ..setUint16(32, channels * 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  v.setUint32(40, dataBytes, Endian.little);
  return out;
}

/// Streams PCM into a `.wav` file: a placeholder header first, sizes patched
/// on [close]. A file left open by a crash is repaired by [repairWavHeader].
class WavFileWriter {
  WavFileWriter._(this.file, this.sampleRate, this._raf);

  static Future<WavFileWriter> create(File file, {required int sampleRate}) async {
    await file.parent.create(recursive: true);
    final raf = await file.open(mode: FileMode.write);
    await raf.writeFrom(wavHeader(dataBytes: 0, sampleRate: sampleRate));
    return WavFileWriter._(file, sampleRate, raf);
  }

  final File file;
  final int sampleRate;
  final RandomAccessFile _raf;
  int _dataBytes = 0;
  bool _closed = false;

  /// Writes are serialised so chunks land in order.
  Future<void> _chain = Future.value();

  int get dataBytes => _dataBytes;
  Duration get duration => Duration(microseconds: _dataBytes * 500000 ~/ sampleRate);

  void add(Uint8List pcm) {
    if (_closed || pcm.isEmpty) return;
    _dataBytes += pcm.length;
    _chain = _chain.then((_) async {
      try {
        await _raf.writeFrom(pcm);
      } catch (e, st) {
        _log.error('write failed', e, st);
      }
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _chain;
    await _raf.setPosition(0);
    await _raf.writeFrom(wavHeader(dataBytes: _dataBytes, sampleRate: sampleRate));
    await _raf.close();
  }
}

/// Rewrites the header sizes from the file length (after a crash mid-recording).
Future<void> repairWavHeader(File file, {required int sampleRate}) async {
  final len = await file.length();
  if (len < 44) return;
  final data = (len - 44) & ~1;
  final raf = await file.open(mode: FileMode.append);
  try {
    await raf.setPosition(0);
    await raf.writeFrom(wavHeader(dataBytes: data, sampleRate: sampleRate));
  } finally {
    await raf.close();
  }
}

/// A recording kept on disk until the server has it: while recording, and
/// afterwards when the upload failed so the user can retry or discard it.
@immutable
class MeetingDraft {
  const MeetingDraft({
    required this.id,
    required this.path,
    required this.createdAt,
    this.title = '',
    this.personalNotes = '',
    this.notesLanguage = 'auto',
    this.durationMs = 0,
    this.meetingId,
    this.error,
    this.liveTranscript = '',
  });

  factory MeetingDraft.fromJson(Map<String, Object?> j) => MeetingDraft(
        id: j['id'] as String,
        path: j['path'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch((j['created_at'] as num?)?.toInt() ?? 0),
        title: j['title'] as String? ?? '',
        personalNotes: j['personal_notes'] as String? ?? '',
        notesLanguage: j['notes_language'] as String? ?? 'auto',
        durationMs: (j['duration_ms'] as num?)?.toInt() ?? 0,
        meetingId: j['meeting_id'] as String?,
        error: j['error'] as String?,
        liveTranscript: j['live_transcript'] as String? ?? '',
      );

  final String id;

  /// The `.wav` file (16 kHz mono s16le).
  final String path;
  final DateTime createdAt;
  final String title;
  final String personalNotes;
  final String notesLanguage;
  final int durationMs;

  /// Set once `POST /meetings` succeeded, so a retry reuses the meeting.
  final String? meetingId;

  /// Why the last upload failed; null while still recording.
  final String? error;

  /// What the live transcript showed, kept for reference if the upload fails.
  final String liveTranscript;

  File get file => File(path);

  MeetingDraft copyWith({
    String? title,
    String? personalNotes,
    String? notesLanguage,
    int? durationMs,
    String? meetingId,
    String? error,
    bool clearError = false,
    bool clearMeetingId = false,
    String? liveTranscript,
  }) =>
      MeetingDraft(
        id: id,
        path: path,
        createdAt: createdAt,
        title: title ?? this.title,
        personalNotes: personalNotes ?? this.personalNotes,
        notesLanguage: notesLanguage ?? this.notesLanguage,
        durationMs: durationMs ?? this.durationMs,
        meetingId: clearMeetingId ? null : meetingId ?? this.meetingId,
        error: clearError ? null : error ?? this.error,
        liveTranscript: liveTranscript ?? this.liveTranscript,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'path': path,
        'created_at': createdAt.millisecondsSinceEpoch,
        'title': title,
        'personal_notes': personalNotes,
        'notes_language': notesLanguage,
        'duration_ms': durationMs,
        'meeting_id': ?meetingId,
        'error': ?error,
        'live_transcript': liveTranscript,
      };
}

/// `drafts.json` plus the `.wav` files next to it.
class MeetingDraftStore extends ChangeNotifier {
  MeetingDraftStore(this.dir) {
    _load();
  }

  final Directory dir;
  final List<MeetingDraft> _drafts = [];

  File get _index => File('${dir.path}/drafts.json');

  /// Newest first.
  List<MeetingDraft> get drafts => List.unmodifiable(_drafts);

  MeetingDraft? byId(String id) => _drafts.where((d) => d.id == id).firstOrNull;

  File fileFor(String id) => File('${dir.path}/$id.wav');

  void _load() {
    try {
      if (!_index.existsSync()) return;
      final raw = jsonDecode(_index.readAsStringSync());
      if (raw is! List) return;
      for (final e in raw) {
        if (e is! Map) continue;
        try {
          final d = MeetingDraft.fromJson(e.cast());
          if (d.file.existsSync()) _drafts.add(d);
        } catch (_) {}
      }
      _drafts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e, st) {
      _log.warn('cannot read drafts', e, st);
    }
  }

  void _save() {
    try {
      dir.createSync(recursive: true);
      _index.writeAsStringSync(jsonEncode([for (final d in _drafts) d.toJson()]));
    } catch (e, st) {
      _log.warn('cannot write drafts', e, st);
    }
    notifyListeners();
  }

  void put(MeetingDraft draft) {
    final i = _drafts.indexWhere((d) => d.id == draft.id);
    if (i < 0) {
      _drafts.insert(0, draft);
    } else {
      _drafts[i] = draft;
    }
    _save();
  }

  /// Forgets the draft and deletes its audio.
  Future<void> remove(String id) async {
    final d = byId(id);
    _drafts.removeWhere((x) => x.id == id);
    _save();
    if (d != null) {
      try {
        if (await d.file.exists()) await d.file.delete();
      } catch (e, st) {
        _log.warn('cannot delete ${d.path}', e, st);
      }
    }
  }
}
