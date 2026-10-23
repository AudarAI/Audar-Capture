import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Locale;

import '../core/config/user_config.dart';
import '../core/hotkeys/blacklist.dart';
import '../core/hotkeys/hotkey_config.dart';
import '../core/i18n/language_variants.dart';
import '../core/log/logger.dart';
import '../platform/app_tray.dart';
import '../platform/float_bar_panel.dart';
import '../platform/global_hotkeys.dart';
import '../platform/mic_capture.dart';
import '../platform/platform_services.dart';
import '../platform/permission_helper_panel.dart';
import '../platform/system_permissions.dart';
import '../services/dictation/dictation_controller.dart';
import '../services/flow/flow_client.dart';
import '../services/hotkeys/global_hotkey_service.dart';
import '../services/permissions/drag_helper.dart';
import '../services/stats/record_stats.dart';
import '../services/auth/audar_auth.dart';
import '../services/flow/flow_socket.dart';
import '../services/stt/audar_stt_session.dart';
import '../services/stt/stt_session.dart';
import '../l10n/app_localizations.dart';
import '../ui/strings.dart';
import 'app_locale.dart';
import 'menu_bar.dart';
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
    required this.stats,
    this.permissions = const UngatedPermissions(),
    this.launchDiagnostics = const NoPermissionHelper(),
    this.dragHelper,
    this.globalHotkeys,
    this.tray = const NoAppTray(),
    this.trayPresenter,
    this.floatBarPresenter,
  });

  final SettingsRepository settings;
  final HotkeyConfigService hotkeys;
  final FlowClient flow;
  final DictationController dictation;

  /// Audar SSO session; its tokens authenticate [AudarSttSession].
  final AudarAuth audarAuth;

  /// OS privacy permissions (Settings › Permissions and the banner).
  final SystemPermissions permissions;

  /// Why macOS may not be able to grant this build anything (debug runs).
  final LaunchDiagnosticsSource launchDiagnostics;

  /// "Drag the app into the list" panel shown next to System Settings.
  final PermissionDragHelper? dragHelper;

  /// System-wide voice hotkeys (Fn hold-to-talk on mac); null without a tap.
  final GlobalHotkeyService? globalHotkeys;

  /// Menu bar item; the window hides there when closed or minimised.
  final AppTray tray;

  /// Lifetime word count / time saved shown in the tray.
  final RecordStats stats;

  /// Keeps [tray] in step with settings, stats and dictation.
  final TrayPresenter? trayPresenter;

  /// Shows dictation state over other apps while the window is hidden.
  final FloatBarPresenter? floatBarPresenter;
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
    DragHelperPanel? dragHelperPanel,
    LaunchDiagnosticsSource? launchDiagnostics,
    GlobalHotkeys? nativeHotkeys,
    AppTray? tray,
    FloatBarPanel? floatBarPanel,
    HotkeyPlatform? platform,
    String? systemLocale,
    DateTime Function()? clock,
  }) {
    final store = UserConfigStore(backend ?? JsonFileConfigBackend(defaultConfigFile()));
    final settings = SettingsRepository(store);
    final hp = platform ?? currentHotkeyPlatform();
    final locale = systemLocale ?? Platform.localeName;
    // Validation messages, tray texts etc. use the currently selected UI language.
    AppLocalizations l10n() => lookupAppLocalizations(resolveAppLocale(settings.language, locale));
    final hotkeys = HotkeyConfigService(store, platform: hp, translate: (key) => trKey(l10n(), key));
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
      inserter: inserter ?? FallbackInserter.forCurrentPlatform(),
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
        microphoneId: settings.selectedMicrophone.isEmpty ? null : settings.selectedMicrophone,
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
    final perms = permissions ?? NativeSystemPermissions.forCurrentPlatform(opener: urlOpener);
    // The panel and diagnostics only exist in the macOS runner.
    final native = perms is NativeSystemPermissions ? NativePermissionHelper() : null;
    final panel = dragHelperPanel ?? native;
    final tap = nativeHotkeys ?? NativeGlobalHotkeys.forCurrentPlatform();
    final globalHotkeys =
        tap.supported ? GlobalHotkeyService(native: tap, hotkeys: hotkeys, dictation: dictation) : null;
    unawaited(globalHotkeys?.start());
    final appTray = tray ?? NativeAppTray.forCurrentPlatform();
    final stats = RecordStats(store, dictation.results);
    final trayPresenter = TrayPresenter(
        tray: appTray, settings: settings, stats: stats, dictation: dictation, l10n: l10n, version: appVersion);
    final floatBar = FloatBarPresenter(
        panel: floatBarPanel ?? NativeFloatBarPanel.forCurrentPlatform(), dictation: dictation, l10n: l10n);
    if (audarAuth.status == AudarAuthStatus.signedIn) unawaited(audarAuth.fetchAccount());
    return AppServices(
        settings: settings,
        hotkeys: hotkeys,
        flow: flow,
        dictation: dictation,
        systemLocale: locale,
        audarAuth: audarAuth,
        permissions: perms,
        launchDiagnostics: launchDiagnostics ?? native ?? const NoPermissionHelper(),
        dragHelper: panel == null ? null : PermissionDragHelper(panel: panel, permissions: perms),
        globalHotkeys: globalHotkeys,
        tray: appTray,
        stats: stats,
        trayPresenter: trayPresenter,
        floatBarPresenter: floatBar);
  }

  static String _newCuid(UserConfigStore store) {
    final r = math.Random.secure();
    final cuid = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    store.set('device', 'cuid', cuid);
    return cuid;
  }

  Future<void> dispose() async {
    await dragHelper?.dispose();
    await globalHotkeys?.dispose();
    trayPresenter?.dispose();
    floatBarPresenter?.dispose();
    stats.dispose();
    dictation.dispose();
    audarAuth.dispose();
    await flow.close();
    await hotkeys.dispose();
    await settings.store.dispose();
  }
}
