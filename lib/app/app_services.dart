import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;

import '../core/config/user_config.dart';
import '../core/hotkeys/blacklist.dart';
import '../core/hotkeys/hotkey_config.dart';
import '../core/i18n/language_variants.dart';
import '../platform/app_tray.dart';
import '../platform/file_dialogs.dart';
import '../platform/float_bar_panel.dart';
import '../platform/global_hotkeys.dart';
import '../platform/meeting_detect_native.dart';
import '../platform/mic_capture.dart';
import '../platform/platform_services.dart';
import '../platform/permission_helper_panel.dart';
import '../platform/system_permissions.dart';
import '../services/dictation/dictation_controller.dart';
import '../services/hotkeys/global_hotkey_service.dart';
import '../services/permissions/drag_helper.dart';
import '../services/stats/record_stats.dart';
import '../services/auth/audar_auth.dart';
import '../services/meetings/live_transcriber.dart';
import '../services/meetings/meeting_detector.dart';
import '../services/meetings/meeting_end_presenter.dart';
import '../services/meetings/meeting_drafts.dart';
import '../services/meetings/meeting_recorder.dart';
import '../services/meetings/meetings_api.dart';
import '../services/stt/audar_stt_session.dart';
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
    required this.dictation,
    required this.systemLocale,
    required this.audarAuth,
    required this.stats,
    required this.meetingsApi,
    required this.meetingDrafts,
    required this.meetingRecorder,
    required this.meetingDetector,
    required this.meetingEndPresenter,
    this.fileDialogs = const NativeFileDialogs(),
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

  /// Audar Meeting Notes: server API, local recordings awaiting upload, and
  /// the recorder itself.
  final MeetingsApi meetingsApi;
  final MeetingDraftStore meetingDrafts;
  final MeetingRecorder meetingRecorder;

  /// Offers to record when Zoom, Teams, a browser… starts using the mic.
  final MeetingDetector meetingDetector;

  /// The floating end-of-meeting card.
  final MeetingEndPresenter meetingEndPresenter;

  /// Import / export panels.
  final FileDialogs fileDialogs;

  /// Locale the UI should render in right now.
  Locale get appLocale => resolveAppLocale(settings.language, systemLocale);

  static String _home() =>
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;

  static File defaultConfigFile() => File('${_home()}/.speakly/user-config.json');

  static Directory defaultLogDir() => Directory('${_home()}/.speakly/logs');

  static Directory defaultMeetingsDir() => Directory('${_home()}/.speakly/meetings');

  factory AppServices.create({
    ConfigBackend? backend,
    AudarHttp? audarHttp,
    AudarSocketConnector? audarConnector,
    UrlOpener? urlOpener,
    DeepLinks? deepLinks,
    AudioCapture? capture,
    AudioCapture? meetingCapture,
    MeetingUploader? meetingUploader,
    Directory? meetingsDir,
    FileDialogs? fileDialogs,
    MeetingDetectPlatform? meetingDetect,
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
      // Settings are read per utterance, so changes need no restart.
      createSession: (sid, codec) => AudarSttSession(
            tokens: audarTokens,
            connector: audarConnector ?? IoAudarSocket.connect,
            wsBase: settings.audarWsBase,
            codec: codec,
            language: settings.audarLanguage.isEmpty ? null : settings.audarLanguage,
          ),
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
    final meetingsApi = MeetingsApi(
      apiBase: () => Uri.parse(settings.audarApiBase),
      authHeaders: () async => {'Authorization': 'Bearer ${await audarAuth.accessToken()}'},
      onUnauthorized: audarAuth.forceRefresh,
      http: audarHttp,
      uploader: meetingUploader,
    );
    final meetingDrafts = MeetingDraftStore(meetingsDir ?? defaultMeetingsDir());
    final meetingRecorder = MeetingRecorder(
      // Its own recorder instance: a meeting and a dictation can overlap.
      capture: meetingCapture ?? RecordMicCapture(),
      api: meetingsApi,
      drafts: meetingDrafts,
      liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
        tokens: audarTokens,
        connector: audarConnector ?? IoAudarSocket.connect,
        wsBase: settings.audarWsBase,
        language: settings.audarLanguage.isEmpty ? null : settings.audarLanguage,
        elapsedMs: elapsedMs,
      ),
      microphoneId: () => settings.selectedMicrophone.isEmpty ? null : settings.selectedMicrophone,
      notesLanguage: () => settings.meetingNotesLanguage,
      autoEndEnabled: () => settings.meetingAutoEndEnabled,
      snoozedUntil: () => settings.meetingAutoEndSnoozeUntil,
      setSnoozedUntil: (until) => settings.meetingAutoEndSnoozeUntil = until,
      clock: clock,
    );
    final meetingPopups = meetingDetect ?? NativeMeetingDetect.forCurrentPlatform();
    final meetingDetector = MeetingDetector(
      platform: meetingPopups,
      // Recording needs Audar, so only offer it when signed in.
      enabled: () => audarAuth.status == AudarAuthStatus.signedIn,
      micBusy: () => meetingRecorder.isBusy || dictation.isRecording || dictation.isProcessing,
      texts: () {
        final l = l10n();
        return (title: l.mnDetectTitle, startLabel: l.mnDetectStart, subtitle: l.mnDetectOpen, closeLabel: l.mnDismiss);
      },
      clock: clock,
    );
    audarAuth.addListener(() => unawaited(meetingDetector.sync()));
    meetingRecorder.addListener(() {
      if (meetingRecorder.isActive) unawaited(meetingDetector.hidePopup());
    });
    meetingDetector.startRequests.listen((_) => unawaited(meetingRecorder.start()));
    meetingDetector.meetingAppPresence.listen(meetingRecorder.meetingAppsChanged);
    final meetingEndPresenter = MeetingEndPresenter(
      platform: meetingPopups,
      recorder: meetingRecorder,
      texts: () {
        final l = l10n();
        return (
          title: l.mnHardStopTitle,
          subtitle: l.mnHardStopSubtitle,
          stopLabel: l.mnStopNow,
          keepLabel: l.mnKeepRecording,
          snoozeTitle: l.mnSnoozeTitle,
          snoozeOptions: [
            (label: l.mnSnoozeMinutes(15), minutes: 15),
            (label: l.mnSnoozeMinutes(30), minutes: 30),
            (label: l.mnSnoozeHour, minutes: 60),
            (label: l.mnSnoozeDay, minutes: 24 * 60),
          ],
        );
      },
    );
    unawaited(meetingDetector.sync());
    if (audarAuth.status == AudarAuthStatus.signedIn) unawaited(audarAuth.fetchAccount());
    return AppServices(
        settings: settings,
        hotkeys: hotkeys,
        dictation: dictation,
        systemLocale: locale,
        audarAuth: audarAuth,
        permissions: perms,
        launchDiagnostics: launchDiagnostics ?? native ?? const NoPermissionHelper(),
        dragHelper: panel == null ? null : PermissionDragHelper(panel: panel, permissions: perms),
        globalHotkeys: globalHotkeys,
        tray: appTray,
        stats: stats,
        meetingsApi: meetingsApi,
        meetingDrafts: meetingDrafts,
        meetingRecorder: meetingRecorder,
        meetingDetector: meetingDetector,
        meetingEndPresenter: meetingEndPresenter,
        fileDialogs: fileDialogs ?? const NativeFileDialogs(),
        trayPresenter: trayPresenter,
        floatBarPresenter: floatBar);
  }

  Future<void> dispose() async {
    await dragHelper?.dispose();
    await globalHotkeys?.dispose();
    meetingEndPresenter.dispose();
    await meetingDetector.dispose();
    meetingRecorder.dispose();
    meetingDrafts.dispose();
    trayPresenter?.dispose();
    floatBarPresenter?.dispose();
    stats.dispose();
    dictation.dispose();
    audarAuth.dispose();
    await hotkeys.dispose();
    await settings.store.dispose();
  }
}
