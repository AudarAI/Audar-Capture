import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Audar Capture'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get navShortcuts;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @askAudarOpened.
  ///
  /// In en, this message translates to:
  /// **'Ask Audar (double press)'**
  String get askAudarOpened;

  /// No description provided for @floatBarReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get floatBarReady;

  /// No description provided for @floatBarOpening.
  ///
  /// In en, this message translates to:
  /// **'Opening…'**
  String get floatBarOpening;

  /// No description provided for @floatBarListening.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get floatBarListening;

  /// No description provided for @floatBarThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get floatBarThinking;

  /// No description provided for @floatBarViaCloud.
  ///
  /// In en, this message translates to:
  /// **'{status} · Audar Cloud'**
  String floatBarViaCloud(String status);

  /// No description provided for @floatBarInserted.
  ///
  /// In en, this message translates to:
  /// **'Inserted'**
  String get floatBarInserted;

  /// No description provided for @floatBarCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied – paste where you need it'**
  String get floatBarCopied;

  /// No description provided for @floatBarCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get floatBarCancelled;

  /// No description provided for @floatBarHoldHint.
  ///
  /// In en, this message translates to:
  /// **'Hold while you speak'**
  String get floatBarHoldHint;

  /// No description provided for @floatBarError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get floatBarError;

  /// No description provided for @floatBarSemantics.
  ///
  /// In en, this message translates to:
  /// **'FloatBar: {label}'**
  String floatBarSemantics(String label);

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Dictation'**
  String get homeTitle;

  /// No description provided for @homeHint.
  ///
  /// In en, this message translates to:
  /// **'Hold {key} in any app to dictate.'**
  String homeHint(String key);

  /// No description provided for @holdToTalk.
  ///
  /// In en, this message translates to:
  /// **'Hold to talk'**
  String get holdToTalk;

  /// No description provided for @handsFree.
  ///
  /// In en, this message translates to:
  /// **'Hands-free'**
  String get handsFree;

  /// No description provided for @stopHandsFree.
  ///
  /// In en, this message translates to:
  /// **'Stop hands-free'**
  String get stopHandsFree;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @resultCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Could not type into the focused app; the text is on your clipboard.'**
  String get resultCardSubtitle;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'Recent captures'**
  String get history;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing captured yet.'**
  String get historyEmpty;

  /// No description provided for @shortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get shortcutsTitle;

  /// No description provided for @fnSuppressed.
  ///
  /// In en, this message translates to:
  /// **'Fn is used for dictation: the system Fn action (emoji/dictation) is suppressed.'**
  String get fnSuppressed;

  /// No description provided for @addShortcut.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addShortcut;

  /// No description provided for @shortcutRejected.
  ///
  /// In en, this message translates to:
  /// **'Shortcut rejected'**
  String get shortcutRejected;

  /// No description provided for @recordPrompt.
  ///
  /// In en, this message translates to:
  /// **'Press the keys for the new shortcut'**
  String get recordPrompt;

  /// No description provided for @shortcutAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get shortcutAvailable;

  /// No description provided for @validationEmpty.
  ///
  /// In en, this message translates to:
  /// **'Please press at least one key'**
  String get validationEmpty;

  /// No description provided for @validationSystemConflict.
  ///
  /// In en, this message translates to:
  /// **'This shortcut conflicts with system shortcuts or is reserved'**
  String get validationSystemConflict;

  /// No description provided for @validationInternalConflict.
  ///
  /// In en, this message translates to:
  /// **'This shortcut conflicts with [{mode}]'**
  String validationInternalConflict(String mode);

  /// No description provided for @featureDictation.
  ///
  /// In en, this message translates to:
  /// **'Dictation'**
  String get featureDictation;

  /// No description provided for @featureHandsFree.
  ///
  /// In en, this message translates to:
  /// **'Hands-free mode'**
  String get featureHandsFree;

  /// No description provided for @featureHandsFreeNoWake.
  ///
  /// In en, this message translates to:
  /// **'Hands-free (no wake)'**
  String get featureHandsFreeNoWake;

  /// No description provided for @featureScreenQuery.
  ///
  /// In en, this message translates to:
  /// **'Screen query'**
  String get featureScreenQuery;

  /// No description provided for @featureClipboardPanel.
  ///
  /// In en, this message translates to:
  /// **'Clipboard panel'**
  String get featureClipboardPanel;

  /// No description provided for @featureScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get featureScreenshot;

  /// No description provided for @featureScrollCapture.
  ///
  /// In en, this message translates to:
  /// **'Scrolling capture'**
  String get featureScrollCapture;

  /// No description provided for @featureScreenRecording.
  ///
  /// In en, this message translates to:
  /// **'Screen recording'**
  String get featureScreenRecording;

  /// No description provided for @featureTranslatePopup.
  ///
  /// In en, this message translates to:
  /// **'Translate selection (popup)'**
  String get featureTranslatePopup;

  /// No description provided for @featureTranslateReplace.
  ///
  /// In en, this message translates to:
  /// **'Translate selection (replace)'**
  String get featureTranslateReplace;

  /// No description provided for @mouseLeft.
  ///
  /// In en, this message translates to:
  /// **'Left click'**
  String get mouseLeft;

  /// No description provided for @mouseRight.
  ///
  /// In en, this message translates to:
  /// **'Right click'**
  String get mouseRight;

  /// No description provided for @mouseMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle click'**
  String get mouseMiddle;

  /// No description provided for @mouseBack.
  ///
  /// In en, this message translates to:
  /// **'Mouse back'**
  String get mouseBack;

  /// No description provided for @mouseForward.
  ///
  /// In en, this message translates to:
  /// **'Mouse forward'**
  String get mouseForward;

  /// No description provided for @mouseButtonN.
  ///
  /// In en, this message translates to:
  /// **'Mouse button {index}'**
  String mouseButtonN(String index);

  /// No description provided for @followSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get followSystem;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @interfaceLanguage.
  ///
  /// In en, this message translates to:
  /// **'Interface language'**
  String get interfaceLanguage;

  /// No description provided for @showLiveTranscript.
  ///
  /// In en, this message translates to:
  /// **'Show live transcript while dictating'**
  String get showLiveTranscript;

  /// No description provided for @dictationEnabled.
  ///
  /// In en, this message translates to:
  /// **'Dictation enabled'**
  String get dictationEnabled;

  /// No description provided for @agentModeSetting.
  ///
  /// In en, this message translates to:
  /// **'Double-press opens Ask Audar'**
  String get agentModeSetting;

  /// No description provided for @audarSection.
  ///
  /// In en, this message translates to:
  /// **'Audar speech service'**
  String get audarSection;

  /// No description provided for @audarApiBase.
  ///
  /// In en, this message translates to:
  /// **'Audar API (https://…)'**
  String get audarApiBase;

  /// No description provided for @audarSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Not signed in to Audar'**
  String get audarSignedOut;

  /// No description provided for @audarSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get audarSignIn;

  /// No description provided for @audarSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Finish signing in in your browser…'**
  String get audarSigningIn;

  /// No description provided for @audarCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get audarCancel;

  /// No description provided for @audarSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String audarSignedInAs(String name);

  /// No description provided for @audarBalance.
  ///
  /// In en, this message translates to:
  /// **'Balance: {amount}'**
  String audarBalance(String amount);

  /// No description provided for @audarSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get audarSignOut;

  /// No description provided for @audarSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Audar sign-in failed: {reason}'**
  String audarSignInFailed(String reason);

  /// No description provided for @audarSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your Audar session has expired. Please sign in again.'**
  String get audarSessionExpired;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Audar Capture'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Voice Beyond Words.'**
  String get loginSubtitle;

  /// No description provided for @loginBrowserDesc.
  ///
  /// In en, this message translates to:
  /// **'Express yourself, capture ideas and get things done with your voice.'**
  String get loginBrowserDesc;

  /// No description provided for @loginWithBrowser.
  ///
  /// In en, this message translates to:
  /// **'Continue with AudarAI'**
  String get loginWithBrowser;

  /// No description provided for @loginSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your browser…'**
  String get loginSigningIn;

  /// No description provided for @loginReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen sign-in page'**
  String get loginReopen;

  /// No description provided for @loginFooter.
  ///
  /// In en, this message translates to:
  /// **'By AudarAI'**
  String get loginFooter;

  /// No description provided for @loginServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get loginServer;

  /// No description provided for @errNoAudio.
  ///
  /// In en, this message translates to:
  /// **'Voice too quiet. Please speak louder and try again.'**
  String get errNoAudio;

  /// No description provided for @errCancelledByUser.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by user'**
  String get errCancelledByUser;

  /// No description provided for @errCancelledBySystem.
  ///
  /// In en, this message translates to:
  /// **'Cancelled by system'**
  String get errCancelledBySystem;

  /// No description provided for @errRecognitionFailed.
  ///
  /// In en, this message translates to:
  /// **'Voice recognition failed'**
  String get errRecognitionFailed;

  /// No description provided for @errAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Please log in again.'**
  String get errAuthFailed;

  /// No description provided for @errConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get errConnectionFailed;

  /// No description provided for @errConnectionTimeout.
  ///
  /// In en, this message translates to:
  /// **'Network error, please try again'**
  String get errConnectionTimeout;

  /// No description provided for @errNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get errNetwork;

  /// No description provided for @errQuotaExceeded.
  ///
  /// In en, this message translates to:
  /// **'Usage quota exceeded. Please upgrade your plan or wait for quota reset.'**
  String get errQuotaExceeded;

  /// No description provided for @errInternal.
  ///
  /// In en, this message translates to:
  /// **'Internal error, please try again'**
  String get errInternal;

  /// No description provided for @navLogs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get navLogs;

  /// No description provided for @logsTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logsTitle;

  /// No description provided for @logsCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy all'**
  String get logsCopy;

  /// No description provided for @logsCopied.
  ///
  /// In en, this message translates to:
  /// **'Logs copied to clipboard'**
  String get logsCopied;

  /// No description provided for @logsOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open log folder'**
  String get logsOpenFolder;

  /// No description provided for @logsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get logsClear;

  /// No description provided for @logsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No log entries yet'**
  String get logsEmpty;

  /// No description provided for @logsLocation.
  ///
  /// In en, this message translates to:
  /// **'Log files: {path}'**
  String logsLocation(String path);

  /// No description provided for @permissionsSection.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get permissionsSection;

  /// No description provided for @permissionsDescription.
  ///
  /// In en, this message translates to:
  /// **'Without these, voice input, meeting recording, and result insertion will not work.'**
  String get permissionsDescription;

  /// No description provided for @permissionsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get permissionsRefresh;

  /// No description provided for @permMicrophoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get permMicrophoneTitle;

  /// No description provided for @permMicrophoneDesc.
  ///
  /// In en, this message translates to:
  /// **'Core dependency for voice input — the app cannot hear you without this.'**
  String get permMicrophoneDesc;

  /// No description provided for @permAccessibilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Accessibility'**
  String get permAccessibilityTitle;

  /// No description provided for @permAccessibilityDesc.
  ///
  /// In en, this message translates to:
  /// **'Inserts voice-input results into your target app and reads the app context during input. Without this, transcribed text has nowhere to land.'**
  String get permAccessibilityDesc;

  /// No description provided for @permSystemAudioTitle.
  ///
  /// In en, this message translates to:
  /// **'System Audio'**
  String get permSystemAudioTitle;

  /// No description provided for @permSystemAudioDesc.
  ///
  /// In en, this message translates to:
  /// **'Records other participants in meetings (Zoom, Meet, Teams, Lark, Tencent). Without this, meeting recordings only contain your own voice.'**
  String get permSystemAudioDesc;

  /// No description provided for @permScreenRecordingTitle.
  ///
  /// In en, this message translates to:
  /// **'Screen Recording'**
  String get permScreenRecordingTitle;

  /// No description provided for @permScreenRecordingDesc.
  ///
  /// In en, this message translates to:
  /// **'Optional. Enables on-screen context awareness features. The app works without this — grant it only if you want screen-based assistance.'**
  String get permScreenRecordingDesc;

  /// No description provided for @permStatusGranted.
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get permStatusGranted;

  /// No description provided for @permStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get permStatusDenied;

  /// No description provided for @permStatusNotDetermined.
  ///
  /// In en, this message translates to:
  /// **'Not granted'**
  String get permStatusNotDetermined;

  /// No description provided for @permStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get permStatusUnknown;

  /// No description provided for @permActionGrant.
  ///
  /// In en, this message translates to:
  /// **'Grant Access'**
  String get permActionGrant;

  /// No description provided for @permActionOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open System Settings'**
  String get permActionOpenSettings;

  /// No description provided for @bannerMicNotDetermined.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is needed for voice input'**
  String get bannerMicNotDetermined;

  /// No description provided for @bannerMicDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone access was denied. Please enable it in System Settings'**
  String get bannerMicDenied;

  /// No description provided for @bannerMicRestricted.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is restricted (Parental Controls or Enterprise Policy). Please contact your administrator'**
  String get bannerMicRestricted;

  /// No description provided for @bannerNativeModule.
  ///
  /// In en, this message translates to:
  /// **'Native module error.'**
  String get bannerNativeModule;

  /// No description provided for @bannerGrant.
  ///
  /// In en, this message translates to:
  /// **'Grant Permission'**
  String get bannerGrant;

  /// No description provided for @bannerOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open System Settings'**
  String get bannerOpenSettings;

  /// No description provided for @bannerAccessibility.
  ///
  /// In en, this message translates to:
  /// **'Accessibility Access'**
  String get bannerAccessibility;

  /// No description provided for @dragHelperInstruction.
  ///
  /// In en, this message translates to:
  /// **'Drag {app} to the list above to allow {permission}'**
  String dragHelperInstruction(String app, String permission);

  /// No description provided for @dragHelperAfterHint.
  ///
  /// In en, this message translates to:
  /// **'Then turn on the switch. macOS may ask you to quit and reopen {app}.'**
  String dragHelperAfterHint(String app);

  /// No description provided for @dragHelperDragLabel.
  ///
  /// In en, this message translates to:
  /// **'Drag'**
  String get dragHelperDragLabel;

  /// No description provided for @dragHelperClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get dragHelperClose;

  /// No description provided for @permDiagTitle.
  ///
  /// In en, this message translates to:
  /// **'macOS may not be able to grant this build any permission'**
  String get permDiagTitle;

  /// No description provided for @permDiagResponsible.
  ///
  /// In en, this message translates to:
  /// **'Launched by {app} (for example by flutter run): macOS checks {app}\'s permissions instead of Audar Capture\'s. Grant them to {app}, or open the built Audar Capture.app from Finder and connect with flutter attach.'**
  String permDiagResponsible(String app);

  /// No description provided for @permDiagAdHoc.
  ///
  /// In en, this message translates to:
  /// **'Ad-hoc signed: every rebuild changes the signature, so earlier grants stop working. Remove Audar Capture from the list (−) and add it again, or sign with your development team.'**
  String get permDiagAdHoc;

  /// No description provided for @permDiagSandboxed.
  ///
  /// In en, this message translates to:
  /// **'Running in the App Sandbox: macOS does not add sandboxed apps to the Accessibility list, and they cannot type into other apps. Build without com.apple.security.app-sandbox.'**
  String get permDiagSandboxed;

  /// No description provided for @permDiagBundle.
  ///
  /// In en, this message translates to:
  /// **'App bundle: {path}'**
  String permDiagBundle(String path);

  /// No description provided for @trayShowWindow.
  ///
  /// In en, this message translates to:
  /// **'Show Window'**
  String get trayShowWindow;

  /// No description provided for @trayHideWindow.
  ///
  /// In en, this message translates to:
  /// **'Hide Window'**
  String get trayHideWindow;

  /// No description provided for @trayOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get trayOpenSettings;

  /// No description provided for @trayQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit Audar Capture'**
  String get trayQuit;

  /// No description provided for @trayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Audar Capture'**
  String get trayTooltip;

  /// No description provided for @homeHotkeyInactive.
  ///
  /// In en, this message translates to:
  /// **'The global shortcut is not active yet: grant Audar Capture Accessibility access in System Settings › Privacy & Security.'**
  String get homeHotkeyInactive;

  /// No description provided for @trayMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Select Microphone'**
  String get trayMicrophone;

  /// No description provided for @trayMicAutoDetect.
  ///
  /// In en, this message translates to:
  /// **'Auto-detect'**
  String get trayMicAutoDetect;

  /// No description provided for @trayMicDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get trayMicDefault;

  /// No description provided for @trayNoMicDevices.
  ///
  /// In en, this message translates to:
  /// **'No microphone devices'**
  String get trayNoMicDevices;

  /// No description provided for @trayTimeSaved.
  ///
  /// In en, this message translates to:
  /// **'Time Saved: {minutes} min'**
  String trayTimeSaved(String minutes);

  /// No description provided for @trayWordCount.
  ///
  /// In en, this message translates to:
  /// **'Word Count: {count} words'**
  String trayWordCount(String count);

  /// No description provided for @trayVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String trayVersion(String version);

  /// No description provided for @trayHintTitle.
  ///
  /// In en, this message translates to:
  /// **'App running in background'**
  String get trayHintTitle;

  /// No description provided for @trayHintDescription.
  ///
  /// In en, this message translates to:
  /// **'To save menu bar space, the window is now hidden. Click the menu bar icon to reopen it.'**
  String get trayHintDescription;

  /// No description provided for @trayHintSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'You can change this behavior in Settings.'**
  String get trayHintSettingsHint;

  /// No description provided for @trayHintDismiss.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get trayHintDismiss;

  /// No description provided for @settingsAutoHideDock.
  ///
  /// In en, this message translates to:
  /// **'Hide Dock Icon when window is closed'**
  String get settingsAutoHideDock;

  /// No description provided for @settingsAutoHideDockHint.
  ///
  /// In en, this message translates to:
  /// **'After hiding the Dock icon, you can only access the app from the menu bar icon. If the menu bar icon is not visible, please enable it in System Settings.'**
  String get settingsAutoHideDockHint;

  /// No description provided for @homeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Do more with your voice.'**
  String get homeHeadline;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Write, translate and capture ideas as naturally as you speak.'**
  String get homeSubtitle;

  /// No description provided for @homeDictateWithKey.
  ///
  /// In en, this message translates to:
  /// **'Hold {key} to dictate'**
  String homeDictateWithKey(String key);

  /// No description provided for @homeNoShortcut.
  ///
  /// In en, this message translates to:
  /// **'No dictation shortcut is set.'**
  String get homeNoShortcut;

  /// No description provided for @homeSetShortcut.
  ///
  /// In en, this message translates to:
  /// **'Set shortcut'**
  String get homeSetShortcut;

  /// No description provided for @homeShortcutInactiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Shortcut inactive'**
  String get homeShortcutInactiveTitle;

  /// No description provided for @homeNewMeeting.
  ///
  /// In en, this message translates to:
  /// **'New meeting'**
  String get homeNewMeeting;

  /// No description provided for @homeImportFile.
  ///
  /// In en, this message translates to:
  /// **'Import file'**
  String get homeImportFile;

  /// No description provided for @homeInputDefault.
  ///
  /// In en, this message translates to:
  /// **'System default microphone'**
  String get homeInputDefault;

  /// No description provided for @homeEngineCloud.
  ///
  /// In en, this message translates to:
  /// **'Dictation via Audar Cloud'**
  String get homeEngineCloud;

  /// No description provided for @homeEngineLocal.
  ///
  /// In en, this message translates to:
  /// **'Dictation on this Mac'**
  String get homeEngineLocal;

  /// No description provided for @homeEngineFallback.
  ///
  /// In en, this message translates to:
  /// **'Dictation via Audar Cloud (model not ready)'**
  String get homeEngineFallback;

  /// No description provided for @homeRecentDictations.
  ///
  /// In en, this message translates to:
  /// **'Recent dictations'**
  String get homeRecentDictations;

  /// No description provided for @homeEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No dictations yet'**
  String get homeEmptyTitle;

  /// No description provided for @homeEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Try a short practice dictation to see how it works.'**
  String get homeEmptyHint;

  /// No description provided for @homePractice.
  ///
  /// In en, this message translates to:
  /// **'Practice dictation'**
  String get homePractice;

  /// No description provided for @homeFailureTitle.
  ///
  /// In en, this message translates to:
  /// **'Dictation failed'**
  String get homeFailureTitle;

  /// No description provided for @homeRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get homeRetry;

  /// No description provided for @homeCopyLast.
  ///
  /// In en, this message translates to:
  /// **'Copy last text'**
  String get homeCopyLast;

  /// No description provided for @homeDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get homeDismiss;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Interface, dictation behaviour, permissions and your speech account.'**
  String get settingsSubtitle;

  /// No description provided for @shortcutsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Click a shortcut to re-record it. Each action takes up to three.'**
  String get shortcutsSubtitle;

  /// No description provided for @shortcutsGroupVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get shortcutsGroupVoice;

  /// No description provided for @shortcutsGroupClipboard.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get shortcutsGroupClipboard;

  /// No description provided for @logsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recent diagnostic records, newest first.'**
  String get logsSubtitle;

  /// No description provided for @recordHint.
  ///
  /// In en, this message translates to:
  /// **'Press the keys together, then release'**
  String get recordHint;

  /// No description provided for @navMeetingNotes.
  ///
  /// In en, this message translates to:
  /// **'Meeting Notes'**
  String get navMeetingNotes;

  /// No description provided for @mnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Record, transcribe and summarize your audio'**
  String get mnSubtitle;

  /// No description provided for @mnNewNote.
  ///
  /// In en, this message translates to:
  /// **'New Note'**
  String get mnNewNote;

  /// No description provided for @mnNewNoteDesc.
  ///
  /// In en, this message translates to:
  /// **'Record your meeting'**
  String get mnNewNoteDesc;

  /// No description provided for @mnImport.
  ///
  /// In en, this message translates to:
  /// **'Import File'**
  String get mnImport;

  /// No description provided for @mnImportDesc.
  ///
  /// In en, this message translates to:
  /// **'Audio or video files'**
  String get mnImportDesc;

  /// No description provided for @mnImportCloudTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload this file to Audar Cloud?'**
  String get mnImportCloudTitle;

  /// No description provided for @mnImportCloudMessage.
  ///
  /// In en, this message translates to:
  /// **'“{name}” will be uploaded to be transcribed. Imported files always use Audar Cloud, even when On this Mac is selected.'**
  String mnImportCloudMessage(String name);

  /// No description provided for @mnImportCloudConfirm.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get mnImportCloudConfirm;

  /// No description provided for @mnNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get mnNotes;

  /// No description provided for @mnSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search Notes...'**
  String get mnSearchPlaceholder;

  /// No description provided for @mnNoMatchingNotes.
  ///
  /// In en, this message translates to:
  /// **'No notes match your search'**
  String get mnNoMatchingNotes;

  /// No description provided for @mnNoNotesYet.
  ///
  /// In en, this message translates to:
  /// **'No notes yet'**
  String get mnNoNotesYet;

  /// No description provided for @mnUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get mnUploadFailed;

  /// No description provided for @mnEmptyRecording.
  ///
  /// In en, this message translates to:
  /// **'Empty recording'**
  String get mnEmptyRecording;

  /// No description provided for @mnApproxDuration.
  ///
  /// In en, this message translates to:
  /// **'≈ {minutes} min'**
  String mnApproxDuration(int minutes);

  /// No description provided for @mnUnfinished.
  ///
  /// In en, this message translates to:
  /// **'Unfinished recording'**
  String get mnUnfinished;

  /// No description provided for @mnRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get mnRetry;

  /// No description provided for @mnCloudFetchFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Showing local items only — we\'ll keep trying.'**
  String get mnCloudFetchFailed;

  /// No description provided for @mnCloudFetchRefused.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your notes: {reason}'**
  String mnCloudFetchRefused(String reason);

  /// No description provided for @mnRecordingStatus.
  ///
  /// In en, this message translates to:
  /// **'Recording...'**
  String get mnRecordingStatus;

  /// No description provided for @mnUploadingStatus.
  ///
  /// In en, this message translates to:
  /// **'Uploading...'**
  String get mnUploadingStatus;

  /// No description provided for @mnGeneratingNotes.
  ///
  /// In en, this message translates to:
  /// **'Generating notes...'**
  String get mnGeneratingNotes;

  /// No description provided for @mnProcessingFailed.
  ///
  /// In en, this message translates to:
  /// **'Processing failed'**
  String get mnProcessingFailed;

  /// No description provided for @mnDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get mnDelete;

  /// No description provided for @mnDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Confirmation'**
  String get mnDeleteConfirmTitle;

  /// No description provided for @mnDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this note? This action cannot be undone.'**
  String get mnDeleteConfirmMessage;

  /// No description provided for @mnDiscardRecordingMessage.
  ///
  /// In en, this message translates to:
  /// **'Delete this recording from this device? This action cannot be undone.'**
  String get mnDiscardRecordingMessage;

  /// No description provided for @mnRetryError.
  ///
  /// In en, this message translates to:
  /// **'Upload failed again. Your recording is still saved — tap Retry to try again.'**
  String get mnRetryError;

  /// No description provided for @mnSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Audar to record and summarize meetings.'**
  String get mnSignInRequired;

  /// No description provided for @mnToday.
  ///
  /// In en, this message translates to:
  /// **'Today {time}'**
  String mnToday(String time);

  /// No description provided for @mnYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday {time}'**
  String mnYesterday(String time);

  /// No description provided for @mnLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get mnLoadMore;

  /// No description provided for @mnFinishing.
  ///
  /// In en, this message translates to:
  /// **'Processing your recording...'**
  String get mnFinishing;

  /// No description provided for @mnFinishingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This usually takes 3–5 minutes.\nCheck back in Meeting Notes anytime.'**
  String get mnFinishingSubtitle;

  /// No description provided for @mnTranscribing.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get mnTranscribing;

  /// No description provided for @mnListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get mnListening;

  /// No description provided for @mnNotesPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Feel free to write notes here'**
  String get mnNotesPlaceholder;

  /// No description provided for @mnPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get mnPause;

  /// No description provided for @mnResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get mnResume;

  /// No description provided for @mnEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get mnEnd;

  /// No description provided for @mnTranscript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get mnTranscript;

  /// No description provided for @mnTranscriptEmpty.
  ///
  /// In en, this message translates to:
  /// **'Transcript will appear here...'**
  String get mnTranscriptEmpty;

  /// No description provided for @mnBackToLive.
  ///
  /// In en, this message translates to:
  /// **'Back to live'**
  String get mnBackToLive;

  /// No description provided for @mnLiveNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network interrupted. Audio is still being recorded on this device — your meeting notes will not be lost. Live transcription will resume automatically when the network recovers.'**
  String get mnLiveNetwork;

  /// No description provided for @mnLiveCredits.
  ///
  /// In en, this message translates to:
  /// **'Insufficient credits — transcription has stopped. Meeting audio is saved locally and will upload when you end the session.'**
  String get mnLiveCredits;

  /// No description provided for @mnLiveAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed — transcription has stopped. Meeting audio is saved locally and will upload when you end the session.'**
  String get mnLiveAuth;

  /// No description provided for @mnLiveGeneric.
  ///
  /// In en, this message translates to:
  /// **'Transcription was interrupted by an error. We will keep trying in the background. Meeting audio is saved locally and will not be lost.'**
  String get mnLiveGeneric;

  /// No description provided for @mnHardStopTitle.
  ///
  /// In en, this message translates to:
  /// **'Recording will stop automatically'**
  String get mnHardStopTitle;

  /// No description provided for @mnHardStopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Idle for too long — your notes will be saved.'**
  String get mnHardStopSubtitle;

  /// No description provided for @mnStopNow.
  ///
  /// In en, this message translates to:
  /// **'Stop now'**
  String get mnStopNow;

  /// No description provided for @mnKeepRecording.
  ///
  /// In en, this message translates to:
  /// **'Keep recording'**
  String get mnKeepRecording;

  /// No description provided for @mnAutoStopIn.
  ///
  /// In en, this message translates to:
  /// **'Stopping in {seconds}s'**
  String mnAutoStopIn(int seconds);

  /// No description provided for @mnFailMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Audio capture failed. Check your microphone and audio settings.'**
  String get mnFailMicrophone;

  /// No description provided for @mnFailNoAudio.
  ///
  /// In en, this message translates to:
  /// **'Nothing was recorded.'**
  String get mnFailNoAudio;

  /// No description provided for @mnFailTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The recording is too large to upload.'**
  String get mnFailTooLarge;

  /// No description provided for @mnFailUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload failed. Your recording is still saved — tap Retry to try again.'**
  String get mnFailUpload;

  /// No description provided for @mnFailNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Your recording is still saved — tap Retry to try again.'**
  String get mnFailNetwork;

  /// No description provided for @mnFailAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Sign in to Audar again, then retry — your recording is still saved.'**
  String get mnFailAuth;

  /// No description provided for @mnFailQuota.
  ///
  /// In en, this message translates to:
  /// **'Insufficient credits. Your recording is still saved and can be uploaded later.'**
  String get mnFailQuota;

  /// No description provided for @mnBackToList.
  ///
  /// In en, this message translates to:
  /// **'Back to list'**
  String get mnBackToList;

  /// No description provided for @mnImportUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading... {percent}%'**
  String mnImportUploading(int percent);

  /// No description provided for @mnImportCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating note...'**
  String get mnImportCreating;

  /// No description provided for @mnImportTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Maximum file size: 1 GB'**
  String get mnImportTooLarge;

  /// No description provided for @mnDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get mnDismiss;

  /// No description provided for @mnNotesTab.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get mnNotesTab;

  /// No description provided for @mnTranscriptTab.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get mnTranscriptTab;

  /// No description provided for @mnSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get mnSaving;

  /// No description provided for @mnSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get mnSaved;

  /// No description provided for @mnSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save'**
  String get mnSaveFailed;

  /// No description provided for @mnUntitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled'**
  String get mnUntitled;

  /// No description provided for @mnFailedToLoad.
  ///
  /// In en, this message translates to:
  /// **'Failed to load note'**
  String get mnFailedToLoad;

  /// No description provided for @mnSummaryPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'No summary yet...'**
  String get mnSummaryPlaceholder;

  /// No description provided for @mnSummarizing.
  ///
  /// In en, this message translates to:
  /// **'Summarizing...'**
  String get mnSummarizing;

  /// No description provided for @mnSummarizingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This usually takes about 30 seconds.\nYour notes will appear here shortly.'**
  String get mnSummarizingSubtitle;

  /// No description provided for @mnTranscriptGenerating.
  ///
  /// In en, this message translates to:
  /// **'Transcript is being generated...'**
  String get mnTranscriptGenerating;

  /// No description provided for @mnNoTranscript.
  ///
  /// In en, this message translates to:
  /// **'No transcript available'**
  String get mnNoTranscript;

  /// No description provided for @mnTranscriptOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Your transcript is saved. Generate notes to distill key points, action items and decisions.'**
  String get mnTranscriptOnlyHint;

  /// No description provided for @mnGenerateNotes.
  ///
  /// In en, this message translates to:
  /// **'Generate AI notes'**
  String get mnGenerateNotes;

  /// No description provided for @mnNotesWillBeIn.
  ///
  /// In en, this message translates to:
  /// **'Notes will be in'**
  String get mnNotesWillBeIn;

  /// No description provided for @mnGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating…'**
  String get mnGenerating;

  /// No description provided for @mnApproxSeconds.
  ///
  /// In en, this message translates to:
  /// **'~30 seconds'**
  String get mnApproxSeconds;

  /// No description provided for @mnRegenerateNotes.
  ///
  /// In en, this message translates to:
  /// **'Regenerate notes'**
  String get mnRegenerateNotes;

  /// No description provided for @mnRegenerateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to regenerate. The original note is unchanged.'**
  String get mnRegenerateFailed;

  /// No description provided for @mnEditNotes.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get mnEditNotes;

  /// No description provided for @mnDoneEditing.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get mnDoneEditing;

  /// No description provided for @mnMyNotes.
  ///
  /// In en, this message translates to:
  /// **'My notes'**
  String get mnMyNotes;

  /// No description provided for @mnSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker {n}'**
  String mnSpeaker(int n);

  /// No description provided for @mnMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get mnMore;

  /// No description provided for @mnSpeakerEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Speaker Name'**
  String get mnSpeakerEditTitle;

  /// No description provided for @mnSpeakerUpdated.
  ///
  /// In en, this message translates to:
  /// **'Speaker name updated successfully'**
  String get mnSpeakerUpdated;

  /// No description provided for @mnSpeakerUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update speaker name'**
  String get mnSpeakerUpdateFailed;

  /// No description provided for @mnSpeakerNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Speaker name is required'**
  String get mnSpeakerNameRequired;

  /// No description provided for @mnEditSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Edit speaker name'**
  String get mnEditSpeaker;

  /// No description provided for @mnExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get mnExport;

  /// No description provided for @mnExportNotesRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Export the notes as TXT or Markdown'**
  String get mnExportNotesRowSubtitle;

  /// No description provided for @mnExportTranscriptRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Export the transcript as TXT or SRT'**
  String get mnExportTranscriptRowSubtitle;

  /// No description provided for @mnExportNotesDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a format for the notes.'**
  String get mnExportNotesDescription;

  /// No description provided for @mnExportTranscriptDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose a format for the transcript.'**
  String get mnExportTranscriptDescription;

  /// No description provided for @mnTxtFormatDesc.
  ///
  /// In en, this message translates to:
  /// **'Plain text (.txt)'**
  String get mnTxtFormatDesc;

  /// No description provided for @mnMarkdownFormatDesc.
  ///
  /// In en, this message translates to:
  /// **'Markdown (.md)'**
  String get mnMarkdownFormatDesc;

  /// No description provided for @mnSrtFormatDesc.
  ///
  /// In en, this message translates to:
  /// **'Subtitle file with timecodes (.srt)'**
  String get mnSrtFormatDesc;

  /// No description provided for @mnInclude.
  ///
  /// In en, this message translates to:
  /// **'Include'**
  String get mnInclude;

  /// No description provided for @mnTimestamps.
  ///
  /// In en, this message translates to:
  /// **'Timestamps'**
  String get mnTimestamps;

  /// No description provided for @mnSrtHint.
  ///
  /// In en, this message translates to:
  /// **'SRT always includes timecodes'**
  String get mnSrtHint;

  /// No description provided for @mnExportNoTranscript.
  ///
  /// In en, this message translates to:
  /// **'There\'s no transcript to export for this recording.'**
  String get mnExportNoTranscript;

  /// No description provided for @mnExportDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Save meeting notes as'**
  String get mnExportDialogTitle;

  /// No description provided for @mnExportNotesSuccess.
  ///
  /// In en, this message translates to:
  /// **'Meeting notes exported'**
  String get mnExportNotesSuccess;

  /// No description provided for @mnExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Export successful'**
  String get mnExportSuccess;

  /// No description provided for @mnExportEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing to export — the notes are empty.'**
  String get mnExportEmpty;

  /// No description provided for @mnExportServerError.
  ///
  /// In en, this message translates to:
  /// **'Export failed. Please try again.'**
  String get mnExportServerError;

  /// No description provided for @mnExportSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the file.'**
  String get mnExportSaveError;

  /// No description provided for @mnShowInFolder.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get mnShowInFolder;

  /// No description provided for @mnSettingsNotesLanguage.
  ///
  /// In en, this message translates to:
  /// **'Notes language'**
  String get mnSettingsNotesLanguage;

  /// No description provided for @mnSettingsNotesLanguageHint.
  ///
  /// In en, this message translates to:
  /// **'Language the AI meeting notes are written in.'**
  String get mnSettingsNotesLanguageHint;

  /// No description provided for @mnNotesLanguageAuto.
  ///
  /// In en, this message translates to:
  /// **'Same as the meeting'**
  String get mnNotesLanguageAuto;

  /// No description provided for @mnSettingsAutoEnd.
  ///
  /// In en, this message translates to:
  /// **'Meeting auto-end detection'**
  String get mnSettingsAutoEnd;

  /// No description provided for @mnSettingsAutoEndHint.
  ///
  /// In en, this message translates to:
  /// **'Remind you to stop recording when the meeting appears to have ended.'**
  String get mnSettingsAutoEndHint;

  /// No description provided for @mnDetectTitle.
  ///
  /// In en, this message translates to:
  /// **'Meeting Detected'**
  String get mnDetectTitle;

  /// No description provided for @mnDetectStart.
  ///
  /// In en, this message translates to:
  /// **'Start Recording'**
  String get mnDetectStart;

  /// No description provided for @mnDetectOpen.
  ///
  /// In en, this message translates to:
  /// **'& open Audar Capture'**
  String get mnDetectOpen;

  /// No description provided for @mnSnoozeTitle.
  ///
  /// In en, this message translates to:
  /// **'Mute meeting-end reminders for'**
  String get mnSnoozeTitle;

  /// No description provided for @mnSnoozeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes'**
  String mnSnoozeMinutes(int minutes);

  /// No description provided for @mnSnoozeHour.
  ///
  /// In en, this message translates to:
  /// **'1 hour'**
  String get mnSnoozeHour;

  /// No description provided for @mnSnoozeDay.
  ///
  /// In en, this message translates to:
  /// **'1 day'**
  String get mnSnoozeDay;

  /// No description provided for @navLiveTranslation.
  ///
  /// In en, this message translates to:
  /// **'Live Translation'**
  String get navLiveTranslation;

  /// No description provided for @ltSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Real-time speech, transcribed and translated as you talk.'**
  String get ltSubtitle;

  /// No description provided for @ltModeHeading.
  ///
  /// In en, this message translates to:
  /// **'MODE'**
  String get ltModeHeading;

  /// No description provided for @ltTranscriptTitle.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get ltTranscriptTitle;

  /// No description provided for @ltTranscriptDesc.
  ///
  /// In en, this message translates to:
  /// **'Read inside Audar Capture. Best for in-person meetings.'**
  String get ltTranscriptDesc;

  /// No description provided for @ltSubtitleTitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle'**
  String get ltSubtitleTitle;

  /// No description provided for @ltSubtitleDesc.
  ///
  /// In en, this message translates to:
  /// **'Floats above any app, best for Zoom or videos.'**
  String get ltSubtitleDesc;

  /// No description provided for @ltSubtitleUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Floating subtitles are only available on macOS.'**
  String get ltSubtitleUnsupported;

  /// No description provided for @ltSessionHeading.
  ///
  /// In en, this message translates to:
  /// **'SESSION'**
  String get ltSessionHeading;

  /// No description provided for @ltSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get ltSourceLabel;

  /// No description provided for @ltTranslateTo.
  ///
  /// In en, this message translates to:
  /// **'Translate to'**
  String get ltTranslateTo;

  /// No description provided for @ltStartSession.
  ///
  /// In en, this message translates to:
  /// **'Start session'**
  String get ltStartSession;

  /// No description provided for @ltHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get ltHistory;

  /// No description provided for @ltHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No live translation sessions yet'**
  String get ltHistoryEmpty;

  /// No description provided for @ltMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get ltMicrophone;

  /// No description provided for @ltLanguageOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get ltLanguageOff;

  /// No description provided for @ltAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get ltAuto;

  /// No description provided for @ltLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get ltLive;

  /// No description provided for @ltEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Start speaking — the translation will appear here…'**
  String get ltEmptyHint;

  /// No description provided for @ltRecognizingHint.
  ///
  /// In en, this message translates to:
  /// **'Recognizing…'**
  String get ltRecognizingHint;

  /// No description provided for @ltBackToLive.
  ///
  /// In en, this message translates to:
  /// **'Back to live'**
  String get ltBackToLive;

  /// No description provided for @ltTranslating.
  ///
  /// In en, this message translates to:
  /// **'Translating…'**
  String get ltTranslating;

  /// No description provided for @ltListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get ltListening;

  /// No description provided for @ltReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Connection lost — reconnecting…'**
  String get ltReconnecting;

  /// No description provided for @ltUnavailableAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed — translation has stopped. Sign in to Audar again.'**
  String get ltUnavailableAuth;

  /// No description provided for @ltUnavailableQuota.
  ///
  /// In en, this message translates to:
  /// **'Insufficient credits — translation has stopped.'**
  String get ltUnavailableQuota;

  /// No description provided for @ltFloatingWindow.
  ///
  /// In en, this message translates to:
  /// **'Collapse into subtitles'**
  String get ltFloatingWindow;

  /// No description provided for @ltSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get ltSettings;

  /// No description provided for @ltShowOriginal.
  ///
  /// In en, this message translates to:
  /// **'Show Original'**
  String get ltShowOriginal;

  /// No description provided for @ltShowOriginalText.
  ///
  /// In en, this message translates to:
  /// **'Show original text'**
  String get ltShowOriginalText;

  /// No description provided for @ltShowTranslation.
  ///
  /// In en, this message translates to:
  /// **'Show Translation'**
  String get ltShowTranslation;

  /// No description provided for @ltShowTranslationText.
  ///
  /// In en, this message translates to:
  /// **'Show AI translated content'**
  String get ltShowTranslationText;

  /// No description provided for @ltFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get ltFontSize;

  /// No description provided for @ltFontXsmall.
  ///
  /// In en, this message translates to:
  /// **'Extra small'**
  String get ltFontXsmall;

  /// No description provided for @ltFontSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get ltFontSmall;

  /// No description provided for @ltFontStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get ltFontStandard;

  /// No description provided for @ltFontLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get ltFontLarge;

  /// No description provided for @ltFontXlarge.
  ///
  /// In en, this message translates to:
  /// **'Extra large'**
  String get ltFontXlarge;

  /// No description provided for @ltEndTitle.
  ///
  /// In en, this message translates to:
  /// **'End this session?'**
  String get ltEndTitle;

  /// No description provided for @ltEndSavedHint.
  ///
  /// In en, this message translates to:
  /// **'Your transcript will be saved to History.'**
  String get ltEndSavedHint;

  /// No description provided for @ltGenerateNotes.
  ///
  /// In en, this message translates to:
  /// **'Generate AI notes'**
  String get ltGenerateNotes;

  /// No description provided for @ltNotesLanguage.
  ///
  /// In en, this message translates to:
  /// **'Notes language'**
  String get ltNotesLanguage;

  /// No description provided for @ltNotesLanguageTarget.
  ///
  /// In en, this message translates to:
  /// **'Notes language (target)'**
  String get ltNotesLanguageTarget;

  /// No description provided for @ltEndSession.
  ///
  /// In en, this message translates to:
  /// **'End Session'**
  String get ltEndSession;

  /// No description provided for @ltEmptyEndMessage.
  ///
  /// In en, this message translates to:
  /// **'No speech was captured. Nothing will be saved and no summary will be generated.'**
  String get ltEmptyEndMessage;

  /// No description provided for @ltEmptySessionToast.
  ///
  /// In en, this message translates to:
  /// **'No speech captured — nothing was saved.'**
  String get ltEmptySessionToast;

  /// No description provided for @ltHardStopTitle.
  ///
  /// In en, this message translates to:
  /// **'Live Translation will stop automatically'**
  String get ltHardStopTitle;

  /// No description provided for @ltHardStopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No speech for a while — your transcript will be saved.'**
  String get ltHardStopSubtitle;

  /// No description provided for @ltKeepTranslating.
  ///
  /// In en, this message translates to:
  /// **'Keep translating'**
  String get ltKeepTranslating;

  /// No description provided for @ltOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open the app'**
  String get ltOpenApp;

  /// No description provided for @ltNotesUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading the recording for AI notes…'**
  String get ltNotesUploading;

  /// No description provided for @ltNotesInMeetingNotes.
  ///
  /// In en, this message translates to:
  /// **'Uploads this session\'s recording to Audar Cloud. The notes appear in Meeting Notes.'**
  String get ltNotesInMeetingNotes;

  /// No description provided for @ltOpenNotes.
  ///
  /// In en, this message translates to:
  /// **'Open notes'**
  String get ltOpenNotes;

  /// No description provided for @ltDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this session from History? This action cannot be undone.'**
  String get ltDeleteConfirm;

  /// No description provided for @ltDeleteKeepsMeeting.
  ///
  /// In en, this message translates to:
  /// **'The recording and AI notes in Meeting Notes are kept until you delete them there.'**
  String get ltDeleteKeepsMeeting;

  /// No description provided for @ltCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get ltCopied;

  /// No description provided for @ltBlockedByMeeting.
  ///
  /// In en, this message translates to:
  /// **'A meeting is being recorded. End it before starting Live Translation.'**
  String get ltBlockedByMeeting;

  /// No description provided for @mnBlockedByLiveTranslation.
  ///
  /// In en, this message translates to:
  /// **'Live Translation is running. End it before recording a meeting.'**
  String get mnBlockedByLiveTranslation;

  /// No description provided for @ltSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Audar to use Live Translation.'**
  String get ltSignInRequired;

  /// No description provided for @navClipboard.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get navClipboard;

  /// No description provided for @cbSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything you copy, in one place.'**
  String get cbSubtitle;

  /// No description provided for @cbOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Clipboard manager is off'**
  String get cbOffTitle;

  /// No description provided for @cbOffHint.
  ///
  /// In en, this message translates to:
  /// **'Keep a searchable history of everything you copy — text, rich content, images and files — and paste it back anywhere.'**
  String get cbOffHint;

  /// No description provided for @cbTurnOn.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get cbTurnOn;

  /// No description provided for @cbSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search clipboard history…'**
  String get cbSearchPlaceholder;

  /// No description provided for @cbFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get cbFilterAll;

  /// No description provided for @cbFilterText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get cbFilterText;

  /// No description provided for @cbFilterRich.
  ///
  /// In en, this message translates to:
  /// **'Rich'**
  String get cbFilterRich;

  /// No description provided for @cbFilterImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get cbFilterImage;

  /// No description provided for @cbFilterFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get cbFilterFile;

  /// No description provided for @cbFilterPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get cbFilterPinned;

  /// No description provided for @cbGroupPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get cbGroupPinned;

  /// No description provided for @cbGroupToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get cbGroupToday;

  /// No description provided for @cbGroupYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get cbGroupYesterday;

  /// No description provided for @cbGroupEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get cbGroupEarlier;

  /// No description provided for @cbEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your clipboard is empty'**
  String get cbEmptyTitle;

  /// No description provided for @cbEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Anything you copy — text, images or files — shows up here automatically.'**
  String get cbEmptyHint;

  /// No description provided for @cbEmptySearch.
  ///
  /// In en, this message translates to:
  /// **'No matching clips'**
  String get cbEmptySearch;

  /// No description provided for @cbCopySample.
  ///
  /// In en, this message translates to:
  /// **'Try copying this text'**
  String get cbCopySample;

  /// No description provided for @cbSampleText.
  ///
  /// In en, this message translates to:
  /// **'Hello from Audar Capture — your clipboard history starts here.'**
  String get cbSampleText;

  /// No description provided for @cbSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select a clip to see it here'**
  String get cbSelectHint;

  /// No description provided for @cbViewList.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get cbViewList;

  /// No description provided for @cbViewGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get cbViewGrid;

  /// No description provided for @cbCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get cbCopy;

  /// No description provided for @cbCopyPlain.
  ///
  /// In en, this message translates to:
  /// **'Copy as plain text'**
  String get cbCopyPlain;

  /// No description provided for @cbPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get cbPaste;

  /// No description provided for @cbPastePlain.
  ///
  /// In en, this message translates to:
  /// **'Paste as Plain Text'**
  String get cbPastePlain;

  /// No description provided for @cbPin.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get cbPin;

  /// No description provided for @cbUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get cbUnpin;

  /// No description provided for @cbDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cbDelete;

  /// No description provided for @cbCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get cbCopied;

  /// No description provided for @cbCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Copy failed'**
  String get cbCopyFailed;

  /// No description provided for @cbPasteFailed.
  ///
  /// In en, this message translates to:
  /// **'Paste failed'**
  String get cbPasteFailed;

  /// No description provided for @cbPinFailed.
  ///
  /// In en, this message translates to:
  /// **'Pin failed'**
  String get cbPinFailed;

  /// No description provided for @cbFooterCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String cbFooterCount(int count);

  /// No description provided for @cbFooterPinned.
  ///
  /// In en, this message translates to:
  /// **'{count} pinned'**
  String cbFooterPinned(int count);

  /// No description provided for @cbClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get cbClearHistory;

  /// No description provided for @cbClearConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear clipboard history?'**
  String get cbClearConfirmTitle;

  /// No description provided for @cbClearConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes all unpinned clips. Pinned clips are kept. This cannot be undone.'**
  String get cbClearConfirmMessage;

  /// No description provided for @cbClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get cbClearAll;

  /// No description provided for @cbConfirmClear.
  ///
  /// In en, this message translates to:
  /// **'Click again to confirm'**
  String get cbConfirmClear;

  /// No description provided for @cbJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get cbJustNow;

  /// No description provided for @cbMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String cbMinutesAgo(int count);

  /// No description provided for @cbHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String cbHoursAgo(int count);

  /// No description provided for @cbDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String cbDaysAgo(int count);

  /// No description provided for @cbMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}mo ago'**
  String cbMonthsAgo(int count);

  /// No description provided for @cbNoClips.
  ///
  /// In en, this message translates to:
  /// **'No clips yet'**
  String get cbNoClips;

  /// No description provided for @cbOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Copy something, then press {hotkey} to open this panel'**
  String cbOpenHint(String hotkey);

  /// No description provided for @cbClipCount.
  ///
  /// In en, this message translates to:
  /// **'{count} clips'**
  String cbClipCount(int count);

  /// No description provided for @cbPinnedCount.
  ///
  /// In en, this message translates to:
  /// **'· {count} pinned'**
  String cbPinnedCount(int count);

  /// No description provided for @cbOpenApp.
  ///
  /// In en, this message translates to:
  /// **'Open Audar Capture Clipboard'**
  String get cbOpenApp;

  /// No description provided for @cbOpenPanel.
  ///
  /// In en, this message translates to:
  /// **'Open panel'**
  String get cbOpenPanel;

  /// No description provided for @cbPanelShortcut.
  ///
  /// In en, this message translates to:
  /// **'Open clipboard panel'**
  String get cbPanelShortcut;

  /// No description provided for @cbPanelShortcutHint.
  ///
  /// In en, this message translates to:
  /// **'Bring up your clipboard history anywhere, then press Return or 1–9 to paste.'**
  String get cbPanelShortcutHint;

  /// No description provided for @cbPanelShortcutOff.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get cbPanelShortcutOff;

  /// No description provided for @cbCaptureSelectScroll.
  ///
  /// In en, this message translates to:
  /// **'Drag to select the area to scroll-capture · Esc to cancel'**
  String get cbCaptureSelectScroll;

  /// No description provided for @cbCaptureScrollHint.
  ///
  /// In en, this message translates to:
  /// **'Scroll the area, then click Done'**
  String get cbCaptureScrollHint;

  /// No description provided for @cbCaptureSelectRecording.
  ///
  /// In en, this message translates to:
  /// **'Drag to select an area to record, or click to record the whole screen · Esc to cancel'**
  String get cbCaptureSelectRecording;

  /// No description provided for @cbCaptureDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get cbCaptureDone;

  /// No description provided for @cbCaptureCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cbCaptureCancel;

  /// No description provided for @cbCaptureStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get cbCaptureStop;

  /// No description provided for @cbOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get cbOpenFile;

  /// No description provided for @cbRevealFile.
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get cbRevealFile;

  /// No description provided for @cbOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the file. It may have been moved or deleted.'**
  String get cbOpenFailed;

  /// No description provided for @cbSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get cbSettings;

  /// No description provided for @cbEnabled.
  ///
  /// In en, this message translates to:
  /// **'Clipboard Manager'**
  String get cbEnabled;

  /// No description provided for @cbMaxClips.
  ///
  /// In en, this message translates to:
  /// **'Maximum History Size'**
  String get cbMaxClips;

  /// No description provided for @cbMaxClipsHint.
  ///
  /// In en, this message translates to:
  /// **'Number of clips to keep (10–10,000). Oldest unpinned clips are removed first.'**
  String get cbMaxClipsHint;

  /// No description provided for @cbMaxClipsConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reduce history size?'**
  String get cbMaxClipsConfirmTitle;

  /// No description provided for @cbMaxClipsConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Lowering the limit to {count} will immediately delete the oldest unpinned clips beyond the new limit. This cannot be undone.'**
  String cbMaxClipsConfirmMessage(int count);

  /// No description provided for @cbIgnoredApps.
  ///
  /// In en, this message translates to:
  /// **'Ignored Applications'**
  String get cbIgnoredApps;

  /// No description provided for @cbIgnoredAppsHint.
  ///
  /// In en, this message translates to:
  /// **'Copies from these apps are never recorded (comma-separated, case-insensitive match)'**
  String get cbIgnoredAppsHint;

  /// No description provided for @cbShowOnCopy.
  ///
  /// In en, this message translates to:
  /// **'Show Panel on Copy'**
  String get cbShowOnCopy;

  /// No description provided for @cbShowOnCopyHint.
  ///
  /// In en, this message translates to:
  /// **'Briefly open the panel whenever something new is copied'**
  String get cbShowOnCopyHint;

  /// No description provided for @cbClearAllData.
  ///
  /// In en, this message translates to:
  /// **'Clear All Data'**
  String get cbClearAllData;

  /// No description provided for @cbClearAllDataConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear all clipboard data?'**
  String get cbClearAllDataConfirmTitle;

  /// No description provided for @cbClearAllDataConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes the entire clipboard history, including pinned clips. This cannot be undone.'**
  String get cbClearAllDataConfirmMessage;

  /// No description provided for @cbClearAllDataDone.
  ///
  /// In en, this message translates to:
  /// **'All clipboard data cleared'**
  String get cbClearAllDataDone;

  /// No description provided for @cbTextOnly.
  ///
  /// In en, this message translates to:
  /// **'On this system only text copies are recorded.'**
  String get cbTextOnly;

  /// No description provided for @cbKbdSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get cbKbdSelect;

  /// No description provided for @cbKbdCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get cbKbdCopy;

  /// No description provided for @cbKbdDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cbKbdDelete;

  /// No description provided for @cbKbdSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get cbKbdSearch;

  /// No description provided for @cbFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} files'**
  String cbFiles(int count);

  /// No description provided for @cbReduce.
  ///
  /// In en, this message translates to:
  /// **'Reduce'**
  String get cbReduce;

  /// No description provided for @cbDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get cbDone;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'Match system'**
  String get themeSystem;

  /// No description provided for @appearanceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Appearance: {mode}'**
  String appearanceTooltip(String mode);

  /// No description provided for @sidebarHide.
  ///
  /// In en, this message translates to:
  /// **'Hide sidebar'**
  String get sidebarHide;

  /// No description provided for @sidebarShow.
  ///
  /// In en, this message translates to:
  /// **'Show sidebar'**
  String get sidebarShow;

  /// No description provided for @accountMenu.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountMenu;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Finish setup'**
  String get setupTitle;

  /// No description provided for @seTitle.
  ///
  /// In en, this message translates to:
  /// **'Speech engine'**
  String get seTitle;

  /// No description provided for @seSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose where your dictation and meetings are turned into text.'**
  String get seSubtitle;

  /// No description provided for @seCloud.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud'**
  String get seCloud;

  /// No description provided for @seCloudHint.
  ///
  /// In en, this message translates to:
  /// **'Works on any Mac with nothing to install. Your audio is sent to Audar to be transcribed.'**
  String get seCloudHint;

  /// No description provided for @seLocal.
  ///
  /// In en, this message translates to:
  /// **'On this Mac'**
  String get seLocal;

  /// No description provided for @seLocalHint.
  ///
  /// In en, this message translates to:
  /// **'Audar-ASR-V2-Edge runs on your Mac. Unless you turn on the Audar Cloud fallback, your audio stays on it, and dictation and meeting transcripts work offline once you\'re signed in.'**
  String get seLocalHint;

  /// No description provided for @sePrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get sePrivate;

  /// No description provided for @seLocalUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Needs a Mac with Apple silicon and macOS 14 or later.'**
  String get seLocalUnsupported;

  /// No description provided for @seLocalScope.
  ///
  /// In en, this message translates to:
  /// **'Used for dictation and meetings recorded in Audar. Imported files, AI notes and Live Translation keep using Audar Cloud.'**
  String get seLocalScope;

  /// No description provided for @edgeModelMeta.
  ///
  /// In en, this message translates to:
  /// **'Arabic and English · {size} · by AudarAI'**
  String edgeModelMeta(String size);

  /// No description provided for @edgeStatusNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get edgeStatusNotInstalled;

  /// No description provided for @edgeStatusDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get edgeStatusDownloading;

  /// No description provided for @edgeStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get edgeStatusPaused;

  /// No description provided for @edgeStatusSettingUp.
  ///
  /// In en, this message translates to:
  /// **'Setting up'**
  String get edgeStatusSettingUp;

  /// No description provided for @edgeStatusStopped.
  ///
  /// In en, this message translates to:
  /// **'Not loaded'**
  String get edgeStatusStopped;

  /// No description provided for @edgeStatusStarting.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get edgeStatusStarting;

  /// No description provided for @edgeStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get edgeStatusReady;

  /// No description provided for @edgeStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Needs attention'**
  String get edgeStatusFailed;

  /// No description provided for @edgeStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get edgeStatusUnsupported;

  /// No description provided for @edgeCheckChip.
  ///
  /// In en, this message translates to:
  /// **'Apple silicon'**
  String get edgeCheckChip;

  /// No description provided for @edgeCheckMemory.
  ///
  /// In en, this message translates to:
  /// **'{size} memory'**
  String edgeCheckMemory(String size);

  /// No description provided for @edgeCheckDisk.
  ///
  /// In en, this message translates to:
  /// **'{size} free'**
  String edgeCheckDisk(String size);

  /// No description provided for @edgeNeeds.
  ///
  /// In en, this message translates to:
  /// **'Needs about {size} of disk space and 2 GB of memory while loaded.'**
  String edgeNeeds(String size);

  /// No description provided for @edgeLowMemory.
  ///
  /// In en, this message translates to:
  /// **'This Mac has less than 8 GB of memory, so other apps may slow down while the model is loaded.'**
  String get edgeLowMemory;

  /// No description provided for @edgeDownload.
  ///
  /// In en, this message translates to:
  /// **'Download model'**
  String get edgeDownload;

  /// No description provided for @edgeDetails.
  ///
  /// In en, this message translates to:
  /// **'Model details'**
  String get edgeDetails;

  /// No description provided for @edgeStep.
  ///
  /// In en, this message translates to:
  /// **'Step {n} of 3'**
  String edgeStep(int n);

  /// No description provided for @edgeStepDownload.
  ///
  /// In en, this message translates to:
  /// **'Downloading the model'**
  String get edgeStepDownload;

  /// No description provided for @edgeStepSetup.
  ///
  /// In en, this message translates to:
  /// **'Setting up the speech runtime'**
  String get edgeStepSetup;

  /// No description provided for @edgeStepLoad.
  ///
  /// In en, this message translates to:
  /// **'Loading the model'**
  String get edgeStepLoad;

  /// No description provided for @edgeProgress.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String edgeProgress(String done, String total);

  /// No description provided for @edgeSpeed.
  ///
  /// In en, this message translates to:
  /// **'{speed}/s'**
  String edgeSpeed(String speed);

  /// No description provided for @edgeEtaMinutes.
  ///
  /// In en, this message translates to:
  /// **'about {n} min left'**
  String edgeEtaMinutes(int n);

  /// No description provided for @edgeEtaSeconds.
  ///
  /// In en, this message translates to:
  /// **'less than a minute left'**
  String get edgeEtaSeconds;

  /// No description provided for @edgeStarting.
  ///
  /// In en, this message translates to:
  /// **'Getting the download ready…'**
  String get edgeStarting;

  /// No description provided for @edgeSetupTool.
  ///
  /// In en, this message translates to:
  /// **'Getting the installer'**
  String get edgeSetupTool;

  /// No description provided for @edgeSetupPython.
  ///
  /// In en, this message translates to:
  /// **'Installing Python for the model'**
  String get edgeSetupPython;

  /// No description provided for @edgeSetupPackages.
  ///
  /// In en, this message translates to:
  /// **'Installing PyTorch, MLX and other packages'**
  String get edgeSetupPackages;

  /// No description provided for @edgeSetupPackage.
  ///
  /// In en, this message translates to:
  /// **'Downloading {name}'**
  String edgeSetupPackage(String name);

  /// No description provided for @edgeSetupCheck.
  ///
  /// In en, this message translates to:
  /// **'Checking the installation'**
  String get edgeSetupCheck;

  /// No description provided for @edgeSetupFinish.
  ///
  /// In en, this message translates to:
  /// **'Finishing up'**
  String get edgeSetupFinish;

  /// No description provided for @edgeLoadingHint.
  ///
  /// In en, this message translates to:
  /// **'The first load takes up to a minute.'**
  String get edgeLoadingHint;

  /// No description provided for @edgePause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get edgePause;

  /// No description provided for @edgeResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get edgeResume;

  /// No description provided for @edgeCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get edgeCancel;

  /// No description provided for @edgePausedHint.
  ///
  /// In en, this message translates to:
  /// **'Paused. Resume to continue where it stopped.'**
  String get edgePausedHint;

  /// No description provided for @edgeReadyActive.
  ///
  /// In en, this message translates to:
  /// **'Ready. Dictation and meetings are transcribed on this Mac.'**
  String get edgeReadyActive;

  /// No description provided for @edgeReadyInactive.
  ///
  /// In en, this message translates to:
  /// **'Installed. Choose On this Mac above to use it for dictation and meetings.'**
  String get edgeReadyInactive;

  /// No description provided for @edgeStoppedHint.
  ///
  /// In en, this message translates to:
  /// **'Installed but not loaded. It loads when On this Mac is chosen.'**
  String get edgeStoppedHint;

  /// No description provided for @edgeLoad.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get edgeLoad;

  /// No description provided for @edgeUnload.
  ///
  /// In en, this message translates to:
  /// **'Unload'**
  String get edgeUnload;

  /// No description provided for @edgeModeAr.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get edgeModeAr;

  /// No description provided for @edgeModeGulf.
  ///
  /// In en, this message translates to:
  /// **'Gulf Arabic (conversational)'**
  String get edgeModeGulf;

  /// No description provided for @edgeQuality.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get edgeQuality;

  /// No description provided for @edgeQualityHint.
  ///
  /// In en, this message translates to:
  /// **'Faster gives text sooner and may make more mistakes.'**
  String get edgeQualityHint;

  /// No description provided for @edgeQualityBest.
  ///
  /// In en, this message translates to:
  /// **'Best'**
  String get edgeQualityBest;

  /// No description provided for @edgeQualityFast.
  ///
  /// In en, this message translates to:
  /// **'Faster'**
  String get edgeQualityFast;

  /// No description provided for @edgeFallback.
  ///
  /// In en, this message translates to:
  /// **'Use Audar Cloud when the model isn\'t available'**
  String get edgeFallback;

  /// No description provided for @edgeFallbackHint.
  ///
  /// In en, this message translates to:
  /// **'Applies to dictation and new meetings. When off, they wait for the model or show an error instead of sending audio to Audar Cloud.'**
  String get edgeFallbackHint;

  /// No description provided for @edgeTry.
  ///
  /// In en, this message translates to:
  /// **'Try it on a file'**
  String get edgeTry;

  /// No description provided for @edgeTryHint.
  ///
  /// In en, this message translates to:
  /// **'Transcribe a WAV or FLAC recording of up to five minutes.'**
  String get edgeTryHint;

  /// No description provided for @edgeTryButton.
  ///
  /// In en, this message translates to:
  /// **'Choose file…'**
  String get edgeTryButton;

  /// No description provided for @edgeTryWorking.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get edgeTryWorking;

  /// No description provided for @edgeTryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No speech was recognised in that file.'**
  String get edgeTryEmpty;

  /// No description provided for @edgeTryFailed.
  ///
  /// In en, this message translates to:
  /// **'That file couldn\'t be transcribed. Use a WAV or FLAC recording of up to five minutes.'**
  String get edgeTryFailed;

  /// No description provided for @edgeTryFileTypes.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get edgeTryFileTypes;

  /// No description provided for @edgeVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {v}'**
  String edgeVersion(String v);

  /// No description provided for @edgeOnDisk.
  ///
  /// In en, this message translates to:
  /// **'{size} on disk'**
  String edgeOnDisk(String size);

  /// No description provided for @edgeMemory.
  ///
  /// In en, this message translates to:
  /// **'{size} memory'**
  String edgeMemory(String size);

  /// No description provided for @edgeCheckUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get edgeCheckUpdates;

  /// No description provided for @edgeChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get edgeChecking;

  /// No description provided for @edgeUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get edgeUpToDate;

  /// No description provided for @edgeUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update ({size})'**
  String edgeUpdate(String size);

  /// No description provided for @edgeUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'A new version of the model is available.'**
  String get edgeUpdateAvailable;

  /// No description provided for @edgeShowInFinder.
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get edgeShowInFinder;

  /// No description provided for @edgeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove…'**
  String get edgeRemove;

  /// No description provided for @edgeRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the on-device model?'**
  String get edgeRemoveTitle;

  /// No description provided for @edgeRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes the model, its runtime and speaker labels from this Mac and frees {size}. Dictation and meetings will use Audar Cloud.'**
  String edgeRemoveMessage(String size);

  /// No description provided for @edgeRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get edgeRemoveConfirm;

  /// No description provided for @edgeInstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Download the on-device model?'**
  String get edgeInstallTitle;

  /// No description provided for @edgeInstallMessage.
  ///
  /// In en, this message translates to:
  /// **'Audar-ASR-V2-Edge ({model}) is downloaded from Hugging Face, and the runtime it needs (about {runtime}) from GitHub and the Python Package Index. Both are installed in your Audar folder. Nothing else on your Mac is changed, and you can remove it at any time.'**
  String edgeInstallMessage(String model, String runtime);

  /// No description provided for @edgeInstallTime.
  ///
  /// In en, this message translates to:
  /// **'On a typical connection this takes 10 to 20 minutes. You can keep using Audar Capture meanwhile.'**
  String get edgeInstallTime;

  /// No description provided for @edgeLicenseAgree.
  ///
  /// In en, this message translates to:
  /// **'I agree to the AudarAI Community License.'**
  String get edgeLicenseAgree;

  /// No description provided for @edgeLicenseRead.
  ///
  /// In en, this message translates to:
  /// **'Read the license'**
  String get edgeLicenseRead;

  /// No description provided for @edgeInstallConfirm.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get edgeInstallConfirm;

  /// No description provided for @edgeErrNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'The download stopped'**
  String get edgeErrNetworkTitle;

  /// No description provided for @edgeErrNetwork.
  ///
  /// In en, this message translates to:
  /// **'A download server couldn\'t be reached. Check your connection; the download continues from where it stopped.'**
  String get edgeErrNetwork;

  /// No description provided for @edgeErrUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'The model isn\'t available right now'**
  String get edgeErrUnavailableTitle;

  /// No description provided for @edgeErrUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Hugging Face didn\'t offer the model for download. Try again later.'**
  String get edgeErrUnavailable;

  /// No description provided for @edgeErrIntegrityTitle.
  ///
  /// In en, this message translates to:
  /// **'A file arrived damaged'**
  String get edgeErrIntegrityTitle;

  /// No description provided for @edgeErrIntegrity.
  ///
  /// In en, this message translates to:
  /// **'A downloaded file didn\'t match its checksum and was deleted. Try again to download it again.'**
  String get edgeErrIntegrity;

  /// No description provided for @edgeErrDiskTitle.
  ///
  /// In en, this message translates to:
  /// **'Not enough disk space'**
  String get edgeErrDiskTitle;

  /// No description provided for @edgeErrDisk.
  ///
  /// In en, this message translates to:
  /// **'Free up some space on this Mac, then try again.'**
  String get edgeErrDisk;

  /// No description provided for @edgeErrRuntimeTitle.
  ///
  /// In en, this message translates to:
  /// **'The speech runtime couldn\'t be set up'**
  String get edgeErrRuntimeTitle;

  /// No description provided for @edgeErrRuntime.
  ///
  /// In en, this message translates to:
  /// **'Installing the runtime failed. Try again, or look at the install log.'**
  String get edgeErrRuntime;

  /// No description provided for @edgeErrServerTitle.
  ///
  /// In en, this message translates to:
  /// **'The model didn\'t load'**
  String get edgeErrServerTitle;

  /// No description provided for @edgeErrServer.
  ///
  /// In en, this message translates to:
  /// **'The model stopped while loading. Try again, or look at the log.'**
  String get edgeErrServer;

  /// No description provided for @edgeErrUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get edgeErrUnknownTitle;

  /// No description provided for @edgeErrUnknown.
  ///
  /// In en, this message translates to:
  /// **'Try again. If it keeps happening, look at the log.'**
  String get edgeErrUnknown;

  /// No description provided for @edgeRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get edgeRetry;

  /// No description provided for @edgeViewLog.
  ///
  /// In en, this message translates to:
  /// **'View log'**
  String get edgeViewLog;

  /// No description provided for @mnSpeakerYou.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get mnSpeakerYou;

  /// No description provided for @mnSpeakerOthers.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get mnSpeakerOthers;

  /// No description provided for @mnOnThisMac.
  ///
  /// In en, this message translates to:
  /// **'On this Mac'**
  String get mnOnThisMac;

  /// No description provided for @mnCloudFallback.
  ///
  /// In en, this message translates to:
  /// **'The on-device model isn\'t ready, so this meeting uses Audar Cloud. Its audio is sent to Audar to be transcribed.'**
  String get mnCloudFallback;

  /// No description provided for @mnSpeakersLoading.
  ///
  /// In en, this message translates to:
  /// **'Getting speaker labels ready. Lines will show who spoke in a moment.'**
  String get mnSpeakersLoading;

  /// No description provided for @mnSpeakersFallback.
  ///
  /// In en, this message translates to:
  /// **'Speaker labels aren\'t available for this meeting, so lines show You or Others.'**
  String get mnSpeakersFallback;

  /// No description provided for @mnSpeakersNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Lines show You or Others. To tell everyone apart, add speaker labels in Settings › Speech engine.'**
  String get mnSpeakersNotInstalled;

  /// No description provided for @mnSystemAudioNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Only your microphone is being recorded. Allow System Audio Recording to include the other people on the call.'**
  String get mnSystemAudioNotAllowed;

  /// No description provided for @mnSystemAudioFailed.
  ///
  /// In en, this message translates to:
  /// **'System audio stopped, so only your microphone is being recorded now.'**
  String get mnSystemAudioFailed;

  /// No description provided for @mnSystemAudioUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Only your microphone is being recorded. Including the other people on a call needs macOS 14.4 or later.'**
  String get mnSystemAudioUnsupported;

  /// No description provided for @mnOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get mnOpenSettings;

  /// No description provided for @mnFinishingOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Finishing the last lines on this Mac.'**
  String get mnFinishingOnDevice;

  /// No description provided for @mnOnDeviceNoNotes.
  ///
  /// In en, this message translates to:
  /// **'This meeting was transcribed on this Mac, so it has a transcript but no AI notes. AI notes are written by Audar Cloud.'**
  String get mnOnDeviceNoNotes;

  /// No description provided for @mnPolishing.
  ///
  /// In en, this message translates to:
  /// **'Improving accuracy: {done} of {total} lines'**
  String mnPolishing(int done, int total);

  /// No description provided for @mnInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The app closed during this recording. Everything up to then was saved.'**
  String get mnInterrupted;

  /// No description provided for @mnRecordSystemAudio.
  ///
  /// In en, this message translates to:
  /// **'Record the other people on calls'**
  String get mnRecordSystemAudio;

  /// No description provided for @mnRecordSystemAudioDesc.
  ///
  /// In en, this message translates to:
  /// **'Adds what your Mac plays, such as a Zoom or Meet call, to meeting recordings. Needs the System Audio Recording permission.'**
  String get mnRecordSystemAudioDesc;

  /// No description provided for @spkTitle.
  ///
  /// In en, this message translates to:
  /// **'Speaker labels'**
  String get spkTitle;

  /// No description provided for @spkDesc.
  ///
  /// In en, this message translates to:
  /// **'Tells people apart in meetings transcribed on this Mac, with {model}. It runs on this Mac too, and only while an on-device meeting is recording.'**
  String spkDesc(String model);

  /// No description provided for @spkNeedsEdge.
  ///
  /// In en, this message translates to:
  /// **'Install the on-device model first.'**
  String get spkNeedsEdge;

  /// No description provided for @spkSize.
  ///
  /// In en, this message translates to:
  /// **'About {download} to download and {disk} on disk.'**
  String spkSize(String download, String disk);

  /// No description provided for @spkInstall.
  ///
  /// In en, this message translates to:
  /// **'Add speaker labels'**
  String get spkInstall;

  /// No description provided for @spkStageDownload.
  ///
  /// In en, this message translates to:
  /// **'Downloading the speaker model'**
  String get spkStageDownload;

  /// No description provided for @spkStagePackages.
  ///
  /// In en, this message translates to:
  /// **'Installing its components'**
  String get spkStagePackages;

  /// No description provided for @spkStageConvert.
  ///
  /// In en, this message translates to:
  /// **'Preparing the model'**
  String get spkStageConvert;

  /// No description provided for @spkStageCheck.
  ///
  /// In en, this message translates to:
  /// **'Checking it works (the first start takes about a minute)'**
  String get spkStageCheck;

  /// No description provided for @spkReady.
  ///
  /// In en, this message translates to:
  /// **'Ready. Meetings recorded on this Mac show who spoke.'**
  String get spkReady;

  /// No description provided for @spkRunning.
  ///
  /// In en, this message translates to:
  /// **'Labelling speakers in the current meeting.'**
  String get spkRunning;

  /// No description provided for @spkStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get spkStarting;

  /// No description provided for @spkFailedInstall.
  ///
  /// In en, this message translates to:
  /// **'Speaker labels couldn\'t be added.'**
  String get spkFailedInstall;

  /// No description provided for @spkFailedStart.
  ///
  /// In en, this message translates to:
  /// **'Speaker labels couldn\'t start. Meetings show You or Others until it works again.'**
  String get spkFailedStart;

  /// No description provided for @spkRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get spkRemove;

  /// No description provided for @spkRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove speaker labels?'**
  String get spkRemoveTitle;

  /// No description provided for @spkRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes the speaker model and its components from this Mac and frees {size}. Meetings on this Mac will show You or Others.'**
  String spkRemoveMessage(String size);

  /// No description provided for @mnSpeakerYouNamed.
  ///
  /// In en, this message translates to:
  /// **'{name} (You)'**
  String mnSpeakerYouNamed(String name);

  /// No description provided for @mnSpeakerCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 speaker} other{{n} speakers}}'**
  String mnSpeakerCount(int n);

  /// No description provided for @mnSearchTranscript.
  ///
  /// In en, this message translates to:
  /// **'Search the transcript'**
  String get mnSearchTranscript;

  /// No description provided for @mnRenameSpeakers.
  ///
  /// In en, this message translates to:
  /// **'Rename speakers'**
  String get mnRenameSpeakers;

  /// No description provided for @mnPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get mnPlay;

  /// No description provided for @mnLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get mnLive;

  /// No description provided for @frTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up dictation'**
  String get frTitle;

  /// No description provided for @frStepOf.
  ///
  /// In en, this message translates to:
  /// **'{step} of {total}'**
  String frStepOf(int step, int total);

  /// No description provided for @frSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip setup'**
  String get frSkip;

  /// No description provided for @frBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get frBack;

  /// No description provided for @frNextMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Check microphone'**
  String get frNextMicrophone;

  /// No description provided for @frNextPractice.
  ///
  /// In en, this message translates to:
  /// **'Test shortcut'**
  String get frNextPractice;

  /// No description provided for @frDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get frDone;

  /// No description provided for @frPermissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow what dictation needs'**
  String get frPermissionsTitle;

  /// No description provided for @frPermissionsBody.
  ///
  /// In en, this message translates to:
  /// **'Dictation needs two permissions. Nothing else is asked for now.'**
  String get frPermissionsBody;

  /// No description provided for @frProcessingCloud.
  ///
  /// In en, this message translates to:
  /// **'Processing in Audar Cloud'**
  String get frProcessingCloud;

  /// No description provided for @frProcessingCloudHint.
  ///
  /// In en, this message translates to:
  /// **'What you say is sent to Audar Cloud to be transcribed. You can choose on-device processing in Settings.'**
  String get frProcessingCloudHint;

  /// No description provided for @frProcessingLocal.
  ///
  /// In en, this message translates to:
  /// **'Processing on this Mac'**
  String get frProcessingLocal;

  /// No description provided for @frProcessingLocalHint.
  ///
  /// In en, this message translates to:
  /// **'What you say is transcribed on this Mac and does not leave it.'**
  String get frProcessingLocalHint;

  /// No description provided for @frMicNeeded.
  ///
  /// In en, this message translates to:
  /// **'So Audar can hear you while you hold the shortcut.'**
  String get frMicNeeded;

  /// No description provided for @frAccessibilityNeeded.
  ///
  /// In en, this message translates to:
  /// **'So Audar can notice the shortcut in any app and type the result where your cursor is.'**
  String get frAccessibilityNeeded;

  /// No description provided for @frAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get frAllow;

  /// No description provided for @frMicDeniedHelp.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is off. In System Settings › Privacy & Security › Microphone, turn on Audar Capture, then come back. This page checks again when you return.'**
  String get frMicDeniedHelp;

  /// No description provided for @frCheckAgain.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get frCheckAgain;

  /// No description provided for @frChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get frChecking;

  /// No description provided for @frMicTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your microphone'**
  String get frMicTitle;

  /// No description provided for @frMicBody.
  ///
  /// In en, this message translates to:
  /// **'Say something at your normal volume. Nothing is recorded or sent during this check.'**
  String get frMicBody;

  /// No description provided for @frInputLabel.
  ///
  /// In en, this message translates to:
  /// **'Input'**
  String get frInputLabel;

  /// No description provided for @frInputDefault.
  ///
  /// In en, this message translates to:
  /// **'Auto-detect (system default)'**
  String get frInputDefault;

  /// No description provided for @frLoadingInputs.
  ///
  /// In en, this message translates to:
  /// **'Looking for inputs…'**
  String get frLoadingInputs;

  /// No description provided for @frLevelLabel.
  ///
  /// In en, this message translates to:
  /// **'Input level'**
  String get frLevelLabel;

  /// No description provided for @frLevelWaiting.
  ///
  /// In en, this message translates to:
  /// **'Allow microphone access to test your input.'**
  String get frLevelWaiting;

  /// No description provided for @frLevelListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get frLevelListening;

  /// No description provided for @frLevelNoSound.
  ///
  /// In en, this message translates to:
  /// **'No sound yet. Speak up, move closer or try another input.'**
  String get frLevelNoSound;

  /// No description provided for @frLevelDetected.
  ///
  /// In en, this message translates to:
  /// **'Sound detected'**
  String get frLevelDetected;

  /// No description provided for @frLevelUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This input could not be opened. Try another input.'**
  String get frLevelUnavailable;

  /// No description provided for @frPracticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Try the shortcut'**
  String get frPracticeTitle;

  /// No description provided for @frPracticeBody.
  ///
  /// In en, this message translates to:
  /// **'Hold {key}, say a sentence, then let go. The text appears in the practice field below and is never typed into another app.'**
  String frPracticeBody(String key);

  /// No description provided for @frPracticeNoKey.
  ///
  /// In en, this message translates to:
  /// **'No dictation shortcut is set. Hold the button below to practise, or set a shortcut in Shortcuts.'**
  String get frPracticeNoKey;

  /// No description provided for @frKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'Dictation shortcut'**
  String get frKeyLabel;

  /// No description provided for @frKeyReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get frKeyReady;

  /// No description provided for @frKeyListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get frKeyListening;

  /// No description provided for @frKeyThinking.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get frKeyThinking;

  /// No description provided for @frShortcutInactive.
  ///
  /// In en, this message translates to:
  /// **'The shortcut starts working once Accessibility is allowed. Until then, hold the button below to practise.'**
  String get frShortcutInactive;

  /// No description provided for @frHoldToPractice.
  ///
  /// In en, this message translates to:
  /// **'Hold to practise'**
  String get frHoldToPractice;

  /// No description provided for @frSampleLabel.
  ///
  /// In en, this message translates to:
  /// **'Practice field'**
  String get frSampleLabel;

  /// No description provided for @frSampleHint.
  ///
  /// In en, this message translates to:
  /// **'Your practice text appears here. You can edit it.'**
  String get frSampleHint;

  /// No description provided for @frRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get frRetry;

  /// No description provided for @frDiscard.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get frDiscard;

  /// No description provided for @frChangeShortcut.
  ///
  /// In en, this message translates to:
  /// **'Change shortcut'**
  String get frChangeShortcut;

  /// No description provided for @helpSection.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get helpSection;

  /// No description provided for @frReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay setup guide'**
  String get frReplay;

  /// No description provided for @frReplayHint.
  ///
  /// In en, this message translates to:
  /// **'Go through permissions, the microphone check and shortcut practice again.'**
  String get frReplayHint;

  /// No description provided for @mnNotesCloudLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes by Audar Cloud'**
  String get mnNotesCloudLabel;

  /// No description provided for @mnNotesCloudHint.
  ///
  /// In en, this message translates to:
  /// **'AI notes are written in Audar Cloud from this meeting\'s transcript. The transcript stays on screen and can be exported whatever happens to the notes.'**
  String get mnNotesCloudHint;

  /// No description provided for @mnNotesGeneratingCloud.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud is writing notes from your transcript. You can keep reading or export the transcript meanwhile.'**
  String get mnNotesGeneratingCloud;

  /// No description provided for @mnNotesReady.
  ///
  /// In en, this message translates to:
  /// **'Notes ready'**
  String get mnNotesReady;

  /// No description provided for @mnNotesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Notes couldn\'t be generated from this transcript'**
  String get mnNotesEmptyTitle;

  /// No description provided for @mnNotesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud finished but returned no notes. Try regenerating, or pick another notes language.'**
  String get mnNotesEmptyBody;

  /// No description provided for @mnNotesFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t generate notes'**
  String get mnNotesFailedTitle;

  /// No description provided for @mnNotesFailedReason.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud said: {reason}'**
  String mnNotesFailedReason(String reason);

  /// No description provided for @mnNotesFailedOffline.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Audar Cloud. Check your connection and try again.'**
  String get mnNotesFailedOffline;

  /// No description provided for @mnNotesFailedGeneric.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud couldn\'t generate notes this time.'**
  String get mnNotesFailedGeneric;

  /// No description provided for @mnNotesTranscriptSafe.
  ///
  /// In en, this message translates to:
  /// **'Your transcript is saved and can still be exported.'**
  String get mnNotesTranscriptSafe;

  /// No description provided for @mnRegenerateEmptyKept.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud returned no notes. Your current notes are unchanged.'**
  String get mnRegenerateEmptyKept;

  /// No description provided for @mnNoteOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get mnNoteOverview;

  /// No description provided for @mnNoteKeyPoints.
  ///
  /// In en, this message translates to:
  /// **'Key points'**
  String get mnNoteKeyPoints;

  /// No description provided for @mnNoteDecisions.
  ///
  /// In en, this message translates to:
  /// **'Decisions'**
  String get mnNoteDecisions;

  /// No description provided for @mnNoteActionItems.
  ///
  /// In en, this message translates to:
  /// **'Action items'**
  String get mnNoteActionItems;

  /// No description provided for @mnNoteNextSteps.
  ///
  /// In en, this message translates to:
  /// **'Next steps'**
  String get mnNoteNextSteps;

  /// No description provided for @slTitle.
  ///
  /// In en, this message translates to:
  /// **'Spoken languages'**
  String get slTitle;

  /// No description provided for @slHint.
  ///
  /// In en, this message translates to:
  /// **'The languages you speak when dictating, in meetings and in Live Translation. Set separately from the interface language.'**
  String get slHint;

  /// No description provided for @slChange.
  ///
  /// In en, this message translates to:
  /// **'Change…'**
  String get slChange;

  /// No description provided for @slAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get slAutomatic;

  /// No description provided for @slAutomaticCloudHint.
  ///
  /// In en, this message translates to:
  /// **'Audar Cloud detects the language as you speak.'**
  String get slAutomaticCloudHint;

  /// No description provided for @slAutomaticEdgeHint.
  ///
  /// In en, this message translates to:
  /// **'The on-device model detects whether each recording is in Arabic or English.'**
  String get slAutomaticEdgeHint;

  /// No description provided for @slMixedEdgeHint.
  ///
  /// In en, this message translates to:
  /// **'With both selected, each recording is detected as Arabic or English. English words inside Arabic speech may be missed.'**
  String get slMixedEdgeHint;

  /// No description provided for @slEngine.
  ///
  /// In en, this message translates to:
  /// **'Showing what {engine} supports. The speech engine is chosen in Settings › Speech engine.'**
  String slEngine(String engine);

  /// No description provided for @slSearch.
  ///
  /// In en, this message translates to:
  /// **'Search languages'**
  String get slSearch;

  /// No description provided for @slNoResults.
  ///
  /// In en, this message translates to:
  /// **'No languages match “{query}”.'**
  String slNoResults(String query);

  /// No description provided for @slNoResultsHint.
  ///
  /// In en, this message translates to:
  /// **'{engine} supports only the languages listed here.'**
  String slNoResultsHint(String engine);

  /// No description provided for @slSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get slSelected;

  /// No description provided for @slMain.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get slMain;

  /// No description provided for @slAlso.
  ///
  /// In en, this message translates to:
  /// **'Also spoken'**
  String get slAlso;

  /// No description provided for @slAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get slAdd;

  /// No description provided for @slChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get slChoose;

  /// No description provided for @slRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {language}'**
  String slRemove(String language);

  /// No description provided for @slOneAtATime.
  ///
  /// In en, this message translates to:
  /// **'{engine} takes one language at a time. To switch between languages, choose Automatic.'**
  String slOneAtATime(String engine);

  /// No description provided for @slNotCombinable.
  ///
  /// In en, this message translates to:
  /// **'Can\'t be combined on {engine}'**
  String slNotCombinable(String engine);

  /// No description provided for @slVariant.
  ///
  /// In en, this message translates to:
  /// **'Regional variant'**
  String get slVariant;

  /// No description provided for @slKept.
  ///
  /// In en, this message translates to:
  /// **'Kept from an earlier version'**
  String get slKept;

  /// No description provided for @slUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available with {engine}'**
  String slUnavailable(String engine);

  /// No description provided for @slIssueTitle.
  ///
  /// In en, this message translates to:
  /// **'Spoken languages don\'t match {engine}'**
  String slIssueTitle(String engine);

  /// No description provided for @slIssueUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{engine} can\'t use {languages}. Speech is detected automatically until you choose again; the speech engine stays as it is.'**
  String slIssueUnsupported(String engine, String languages);

  /// No description provided for @slIssueTooMany.
  ///
  /// In en, this message translates to:
  /// **'{engine} takes one spoken language at a time. Speech is detected automatically until you choose again; the speech engine stays as it is.'**
  String slIssueTooMany(String engine);

  /// No description provided for @slIssueCombination.
  ///
  /// In en, this message translates to:
  /// **'{engine} can\'t use {languages} together. Speech is detected automatically until you choose again; the speech engine stays as it is.'**
  String slIssueCombination(String engine, String languages);

  /// No description provided for @slUseAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Use automatic'**
  String get slUseAutomatic;

  /// No description provided for @slChooseLanguages.
  ///
  /// In en, this message translates to:
  /// **'Choose languages'**
  String get slChooseLanguages;

  /// No description provided for @slKeepSupported.
  ///
  /// In en, this message translates to:
  /// **'Remove unsupported'**
  String get slKeepSupported;

  /// No description provided for @slLangAr.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get slLangAr;

  /// No description provided for @slLangEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get slLangEn;

  /// No description provided for @slLangZh.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get slLangZh;

  /// No description provided for @slLangJa.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get slLangJa;

  /// No description provided for @slLangKo.
  ///
  /// In en, this message translates to:
  /// **'Korean'**
  String get slLangKo;

  /// No description provided for @slLangEs.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get slLangEs;

  /// No description provided for @slLangFr.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get slLangFr;

  /// No description provided for @slLangDe.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get slLangDe;

  /// No description provided for @slLangPt.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get slLangPt;

  /// No description provided for @slLangRu.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get slLangRu;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
