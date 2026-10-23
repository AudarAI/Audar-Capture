import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/config/user_config.dart';
import '../core/i18n/language_variants.dart';
import 'app_locale.dart';

const defaultAudarApiBase = 'https://api.staging.audarai.com';

/// Typed view over the `user-config` sections the app uses (SPEC C-2).
class SettingsRepository extends ChangeNotifier {
  SettingsRepository(this.store);
  final UserConfigStore store;

  void _set(String section, String key, Object? v) {
    store.set(section, key, v);
    notifyListeners();
  }

  // voiceModes
  bool get dictationEnabled => store.getBool('voiceModes', 'dictationEnabled', true);
  set dictationEnabled(bool v) => _set('voiceModes', 'dictationEnabled', v);
  bool get agentModeEnabled => store.getBool('voiceModes', 'agentModeEnabled', true);
  set agentModeEnabled(bool v) => _set('voiceModes', 'agentModeEnabled', v);
  bool get noWakeModeEnabled => store.getBool('voiceModes', 'noWakeModeEnabled', false);
  set noWakeModeEnabled(bool v) => _set('voiceModes', 'noWakeModeEnabled', v);

  /// Reads `'faithful'` only on an exact match; anything else is `polish`.
  String get voiceInputMode => store.get('voiceModes', 'voiceInputMode') == 'faithful' ? 'faithful' : 'polish';
  set voiceInputMode(String v) => _set('voiceModes', 'voiceInputMode', v == 'faithful' ? 'faithful' : 'polish');

  // preferences
  bool get showDictationMiddleResult => store.getBool('preferences', 'showDictationMiddleResult', true);
  set showDictationMiddleResult(bool v) => _set('preferences', 'showDictationMiddleResult', v);
  bool get muteAudioWhenDictating => store.getBool('preferences', 'muteAudioWhenDictating', true);
  set muteAudioWhenDictating(bool v) => _set('preferences', 'muteAudioWhenDictating', v);

  /// Reads `'opus'` only on an exact match (default opus); otherwise `pcm`.
  String get audioCodec {
    final v = store.get('preferences', 'audioCodec');
    return v.isEmpty || v == 'opus' ? 'opus' : 'pcm';
  }

  set audioCodec(String v) => _set('preferences', 'audioCodec', v);

  /// UI language: `''` follows the system; otherwise `en`, `zh-CN` or `zh-TW`.
  String get language {
    final v = store.get('preferences', 'language');
    return uiLanguageOptions.contains(v) ? v : uiLanguageSystem;
  }

  set language(String v) => _set('preferences', 'language', uiLanguageOptions.contains(v) ? v : uiLanguageSystem);

  String get theme => store.get('preferences', 'theme', 'system');
  set theme(String v) => _set('preferences', 'theme', v);

  /// Chosen input device id (`''` = auto-detect, i.e. the system default) and
  /// its display name, as shown in the tray's "Select Microphone" menu.
  String get selectedMicrophone => store.get('preferences', 'selectedMicrophone');
  String get selectedMicrophoneLabel => store.get('preferences', 'selectedMicrophoneLabel');
  void selectMicrophone(String id, String label) {
    store.set('preferences', 'selectedMicrophoneLabel', id.isEmpty ? '' : label);
    _set('preferences', 'selectedMicrophone', id);
  }

  /// Hide the Dock icon while the window is in the tray (first-run default on).
  bool get autoHideDockIcon => store.getBool('preferences', 'autoHideDockIcon', true);
  set autoHideDockIcon(bool v) => _set('preferences', 'autoHideDockIcon', v);

  /// The one-time "still running in the menu bar" hint has been shown.
  bool get hasSeenTrayHint => store.getBool('preferences', 'hasSeenTrayHint', false);
  set hasSeenTrayHint(bool v) => _set('preferences', 'hasSeenTrayHint', v);

  // dictation languages
  /// `system` | `manual`; derived from legacy `autoDetectLanguages` when unset.
  String get languageVariantMode {
    final v = store.get('dictation', 'languageVariantMode');
    if (v == 'system' || v == 'manual') return v;
    return store.getBool('dictation', 'autoDetectLanguages', true) ? 'system' : 'manual';
  }

  set languageVariantMode(String v) {
    store.set('dictation', 'autoDetectLanguages', v == 'system');
    _set('dictation', 'languageVariantMode', v);
  }

  Map<String, String> storedOutputLanguageMap() {
    try {
      final v = jsonDecode(store.get('dictation', 'outputLanguageMap', '{}'));
      return v is Map ? {for (final e in v.entries) '${e.key}': '${e.value}'} : {};
    } catch (_) {
      return {};
    }
  }

  /// In system mode the stored map is ignored and derived from the OS locale.
  Map<String, String> outputLanguageMap(String systemLocale) => languageVariantMode == 'system'
      ? buildDefaultOutputLanguageMap(systemLocale)
      : mergeOutputLanguageMap(storedOutputLanguageMap(), normalizeOsLocale(systemLocale));

  void setOutputVariant(String base, String variant) =>
      _set('dictation', 'outputLanguageMap', jsonEncode({...storedOutputLanguageMap(), base: variant}));

  List<String> get spokenLanguages {
    try {
      return sanitizeSpokenLanguages(jsonDecode(store.get('dictation', 'spokenLanguages', '[]')));
    } catch (_) {
      return [];
    }
  }

  set spokenLanguages(List<String> v) => _set('dictation', 'spokenLanguages', jsonEncode(sanitizeSpokenLanguages(v)));

  /// Payload for `start.context.language_settings` (always manual detection off).
  Map<String, Object?> languageSettings(String systemLocale) => {
        'auto_detect_languages': false,
        'output_language_map': outputLanguageMap(systemLocale),
      };

  // connection (developer settings; not part of the original UI)
  String get serverBase => store.get('connection', 'wsBase', 'wss://www.genspark.ai');
  set serverBase(String v) => _set('connection', 'wsBase', v);
  String get sessionId => store.get('connection', 'sessionId');
  set sessionId(String v) => _set('connection', 'sessionId', v);

  /// Speech backend: `audar` only on an exact match, otherwise `genspark`.
  String get sttBackend => store.get('connection', 'sttBackend') == 'audar' ? 'audar' : 'genspark';
  set sttBackend(String v) => _set('connection', 'sttBackend', v == 'audar' ? 'audar' : 'genspark');

  /// Audar API origin (relay, account, speech). Blank resets to the default.
  String get audarApiBase {
    final v = store.get('connection', 'audarApiBase').trim();
    return v.isEmpty ? defaultAudarApiBase : v;
  }

  set audarApiBase(String v) => _set('connection', 'audarApiBase', v.trim());

  /// WebSocket origin derived from [audarApiBase] (https → wss, http → ws).
  Uri get audarWsBase {
    final api = Uri.parse(audarApiBase);
    return api.replace(scheme: api.scheme == 'http' ? 'ws' : 'wss');
  }

  /// Recognition language sent to Audar (e.g. `zh`); empty = auto-detect.
  String get audarLanguage => store.get('connection', 'audarLanguage').trim();
  set audarLanguage(String v) => _set('connection', 'audarLanguage', v.trim());
}
