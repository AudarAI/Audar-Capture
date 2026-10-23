// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Speakly';

  @override
  String get navHome => 'Home';

  @override
  String get navShortcuts => 'Shortcuts';

  @override
  String get navLanguages => 'Languages';

  @override
  String get navSettings => 'Settings';

  @override
  String get askGensparkOpened => 'Ask Genspark (double press)';

  @override
  String get floatBarReady => 'Ready';

  @override
  String get floatBarOpening => 'Opening…';

  @override
  String get floatBarListening => 'Listening';

  @override
  String get floatBarThinking => 'Thinking…';

  @override
  String get floatBarInserted => 'Inserted';

  @override
  String get floatBarCopied => 'Copied – paste where you need it';

  @override
  String get floatBarCancelled => 'Cancelled';

  @override
  String get floatBarError => 'Error';

  @override
  String floatBarSemantics(String label) {
    return 'FloatBar: $label';
  }

  @override
  String get homeTitle => 'Dictation';

  @override
  String homeHint(String key) {
    return 'Hold $key (or the button below) to dictate; release to insert.';
  }

  @override
  String get holdToTalk => 'Hold to talk';

  @override
  String get handsFree => 'Hands-free';

  @override
  String get stopHandsFree => 'Stop hands-free';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get resultCardSubtitle =>
      'Could not type into the focused app; the text is on your clipboard.';

  @override
  String get history => 'History';

  @override
  String get historyEmpty => 'Nothing dictated yet.';

  @override
  String nativeHotkeyPrefix(String id) {
    return 'Native hotkey prefix: $id';
  }

  @override
  String get shortcutsTitle => 'Shortcuts';

  @override
  String get fnSuppressed =>
      'Fn is used for dictation: the system Fn action (emoji/dictation) is suppressed.';

  @override
  String get addShortcut => 'Add';

  @override
  String get shortcutRejected => 'Shortcut rejected';

  @override
  String get recordPrompt => 'Press the keys for the new shortcut';

  @override
  String get shortcutAvailable => 'Available';

  @override
  String get validationEmpty => 'Please press at least one key';

  @override
  String get validationSystemConflict =>
      'This shortcut conflicts with system shortcuts or is reserved';

  @override
  String validationInternalConflict(String mode) {
    return 'This shortcut conflicts with [$mode]';
  }

  @override
  String get featureDictation => 'Dictation';

  @override
  String get featureHandsFree => 'Hands-free mode';

  @override
  String get featureHandsFreeNoWake => 'Hands-free (no wake)';

  @override
  String get featureScreenQuery => 'Screen query';

  @override
  String get featureClipboardPanel => 'Clipboard panel';

  @override
  String get featureScreenshot => 'Screenshot';

  @override
  String get featureScrollCapture => 'Scrolling capture';

  @override
  String get featureScreenRecording => 'Screen recording';

  @override
  String get featureTranslatePopup => 'Translate selection (popup)';

  @override
  String get featureTranslateReplace => 'Translate selection (replace)';

  @override
  String get mouseLeft => 'Left click';

  @override
  String get mouseRight => 'Right click';

  @override
  String get mouseMiddle => 'Middle click';

  @override
  String get mouseBack => 'Mouse back';

  @override
  String get mouseForward => 'Mouse forward';

  @override
  String mouseButtonN(String index) {
    return 'Mouse button $index';
  }

  @override
  String get languagesTitle => 'Languages';

  @override
  String get outputSpelling => 'Output spelling';

  @override
  String get followSystem => 'Follow system';

  @override
  String get chooseManually => 'Choose';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => 'Chinese';

  @override
  String variantFromLocale(String locale, String variant) {
    return 'System locale $locale → $variant';
  }

  @override
  String spokenLanguagesTitle(int count) {
    return 'Languages I speak ($count)';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get interfaceLanguage => 'Interface language';

  @override
  String get dictationMode => 'Dictation mode';

  @override
  String get modePolish => 'AI polish';

  @override
  String get modePolishDesc =>
      'Cleans up filler words and formatting (formatLevel 1)';

  @override
  String get modeFaithful => 'Faithful';

  @override
  String get modeFaithfulDesc => 'Inserts what you said (formatLevel 0)';

  @override
  String get showLiveTranscript => 'Show live transcript while dictating';

  @override
  String get dictationEnabled => 'Dictation enabled';

  @override
  String get agentModeSetting => 'Double-press opens Ask Genspark';

  @override
  String get audarSection => 'Audar speech service';

  @override
  String get audarApiBase => 'Audar API (https://…)';

  @override
  String get audarLanguage =>
      'Recognition language, e.g. zh (empty = auto-detect)';

  @override
  String get audarSignedOut => 'Not signed in to Audar';

  @override
  String get audarSignIn => 'Sign in';

  @override
  String get audarSigningIn => 'Finish signing in in your browser…';

  @override
  String get audarCancel => 'Cancel';

  @override
  String audarSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String audarBalance(String amount) {
    return 'Balance: $amount';
  }

  @override
  String get audarSignOut => 'Sign out';

  @override
  String audarSignInFailed(String reason) {
    return 'Audar sign-in failed: $reason';
  }

  @override
  String get audarSessionExpired =>
      'Your Audar session has expired. Please sign in again.';

  @override
  String get errNoAudio =>
      'Voice too quiet. Please speak louder and try again.';

  @override
  String get errCancelledByUser => 'Cancelled by user';

  @override
  String get errCancelledBySystem => 'Cancelled by system';

  @override
  String get errRecognitionFailed => 'Voice recognition failed';

  @override
  String get errAuthFailed => 'Authentication failed. Please log in again.';

  @override
  String get errConnectionFailed => 'Connection failed';

  @override
  String get errConnectionTimeout => 'Network error, please try again';

  @override
  String get errNetwork => 'Network error';

  @override
  String get errQuotaExceeded =>
      'Usage quota exceeded. Please upgrade your plan or wait for quota reset.';

  @override
  String get errInternal => 'Internal error, please try again';

  @override
  String get navLogs => 'Logs';

  @override
  String get logsTitle => 'Logs';

  @override
  String get logsCopy => 'Copy all';

  @override
  String get logsCopied => 'Logs copied to clipboard';

  @override
  String get logsOpenFolder => 'Open log folder';

  @override
  String get logsClear => 'Clear';

  @override
  String get logsEmpty => 'No log entries yet';

  @override
  String logsLocation(String path) {
    return 'Log files: $path';
  }

  @override
  String get permissionsSection => 'Permissions';

  @override
  String get permissionsDescription =>
      'Without these, voice input, meeting recording, and result insertion will not work.';

  @override
  String get permissionsRefresh => 'Refresh';

  @override
  String get permMicrophoneTitle => 'Microphone';

  @override
  String get permMicrophoneDesc =>
      'Core dependency for voice input — the app cannot hear you without this.';

  @override
  String get permAccessibilityTitle => 'Accessibility';

  @override
  String get permAccessibilityDesc =>
      'Inserts voice-input results into your target app and reads the app context during input. Without this, transcribed text has nowhere to land.';

  @override
  String get permSystemAudioTitle => 'System Audio';

  @override
  String get permSystemAudioDesc =>
      'Records other participants in meetings (Zoom, Meet, Teams, Lark, Tencent). Without this, meeting recordings only contain your own voice.';

  @override
  String get permScreenRecordingTitle => 'Screen Recording';

  @override
  String get permScreenRecordingDesc =>
      'Optional. Enables on-screen context awareness features. The app works without this — grant it only if you want screen-based assistance.';

  @override
  String get permStatusGranted => 'Granted';

  @override
  String get permStatusDenied => 'Denied';

  @override
  String get permStatusNotDetermined => 'Not granted';

  @override
  String get permStatusUnknown => 'Unknown';

  @override
  String get permActionGrant => 'Grant Access';

  @override
  String get permActionOpenSettings => 'Open System Settings';

  @override
  String get bannerMicNotDetermined =>
      'Microphone access is needed for voice input';

  @override
  String get bannerMicDenied =>
      'Microphone access was denied. Please enable it in System Settings';

  @override
  String get bannerMicRestricted =>
      'Microphone access is restricted (Parental Controls or Enterprise Policy). Please contact your administrator';

  @override
  String get bannerNativeModule => 'Native module error.';

  @override
  String get bannerGrant => 'Grant Permission';

  @override
  String get bannerOpenSettings => 'Open System Settings';

  @override
  String get bannerAccessibility => 'Accessibility Access';

  @override
  String dragHelperInstruction(String app, String permission) {
    return 'Drag $app to the list above to allow $permission';
  }

  @override
  String dragHelperAfterHint(String app) {
    return 'Then turn on the switch. macOS may ask you to quit and reopen $app.';
  }

  @override
  String get dragHelperDragLabel => 'Drag';

  @override
  String get dragHelperClose => 'Close';

  @override
  String get permDiagTitle =>
      'macOS may not be able to grant this build any permission';

  @override
  String permDiagResponsible(String app) {
    return 'Launched by $app (for example by flutter run): macOS checks $app\'s permissions instead of Speakly\'s. Grant them to $app, or open the built Speakly.app from Finder and connect with flutter attach.';
  }

  @override
  String get permDiagAdHoc =>
      'Ad-hoc signed: every rebuild changes the signature, so earlier grants stop working. Remove Speakly from the list (−) and add it again, or sign with your development team.';

  @override
  String get permDiagSandboxed =>
      'Running in the App Sandbox: macOS does not add sandboxed apps to the Accessibility list, and they cannot type into other apps. Build without com.apple.security.app-sandbox.';

  @override
  String permDiagBundle(String path) {
    return 'App bundle: $path';
  }

  @override
  String get trayShowWindow => 'Show Window';

  @override
  String get trayHideWindow => 'Hide Window';

  @override
  String get trayOpenSettings => 'Open Settings';

  @override
  String get trayQuit => 'Quit Speakly';

  @override
  String get trayTooltip => 'Speakly - AI Voice Assistant';

  @override
  String get homeHotkeyInactive =>
      'The global shortcut is not active yet: grant Speakly Accessibility access in System Settings › Privacy & Security.';

  @override
  String get trayMicrophone => 'Select Microphone';

  @override
  String get trayMicAutoDetect => 'Auto-detect';

  @override
  String get trayMicDefault => 'Default';

  @override
  String get trayNoMicDevices => 'No microphone devices';

  @override
  String trayTimeSaved(String minutes) {
    return 'Time Saved: $minutes min';
  }

  @override
  String trayWordCount(String count) {
    return 'Word Count: $count words';
  }

  @override
  String trayVersion(String version) {
    return 'Version $version';
  }

  @override
  String get trayHintTitle => 'App running in background';

  @override
  String get trayHintDescription =>
      'To save menu bar space, the window is now hidden. Click the menu bar icon to reopen it.';

  @override
  String get trayHintSettingsHint =>
      'You can change this behavior in Settings.';

  @override
  String get trayHintDismiss => 'Got it';

  @override
  String get settingsAutoHideDock => 'Hide Dock Icon when window is closed';

  @override
  String get settingsAutoHideDockHint =>
      'After hiding the Dock icon, you can only access the app from the menu bar icon. If the menu bar icon is not visible, please enable it in System Settings.';

  @override
  String get homeHeroLead => 'Skip the keyboard, just';

  @override
  String get homeTryIt => 'Try it here';

  @override
  String get homeTryItHint =>
      'Hold the button, speak, then let go. The text is inserted where your cursor is.';

  @override
  String get statTimeSaved => 'Time saved';

  @override
  String get statWordCount => 'Word count';

  @override
  String get statSessions => 'Sessions';

  @override
  String get statUnitMin => 'min';

  @override
  String get statUnitWords => 'words';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsSubtitle =>
      'Interface, dictation behaviour, permissions and your speech account.';

  @override
  String get shortcutsSubtitle =>
      'Click a shortcut to re-record it. Each action takes up to three.';

  @override
  String get shortcutsGroupVoice => 'Voice input';

  @override
  String get shortcutsGroupClipboard => 'Clipboard';

  @override
  String get shortcutsGroupTranslation => 'Translation';

  @override
  String get languagesSubtitle =>
      'Which languages you speak, and how the output is spelled.';

  @override
  String get logsSubtitle => 'Recent diagnostic records, newest first.';

  @override
  String get recordHint => 'Press the keys together, then release';
}
