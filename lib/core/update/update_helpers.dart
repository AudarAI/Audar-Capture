import '../js_compat.dart';

/// Minimal `latest*.yml` reader (SPEC M-7). `version:` must start a line;
/// `url:` entries may be indented or list items.
({String version, List<String> fileUrls})? parseUpdateFeedManifest(
  String? text,
) {
  if (text == null || text.isEmpty) return null;
  final v = RegExp(
    r'''^version:\s*['"]?([^'"\s]+)''',
    multiLine: true,
  ).firstMatch(text);
  if (v == null) return null;
  final urls = RegExp(
    r'''^\s*-?\s*url:\s*['"]?([^'"\s]+)''',
    multiLine: true,
  ).allMatches(text).map((m) => m.group(1)!).toList();
  return (version: v.group(1)!, fileUrls: urls);
}

/// First `.dmg` (darwin) / `.exe` (others) URL, else the first URL.
String? pickInstallerUrl(List<String> fileUrls, String platform) {
  if (fileUrls.isEmpty) return null;
  final ext = platform == 'darwin' ? '.dmg' : '.exe';
  return fileUrls.firstWhere(
    (u) => u.toLowerCase().endsWith(ext),
    orElse: () => fileUrls.first,
  );
}

const releaseNotesMaxLength = 200;

/// Release notes → one plain-text line of at most 200 chars plus `…` (SPEC M-8).
String? normalizeReleaseNotes(Object? notes) {
  String text;
  if (notes is List) {
    text = notes
        .map((e) => e is Map && e['note'] is String ? e['note'] as String : '')
        .where((n) => jsTrim(n).isNotEmpty)
        .join(' ');
  } else if (notes is String) {
    text = notes;
  } else {
    return null;
  }
  text = jsTrim(jsCollapseWs(text.replaceAll(RegExp('<[^>]*>'), ' ')));
  if (text.isEmpty) return null;
  if (text.length <= releaseNotesMaxLength) return text;
  var cut = text.substring(0, releaseNotesMaxLength);
  final lastSpace = cut.lastIndexOf(' ');
  if (lastSpace > 100) cut = cut.substring(0, lastSpace);
  return '${jsTrimEnd(cut)}…';
}

final _distId = RegExp(r'^sp\d{6}$');

/// Distribution (install-source) ids look like `sp123456` (SPEC M-9).
String normalizeDistributionId(Object? candidate) {
  if (candidate is! String) return '';
  final t = jsTrim(candidate);
  return t.isNotEmpty && _distId.hasMatch(t) ? t : '';
}

String resolveDistributionFromBinary(
  Map<String, Object?>? pkgConfig,
  Object? envValue,
) {
  final fromPkg = normalizeDistributionId(pkgConfig?['distributionId']);
  return fromPkg.isNotEmpty ? fromPkg : normalizeDistributionId(envValue);
}

({bool shouldWrite, String? newValue}) decideDistributionWrite(
  String fromBinary,
  String? persisted,
) {
  if (fromBinary.isEmpty || persisted == fromBinary) {
    return (shouldWrite: false, newValue: null);
  }
  return (shouldWrite: true, newValue: fromBinary);
}

String resolveEffectiveDistribution(String? persisted, String fromBinary) =>
    (persisted != null && persisted.isNotEmpty) ? persisted : fromBinary;

const toolingArgPrefixes = [
  '--remote-debugging',
  '--remote-allow-origins',
  '--inspect',
  '--proxy-server',
  '--no-sandbox',
  '--enable-logging',
  '--user-data-dir',
  '--allow-pre-commit-input',
  '--updated',
];

/// True when the app was launched with non-tooling extra arguments, in which
/// case promotional UI is suppressed (SPEC M-10).
bool hasPromoBlockingLaunchArgs(List<String> argv, {required bool isPackaged}) {
  final skip = isPackaged ? 1 : 2;
  final extras = argv.length > skip ? argv.sublist(skip) : const <String>[];
  return extras.any(
    (a) => a != '.' && a.isNotEmpty && !toolingArgPrefixes.any(a.startsWith),
  );
}
