import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/clipboard/clip_list.dart';
import '../core/config/user_config.dart';
import '../core/i18n/language_variants.dart';
import '../core/i18n/speech_languages.dart';
import '../services/clipboard/clipboard_manager.dart' show ClipboardSettings;
import 'app_locale.dart';

/// Packaged builds always talk to this origin; override it at build time with
/// `--dart-define=AUDAR_API_BASE=https://…`.
const defaultAudarApiBase = String.fromEnvironment(
  'AUDAR_API_BASE',
  defaultValue: 'https://api.audarai.com',
);

/// Typed view over the `user-config` sections the app uses (SPEC C-2).
class SettingsRepository extends ChangeNotifier implements ClipboardSettings {
  SettingsRepository(this.store, {this.audarApiBaseEditable = kDebugMode});
  final UserConfigStore store;

  /// Whether the Audar API origin may be changed at runtime. Only development
  /// (debug) builds allow it; packaged builds are pinned to [defaultAudarApiBase].
  final bool audarApiBaseEditable;

  void _set(String section, String key, Object? v) {
    store.set(section, key, v);
    notifyListeners();
  }

  // voiceModes
  bool get dictationEnabled =>
      store.getBool('voiceModes', 'dictationEnabled', true);
  set dictationEnabled(bool v) => _set('voiceModes', 'dictationEnabled', v);
  bool get agentModeEnabled =>
      store.getBool('voiceModes', 'agentModeEnabled', true);
  set agentModeEnabled(bool v) => _set('voiceModes', 'agentModeEnabled', v);
  bool get noWakeModeEnabled =>
      store.getBool('voiceModes', 'noWakeModeEnabled', false);
  set noWakeModeEnabled(bool v) => _set('voiceModes', 'noWakeModeEnabled', v);

  // preferences
  bool get showDictationMiddleResult =>
      store.getBool('preferences', 'showDictationMiddleResult', true);
  set showDictationMiddleResult(bool v) =>
      _set('preferences', 'showDictationMiddleResult', v);
  bool get muteAudioWhenDictating =>
      store.getBool('preferences', 'muteAudioWhenDictating', true);
  set muteAudioWhenDictating(bool v) =>
      _set('preferences', 'muteAudioWhenDictating', v);

  /// UI language: `''` follows the system; otherwise `en`, `zh-CN` or `zh-TW`.
  String get language {
    final v = store.get('preferences', 'language');
    return uiLanguageOptions.contains(v) ? v : uiLanguageSystem;
  }

  set language(String v) => _set(
    'preferences',
    'language',
    uiLanguageOptions.contains(v) ? v : uiLanguageSystem,
  );

  String get theme => store.get('preferences', 'theme', 'system');
  set theme(String v) => _set('preferences', 'theme', v);

  /// Chosen input device id (`''` = auto-detect, i.e. the system default) and
  /// its display name, as shown in the tray's "Select Microphone" menu.
  String get selectedMicrophone =>
      store.get('preferences', 'selectedMicrophone');
  String get selectedMicrophoneLabel =>
      store.get('preferences', 'selectedMicrophoneLabel');
  void selectMicrophone(String id, String label) {
    store.set(
      'preferences',
      'selectedMicrophoneLabel',
      id.isEmpty ? '' : label,
    );
    _set('preferences', 'selectedMicrophone', id);
  }

  /// Hide the Dock icon while the window is in the tray (first-run default on).
  bool get autoHideDockIcon =>
      store.getBool('preferences', 'autoHideDockIcon', true);
  set autoHideDockIcon(bool v) => _set('preferences', 'autoHideDockIcon', v);

  /// The one-time "still running in the menu bar" hint has been shown.
  bool get hasSeenTrayHint =>
      store.getBool('preferences', 'hasSeenTrayHint', false);
  set hasSeenTrayHint(bool v) => _set('preferences', 'hasSeenTrayHint', v);

  // onboarding
  /// The first-run guide (`onboarding.firstRun`): `''` while it has never
  /// been finished or skipped (it then opens once at startup), `completed`
  /// or `skipped`. Replaying it from Settings never resets this.
  String get firstRunGuide {
    final v = store.get('onboarding', 'firstRun');
    return v == firstRunCompleted || v == firstRunSkipped ? v : '';
  }

  set firstRunGuide(String v) => _set(
    'onboarding',
    'firstRun',
    v == firstRunCompleted || v == firstRunSkipped ? v : '',
  );

  static const firstRunCompleted = 'completed';
  static const firstRunSkipped = 'skipped';

  /// Someone has dictated with this install before (the usage stats count a
  /// session): an existing user who updated, not a first-time one.
  bool get hasDictatedBefore => store.getInt('stats', 'sessionCount', 0) > 0;

  // dictation languages
  /// `system` | `manual`; derived from legacy `autoDetectLanguages` when unset.
  String get languageVariantMode {
    final v = store.get('dictation', 'languageVariantMode');
    if (v == 'system' || v == 'manual') return v;
    return store.getBool('dictation', 'autoDetectLanguages', true)
        ? 'system'
        : 'manual';
  }

