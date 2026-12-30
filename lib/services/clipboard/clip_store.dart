import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/clipboard/clip_list.dart';
import '../../core/clipboard/monitor_logic.dart';
import '../../core/log/logger.dart';

const _log = Logger('clip-store');

/// Downscales a PNG so its longest edge is at most `maxEdge`; null if it
/// cannot be decoded.
typedef Thumbnailer = Future<Uint8List?> Function(Uint8List png, int maxEdge);

class _Row {
  _Row(this.meta, this.hash, this.repCount);
  ClipMeta meta;
  String hash;
  int repCount;
}

/// Clipboard history on disk: `clips.json` holds every entry's metadata and text, images live in
/// `images/<id>.png` (plus a ≤ 480 px `images/<id>.thumb.png` for lists), and
/// the pasteboard flavours captured with a copy in `reps/<id>.bin`, so a
/// paste restores rich text, files and images as they were copied.
///
/// The index is kept in memory and written 300 ms after the last change
/// ([flush] writes at once). Clip content is never logged.
class ClipStore {
  ClipStore(this.dir, {this.thumbnailer, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Longest edge of list thumbnails (a 240 px card on a 2× display).
  static const thumbMaxEdge = 480;

  final Directory dir;
  final Thumbnailer? thumbnailer;
  final DateTime Function() _clock;
  final _rows = <int, _Row>{};
  int _nextId = 1;
  bool _loaded = false;
  Timer? _saveTimer;

  File get _index => File('${dir.path}/clips.json');
  File imageFile(int id) => File('${dir.path}/images/$id.png');
  File thumbFile(int id) => File('${dir.path}/images/$id.thumb.png');
  File _repsFile(int id) => File('${dir.path}/reps/$id.bin');

  /// Reads the index (once). A damaged index starts an empty history and is
  /// kept as `clips.json.bad`.
  void load() {
    if (_loaded) return;
    _loaded = true;
    if (!_index.existsSync()) return;
    try {
      final raw = jsonDecode(_index.readAsStringSync()) as Map<String, Object?>;
      _nextId = (raw['nextId'] as num?)?.toInt() ?? 1;
      for (final e in (raw['clips'] as List? ?? const [])) {
        final m = (e as Map).cast<String, Object?>();
        final id = (m['id'] as num).toInt();
        _rows[id] = _Row(
          ClipMeta(
            id: id,
            contentType: ClipContentType.parse(m['type']),
            textContent: m['text'] as String?,
            hasImage: m['image'] == true,
            sourceApp: m['source'] as String?,
            createdAt: DateTime.parse(m['created'] as String),
            lastUsedAt: DateTime.parse(m['used'] as String),
            useCount: (m['uses'] as num?)?.toInt() ?? 1,
            isPinned: m['pinned'] == true,
          ),
          m['hash'] as String? ?? '',
          (m['reps'] as num?)?.toInt() ?? 0,
        );
        if (id >= _nextId) _nextId = id + 1;
      }
      _log.info('loaded ${_rows.length} clips');
    } catch (e) {
      _log.warn('clips.json unreadable, starting empty: $e');
      _rows.clear();
      try {
        _index.renameSync('${_index.path}.bad');
      } catch (_) {}
    }
  }

  int get length => _rows.length;

  /// Every clip in the store's order.
  List<ClipMeta> all() => sortClips(_rows.values.map((r) => r.meta));

  ClipMeta? get(int id) => _rows[id]?.meta;

  ClipMeta? findByHash(String hash) {
    for (final r in _rows.values) {
      if (r.hash == hash) return r.meta;
    }
    return null;
  }

  ({int total, int pinned}) counts() => (
    total: _rows.length,
    pinned: _rows.values.where((r) => r.meta.isPinned).length,
  );

  ClipMeta insert({
    required ClipContentType contentType,
    String? textContent,
    Uint8List? imagePng,
    required String contentHash,
    String? sourceApp,
    List<ClipRepresentation> representations = const [],
  }) {
    final id = _nextId++;
    final now = _clock().toUtc();
    final hasImage = imagePng != null && imagePng.isNotEmpty;
    if (hasImage) _write(imageFile(id), imagePng);
    if (representations.isNotEmpty) {
      _write(_repsFile(id), encodeRepresentations(representations));
    }
    final meta = ClipMeta(
      id: id,
      contentType: contentType,
      textContent: textContent,
      hasImage: hasImage,
      sourceApp: sourceApp,
      createdAt: now,
      lastUsedAt: now,
    );
    _rows[id] = _Row(meta, contentHash, representations.length);
    _scheduleSave();
    return meta;
  }

  /// Makes the list thumbnail of an image clip; false if there is none.
  Future<bool> makeThumbnail(int id) async {
    final t = thumbnailer;
    final src = imageFile(id);
    if (t == null || !src.existsSync()) return false;
    try {
      // Synchronous file access, like the rest of the store (insert wrote
      // this image the same way): no file is left open while awaiting, which
      // on Windows would stop the folder from being deleted.
      final thumb = await t(src.readAsBytesSync(), thumbMaxEdge);
      if (thumb == null || thumb.isEmpty || !_rows.containsKey(id)) {
        return false;
      }
      _write(thumbFile(id), thumb);
      return true;
    } catch (e) {
      _log.warn('thumbnail failed id:$id: $e');
      return false;
    }
  }

  /// Thumbnail if made, else the full image; null without an image.
  File? listImage(int id) {
    if (_rows[id]?.meta.hasImage != true) return null;
    final t = thumbFile(id);
    return t.existsSync() ? t : imageFile(id);
  }

  Uint8List? imageBytes(int id) {
    if (_rows[id]?.meta.hasImage != true) return null;
    final f = imageFile(id);
    return f.existsSync() ? f.readAsBytesSync() : null;
  }

  List<ClipRepresentation> representations(int id) {
    final r = _rows[id];
    if (r == null || r.repCount == 0) return const [];
    final f = _repsFile(id);
    if (!f.existsSync()) return const [];
    try {
      return decodeRepresentations(f.readAsBytesSync());
    } catch (e) {
      _log.warn('representations unreadable id:$id: $e');
      return const [];
    }
  }

  /// Copied or pasted again: moves to the front and counts the use.
  void touch(int id) {
    final r = _rows[id];
    if (r == null) return;
    r.meta = r.meta.copyWith(
      lastUsedAt: _clock().toUtc(),
      useCount: r.meta.useCount + 1,
    );
    _scheduleSave();
  }

  /// Returns the new pinned state, or null if the clip is gone.
  bool? togglePin(int id) {
    final r = _rows[id];
    if (r == null) return null;
    r.meta = r.meta.copyWith(isPinned: !r.meta.isPinned);
    _scheduleSave();
    return r.meta.isPinned;
  }

  bool delete(int id) => deleteMany([id]) > 0;

  int deleteMany(Iterable<int> ids) {
    var n = 0;
    for (final id in ids) {
      if (_rows.remove(id) != null) {
        _deleteFiles(id);
        n++;
      }
    }
    if (n > 0) _scheduleSave();
    return n;
  }

  /// Deletes every unpinned clip; returns how many.
  int clearHistory() => deleteMany([
    for (final r in _rows.values)
      if (!r.meta.isPinned) r.meta.id,
  ]);

  /// Deletes everything, pinned clips included.
  int clearAll() {
    final n = _rows.length;
    _rows.clear();
    for (final sub in ['images', 'reps']) {
      try {
        final d = Directory('${dir.path}/$sub');
        if (d.existsSync()) d.deleteSync(recursive: true);
      } catch (e) {
        _log.warn('could not wipe $sub: $e');
      }
    }
    _scheduleSave();
    return n;
  }

  /// Deletes the least recently used unpinned clips beyond [maxClips];
  /// pinned clips never count and are never evicted. Returns how many.
  int enforceLimit(int maxClips) {
    final unpinned = all().where((c) => !c.isPinned).toList();
    if (unpinned.length <= maxClips) return 0;
    final n = deleteMany(unpinned.skip(maxClips).map((c) => c.id));
    _log.info('enforceLimit max:$maxClips evicted:$n');
    return n;
  }

  void _deleteFiles(int id) {
    for (final f in [imageFile(id), thumbFile(id), _repsFile(id)]) {
      try {
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  void _write(File f, List<int> bytes) {
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes);
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), flush);
  }

  /// Writes the index now (atomically, via a temp file).
  void flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!_loaded) return;
    try {
      dir.createSync(recursive: true);
      final tmp = File('${_index.path}.tmp');
      tmp.writeAsStringSync(
        jsonEncode({
          'version': 1,
          'nextId': _nextId,
          'clips': [
            for (final r in _rows.values)
              {
                'id': r.meta.id,
                'type': r.meta.contentType.wire,
                'text': r.meta.textContent,
                'image': r.meta.hasImage,
                'source': r.meta.sourceApp,
                'created': r.meta.createdAt.toUtc().toIso8601String(),
                'used': r.meta.lastUsedAt.toUtc().toIso8601String(),
                'uses': r.meta.useCount,
                'pinned': r.meta.isPinned,
                'hash': r.hash,
                'reps': r.repCount,
              },
          ],
        }),
      );
      tmp.renameSync(_index.path);
    } catch (e) {
      _log.error('could not save clips.json', e);
    }
  }

  void dispose() => flush();
}

/// `reps/<id>.bin`: per flavour a big-endian u32 name length, the UTF-8
/// name, a u32 data length and the data.
Uint8List encodeRepresentations(List<ClipRepresentation> reps) {
  final b = BytesBuilder(copy: false);
  final len = ByteData(4);
  void u32(int v) {
    len.setUint32(0, v);
    b.add(Uint8List.fromList(len.buffer.asUint8List()));
  }

  for (final r in reps) {
    final name = utf8.encode(r.format);
    u32(name.length);
    b.add(name);
    u32(r.data.length);
    b.add(r.data);
  }
  return b.takeBytes();
}

List<ClipRepresentation> decodeRepresentations(Uint8List bytes) {
  final v = ByteData.sublistView(bytes);
  final out = <ClipRepresentation>[];
  var at = 0;
  while (at + 4 <= bytes.length) {
    final n = v.getUint32(at);
    final name = utf8.decode(bytes.sublist(at + 4, at + 4 + n));
    at += 4 + n;
    final d = v.getUint32(at);
    out.add(
      ClipRepresentation(
        name,
        Uint8List.sublistView(bytes, at + 4, at + 4 + d),
      ),
    );
    at += 4 + d;
  }
  return out;
}
