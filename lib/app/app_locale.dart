import 'package:flutter/widgets.dart';

import '../core/i18n/locales.dart';

/// Values of `preferences.language`: empty means "follow the system", as in
/// the original client. The others are the UI locales this app ships.
const uiLanguageSystem = '';
const uiLanguageOptions = [uiLanguageSystem, 'en', 'zh-CN', 'zh-TW'];

const appLocaleEn = Locale('en');
const appLocaleZhHans = Locale('zh');
const appLocaleZhHant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

/// Picks the app locale from the language preference, falling back to the OS
/// locale through the original's UI-locale rule (HK/MO → Traditional).
///
/// Unlike the original rule, a script subtag (`zh-Hant`, `zh_Hant`) is also
/// honoured, and `_` separators from `Platform.localeName` are accepted.
Locale resolveAppLocale(String preference, String systemLocale) {
  final tag = preference.isEmpty ? systemLocale : preference;
  final dashed = tag.replaceAll('_', '-');
  if (dashed.toLowerCase().contains('hant')) return appLocaleZhHant;
  return switch (normalizeUiLanguage(dashed)) {
    'zh-CN' => appLocaleZhHans,
    'zh-TW' => appLocaleZhHant,
    _ => appLocaleEn,
  };
}
