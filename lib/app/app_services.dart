import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart' show Locale;

import '../core/config/user_config.dart';
import '../core/hotkeys/blacklist.dart';
import '../core/hotkeys/hotkey_config.dart';
import '../core/i18n/language_variants.dart';
import '../platform/app_tray.dart';
import '../platform/clipboard_native.dart';
import '../platform/file_dialogs.dart';
import '../platform/float_bar_panel.dart';
import '../platform/global_hotkeys.dart';
import '../platform/meeting_detect_native.dart';
import '../platform/clip_player.dart';
import '../platform/native_mic.dart';
import '../platform/mic_capture.dart';
import '../platform/microphones.dart';
import '../platform/platform_services.dart';
import '../platform/permission_helper_panel.dart';
import '../platform/screen_capture_native.dart';
import '../platform/system_audio_capture.dart';
import '../platform/system_permissions.dart';
import '../core/permissions/permission_rules.dart' show PermissionState;
import '../services/dictation/dictation_controller.dart';
import '../services/hotkeys/global_hotkey_service.dart';
import '../services/permissions/drag_helper.dart';
import '../services/stats/record_stats.dart';
import '../services/auth/audar_auth.dart';
import '../services/clipboard/clip_store.dart';
import '../services/clipboard/clipboard_manager.dart';
import '../services/clipboard/thumbnailer.dart';
import '../ui/clipboard/clipboard_texts.dart';
import '../platform/subtitle_panel.dart';
import '../services/live_translate/live_translate_session.dart';
import '../services/live_translate/live_translator.dart';
import '../services/live_translate/lt_models.dart';
import '../services/live_translate/lt_presenters.dart';
import '../services/meetings/live_transcriber.dart';
import '../services/meetings/local_meetings.dart';
import '../services/meetings/meeting_detector.dart';
import '../services/meetings/on_device/meeting_polisher.dart';
import '../services/meetings/on_device/on_device_transcriber.dart';
import '../services/meetings/meeting_end_presenter.dart';
import '../services/meetings/meeting_drafts.dart';
import '../services/meetings/meeting_recorder.dart';
import '../services/meetings/meetings_api.dart';
import '../services/edge/edge_model_manager.dart';
import '../services/edge/speaker_model_manager.dart';
import '../services/stt/audar_stt_session.dart';
import '../services/stt/edge_stt_session.dart';
import '../l10n/app_localizations.dart';
import '../ui/strings.dart';
import 'app_locale.dart';
import 'menu_bar.dart';
import 'settings_repository.dart';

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
    required this.liveTranslate,
    required this.liveTranslateHistory,
    required this.liveTranslateEndPresenter,
    required this.subtitlePresenter,
    required this.clipboard,
    required this.edge,
    required this.speakers,
    required this.localMeetings,
    required this.meetingPolisher,
    required this.clipPlayer,
    this.fileDialogs = const NativeFileDialogs(),
    this.permissions = const UngatedPermissions(),
    this.launchDiagnostics = const NoPermissionHelper(),
    this.dragHelper,
    this.globalHotkeys,
    this.tray = const NoAppTray(),
    this.trayPresenter,
    this.floatBarPresenter,
    this.microphones = const NoMicrophoneDevices(),
    this.dictationOnDevice = _cloud,
    this.cloudFallback = _cloud,
  });

  static bool _cloud() => false;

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

  /// Live Translation: the running session, saved sessions, its idle end
  /// card and the floating subtitles.
  final LiveTranslateSession liveTranslate;
  final LtHistoryStore liveTranslateHistory;
  final LtEndPresenter liveTranslateEndPresenter;
  final LtSubtitlePresenter subtitlePresenter;

  /// Clipboard history and its floating panel.
  final ClipboardManager clipboard;

  /// The on-device speech model: install, load, update, remove.
  final EdgeModelManager edge;

  /// Speaker labels for on-device meetings (an add-on to [edge]).
  final SpeakerModelManager speakers;

  /// Meetings recorded and transcribed on this Mac, and the pass that
  /// re-transcribes their lines at full quality when the app is idle.
  final LocalMeetingStore localMeetings;
  final MeetingPolisher meetingPolisher;

  /// Plays a transcript line from its recording.
  final ClipPlayer clipPlayer;

  /// Meeting to open in Meeting Notes (set by Live Translation's AI notes).
  final ValueNotifier<String?> meetingToOpen = ValueNotifier(null);

  /// Import / export panels.
  final FileDialogs fileDialogs;

  /// Audio inputs to choose from (the setup guide's input selector).
  final MicrophoneDevices microphones;

  /// Whether dictation is transcribed on this Mac right now (the on-device
  /// engine) rather than by Audar Cloud. Read per call, like dictation does.
  final bool Function() dictationOnDevice;

  /// Whether "On this Mac" is chosen but audio goes to Audar Cloud right now,
  /// because the model is not usable and the user allowed the fallback.
  final bool Function() cloudFallback;

  /// Locale the UI should render in right now.
  Locale get appLocale => resolveAppLocale(settings.language, systemLocale);

  static String _home() =>
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.systemTemp.path;

  static File defaultConfigFile() => File('${_home()}/.audar/user-config.json');

  static Directory defaultLogDir() => Directory('${_home()}/.audar/logs');

  static Directory defaultMeetingsDir() =>
      Directory('${_home()}/.audar/meetings');

  static Directory defaultLiveTranslateDir() =>
      Directory('${_home()}/.audar/live-translate');

  static Directory defaultClipboardDir() =>
      Directory('${_home()}/.audar/clipboard');

  static Directory defaultEdgeDir() => Directory('${_home()}/.audar/on-device');

  factory AppServices.create({
    String appVersion = 'dev',
    ConfigBackend? backend,
    AudarHttp? audarHttp,
    AudarSocketConnector? audarConnector,
    UrlOpener? urlOpener,
    DeepLinks? deepLinks,
    AudioCapture? capture,
    AudioCapture? meetingCapture,
    MeetingUploader? meetingUploader,
    Directory? meetingsDir,
    Directory? liveTranslateDir,
    SubtitlePanel? subtitlePanel,
    ClipboardSource? clipboardSource,
    ClipboardPanel? clipboardPanel,
    ScreenCapture? screenCapture,
    FileOpener? fileOpener,
    Directory? clipboardDir,
    EdgeModelManager? edge,
    SpeakerModelManager? speakers,
    SystemAudioCapture? systemAudio,
    ClipPlayer? clipPlayer,
    FileDialogs? fileDialogs,
    MicrophoneDevices? microphones,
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
    final store = UserConfigStore(
      backend ?? JsonFileConfigBackend(defaultConfigFile()),
    );
    final settings = SettingsRepository(store)
      // Spoken languages moved to their own key; read the old ones once.
      ..migrateSpeechLanguages();
    final hp = platform ?? currentHotkeyPlatform();
    final locale = systemLocale ?? Platform.localeName;
    // Validation messages, tray texts etc. use the currently selected UI language.
    AppLocalizations l10n() =>
        lookupAppLocalizations(resolveAppLocale(settings.language, locale));
    final hotkeys = HotkeyConfigService(
      store,
      platform: hp,
      translate: (key) => trKey(l10n(), key),
    );
    // Hands-free (no wake) is merged into hands-free; its keys move there.
    hotkeys.moveFeatureBindings('handsFreeNoWake', 'handsFree');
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
      authHeaders: () async => {
        'Authorization': 'Bearer ${await audarAuth.accessToken()}',
      },
      onUnauthorized: audarAuth.forceRefresh,
      clock: clock,
      http: audarHttp,
    );
    late final ClipboardManager clipboard;
    // The runner's own capture: the record plugin turns a multi-channel
    // microphone (recent MacBook Pros) into silence.
    final mic = capture ?? NativeMic.dictation();
    final edgeModel = edge ?? EdgeModelManager(root: defaultEdgeDir());
    // Cloud unless the on-device engine is chosen and usable; when it is not
    // installed or broke, fall back to the cloud only if the user allowed it.
    bool useEdge() {
      if (settings.speechEngine != 'edge') return false;
      if (!settings.edgeCloudFallback) return true;
      final p = edgeModel.phase;
      return edgeModel.isInstalled &&
          p != EdgePhase.failed &&
          p != EdgePhase.settingUp;
    }

    bool cloudFallback() => settings.speechEngine == 'edge' && !useEdge();

    final dictation = DictationController(
      capture: mic,
      cloudFallback: cloudFallback,
      // Dictation pastes through the clipboard; that is not a user copy.
      inserter: _UnrecordedInserter(
        inserter ?? FallbackInserter.forCurrentPlatform(),
        () => clipboard,
      ),
      // Settings are read per utterance, so changes need no restart.
      createSession: (sid, codec) => useEdge()
          ? EdgeSttSession(
              endpoint: edgeModel.ensureRunning,
              readyEndpoint: () => edgeModel.endpoint,
              sampleRate: switch (mic) {
                RecordMicCapture(:final sampleRate) ||
                NativeMic(:final sampleRate) => sampleRate,
                _ => NativeMic.speechSampleRate,
              },
              options: EdgeSttOptions(
                mode: settings.edgeSpeechMode,
                beams: settings.edgeQuality == 'fast' ? 1 : 4,
              ),
            )
          : AudarSttSession(
              tokens: audarTokens,
              connector: audarConnector ?? IoAudarSocket.connect,
              wsBase: settings.audarWsBase,
              codec: codec,
              language: settings.cloudSpeechLanguage,
            ),
      clock: clock,
      settings: () => DictationSettings(
        dictationEnabled: settings.dictationEnabled,
        agentModeEnabled: settings.agentModeEnabled,
        showMiddleResult: settings.showDictationMiddleResult,
        microphoneId: settings.selectedMicrophone.isEmpty
            ? null
            : settings.selectedMicrophone,
      ),
      contextProvider: () async => {
        'language': normalizeOsLocale(locale),
        'language_settings': settings.languageSettings(locale),
        if (settings.spokenLanguages.isNotEmpty)
          'spoken_languages': applyVariantsToSpokenLanguages(
            settings.spokenLanguages,
            settings.outputLanguageMap(locale),
          ),
        'os': {
          'type': Platform.operatingSystem,
          'version': Platform.operatingSystemVersion,
        },
        'app': {'version': appVersion},
      },
    );
    final perms =
        permissions ??
        NativeSystemPermissions.forCurrentPlatform(opener: urlOpener);
    // The panel and diagnostics only exist in the macOS runner.
    final native = perms is NativeSystemPermissions
        ? NativePermissionHelper()
        : null;
    final panel = dragHelperPanel ?? native;
    final tap = nativeHotkeys ?? NativeGlobalHotkeys.forCurrentPlatform();
    final globalHotkeys = tap.supported
        ? GlobalHotkeyService(
            native: tap,
            hotkeys: hotkeys,
            dictation: dictation,
            // The app is unusable until signed in (see AudarApp).
            enabled: () => audarAuth.status == AudarAuthStatus.signedIn,
          )
        : null;
    unawaited(globalHotkeys?.start());
    clipboard = ClipboardManager(
      store: ClipStore(
        clipboardDir ?? defaultClipboardDir(),
        thumbnailer: scalePng,
      ),
      source: clipboardSource ?? NativeClipboardSource.forCurrentPlatform(),
      panel: clipboardPanel ?? NativeClipboardPanel.forCurrentPlatform(),
      settings: settings,
      texts: L10nClipboardTexts(l10n),
      capture: screenCapture ?? NativeScreenCapture.forCurrentPlatform(),
      files: fileOpener ?? const SystemFileOpener(),
      setHotkeyAction: globalHotkeys?.setAction,
      hotkeyLabel: () {
        final b = hotkeys.getFeatureBindings('clipboardPanel');
        return b.isEmpty ? '' : hotkeys.displayLabel(b.first);
      },
      clock: clock,
    );
    final appTray = tray ?? NativeAppTray.forCurrentPlatform();
    // The browser stays on the SSO page after handing over to audar://, so
    // bring the app forward once the sign-in completes.
    var authStatus = audarAuth.status;
    audarAuth.addListener(() {
      final was = authStatus;
      authStatus = audarAuth.status;
      if (was == AudarAuthStatus.signingIn &&
          authStatus == AudarAuthStatus.signedIn) {
        unawaited(appTray.showWindow());
      }
    });
    final stats = RecordStats(store, dictation.results);
    final trayPresenter = TrayPresenter(
      tray: appTray,
      settings: settings,
      stats: stats,
      dictation: dictation,
      l10n: l10n,
      version: appVersion,
    );
    final floatBar = FloatBarPresenter(
      panel: floatBarPanel ?? NativeFloatBarPanel.forCurrentPlatform(),
      dictation: dictation,
      l10n: l10n,
    );
    final meetingsApi = MeetingsApi(
      apiBase: () => Uri.parse(settings.audarApiBase),
      authHeaders: () async => {
        'Authorization': 'Bearer ${await audarAuth.accessToken()}',
      },
      onUnauthorized: audarAuth.forceRefresh,
      http: audarHttp,
      uploader: meetingUploader,
    );
    final meetingDrafts = MeetingDraftStore(
      meetingsDir ?? defaultMeetingsDir(),
    );
    final localMeetings = LocalMeetingStore(
      Directory('${(meetingsDir ?? defaultMeetingsDir()).path}/local'),
    );
    unawaited(localMeetings.load());
    final speakerModel = speakers ?? SpeakerModelManager(edge: edgeModel);
    // One keep-alive connection to the local model for meeting lines.
    final meetingAsrClient = HttpClient()
      ..idleTimeout = const Duration(seconds: 30);
    Future<String> onDeviceText(
      Uint8List pcm, {
      required int beams,
      required bool fast,
    }) async {
      final r = await edgeTranscribePcm(
        meetingAsrClient,
        await edgeModel.ensureRunning(),
        pcm,
        sampleRate: 16000,
        mode: settings.edgeSpeechMode,
        beams: beams,
        fast: fast,
      );
      return r['text'] as String? ?? '';
    }

    // Its own recorder instance: a meeting and a dictation can overlap. Live
    // Translation shares it (it never runs alongside a meeting).
    // Meetings: the echo-cancelled microphone (16 kHz), so a call playing
    // through the speakers is not taken for your voice. Live Translation
    // uses the plain microphone (24 kHz).
    final meetingMic = meetingCapture ?? NativeMic.meeting();
    final translateMic = meetingCapture ?? NativeMic.translation();
    late final MeetingPolisher polisher;
    final meetingRecorder = MeetingRecorder(
      capture: meetingMic,
      inputSampleRate: meetingCapture == null
          ? NativeMic.meetingSampleRate
          : NativeMic.speechSampleRate,
      api: meetingsApi,
      drafts: meetingDrafts,
      systemAudio: systemAudio ?? NativeSystemAudioCapture.forCurrentPlatform(),
      recordSystemAudio: () => settings.meetingRecordSystemAudio,
      systemAudioAllowed: () async {
        var state = await perms.checkSystemAudio();
        // Asks once; after a refusal macOS answers at once without asking.
        if (state != PermissionState.granted) {
          state = await perms.requestSystemAudio();
        }
        return state == PermissionState.granted;
      },
      // Same choice as dictation: Settings › Speech engine.
      onDevice: useEdge,
      cloudFallback: cloudFallback,
      local: localMeetings,
      onDeviceTranscriber: (onSegment, systemAudioPending) =>
          OnDeviceMeetingTranscriber(
            // Live lines use the quick single-beam pass; the full-quality pass
            // runs after the meeting (see MeetingPolisher).
            asr: (pcm, {required fast}) =>
                onDeviceText(pcm, beams: 1, fast: true),
            diarizer: speakerModel.connector,
            onSegment: onSegment,
            systemAudioPending: systemAudioPending,
          ),
      onLocalSaved: (_) => polisher.poke(),
      liveTranscriber: (elapsedMs) => MeetingLiveTranscriber(
        tokens: audarTokens,
        connector: audarConnector ?? IoAudarSocket.connect,
        wsBase: settings.audarWsBase,
        language: settings.cloudSpeechLanguage,
        elapsedMs: elapsedMs,
      ),
      microphoneId: () => settings.selectedMicrophone.isEmpty
          ? null
          : settings.selectedMicrophone,
      notesLanguage: () => settings.meetingNotesLanguage,
      autoEndEnabled: () => settings.meetingAutoEndEnabled,
      snoozedUntil: () => settings.meetingAutoEndSnoozeUntil,
      setSnoozedUntil: (until) => settings.meetingAutoEndSnoozeUntil = until,
      clock: clock,
    );
    polisher = MeetingPolisher(
      store: localMeetings,
      asr: (pcm) => onDeviceText(pcm, beams: 4, fast: false),
      idle: () =>
          !meetingRecorder.isActive &&
          !dictation.isRecording &&
          !dictation.isProcessing &&
          edgeModel.endpoint != null,
      enabled: () => settings.edgeQuality == 'best',
    )..start();
    final ltDir = liveTranslateDir ?? defaultLiveTranslateDir();
    final ltHistory = LtHistoryStore(Directory('${ltDir.path}/history'));
    final liveTranslate = LiveTranslateSession(
      capture: translateMic,
      history: ltHistory,
      audioDir: Directory('${ltDir.path}/audio'),
      translator: (target, elapsedMs) => LiveTranslator(
        tokens: audarTokens,
        connector: audarConnector ?? IoAudarSocket.connect,
        wsBase: settings.audarWsBase,
        sourceLanguage: settings.cloudSpeechLanguage,
        targetLanguage: target,
        elapsedMs: elapsedMs,
      ),
      // AI notes: the recording becomes a Meeting Notes draft and is uploaded
      // like one (it stays in the list for a retry if that fails).
      requestNotes: (draft) async {
        final file = meetingDrafts.fileFor(draft.id);
        await file.parent.create(recursive: true);
        final moved = await draft.file.rename(file.path);
        meetingDrafts.put(
          MeetingDraft(
            id: draft.id,
            path: moved.path,
            createdAt: draft.createdAt,
            notesLanguage: draft.notesLanguage,
            durationMs: draft.durationMs,
            liveTranscript: draft.liveTranscript,
            error: draft.error,
          ),
        );
        return meetingRecorder.isBusy ? null : meetingRecorder.retry(draft.id);
      },
      microphoneId: () => settings.selectedMicrophone.isEmpty
          ? null
          : settings.selectedMicrophone,
      snoozedUntil: () => settings.meetingAutoEndSnoozeUntil,
      setSnoozedUntil: (until) => settings.meetingAutoEndSnoozeUntil = until,
      clock: clock,
    );
    final meetingPopups =
        meetingDetect ?? NativeMeetingDetect.forCurrentPlatform();
    final meetingDetector = MeetingDetector(
      platform: meetingPopups,
      // Recording needs Audar, so only offer it when signed in.
      enabled: () => audarAuth.status == AudarAuthStatus.signedIn,
      micBusy: () =>
          meetingRecorder.isBusy ||
          liveTranslate.isActive ||
          dictation.isRecording ||
          dictation.isProcessing,
      texts: () {
        final l = l10n();
        return (
          title: l.mnDetectTitle,
          startLabel: l.mnDetectStart,
          subtitle: l.mnDetectOpen,
          closeLabel: l.mnDismiss,
        );
      },
      clock: clock,
    );
    audarAuth.addListener(() => unawaited(meetingDetector.sync()));
    meetingRecorder.addListener(() {
      if (meetingRecorder.isActive) unawaited(meetingDetector.hidePopup());
    });
    meetingDetector.startRequests.listen((_) {
      if (!liveTranslate.isActive) unawaited(meetingRecorder.start());
    });
    meetingDetector.meetingAppPresence.listen((present) {
      meetingRecorder.meetingAppsChanged(present);
      // On-device meetings: load the speaker model while a call is on, so a
      // recording started then is labelled from its first line.
      speakerModel.keepWarm(present && useEdge());
    });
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
    MeetingEndTexts ltEndTexts() {
      final l = l10n();
      return (
        title: l.ltHardStopTitle,
        subtitle: l.ltHardStopSubtitle,
        stopLabel: l.mnStopNow,
        keepLabel: l.ltKeepTranslating,
        snoozeTitle: l.mnSnoozeTitle,
        snoozeOptions: [
          (label: l.mnSnoozeMinutes(15), minutes: 15),
          (label: l.mnSnoozeMinutes(30), minutes: 30),
          (label: l.mnSnoozeHour, minutes: 60),
          (label: l.mnSnoozeDay, minutes: 24 * 60),
        ],
      );
    }

    final ltEndPresenter = LtEndPresenter(
      platform: meetingPopups,
      session: liveTranslate,
      texts: ltEndTexts,
    );
    final subtitlePresenter = LtSubtitlePresenter(
      panel: subtitlePanel ?? NativeSubtitlePanel.forCurrentPlatform(),
      session: liveTranslate,
      fontScale: () =>
          LtFontSize.parse(settings.transcriptFontSize).px /
          LtFontSize.standard.px,
      texts: () {
        final l = l10n();
        return (
          emptyHint: l.ltEmptyHint,
          pause: l.mnPause,
          resume: l.mnResume,
          end: l.ltEndSession,
          openApp: l.ltOpenApp,
        );
      },
    );
    unawaited(meetingDetector.sync());
    // Keep the model loaded exactly while the on-device engine is chosen.
    void syncEdge() {
      edgeModel.wantRunning = settings.speechEngine == 'edge';
      polisher.poke();
    }

    syncEdge();
    settings.addListener(syncEdge);
    edgeModel.addListener(polisher.poke);
    // Busy states ending let the full-quality pass continue.
    meetingRecorder.addListener(polisher.poke);
    dictation.addListener(polisher.poke);
    unawaited(edgeModel.init().then((_) => speakerModel.init()));
    if (audarAuth.status == AudarAuthStatus.signedIn) {
      unawaited(audarAuth.fetchAccount());
    }
    return AppServices(
      settings: settings,
      hotkeys: hotkeys,
      dictation: dictation,
      systemLocale: locale,
      audarAuth: audarAuth,
      permissions: perms,
      launchDiagnostics:
          launchDiagnostics ?? native ?? const NoPermissionHelper(),
      dragHelper: panel == null
          ? null
          : PermissionDragHelper(panel: panel, permissions: perms),
      globalHotkeys: globalHotkeys,
      tray: appTray,
      stats: stats,
      meetingsApi: meetingsApi,
      meetingDrafts: meetingDrafts,
      meetingRecorder: meetingRecorder,
      meetingDetector: meetingDetector,
      meetingEndPresenter: meetingEndPresenter,
      liveTranslate: liveTranslate,
      liveTranslateHistory: ltHistory,
      liveTranslateEndPresenter: ltEndPresenter,
      subtitlePresenter: subtitlePresenter,
      clipboard: clipboard,
      edge: edgeModel,
      speakers: speakerModel,
      localMeetings: localMeetings,
      meetingPolisher: polisher,
      clipPlayer: clipPlayer ?? NativeClipPlayer.forCurrentPlatform(),
      fileDialogs: fileDialogs ?? const NativeFileDialogs(),
      trayPresenter: trayPresenter,
      floatBarPresenter: floatBar,
      microphones: microphones ?? RecordMicrophoneDevices(),
      dictationOnDevice: useEdge,
      cloudFallback: cloudFallback,
    );
  }

  Future<void> dispose() async {
    await dragHelper?.dispose();
    await globalHotkeys?.dispose();
    meetingEndPresenter.dispose();
    liveTranslateEndPresenter.dispose();
    subtitlePresenter.dispose();
    clipboard.dispose();
    meetingPolisher.dispose();
    speakers.dispose();
    edge.dispose();
    liveTranslate.dispose();
    liveTranslateHistory.dispose();
    meetingToOpen.dispose();
    await meetingDetector.dispose();
    meetingRecorder.dispose();
    meetingDrafts.dispose();
    localMeetings.dispose();
    trayPresenter?.dispose();
    floatBarPresenter?.dispose();
    stats.dispose();
    dictation.dispose();
    audarAuth.dispose();
    await hotkeys.dispose();
    await settings.store.dispose();
  }
}

/// Inserts through [inner] while the clipboard manager ignores the
/// clipboard changes that causes.
class _UnrecordedInserter implements TextInserter {
  _UnrecordedInserter(this.inner, this.clipboard);
  final TextInserter inner;
  final ClipboardManager Function() clipboard;

  @override
  Future<InsertResult> insert(String text) =>
      clipboard().withoutRecording(() => inner.insert(text));
}
