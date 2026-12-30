import '../data/tables.g.dart' as tables;

/// UI locales shipped with the app (SPEC L-3).
const supportedUiLocales = [
  'en',
  'zh-CN',
  'zh-TW',
  'ja-JP',
  'ko-KR',
  'es-ES',
  'pt-BR',
  'fr-FR',
  'de-DE',
  'it-IT', //
  'ru-RU',
  'ar-EG',
  'he-IL',
  'hi-IN',
  'id-ID',
  'ms-MY',
  'nl-NL',
  'pl-PL',
  'th-TH',
];

const rtlUiLocales = {'ar-EG', 'he-IL'};

const _baseToUiLocale = {
  'ja': 'ja-JP',
  'ko': 'ko-KR',
  'es': 'es-ES',
  'pt': 'pt-BR',
  'fr': 'fr-FR',
  'de': 'de-DE', //
  'it': 'it-IT',
  'ru': 'ru-RU',
  'ar': 'ar-EG',
  'he': 'he-IL',
  'hi': 'hi-IN',
  'id': 'id-ID',
  'ms': 'ms-MY', 'nl': 'nl-NL', 'pl': 'pl-PL', 'th': 'th-TH', 'en': 'en',
};

/// Locale string → supported UI locale. Only `-` separates subtags here, so
/// `zh_TW` falls back to `en`; HK/MO map to zh-TW.
String normalizeUiLanguage(String locale) {
  final lower = locale.toLowerCase();
  for (final l in supportedUiLocales) {
    if (l.toLowerCase() == lower) return l;
  }
  final base = lower.split('-').first;
  if (base == 'zh') {
    return lower.contains('tw') || lower.contains('hk') || lower.contains('mo')
        ? 'zh-TW'
        : 'zh-CN';
  }
  return _baseToUiLocale[base] ?? 'en';
}

/// Translation popup target derived from the UI locale (SPEC L-2).
String uiLocaleToTargetLang(String uiLocale) {
  final m = RegExp(r'^[a-z]{2}').firstMatch(uiLocale.toLowerCase());
  final code = m?.group(0) ?? '';
  return tables.translationLanguages.any((l) => l['code'] == code)
      ? code
      : tables.defaultTargetLanguage;
}
