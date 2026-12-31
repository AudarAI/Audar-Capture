import 'monitor_logic.dart';

/// One history entry without its image bytes or pasteboard flavours.
class ClipMeta {
  const ClipMeta({
    required this.id,
    required this.contentType,
    required this.textContent,
    required this.hasImage,
    required this.sourceApp,
    required this.createdAt,
    required this.lastUsedAt,
    this.useCount = 1,
    this.isPinned = false,
  });

  final int id;
  final ClipContentType contentType;

  /// Text, the HTML's plain text, or file paths one per line; null for images.
  final String? textContent;
  final bool hasImage;
  final String? sourceApp;
  final DateTime createdAt;
  final DateTime lastUsedAt;
  final int useCount;
  final bool isPinned;

  bool get hasText => textContent != null && textContent!.isNotEmpty;

  ClipMeta copyWith({DateTime? lastUsedAt, int? useCount, bool? isPinned}) =>
      ClipMeta(
        id: id,
        contentType: contentType,
        textContent: textContent,
        hasImage: hasImage,
        sourceApp: sourceApp,
        createdAt: createdAt,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
        useCount: useCount ?? this.useCount,
        isPinned: isPinned ?? this.isPinned,
      );
}

/// Type filter of the panel and the page: one content type, or pinned.
enum ClipFilter {
  text,
  html,
  image,
  file,
  pinned;

  static ClipFilter? parse(Object? v) =>
      values.where((f) => f.name == v).firstOrNull;
}

/// The store's order: pinned first, then most recently used, newest id first.
int compareClips(ClipMeta a, ClipMeta b) {
  if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
  final used = b.lastUsedAt.compareTo(a.lastUsedAt);
  return used != 0 ? used : b.id - a.id;
}

List<ClipMeta> sortClips(Iterable<ClipMeta> clips) =>
    [...clips]..sort(compareClips);

List<ClipMeta> filterClips(List<ClipMeta> clips, ClipFilter? filter) =>
    switch (filter) {
      null => clips,
      ClipFilter.pinned => clips.where((c) => c.isPinned).toList(),
      ClipFilter.text =>
        clips.where((c) => c.contentType == ClipContentType.text).toList(),
      ClipFilter.html =>
        clips.where((c) => c.contentType == ClipContentType.html).toList(),
      ClipFilter.image =>
        clips.where((c) => c.contentType == ClipContentType.image).toList(),
      ClipFilter.file =>
        clips.where((c) => c.contentType == ClipContentType.filePath).toList(),
    };

/// Case-insensitive substring search over the clip text (images never match).
List<ClipMeta> searchClips(List<ClipMeta> clips, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return clips;
  return clips
      .where((c) => c.textContent?.toLowerCase().contains(q) ?? false)
      .toList();
}

/// A text clip shown with the JSON badge.
bool isJsonText(String? text) {
  if (text == null) return false;
  final t = text.trim();
  return (t.startsWith('{') || t.startsWith('[')) && t.length > 2;
}

/// A single-line http(s) URL.
bool isUrlText(String? text) {
  if (text == null) return false;
  final t = text.trim();
  return !t.contains('\n') && RegExp(r'^https?://\S+$').hasMatch(t);
}

/// The paths of a file clip, one per line, blank lines dropped.
List<String> clipFilePaths(ClipMeta clip) =>
    clip.contentType != ClipContentType.filePath
    ? const []
    : (clip.textContent ?? '')
          .split('\n')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();

String fileBaseName(String path) {
  final parts = path.split(RegExp(r'[/\\]'));
  return parts.lastWhere((p) => p.isNotEmpty, orElse: () => path);
}

/// One line for list rows: file names, or the text with whitespace collapsed;
/// empty for images.
String clipPreviewLine(ClipMeta clip) {
  final names = clipFilePaths(clip).map(fileBaseName).toList();
  if (names.isNotEmpty) return names.join(', ');
  return (clip.textContent ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Relative age: just now, then minutes, hours,
/// days (under 30) and 30-day months.
enum AgeUnit { justNow, minutes, hours, days, months }

(AgeUnit, int) relativeAge(DateTime then, DateTime now) {
  final diff = now.difference(then);
  if (diff.isNegative || diff.inSeconds < 60) return (AgeUnit.justNow, 0);
  if (diff.inMinutes < 60) return (AgeUnit.minutes, diff.inMinutes);
  if (diff.inHours < 24) return (AgeUnit.hours, diff.inHours);
  if (diff.inDays < 30) return (AgeUnit.days, diff.inDays);
  return (AgeUnit.months, diff.inDays ~/ 30);
}

/// List sections of the Clipboard page.
enum ClipGroup { pinned, today, yesterday, earlier }

/// Grouped by last use (the sort key, so every group stays contiguous).
ClipGroup clipGroup(ClipMeta clip, DateTime now) {
  if (clip.isPinned) return ClipGroup.pinned;
  final todayStart = DateTime(now.year, now.month, now.day);
  final used = clip.lastUsedAt.toLocal();
  if (!used.isBefore(todayStart)) return ClipGroup.today;
  if (!used.isBefore(todayStart.subtract(const Duration(days: 1)))) {
    return ClipGroup.yesterday;
  }
  return ClipGroup.earlier;
}

/// After deleting [deletedId] from the visible [clips]: the next clip, else
/// the previous one.
int? selectionAfterDelete(List<ClipMeta> clips, int deletedId) {
  final i = clips.indexWhere((c) => c.id == deletedId);
  if (i < 0) return null;
  if (i + 1 < clips.length) return clips[i + 1].id;
  return i > 0 ? clips[i - 1].id : null;
}

/// Moves the selection by [delta] within [clips], clamped.
int? moveSelection(List<ClipMeta> clips, int? currentId, int delta) {
  if (clips.isEmpty) return null;
  final i = currentId == null ? -1 : clips.indexWhere((c) => c.id == currentId);
  if (i < 0) return delta < 0 ? clips.last.id : clips.first.id;
  return clips[(i + delta).clamp(0, clips.length - 1)].id;
}

/// Allowed history sizes (Settings).
const minMaxClips = 10, maxMaxClips = 10000, defaultMaxClips = 500;

const defaultIgnoredApps =
    '1Password,Keychain Access,KeePassXC,Bitwarden,Dashlane,LastPass,Enpass';
