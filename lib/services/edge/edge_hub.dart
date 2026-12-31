import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The Hugging Face repository the on-device model is installed from.
const edgeRepo = 'audarai/Audar-ASR-V2-Edge';
const edgeModelName = 'Audar-ASR-V2-Edge';
const edgeModelPage = 'https://huggingface.co/$edgeRepo';
const edgeLicenseUrl =
    'https://www.audarai.com/license/audarai-community-license-v1.0';

/// Only what the local runtime needs: the Python package, the weights, the
/// checksums and the licence. Benchmarks, images and the CUDA/C++ sources
/// stay on the Hub.
bool edgeFileWanted(String path) =>
    path.startsWith('edge/') ||
    path.startsWith('weights/') ||
    const {
      'SHA256SUMS',
      'LICENSE',
      'NOTICE',
      'requirements.txt',
      'requirements-server.txt',
    }.contains(path);

/// One file of a snapshot, with what its content must hash to.
class EdgeFile {
  const EdgeFile({
    required this.path,
    required this.size,
    this.sha256,
    this.gitSha1,
  });

  final String path;
  final int size;

  /// Set for files stored with Git LFS / Xet (the weights).
  final String? sha256;

  /// Git blob id, set for every file; used when there is no [sha256].
  final String? gitSha1;

  /// Same content as [other], so an installed copy can be reused.
  bool sameContent(EdgeFile other) =>
      size == other.size &&
      ((sha256 != null && sha256 == other.sha256) ||
          (sha256 == null && gitSha1 != null && gitSha1 == other.gitSha1));

  Map<String, Object?> toJson() => {
    'path': path,
    'size': size,
    'sha256': sha256,
    'gitSha1': gitSha1,
  };

  static EdgeFile fromJson(Map<String, Object?> j) => EdgeFile(
    path: j['path']! as String,
    size: (j['size']! as num).toInt(),
    sha256: j['sha256'] as String?,
    gitSha1: j['gitSha1'] as String?,
  );
}

/// A pinned revision of the model repository and the files to install from it.
class EdgeSnapshot {
  const EdgeSnapshot({required this.revision, required this.files});
  final String revision;
  final List<EdgeFile> files;

  int get totalBytes => files.fold(0, (n, f) => n + f.size);
  String get shortRevision =>
      revision.length > 7 ? revision.substring(0, 7) : revision;

  Map<String, Object?> toJson() => {
    'revision': revision,
    'files': [for (final f in files) f.toJson()],
  };

  static EdgeSnapshot fromJson(Map<String, Object?> j) => EdgeSnapshot(
    revision: j['revision']! as String,
    files: [
      for (final f in (j['files']! as List))
        EdgeFile.fromJson((f as Map).cast<String, Object?>()),
    ],
  );
}

/// Why a download step failed, in terms the UI can explain.
enum EdgeFailure {
  network,
  unavailable,
  integrity,
  diskFull,
  runtime,
  server,
  unsupported,
  unknown,
}

class EdgeException implements Exception {
  EdgeException(this.failure, [this.detail = '']);
  final EdgeFailure failure;
  final String detail;
  @override
  String toString() =>
      'EdgeException(${failure.name}${detail.isEmpty ? '' : ': $detail'})';
}

/// Thrown when the user paused or cancelled.
class EdgeCancelled implements Exception {
  const EdgeCancelled();
}

/// Lets a long operation be stopped from outside (pause, cancel, remove).
class EdgeCancelToken {
  bool _cancelled = false;
  final _onCancel = <void Function()>[];
  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final f in List.of(_onCancel)) {
      f();
    }
  }

  /// Runs [f] on cancel; returns a function that unregisters it.
  void Function() onCancel(void Function() f) {
    if (_cancelled) {
      f();
      return () {};
    }
    _onCancel.add(f);
    return () => _onCancel.remove(f);
  }

  void throwIfCancelled() {
    if (_cancelled) throw const EdgeCancelled();
  }
}

/// Maps I/O errors to an [EdgeFailure].
EdgeException edgeFailureFrom(Object e) {
  if (e is EdgeException) return e;
  if (e is FileSystemException) {
    final code = e.osError?.errorCode;
    // ENOSPC / EDQUOT on macOS.
    if (code == 28 || code == 69) {
      return EdgeException(EdgeFailure.diskFull, e.message);
    }
    return EdgeException(
      EdgeFailure.unknown,
      '${e.message} ${e.path ?? ''}'.trim(),
    );
  }
  if (e is SocketException ||
      e is HttpException ||
      e is TimeoutException ||
      e is HandshakeException) {
    return EdgeException(EdgeFailure.network, '$e');
  }
  return EdgeException(EdgeFailure.unknown, '$e');
}