  set languageVariantMode(String v) {
    store.set('dictation', 'autoDetectLanguages', v == 'system');
    _set('dictation', 'languageVariantMode', v);
  }

  Map<String, String> storedOutputLanguageMap() {
    try {
      final v = jsonDecode(store.get('dictation', 'outputLanguageMap', '{}'));
      return v is Map
          ? {for (final e in v.entries) '${e.key}': '${e.value}'}
          : {};
    } catch (_) {
      return {};
    }
  }

  /// In system mode the stored map is ignored and derived from the OS locale.
  Map<String, String> outputLanguageMap(String systemLocale) =>
      languageVariantMode == 'system'
      ? buildDefaultOutputLanguageMap(systemLocale)
      : mergeOutputLanguageMap(
          storedOutputLanguageMap(),
          normalizeOsLocale(systemLocale),
        );

  void setOutputVariant(String base, String variant) => _set(
    'dictation',
    'outputLanguageMap',
    jsonEncode({...storedOutputLanguageMap(), base: variant}),
  );

  List<String> get spokenLanguages {
    try {
      return sanitizeSpokenLanguages(
        jsonDecode(store.get('dictation', 'spokenLanguages', '[]')),
      );
    } catch (_) {
      return [];
    }
  }

  set spokenLanguages(List<String> v) => _set(
    'dictation',
    'spokenLanguages',
    jsonEncode(sanitizeSpokenLanguages(v)),
  );

  /// Payload for `start.context.language_settings` (always manual detection off).
  Map<String, Object?> languageSettings(String systemLocale) => {
    'auto_detect_languages': false,
    'output_language_map': outputLanguageMap(systemLocale),
  };

  /// Audar API origin (relay, account, speech). Blank resets to the default.
  /// A stored override is ignored unless [audarApiBaseEditable].
  String get audarApiBase {
    if (!audarApiBaseEditable) return defaultAudarApiBase;
    final v = store.get('connection', 'audarApiBase').trim();
    return v.isEmpty ? defaultAudarApiBase : v;
  }

  set audarApiBase(String v) {
    if (audarApiBaseEditable) _set('connection', 'audarApiBase', v.trim());
  }

  /// WebSocket origin derived from [audarApiBase] (https → wss, http → ws).
  Uri get audarWsBase {
    final api = Uri.parse(audarApiBase);
    return api.replace(scheme: api.scheme == 'http' ? 'ws' : 'wss');
  }

  // meeting notes
  /// Language the AI meeting notes are written in: `auto` follows the speech.
  String get meetingNotesLanguage {
    final v = store.get('recordingPreferences', 'notesLanguage').trim();
    return v.isEmpty ? 'auto' : v;
  }

  set meetingNotesLanguage(String v) => _set(
    'recordingPreferences',
    'notesLanguage',
    v.trim().isEmpty ? 'auto' : v.trim(),
  );

  /// Meetings also record what the Mac plays (the other people on a call),
  /// not just the microphone. Needs the System Audio Recording permission.
  bool get meetingRecordSystemAudio =>
      store.getBool('preferences', 'meetingRecordSystemAudio', true);
  set meetingRecordSystemAudio(bool v) =>
      _set('preferences', 'meetingRecordSystemAudio', v);

  /// Meeting auto-end detection: remind to stop recording when the meeting
  /// appears to have ended.
  bool get meetingAutoEndEnabled =>
      store.getBool('preferences', 'meetingAutoEndEnabled', true);
  set meetingAutoEndEnabled(bool v) =>
      _set('preferences', 'meetingAutoEndEnabled', v);

  /// End reminders are muted until then (`meetingAutoEndSnoozeUntilSec`, 0 = not muted).
  DateTime? get meetingAutoEndSnoozeUntil {
    final sec = store.getInt('preferences', 'meetingAutoEndSnoozeUntilSec', 0);
    return sec <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(sec * 1000);
  }

  set meetingAutoEndSnoozeUntil(DateTime? v) => _set(
    'preferences',
    'meetingAutoEndSnoozeUntilSec',
    v == null ? 0 : v.millisecondsSinceEpoch ~/ 1000,
  );

  // live translation
  /// Translation target (`recordingPreferences.targetLanguage`, e.g. `zh-CN`);
  /// `''` = off (the default).
  String get liveTranslateTarget =>
      store.get('recordingPreferences', 'targetLanguage').trim();
  set liveTranslateTarget(String v) =>
      _set('recordingPreferences', 'targetLanguage', v.trim());

  /// Transcript font step (`recordingPreferences.transcriptFontSize`).
  String get transcriptFontSize =>
      store.get('recordingPreferences', 'transcriptFontSize', 'standard');
  set transcriptFontSize(String v) =>
      _set('recordingPreferences', 'transcriptFontSize', v);

