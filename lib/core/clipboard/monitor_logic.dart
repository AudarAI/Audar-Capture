import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// What a clip holds.
enum ClipContentType {
  text('text'),
  html('html'),
  image('image'),
  filePath('file_path');

  const ClipContentType(this.wire);
  final String wire;

  /// Unknown values are text.
  static ClipContentType parse(Object? v) =>
      values.firstWhere((t) => t.wire == v, orElse: () => ClipContentType.text);
}

/// One pasteboard flavour as read or written (`{format, data}`), e.g.
/// `public.html` with its bytes.
class ClipRepresentation {
  const ClipRepresentation(this.format, this.data);
  final String format;
  final Uint8List data;
}

/// The native `readClipboardMultiFormat` result. [kind] is one of `text`,
/// `html`, `image`, `file_path`, `concealed` (password managers' marker
/// types), `oversize` (an image above the size budget), `empty` or
/// `unreadable`.
class ClipboardReadResult {
  const ClipboardReadResult({
    required this.changeCount,
    required this.kind,
    this.text,
    this.html,
    this.filePaths,
    this.imagePng,
    this.formats = const [],
    this.transientFailure = false,
  });

  final int changeCount;
  final String kind;
  final String? text;
  final String? html;
  final List<String>? filePaths;
  final Uint8List? imagePng;
  final List<ClipRepresentation> formats;

  /// The read failed in a way worth retrying on the next poll.
  final bool transientFailure;
}

/// A change classified as worth keeping, before it is stored.
class ClassifiedClip {
  const ClassifiedClip({
    required this.contentType,
    required this.textContent,
    required this.imagePng,
    required this.contentHash,
    required this.representations,
  });
  final ClipContentType contentType;
  final String? textContent;
  final Uint8List? imagePng;
  final String contentHash;
  final List<ClipRepresentation> representations;
}

/// Outcome of [ClipboardMonitorLogic.decide]: either ingest [clip], or skip
/// for [reason]; [committed] says whether the change is consumed (false means
/// the next poll looks at it again).
class MonitorDecision {
  const MonitorDecision.ingest(ClassifiedClip this.clip, this.sourceApp)
    : reason = null,
      committed = true;
  const MonitorDecision.skip(String this.reason, {required this.committed})
    : clip = null,
      sourceApp = null;

  final ClassifiedClip? clip;
  final String? sourceApp;
  final String? reason;
  final bool committed;
  bool get ingest => clip != null;
}

/// `sha256(prefix + content)` with per-type prefixes (`text:`,
/// `html:`, `image:`, `filepath:`). Strings hash as UTF-8.
String computeContentHash(ClipContentType type, Object content) {
  final prefix = type == ClipContentType.filePath
      ? 'filepath:'
      : '${type.wire}:';
  final bytes = content is String ? utf8.encode(content) : content as List<int>;
  return sha256.convert([...utf8.encode(prefix), ...bytes]).toString();
}

const _htmlEntities = {
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&apos;': "'",
  '&nbsp;': ' ',
};

