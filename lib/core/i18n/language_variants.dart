import '../data/tables.g.dart' as tables;
import '../js_compat.dart';

class LanguageVariantGroup {
  const LanguageVariantGroup(this.baseCode, this.defaultVariant, this.variants);
  final String baseCode;
  final String defaultVariant;
  final List<String> variants;
}

/// Languages whose output spelling/script can be chosen (SPEC L-1).
const languageVariantGroups = [
  LanguageVariantGroup('en', 'en-US', ['en-US', 'en-GB', 'en-AU', 'en-CA']),
  LanguageVariantGroup('zh', 'zh-CN', ['zh-CN', 'zh-HK', 'zh-TW']),
];

LanguageVariantGroup? languageVariantGroup(String base) {
  for (final g in languageVariantGroups) {
    if (g.baseCode == base) return g;
  }
  return null;
}

/// Picks a variant from a locale hint using *substring* tests, as the original
/// does (so `ca-ES` → `en-CA`, `zh-Hant-HK` → `zh-TW`).
String defaultVariantForBase(String base, String hint) {
  final g = languageVariantGroup(base);
  if (g == null) return '';
  final l = hint.toLowerCase();
  if (base == 'zh') {
    if (l.contains('tw') || l.contains('hant')) return 'zh-TW';
    if (l.contains('hk') || l.contains('mo')) return 'zh-HK';
    return 'zh-CN';
  }
  if (l.contains('gb')) return 'en-GB';
  if (l.contains('au')) return 'en-AU';
  if (l.contains('ca')) return 'en-CA';
  return 'en-US';
}

Map<String, String> buildDefaultOutputLanguageMap(String hint) => {
      for (final g in languageVariantGroups) g.baseCode: defaultVariantForBase(g.baseCode, hint),
    };

/// Saved choices win only when they are valid variants of their group.
/// Like the original, a null map is a programming error.
Map<String, String> mergeOutputLanguageMap(Map<String, Object?>? saved, String hint) {
  if (saved == null) throw ArgumentError.notNull('saved');
  final out = buildDefaultOutputLanguageMap(hint);
  for (final g in languageVariantGroups) {
    final v = saved[g.baseCode];
    if (jsTruthy(v) && v is String && g.variants.contains(v)) out[g.baseCode] = v;
  }
  return out;
}

String? _canonicalVariant(String code) {
  final l = code.toLowerCase();
  for (final g in languageVariantGroups) {
    for (final v in g.variants) {
      if (v.toLowerCase() == l) return v;
    }
  }
  return null;
}

String? systemLocaleVariantLabelKey(String locale) => _canonicalVariant(locale);

final _tw = RegExp(r'\btw\b'), _hk = RegExp(r'\bhk\b'), _mo = RegExp(r'\bmo\b');

/// OS locale (e.g. `en_GB`, `zh-Hant-HK`) → BCP-47 tag used for dictation.
String normalizeOsLocale(String raw) {
  final trimmed = jsTrim(raw);
  if (trimmed.isEmpty) return 'en';
  final bcp = trimmed.replaceAll('_', '-');
  final exact = _canonicalVariant(bcp);
  if (exact != null) return exact;
  final lower = bcp.toLowerCase();
  final lang = lower.split('-').first;
  if (lang == 'zh') {
    if (lower.contains('hant') || _tw.hasMatch(lower)) return 'zh-TW';
    if (_hk.hasMatch(lower) || _mo.hasMatch(lower)) return 'zh-HK';
    return 'zh-CN';
  }
  if (lang == 'en') return defaultVariantForBase('en', lower);
  return bcp;
}

final List<String> spokenLanguageCodes = [for (final e in tables.spokenLanguages) e.$1];
final Set<String> _spokenSet = spokenLanguageCodes.toSet();

List<String> sanitizeSpokenLanguages(Object? raw) {
  if (raw is! List) return [];
  final seen = <String>{};
  return [
    for (final e in raw)
      if (e is String && _spokenSet.contains(e) && seen.add(e)) e,
  ];
}

List<String> applyVariantsToSpokenLanguages(List<String> codes, Map<String, Object?> map) => [
      for (final c in codes)
        if (jsTruthy(map[c.split('-').first]) && _spokenSet.contains(c)) map[c.split('-').first].toString() else c,
    ];