  // speech engine
  /// Who transcribes dictation: `cloud` (Audar) or `edge` (the on-device
  /// model on this Mac).
  String get speechEngine =>
      store.get('speech', 'engine') == 'edge' ? 'edge' : 'cloud';
  set speechEngine(String v) =>
      _set('speech', 'engine', v == 'edge' ? 'edge' : 'cloud');

  // spoken languages (independent of the interface language)
  /// The languages the user speaks, main language first; empty = Automatic.
  /// Stored as JSON in `speech.languages`. Before that key exists, it is
  /// read from the older per-engine keys (see [migrateSpeechLanguages]).
  List<String> get speechLanguages {
    if (!store.has('speech', 'languages')) return _legacySpeechLanguages();
    try {
      return sanitizeSpeechLanguages(
        jsonDecode(store.get('speech', 'languages', '[]')),
      );
    } catch (_) {
      return const [];
    }
  }

  /// Saves the choice. The older keys are kept in step with what each engine
  /// now receives, so an earlier version reads the same languages.
  set speechLanguages(List<String> v) {
    final clean = sanitizeSpeechLanguages(v);
    store.set(
      'connection',
      'audarLanguage',
      cloudSpeechLanguages.valueFor(clean) ?? '',
    );
    store.set('speech', 'edgeMode', edgeSpeechLanguages.modeFor(clean));
    _set('speech', 'languages', jsonEncode(clean));
  }

  /// Writes `speech.languages` once from the older keys: the free-text cloud
  /// `connection.audarLanguage` and the on-device `speech.edgeMode`. The
  /// selected engine's value wins; the older keys are left as they are.
  void migrateSpeechLanguages() {
    if (store.has('speech', 'languages')) return;
    store.set('speech', 'languages', jsonEncode(_legacySpeechLanguages()));
  }

  List<String> _legacySpeechLanguages() {
    if (speechEngine == speechEngineEdge) {
      final mode = store.get('speech', 'edgeMode');
      return EdgeSpeechLanguages.selectionForMode(
        EdgeSpeechLanguages.modes.contains(mode) ? mode : 'auto',
      );
    }
    return selectionForLegacyCloudLanguage(
      store.get('connection', 'audarLanguage'),
    );
  }

  /// `language` for Audar Cloud speech; null lets the server detect it.
  String? get cloudSpeechLanguage =>
      cloudSpeechLanguages.valueFor(speechLanguages);

  /// `mode` for the on-device model: `auto`, `ar`, `en` or `emirati`.
  String get edgeSpeechMode => edgeSpeechLanguages.modeFor(speechLanguages);

  /// Why the saved languages don't suit the selected engine, if they don't.
  /// The engine is never changed to fit; that engine's automatic detection
  /// is used until the user picks again.
  SpeechLanguageIssue? get speechLanguageIssue =>
      speechLanguagesFor(speechEngine).check(speechLanguages);

  /// On-device accuracy: `best` (beam 4) or `fast` (beam 1).
  String get edgeQuality =>
      store.get('speech', 'edgeQuality') == 'fast' ? 'fast' : 'best';
  set edgeQuality(String v) =>
      _set('speech', 'edgeQuality', v == 'fast' ? 'fast' : 'best');

  /// Use Audar Cloud when the on-device model can't be used (off by default:
  /// someone who chose on-device may not want audio to leave the Mac).
  bool get edgeCloudFallback =>
      store.getBool('speech', 'edgeCloudFallback', false);
  set edgeCloudFallback(bool v) => _set('speech', 'edgeCloudFallback', v);

  // clipboard manager
  /// Clipboard history on/off (`clipboardManager.enabled`, off by default).
  @override
  bool get clipboardEnabled =>
      store.getBool('clipboardManager', 'enabled', false);
  set clipboardEnabled(bool v) => _set('clipboardManager', 'enabled', v);

  /// Clips kept, clamped to 10–10,000 (default 500); pinned clips don't count.
  @override
  int get clipboardMaxClips => store
      .getInt('clipboardManager', 'maxClips', defaultMaxClips)
      .clamp(minMaxClips, maxMaxClips);
  set clipboardMaxClips(int v) =>
      _set('clipboardManager', 'maxClips', v.clamp(minMaxClips, maxMaxClips));

  /// Comma-separated app names whose copies are never recorded.
  @override
  String get clipboardIgnoredApps =>
      store.has('clipboardManager', 'ignoredApps')
      ? store.get('clipboardManager', 'ignoredApps')
      : defaultIgnoredApps;
  set clipboardIgnoredApps(String v) =>
      _set('clipboardManager', 'ignoredApps', v);

  /// Briefly show the panel whenever something new is copied.
  @override
  bool get clipboardShowOnCopy =>
      store.getBool('clipboardManager', 'showOnCopy', false);
  set clipboardShowOnCopy(bool v) => _set('clipboardManager', 'showOnCopy', v);

  /// The Clipboard page shows its history as cards rather than list + detail.
  bool get clipboardGridView =>
      store.get('clipboardManager', 'pageView') == 'grid';
  set clipboardGridView(bool v) =>
      _set('clipboardManager', 'pageView', v ? 'grid' : 'list');
}
