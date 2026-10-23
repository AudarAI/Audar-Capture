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
  /// **'Speakly'**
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

  /// No description provided for @navLanguages.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get navLanguages;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @askGensparkOpened.
  ///
  /// In en, this message translates to:
  /// **'Ask Genspark (double press)'**
  String get askGensparkOpened;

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
  /// **'Hold {key} (or the button below) to dictate; release to insert.'**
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
  /// **'History'**
  String get history;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing dictated yet.'**
  String get historyEmpty;

  /// No description provided for @nativeHotkeyPrefix.
  ///
  /// In en, this message translates to:
  /// **'Native hotkey prefix: {id}'**
  String nativeHotkeyPrefix(String id);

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

  /// No description provided for @languagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get languagesTitle;

  /// No description provided for @outputSpelling.
  ///
  /// In en, this message translates to:
  /// **'Output spelling'**
  String get outputSpelling;

  /// No description provided for @followSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get followSystem;

  /// No description provided for @chooseManually.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get chooseManually;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// No description provided for @variantFromLocale.
  ///
  /// In en, this message translates to:
  /// **'System locale {locale} → {variant}'**
  String variantFromLocale(String locale, String variant);

  /// No description provided for @spokenLanguagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Languages I speak ({count})'**
  String spokenLanguagesTitle(int count);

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

  /// No description provided for @dictationMode.
  ///
  /// In en, this message translates to:
  /// **'Dictation mode'**
  String get dictationMode;

  /// No description provided for @modePolish.
  ///
  /// In en, this message translates to:
  /// **'AI polish'**
  String get modePolish;

  /// No description provided for @modePolishDesc.
  ///
  /// In en, this message translates to:
  /// **'Cleans up filler words and formatting (formatLevel 1)'**
  String get modePolishDesc;

  /// No description provided for @modeFaithful.
  ///
  /// In en, this message translates to:
  /// **'Faithful'**
  String get modeFaithful;

  /// No description provided for @modeFaithfulDesc.
  ///
  /// In en, this message translates to:
  /// **'Inserts what you said (formatLevel 0)'**
  String get modeFaithfulDesc;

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
  /// **'Double-press opens Ask Genspark'**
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

  /// No description provided for @audarLanguage.
  ///
  /// In en, this message translates to:
  /// **'Recognition language, e.g. zh (empty = auto-detect)'**
  String get audarLanguage;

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
  /// **'Launched by {app} (for example by flutter run): macOS checks {app}\'s permissions instead of Speakly\'s. Grant them to {app}, or open the built Speakly.app from Finder and connect with flutter attach.'**
  String permDiagResponsible(String app);

  /// No description provided for @permDiagAdHoc.
  ///
  /// In en, this message translates to:
  /// **'Ad-hoc signed: every rebuild changes the signature, so earlier grants stop working. Remove Speakly from the list (−) and add it again, or sign with your development team.'**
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
  /// **'Quit Speakly'**
  String get trayQuit;

  /// No description provided for @trayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Speakly - AI Voice Assistant'**
  String get trayTooltip;

  /// No description provided for @homeHotkeyInactive.
  ///
  /// In en, this message translates to:
  /// **'The global shortcut is not active yet: grant Speakly Accessibility access in System Settings › Privacy & Security.'**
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

  /// No description provided for @homeHeroLead.
  ///
  /// In en, this message translates to:
  /// **'Skip the keyboard, just'**
  String get homeHeroLead;

  /// No description provided for @homeTryIt.
  ///
  /// In en, this message translates to:
  /// **'Try it here'**
  String get homeTryIt;

  /// No description provided for @homeTryItHint.
  ///
  /// In en, this message translates to:
  /// **'Hold the button, speak, then let go. The text is inserted where your cursor is.'**
  String get homeTryItHint;

  /// No description provided for @statTimeSaved.
  ///
  /// In en, this message translates to:
  /// **'Time saved'**
  String get statTimeSaved;

  /// No description provided for @statWordCount.
  ///
  /// In en, this message translates to:
  /// **'Word count'**
  String get statWordCount;

  /// No description provided for @statSessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get statSessions;

  /// No description provided for @statUnitMin.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get statUnitMin;

  /// No description provided for @statUnitWords.
  ///
  /// In en, this message translates to:
  /// **'words'**
  String get statUnitWords;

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

  /// No description provided for @shortcutsGroupTranslation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get shortcutsGroupTranslation;

  /// No description provided for @languagesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Which languages you speak, and how the output is spelled.'**
  String get languagesSubtitle;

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
