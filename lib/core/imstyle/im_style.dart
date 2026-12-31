import '../js_compat.dart';

const imStyleConnectSourceIds = ['microsoft_teams', 'slack', 'google_chat'];
const imStyleSourceIds = [...imStyleConnectSourceIds, 'custom'];

const pasteMinMessages = 10;
const pasteMaxMessages = 500;
const pasteMaxMessageChars = 2000;

/// 1..500 non-blank strings of ≤2000 chars. The
/// 10-message minimum is advertised but not enforced here (SPEC M-16).
bool isValidPastedCorpus(Object? messages) {
  if (messages is! List ||
      messages.isEmpty ||
      messages.length > pasteMaxMessages) {
    return false;
  }
  return messages.every(
    (m) =>
        m is String && jsTrim(m).isNotEmpty && m.length <= pasteMaxMessageChars,
  );
}

const _matchers = [
  (
    source: 'microsoft_teams',
    bundleIds: ['com.microsoft.teams2', 'com.microsoft.teams'],
    appNames: ['ms-teams', 'ms-teams.exe', 'teams.exe'],
    prefixes: ['microsoft teams'],
  ),
  (
    source: 'slack',
    bundleIds: ['com.tinyspeck.slackmacgap'],
    appNames: ['slack', 'slack.exe'],
    prefixes: <String>[],
  ),
];

/// IM source for the frontmost app: bundle id first, then app name.
String? matchImStyleSourceByApp({String? bundleId, String? appName}) {
  final b = jsTrim(bundleId ?? '').toLowerCase();
  if (b.isNotEmpty) {
    for (final m in _matchers) {
      if (m.bundleIds.contains(b)) return m.source;
    }
  }
  final n = jsTrim(appName ?? '').toLowerCase();
  if (n.isEmpty) return null;
  for (final m in _matchers) {
    if (m.appNames.contains(n) || m.prefixes.any(n.startsWith)) return m.source;
  }
  return null;
}