class _DigestSink implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

/// Hashes a stream of bytes the way a snapshot file says it should be hashed.
class _Hasher {
  _Hasher(EdgeFile f) : _lfs = f.sha256 != null {
    _input = (_lfs ? sha256 : sha1).startChunkedConversion(_out);
    if (!_lfs) _input.add(utf8.encode('blob ${f.size}\u0000'));
  }
  final bool _lfs;
  final _out = _DigestSink();
  late final ByteConversionSink _input;

  void add(List<int> bytes) => _input.add(bytes);

  String finish() {
    _input.close();
    return _out.value.toString();
  }
}

/// Reads the model repository and downloads its files, resumably and verified.
class EdgeHub {
  EdgeHub({
    this.base = 'https://huggingface.co',
    this.repo = edgeRepo,
    this.wanted = edgeFileWanted,
    this.required = const [
      'weights/model.safetensors',
      'edge/server.py',
      'requirements-server.txt',
      'SHA256SUMS',
    ],
    HttpClient Function()? client,
  }) : _client = client ?? HttpClient.new;

  final String base;
  final String repo;

  /// Which files of the repository to install.
  final bool Function(String path) wanted;

  /// Files a snapshot must have to be installable.
  final List<String> required;
  final HttpClient Function() _client;

  static const _userAgent = 'AudarCapture-OnDevice';

