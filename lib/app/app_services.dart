import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Locale;

import '../core/config/user_config.dart';
import '../core/hotkeys/blacklist.dart';
import '../core/hotkeys/hotkey_config.dart';
import '../core/i18n/language_variants.dart';
import '../core/log/logger.dart';
import '../platform/mic_capture.dart';
import '../platform/platform_services.dart';
import '../platform/system_permissions.dart';
import '../services/dictation/dictation_controller.dart';
import '../services/flow/flow_client.dart';
import '../services/auth/audar_auth.dart';
import '../services/flow/flow_socket.dart';
import '../services/stt/audar_stt_session.dart';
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
    required this.audarAuth,
    this.permissions = const UngatedPermissions(),
  });

  final SettingsRepository settings;
  final HotkeyConfigService hotkeys;
  final FlowClient flow;
  final DictationController dictation;

  /// Audar SSO session; its tokens authenticate [AudarSttSession].
  final AudarAuth audarAuth;

  /// OS privacy permissions (Settings › Permissions and the banner).
  final SystemPermissions permissions;
  final String systemLocale;

  /// Locale the UI should render in right now.
  Locale get appLocale => resolveAppLocale(settings.language, systemLocale);

  static String _home() =>
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;

  static File defaultConfigFile() => File('${_home()}/.speakly/user-config.json');

  static Directory defaultLogDir() => Directory('${_home()}/.speakly/logs');

  factory AppServices.create({
    ConfigBackend? backend,
    FlowSocketConnector? connector,
    AudarHttp? audarHttp,
    AudarSocketConnector? audarConnector,
    UrlOpener? urlOpener,
    DeepLinks? deepLinks,
    AudioCapture? capture,
    TextInserter? inserter,
    SystemPermissions? permissions,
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
      log: const Logger('flow').info,
    );
    final audarAuth = AudarAuth(
      apiBase: () => Uri.parse(settings.audarApiBase),
      store: store,
      opener: urlOpener ?? const SystemUrlOpener(),
      callbacks: (deepLinks ?? AppLinksDeepLinks()).links,
      http: audarHttp,
      clock: clock,
    );
    final audarTokens = AudarTokenProvider(
      apiBase: () => Uri.parse(settings.audarApiBase),
      authHeaders: () async => {'Authorization': 'Bearer ${await audarAuth.accessToken()}'},
      onUnauthorized: audarAuth.forceRefresh,
      clock: clock,
      http: audarHttp,
    );
    final dictation = DictationController(
      capture: capture ?? RecordMicCapture(),
      inserter: inserter ?? ClipboardInserter(),
      // Read per utterance, so switching backends needs no restart.
      createSession: (sid, codec) => settings.sttBackend == 'audar'
          ? AudarSttSession(
              tokens: audarTokens,
              connector: audarConnector ?? IoAudarSocket.connect,
              wsBase: settings.audarWsBase,
              codec: codec,
              language: settings.audarLanguage.isEmpty ? null : settings.audarLanguage,
            )
          : SttSession(client: flow, sessionId: sid, codec: codec),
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
    if (audarAuth.status == AudarAuthStatus.signedIn) unawaited(audarAuth.fetchAccount());
    return AppServices(
        settings: settings,
        hotkeys: hotkeys,
        flow: flow,
        dictation: dictation,
        systemLocale: locale,
        audarAuth: audarAuth,
        permissions: permissions ?? NativeSystemPermissions.forCurrentPlatform(opener: urlOpener));
  }

  static String _newCuid(UserConfigStore store) {
    final r = math.Random.secure();
    final cuid = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    store.set('device', 'cuid', cuid);
    return cuid;
  }

  Future<void> dispose() async {
    dictation.dispose();
    audarAuth.dispose();
    await flow.close();
    await hotkeys.dispose();
    await settings.store.dispose();
  }
}
