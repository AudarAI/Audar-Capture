import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Locale;

import '../core/config/user_config.dart';
import '../core/hotkeys/blacklist.dart';
import '../core/hotkeys/hotkey_config.dart';
import '../core/i18n/language_variants.dart';
import '../platform/platform_services.dart';
import '../services/dictation/dictation_controller.dart';
import '../services/flow/flow_client.dart';
import '../services/flow/flow_socket.dart';
import '../services/stt/stt_session.dart';
import '../l10n/app_localizations.dart';
import '../ui/strings.dart';
import 'app_locale.dart';
import 'settings_repository.dart';

const appVersion = '0.1.0';

HotkeyPlatform currentHotkeyPlatform() => Platform.isMacOS
    ? HotkeyPlatform.mac
    : Platform.isWindows
        ? HotkeyPlatform.windows
        : HotkeyPlatform.linux;

/// Composition root: builds the object graph used by the UI.
class AppServices {
  AppServices({
    required this.settings,
    required this.hotkeys,
    required this.flow,
    required this.dictation,
    required this.systemLocale,
  });

  final SettingsRepository settings;
  final HotkeyConfigService hotkeys;
  final FlowClient flow;
  final DictationController dictation;
  final String systemLocale;

  /// Locale the UI should render in right now.
  Locale get appLocale => resolveAppLocale(settings.language, systemLocale);

  static File defaultConfigFile() {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;
    return File('$home/.speakly/user-config.json');
  }

  factory AppServices.create({
    ConfigBackend? backend,
    FlowSocketConnector? connector,
    AudioCapture? capture,
    TextInserter? inserter,
    HotkeyPlatform? platform,
    String? systemLocale,
    DateTime Function()? clock,
  }) {
    final store = UserConfigStore(backend ?? JsonFileConfigBackend(defaultConfigFile()));
    final settings = SettingsRepository(store);
    final hp = platform ?? currentHotkeyPlatform();
    final locale = systemLocale ?? Platform.localeName;
    // Validation messages are produced in the currently selected UI language.
    final hotkeys = HotkeyConfigService(store,
        platform: hp,
        translate: (key) => trKey(lookupAppLocalizations(resolveAppLocale(settings.language, locale)), key));
    final clientId = store.get('device', 'cuid').isNotEmpty ? store.get('device', 'cuid') : _newCuid(store);
    final flow = FlowClient(
      config: FlowClientConfig(
        wsBase: settings.serverBase,
        clientId: clientId,
        appVersion: appVersion,
        channel: switch (hp) { HotkeyPlatform.mac => 'macos', HotkeyPlatform.windows => 'windows', _ => 'linux' },
        appId: 'speakly-flutter',
        userAgent: 'SpeaklyFlutter/$appVersion ${Platform.operatingSystem}/${Platform.operatingSystemVersion}',
      ),
      connector: connector ?? IoFlowSocket.connect,
      sessionCookie: () => settings.sessionId.isEmpty ? null : settings.sessionId,
      clock: clock,
    );
    final dictation = DictationController(
      capture: capture ?? SyntheticPcmCapture(),
      inserter: inserter ?? ClipboardInserter(),
      createSession: (sid, codec) => SttSession(client: flow, sessionId: sid, codec: codec),
      clock: clock,
      settings: () => DictationSettings(
        dictationEnabled: settings.dictationEnabled,
        agentModeEnabled: settings.agentModeEnabled,
        showMiddleResult: settings.showDictationMiddleResult,
        voiceInputMode: settings.voiceInputMode,
      ),
      contextProvider: () async => {
        'language': normalizeOsLocale(locale),
        'language_settings': settings.languageSettings(locale),
        if (settings.spokenLanguages.isNotEmpty)
          'spoken_languages': applyVariantsToSpokenLanguages(settings.spokenLanguages, settings.outputLanguageMap(locale)),
        'os': {'type': Platform.operatingSystem, 'version': Platform.operatingSystemVersion},
        'app': {'version': appVersion},
        'enableAIPolish': true,
      },
    );
    return AppServices(settings: settings, hotkeys: hotkeys, flow: flow, dictation: dictation, systemLocale: locale);
  }

  static String _newCuid(UserConfigStore store) {
    final r = math.Random.secure();
    final cuid = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    store.set('device', 'cuid', cuid);
    return cuid;
  }

  Future<void> dispose() async {
    dictation.dispose();
    await flow.close();
    await hotkeys.dispose();
    await settings.store.dispose();
  }
}