  /// The newest revision on `main` and the files to install from it.
  Future<EdgeSnapshot> snapshot({
    String revision = 'main',
    EdgeCancelToken? cancel,
  }) async {
    final uri = Uri.parse(
      '$base/api/models/$repo/revision/$revision?blobs=true',
    );
    final client = _client()..connectionTimeout = const Duration(seconds: 20);
    final off = cancel?.onCancel(() => client.close(force: true));
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8
          .decodeStream(res)
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 401 ||
          res.statusCode == 403 ||
          res.statusCode == 404) {
        throw EdgeException(EdgeFailure.unavailable, 'HTTP ${res.statusCode}');
      }
      if (res.statusCode != 200) {
        throw EdgeException(EdgeFailure.network, 'HTTP ${res.statusCode}');
      }
      final j = jsonDecode(body) as Map<String, Object?>;
      final sha = j['sha'] as String?;
      final siblings = (j['siblings'] as List?) ?? const [];
      if (sha == null || !RegExp(r'^[0-9a-f]{40}$').hasMatch(sha)) {
        throw EdgeException(EdgeFailure.unavailable, 'no revision');
      }
      final files = <EdgeFile>[];
      for (final s in siblings.cast<Map>()) {
        final path = s['rfilename'] as String? ?? '';
        if (!wanted(path) || !_safePath(path)) continue;
        final lfs = s['lfs'] as Map?;
        files.add(
          EdgeFile(
            path: path,
            size: ((lfs?['size'] ?? s['size']) as num?)?.toInt() ?? 0,
            sha256: lfs?['sha256'] as String?,
            gitSha1: s['blobId'] as String?,
          ),
        );
      }
      // The runtime refuses to load without these, so a snapshot missing
      // them is not installable.
      for (final need in required) {
        if (!files.any((f) => f.path == need)) {
          throw EdgeException(EdgeFailure.unavailable, 'missing $need');
        }
      }
      if (files.any((f) => f.sha256 == null && f.gitSha1 == null)) {
        throw EdgeException(EdgeFailure.unavailable, 'file without checksum');
      }
      files.sort((a, b) => a.size.compareTo(b.size));
      return EdgeSnapshot(revision: sha, files: files);
    } on EdgeException {
      rethrow;
    } catch (e) {
      cancel?.throwIfCancelled();
      throw edgeFailureFrom(e);
    } finally {
      off?.call();
      client.close(force: true);
    }
  }

  static bool _safePath(String p) =>
      p.isNotEmpty &&
      !p.startsWith('/') &&
      !p.split('/').any((s) => s.isEmpty || s == '.' || s == '..');

  Uri fileUrl(String revision, String path) =>
      Uri.parse('$base/$repo/resolve/$revision/$path');

  /// Downloads [file] to [dest], resuming a `.part` left by an earlier try.
  /// [onBytes] gets every newly received byte count (negative when a partial
  /// file had to be thrown away). The content is checked before [dest] exists.
  Future<void> download(
    EdgeFile file,
    String revision,
    File dest, {
    required void Function(int delta) onBytes,
    required EdgeCancelToken cancel,
  }) async {
    final part = File('${dest.path}.part');
    await part.parent.create(recursive: true);
    var have = await part.exists() ? await part.length() : 0;
    if (have > file.size) {
      onBytes(-have);
      await part.delete();
      have = 0;
    }
    // Only the big (sha256) files resume; small ones restart.
    if (have > 0 && file.sha256 == null) {
      onBytes(-have);
      await part.delete();
      have = 0;
    }
    var hasher = _Hasher(file);
    if (have > 0) {
      await for (final chunk in part.openRead()) {
        cancel.throwIfCancelled();
        hasher.add(chunk);
      }
    }
    if (have < file.size) {
      final client = _client()
        ..connectionTimeout = const Duration(seconds: 20)
        ..idleTimeout = const Duration(seconds: 15);
      final off = cancel.onCancel(() => client.close(force: true));
      IOSink? sink;
      try {
        var uri = fileUrl(revision, file.path);
        HttpClientResponse? res;
        for (var hop = 0; hop < 8; hop++) {
          final req = await client.getUrl(uri);
          req.followRedirects = false;
          req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
          if (have > 0) {
            req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
          }
          final r = await req.close().timeout(const Duration(seconds: 30));
          if (r.isRedirect || (r.statusCode >= 300 && r.statusCode < 400)) {
            final loc = r.headers.value(HttpHeaders.locationHeader);
            await r.drain<void>();
            if (loc == null) {
              throw EdgeException(
                EdgeFailure.network,
                'redirect without location',
              );
            }
            uri = uri.resolve(loc);
            continue;
          }
          res = r;
          break;
        }
        if (res == null) {
          throw EdgeException(EdgeFailure.network, 'too many redirects');
        }
        if (res.statusCode == 401 ||
            res.statusCode == 403 ||
            res.statusCode == 404) {
          await res.drain<void>();
          throw EdgeException(
            EdgeFailure.unavailable,
            'HTTP ${res.statusCode} for ${file.path}',
          );
        }
        if (res.statusCode == 416 && have > 0) {
          // The range is past the end: the partial file is not of this
          // revision. Start again.
          await res.drain<void>();
          onBytes(-have);
          await part.delete();
          throw EdgeException(EdgeFailure.network, 'range not satisfiable');
        }
        if (res.statusCode == 200 && have > 0) {
          // Server ignored the range: start from zero.
          onBytes(-have);
          have = 0;
          hasher = _Hasher(file);
          sink = part.openWrite();
        } else if (res.statusCode == 206 || res.statusCode == 200) {
          sink = part.openWrite(
            mode: have > 0 ? FileMode.append : FileMode.write,
          );
        } else {
          await res.drain<void>();
          throw EdgeException(EdgeFailure.network, 'HTTP ${res.statusCode}');
        }
        await for (final chunk in res.timeout(const Duration(seconds: 60))) {
          cancel.throwIfCancelled();
          sink.add(chunk);
          hasher.add(chunk);
          have += chunk.length;
          onBytes(chunk.length);
          if (have > file.size) break;
        }
        await sink.flush();
        await sink.close();
        sink = null;
      } catch (e) {
        await sink?.close().catchError((_) {});
        cancel.throwIfCancelled();
        throw edgeFailureFrom(e);
      } finally {
        off();
        client.close(force: true);
      }
    }
    cancel.throwIfCancelled();
    final got = await part.length();
    final digest = hasher.finish();
    final want = file.sha256 ?? file.gitSha1;
    if (got != file.size || digest != want) {
      onBytes(-got);
      await part.delete();
      throw EdgeException(EdgeFailure.integrity, file.path);
    }
    if (await dest.exists()) await dest.delete();
    await part.rename(dest.path);
  }

  /// Checks an already present file (e.g. reused from an older install).
  static Future<bool> verify(EdgeFile file, File f) async {
    if (!await f.exists() || await f.length() != file.size) return false;
    final h = _Hasher(file);
    await for (final chunk in f.openRead()) {
      h.add(chunk);
    }
    return h.finish() == (file.sha256 ?? file.gitSha1);
  }
}