/// Display/search text for an HTML-only copy: scripts and styles dropped,
/// tags stripped, common entities decoded, whitespace collapsed.
String htmlToDisplayText(String html) => html
    .replaceAll(
      RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false),
      ' ',
    )
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAllMapped(
      RegExp(r'&(amp|lt|gt|quot|#39|apos|nbsp);'),
      (m) => _htmlEntities[m[0]] ?? m[0]!,
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Whether copies from [sourceApp] are ignored: case-insensitive substring
/// match against the comma-separated [ignoredApps]; entries shorter than 3
/// characters never match.
bool isIgnoredApp(String? sourceApp, String ignoredApps) {
  if (sourceApp == null || sourceApp.isEmpty) return false;
  final needle = sourceApp.toLowerCase();
  return ignoredApps.split(',').any((entry) {
    final ignored = entry.trim().toLowerCase();
    return ignored.length >= 3 && needle.contains(ignored);
  });
}

/// Ingest state machine of the clipboard monitor:
///
/// - Two-phase commit: a poll records the change count as pending; only
///   decisions that fully consume the change commit it, so retry branches
///   look at the same change again on the next poll.
/// - A change whose formats are not readable yet (asynchronous writes) is
///   retried for up to three polls, then given up.
/// - Our own writes are marked before they happen and drained only on
///   committed polls, so they are never recorded as user copies; a change
///   count beyond the post-write watermark is a user copy that landed in the
///   same poll window and is kept.
class ClipboardMonitorLogic {
  ClipboardMonitorLogic({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const maxNoPayloadRetries = 3;

  final DateTime Function() _now;
  int? _committed;
  int? _pending;
  int _selfTriggers = 0;
  int? _selfWriteWatermark;
  DateTime _suppressedUntil = DateTime.fromMillisecondsSinceEpoch(0);
  int? _retryToken;
  int _retryCount = 0;

  /// Ignore every change for [d] (e.g. while dictation pastes through the
  /// clipboard). See [isSuppressed].
  void suppressFor(Duration d) {
    final until = _now().add(d);
    if (until.isAfter(_suppressedUntil)) _suppressedUntil = until;
  }

  bool get isSuppressed => _now().isBefore(_suppressedUntil);

  void clearSuppression() =>
      _suppressedUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Call before every write of our own.
  void markSelfTriggered() => _selfTriggers++;

  /// The change count right after our own write.
  void setSelfTriggerWatermark(int changeCount) =>
      _selfWriteWatermark = changeCount;

  /// Drops pending self-write tokens (a write that wrote nothing must not
  /// eat the user's next copy).
  void clearSelfTrigger() {
    _selfTriggers = 0;
    _selfWriteWatermark = null;
  }

  /// Phase 1: records [count] as pending; true when it differs from the last
  /// committed count (a fresh start treats any count as a change).
  bool observeChangeCount(int count) {
    _pending = count;
    return _committed == null || count != _committed;
  }

  /// Consumes the pending change without looking at it (changes made while
  /// [isSuppressed]).
  void commitSilently() => _commitAndDrain();

  MonitorDecision decide(
    ClipboardReadResult result,
    String? sourceApp,
    String ignoredApps,
  ) {
    if (result.changeCount != 0) _pending = result.changeCount;
    if (result.transientFailure) {
      return const MonitorDecision.skip('transient_failure', committed: false);
    }
    if (result.kind == 'oversize') return _finalizeSkip('oversize');
    // Password managers' concealed / transient markers: consume, keep nothing.
    if (result.kind == 'concealed') return _finalizeSkip('concealed');
    final clip = classify(result);
    if (clip == null) {
      final token = _pending ?? 0;
      if (_retryToken != token) {
        _retryToken = token;
        _retryCount = 0;
      }
      _retryCount++;
      if (_retryCount < maxNoPayloadRetries) {
        return const MonitorDecision.skip('retry_pending', committed: false);
      }
      return _finalizeSkip('gave_up');
    }
    final pending = _pending;
    final watermark = _selfWriteWatermark;
    if (_commitAndDrain()) {
      final copiedAfterOurWrite =
          watermark != null && pending != null && pending > watermark;
      if (!copiedAfterOurWrite) {
        return const MonitorDecision.skip('self_copy', committed: true);
      }
    }
    if (isIgnoredApp(sourceApp, ignoredApps)) {
      return const MonitorDecision.skip('ignored_app', committed: true);
    }
    return MonitorDecision.ingest(clip, sourceApp);
  }

  /// The clip a read result describes, or null when its payload is missing.
  static ClassifiedClip? classify(ClipboardReadResult r) {
    final reps = r.formats;
    switch (r.kind) {
      case 'file_path':
        final paths = r.filePaths;
        final joined = paths != null && paths.isNotEmpty
            ? paths.join('\n')
            : (r.text ?? '');
        if (joined.isEmpty) return null;
        return ClassifiedClip(
          contentType: ClipContentType.filePath,
          textContent: joined,
          imagePng: null,
          contentHash: computeContentHash(ClipContentType.filePath, joined),
          representations: reps,
        );
      case 'html':
        final html = r.html ?? '';
        if (html.isEmpty) return null;
        final text = r.text != null && r.text!.isNotEmpty
            ? r.text!
            : htmlToDisplayText(html);
        return ClassifiedClip(
          contentType: ClipContentType.html,
          textContent: text,
          imagePng: null,
          contentHash: computeContentHash(ClipContentType.html, html),
          representations: reps,
        );
      case 'text':
        final text = r.text ?? '';
        if (text.isEmpty) return null;
        return ClassifiedClip(
          contentType: ClipContentType.text,
          textContent: text,
          imagePng: null,
          contentHash: computeContentHash(ClipContentType.text, text),
          representations: reps,
        );
      case 'image':
        final png = r.imagePng;
        if (png == null || png.isEmpty) return null;
        return ClassifiedClip(
          contentType: ClipContentType.image,
          textContent: null,
          imagePng: png,
          contentHash: computeContentHash(ClipContentType.image, png),
          representations: reps,
        );
    }
    return null;
  }

  MonitorDecision _finalizeSkip(String reason) {
    _commitAndDrain();
    return MonitorDecision.skip(reason, committed: true);
  }

  /// Phase 2; drains self-write tokens exactly once per consumed change.
  bool _commitAndDrain() {
    _committed = _pending;
    _retryToken = null;
    _retryCount = 0;
    final drained = _selfTriggers;
    _selfTriggers = 0;
    _selfWriteWatermark = null;
    return drained > 0;
  }
}
