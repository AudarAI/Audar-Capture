// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Audar Capture';

  @override
  String get navHome => 'Home';

  @override
  String get navShortcuts => 'Shortcuts';

  @override
  String get navSettings => 'Settings';

  @override
  String get askAudarOpened => 'Ask Audar (double press)';

  @override
  String get floatBarReady => 'Ready';

  @override
  String get floatBarOpening => 'Opening…';

  @override
  String get floatBarListening => 'Listening';

  @override
  String get floatBarThinking => 'Thinking…';

  @override
  String floatBarViaCloud(String status) {
    return '$status · Audar Cloud';
  }

  @override
  String get floatBarInserted => 'Inserted';

  @override
  String get floatBarCopied => 'Copied – paste where you need it';

  @override
  String get floatBarCancelled => 'Cancelled';

  @override
  String get floatBarHoldHint => 'Hold while you speak';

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
    return 'Hold $key in any app to dictate.';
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
  String get history => 'Recent captures';

  @override
  String get historyEmpty => 'Nothing captured yet.';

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
  String get followSystem => 'Follow system';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get interfaceLanguage => 'Interface language';

  @override
  String get showLiveTranscript => 'Show live transcript while dictating';

  @override
  String get dictationEnabled => 'Dictation enabled';

  @override
  String get agentModeSetting => 'Double-press opens Ask Audar';

  @override
  String get audarSection => 'Audar speech service';

  @override
  String get audarApiBase => 'Audar API (https://…)';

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
  String get loginTitle => 'Audar Capture';

  @override
  String get loginSubtitle => 'Voice Beyond Words.';

  @override
  String get loginBrowserDesc =>
      'Express yourself, capture ideas and get things done with your voice.';

  @override
  String get loginWithBrowser => 'Continue with AudarAI';

  @override
  String get loginSigningIn => 'Waiting for your browser…';

  @override
  String get loginReopen => 'Reopen sign-in page';

  @override
  String get loginFooter => 'By AudarAI';

  @override
  String get loginServer => 'Server';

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
    return 'Launched by $app (for example by flutter run): macOS checks $app\'s permissions instead of Audar Capture\'s. Grant them to $app, or open the built Audar Capture.app from Finder and connect with flutter attach.';
  }

  @override
  String get permDiagAdHoc =>
      'Ad-hoc signed: every rebuild changes the signature, so earlier grants stop working. Remove Audar Capture from the list (−) and add it again, or sign with your development team.';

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
  String get trayQuit => 'Quit Audar Capture';

  @override
  String get trayTooltip => 'Audar Capture';

  @override
  String get homeHotkeyInactive =>
      'The global shortcut is not active yet: grant Audar Capture Accessibility access in System Settings › Privacy & Security.';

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
  String get homeHeadline => 'Do more with your voice.';

  @override
  String get homeSubtitle =>
      'Write, translate and capture ideas as naturally as you speak.';

  @override
  String homeDictateWithKey(String key) {
    return 'Hold $key to dictate';
  }

  @override
  String get homeNoShortcut => 'No dictation shortcut is set.';

  @override
  String get homeSetShortcut => 'Set shortcut';

  @override
  String get homeShortcutInactiveTitle => 'Shortcut inactive';

  @override
  String get homeNewMeeting => 'New meeting';

  @override
  String get homeImportFile => 'Import file';

  @override
  String get homeInputDefault => 'System default microphone';

  @override
  String get homeEngineCloud => 'Dictation via Audar Cloud';

  @override
  String get homeEngineLocal => 'Dictation on this Mac';

  @override
  String get homeEngineFallback =>
      'Dictation via Audar Cloud (model not ready)';

  @override
  String get homeRecentDictations => 'Recent dictations';

  @override
  String get homeEmptyTitle => 'No dictations yet';

  @override
  String get homeEmptyHint =>
      'Try a short practice dictation to see how it works.';

  @override
  String get homePractice => 'Practice dictation';

  @override
  String get homeFailureTitle => 'Dictation failed';

  @override
  String get homeRetry => 'Try again';

  @override
  String get homeCopyLast => 'Copy last text';

  @override
  String get homeDismiss => 'Dismiss';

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
  String get logsSubtitle => 'Recent diagnostic records, newest first.';

  @override
  String get recordHint => 'Press the keys together, then release';

  @override
  String get navMeetingNotes => 'Meeting Notes';

  @override
  String get mnSubtitle => 'Record, transcribe and summarize your audio';

  @override
  String get mnNewNote => 'New Note';

  @override
  String get mnNewNoteDesc => 'Record your meeting';

  @override
  String get mnImport => 'Import File';

  @override
  String get mnImportDesc => 'Audio or video files';

  @override
  String get mnImportCloudTitle => 'Upload this file to Audar Cloud?';

  @override
  String mnImportCloudMessage(String name) {
    return '“$name” will be uploaded to be transcribed. Imported files always use Audar Cloud, even when On this Mac is selected.';
  }

  @override
  String get mnImportCloudConfirm => 'Upload';

  @override
  String get mnNotes => 'Notes';

  @override
  String get mnSearchPlaceholder => 'Search Notes...';

  @override
  String get mnNoMatchingNotes => 'No notes match your search';

  @override
  String get mnNoNotesYet => 'No notes yet';

  @override
  String get mnUploadFailed => 'Upload failed';

  @override
  String get mnEmptyRecording => 'Empty recording';

  @override
  String mnApproxDuration(int minutes) {
    return '≈ $minutes min';
  }

  @override
  String get mnUnfinished => 'Unfinished recording';

  @override
  String get mnRetry => 'Retry';

  @override
  String get mnCloudFetchFailed =>
      'Couldn\'t reach the server. Showing local items only — we\'ll keep trying.';

  @override
  String mnCloudFetchRefused(String reason) {
    return 'Couldn\'t load your notes: $reason';
  }

  @override
  String get mnRecordingStatus => 'Recording...';

  @override
  String get mnUploadingStatus => 'Uploading...';

  @override
  String get mnGeneratingNotes => 'Generating notes...';

  @override
  String get mnProcessingFailed => 'Processing failed';

  @override
  String get mnDelete => 'Delete';

  @override
  String get mnDeleteConfirmTitle => 'Delete Confirmation';

  @override
  String get mnDeleteConfirmMessage =>
      'Are you sure you want to delete this note? This action cannot be undone.';

  @override
  String get mnDiscardRecordingMessage =>
      'Delete this recording from this device? This action cannot be undone.';

  @override
  String get mnRetryError =>
      'Upload failed again. Your recording is still saved — tap Retry to try again.';

  @override
  String get mnSignInRequired =>
      'Sign in to Audar to record and summarize meetings.';

  @override
  String mnToday(String time) {
    return 'Today $time';
  }

  @override
  String mnYesterday(String time) {
    return 'Yesterday $time';
  }

  @override
  String get mnLoadMore => 'Load more';

  @override
  String get mnFinishing => 'Processing your recording...';

  @override
  String get mnFinishingSubtitle =>
      'This usually takes 3–5 minutes.\nCheck back in Meeting Notes anytime.';

  @override
  String get mnTranscribing => 'Transcribing…';

  @override
  String get mnListening => 'Listening…';

  @override
  String get mnNotesPlaceholder => 'Feel free to write notes here';

  @override
  String get mnPause => 'Pause';

  @override
  String get mnResume => 'Resume';

  @override
  String get mnEnd => 'End';

  @override
  String get mnTranscript => 'Transcript';

  @override
  String get mnTranscriptEmpty => 'Transcript will appear here...';

  @override
  String get mnBackToLive => 'Back to live';

  @override
  String get mnLiveNetwork =>
      'Network interrupted. Audio is still being recorded on this device — your meeting notes will not be lost. Live transcription will resume automatically when the network recovers.';

  @override
  String get mnLiveCredits =>
      'Insufficient credits — transcription has stopped. Meeting audio is saved locally and will upload when you end the session.';

  @override
  String get mnLiveAuth =>
      'Authentication failed — transcription has stopped. Meeting audio is saved locally and will upload when you end the session.';

  @override
  String get mnLiveGeneric =>
      'Transcription was interrupted by an error. We will keep trying in the background. Meeting audio is saved locally and will not be lost.';

  @override
  String get mnHardStopTitle => 'Recording will stop automatically';

  @override
  String get mnHardStopSubtitle =>
      'Idle for too long — your notes will be saved.';

  @override
  String get mnStopNow => 'Stop now';

  @override
  String get mnKeepRecording => 'Keep recording';

  @override
  String mnAutoStopIn(int seconds) {
    return 'Stopping in ${seconds}s';
  }

  @override
  String get mnFailMicrophone =>
      'Audio capture failed. Check your microphone and audio settings.';

  @override
  String get mnFailNoAudio => 'Nothing was recorded.';

  @override
  String get mnFailTooLarge => 'The recording is too large to upload.';

  @override
  String get mnFailUpload =>
      'Upload failed. Your recording is still saved — tap Retry to try again.';

  @override
  String get mnFailNetwork =>
      'Couldn\'t reach the server. Your recording is still saved — tap Retry to try again.';

  @override
  String get mnFailAuth =>
      'Authentication failed. Sign in to Audar again, then retry — your recording is still saved.';

  @override
  String get mnFailQuota =>
      'Insufficient credits. Your recording is still saved and can be uploaded later.';

  @override
  String get mnBackToList => 'Back to list';

  @override
  String mnImportUploading(int percent) {
    return 'Uploading... $percent%';
  }

  @override
  String get mnImportCreating => 'Creating note...';

  @override
  String get mnImportTooLarge => 'Maximum file size: 1 GB';

  @override
  String get mnDismiss => 'Dismiss';

  @override
  String get mnNotesTab => 'Notes';

  @override
  String get mnTranscriptTab => 'Transcript';

  @override
  String get mnSaving => 'Saving...';

  @override
  String get mnSaved => 'Saved';

  @override
  String get mnSaveFailed => 'Couldn\'t save';

  @override
  String get mnUntitled => 'Untitled';

  @override
  String get mnFailedToLoad => 'Failed to load note';

  @override
  String get mnSummaryPlaceholder => 'No summary yet...';

  @override
  String get mnSummarizing => 'Summarizing...';

  @override
  String get mnSummarizingSubtitle =>
      'This usually takes about 30 seconds.\nYour notes will appear here shortly.';

  @override
  String get mnTranscriptGenerating => 'Transcript is being generated...';

  @override
  String get mnNoTranscript => 'No transcript available';

  @override
  String get mnTranscriptOnlyHint =>
      'Your transcript is saved. Generate notes to distill key points, action items and decisions.';

  @override
  String get mnGenerateNotes => 'Generate AI notes';

  @override
  String get mnNotesWillBeIn => 'Notes will be in';

  @override
  String get mnGenerating => 'Generating…';

  @override
  String get mnApproxSeconds => '~30 seconds';

  @override
  String get mnRegenerateNotes => 'Regenerate notes';

  @override
  String get mnRegenerateFailed =>
      'Failed to regenerate. The original note is unchanged.';

  @override
  String get mnEditNotes => 'Edit';

  @override
  String get mnDoneEditing => 'Done';

  @override
  String get mnMyNotes => 'My notes';

  @override
  String mnSpeaker(int n) {
    return 'Speaker $n';
  }

  @override
  String get mnMore => 'More';

  @override
  String get mnSpeakerEditTitle => 'Edit Speaker Name';

  @override
  String get mnSpeakerUpdated => 'Speaker name updated successfully';

  @override
  String get mnSpeakerUpdateFailed => 'Failed to update speaker name';

  @override
  String get mnSpeakerNameRequired => 'Speaker name is required';

  @override
  String get mnEditSpeaker => 'Edit speaker name';

  @override
  String get mnExport => 'Export';

  @override
  String get mnExportNotesRowSubtitle => 'Export the notes as TXT or Markdown';

  @override
  String get mnExportTranscriptRowSubtitle =>
      'Export the transcript as TXT or SRT';

  @override
  String get mnExportNotesDescription => 'Choose a format for the notes.';

  @override
  String get mnExportTranscriptDescription =>
      'Choose a format for the transcript.';

  @override
  String get mnTxtFormatDesc => 'Plain text (.txt)';

  @override
  String get mnMarkdownFormatDesc => 'Markdown (.md)';

  @override
  String get mnSrtFormatDesc => 'Subtitle file with timecodes (.srt)';

  @override
  String get mnInclude => 'Include';

  @override
  String get mnTimestamps => 'Timestamps';

  @override
  String get mnSrtHint => 'SRT always includes timecodes';

  @override
  String get mnExportNoTranscript =>
      'There\'s no transcript to export for this recording.';

  @override
  String get mnExportDialogTitle => 'Save meeting notes as';

  @override
  String get mnExportNotesSuccess => 'Meeting notes exported';

  @override
  String get mnExportSuccess => 'Export successful';

  @override
  String get mnExportEmpty => 'Nothing to export — the notes are empty.';

  @override
  String get mnExportServerError => 'Export failed. Please try again.';

  @override
  String get mnExportSaveError => 'Could not save the file.';

  @override
  String get mnShowInFolder => 'Show';

  @override
  String get mnSettingsNotesLanguage => 'Notes language';

  @override
  String get mnSettingsNotesLanguageHint =>
      'Language the AI meeting notes are written in.';

  @override
  String get mnNotesLanguageAuto => 'Same as the meeting';

  @override
  String get mnSettingsAutoEnd => 'Meeting auto-end detection';

  @override
  String get mnSettingsAutoEndHint =>
      'Remind you to stop recording when the meeting appears to have ended.';

  @override
  String get mnDetectTitle => 'Meeting Detected';

  @override
  String get mnDetectStart => 'Start Recording';

  @override
  String get mnDetectOpen => '& open Audar Capture';

  @override
  String get mnSnoozeTitle => 'Mute meeting-end reminders for';

  @override
  String mnSnoozeMinutes(int minutes) {
    return '$minutes minutes';
  }

  @override
  String get mnSnoozeHour => '1 hour';

  @override
  String get mnSnoozeDay => '1 day';

  @override
  String get navLiveTranslation => 'Live Translation';

  @override
  String get ltSubtitle =>
      'Real-time speech, transcribed and translated as you talk.';

  @override
  String get ltModeHeading => 'MODE';

  @override
  String get ltTranscriptTitle => 'Transcript';

  @override
  String get ltTranscriptDesc =>
      'Read inside Audar Capture. Best for in-person meetings.';

  @override
  String get ltSubtitleTitle => 'Subtitle';

  @override
  String get ltSubtitleDesc => 'Floats above any app, best for Zoom or videos.';

  @override
  String get ltSubtitleUnsupported =>
      'Floating subtitles are only available on macOS.';

  @override
  String get ltSessionHeading => 'SESSION';

  @override
  String get ltSourceLabel => 'Source';

  @override
  String get ltTranslateTo => 'Translate to';

  @override
  String get ltStartSession => 'Start session';

  @override
  String get ltHistory => 'History';

  @override
  String get ltHistoryEmpty => 'No live translation sessions yet';

  @override
  String get ltMicrophone => 'Microphone';

  @override
  String get ltLanguageOff => 'Off';

  @override
  String get ltAuto => 'Auto';

  @override
  String get ltLive => 'Live';

  @override
  String get ltEmptyHint =>
      'Start speaking — the translation will appear here…';

  @override
  String get ltRecognizingHint => 'Recognizing…';

  @override
  String get ltBackToLive => 'Back to live';

  @override
  String get ltTranslating => 'Translating…';

  @override
  String get ltListening => 'Listening…';

  @override
  String get ltReconnecting => 'Connection lost — reconnecting…';

  @override
  String get ltUnavailableAuth =>
      'Authentication failed — translation has stopped. Sign in to Audar again.';

  @override
  String get ltUnavailableQuota =>
      'Insufficient credits — translation has stopped.';

  @override
  String get ltFloatingWindow => 'Collapse into subtitles';

  @override
  String get ltSettings => 'Settings';

  @override
  String get ltShowOriginal => 'Show Original';

  @override
  String get ltShowOriginalText => 'Show original text';

  @override
  String get ltShowTranslation => 'Show Translation';

  @override
  String get ltShowTranslationText => 'Show AI translated content';

  @override
  String get ltFontSize => 'Font size';

  @override
  String get ltFontXsmall => 'Extra small';

  @override
  String get ltFontSmall => 'Small';

  @override
  String get ltFontStandard => 'Standard';

  @override
  String get ltFontLarge => 'Large';

  @override
  String get ltFontXlarge => 'Extra large';

  @override
  String get ltEndTitle => 'End this session?';

  @override
  String get ltEndSavedHint => 'Your transcript will be saved to History.';

  @override
  String get ltGenerateNotes => 'Generate AI notes';

  @override
  String get ltNotesLanguage => 'Notes language';

  @override
  String get ltNotesLanguageTarget => 'Notes language (target)';

  @override
  String get ltEndSession => 'End Session';

  @override
  String get ltEmptyEndMessage =>
      'No speech was captured. Nothing will be saved and no summary will be generated.';

  @override
  String get ltEmptySessionToast => 'No speech captured — nothing was saved.';

  @override
  String get ltHardStopTitle => 'Live Translation will stop automatically';

  @override
  String get ltHardStopSubtitle =>
      'No speech for a while — your transcript will be saved.';

  @override
  String get ltKeepTranslating => 'Keep translating';

  @override
  String get ltOpenApp => 'Open the app';

  @override
  String get ltNotesUploading => 'Uploading the recording for AI notes…';

  @override
  String get ltNotesInMeetingNotes =>
      'Uploads this session\'s recording to Audar Cloud. The notes appear in Meeting Notes.';

  @override
  String get ltOpenNotes => 'Open notes';

  @override
  String get ltDeleteConfirm =>
      'Delete this session from History? This action cannot be undone.';

  @override
  String get ltDeleteKeepsMeeting =>
      'The recording and AI notes in Meeting Notes are kept until you delete them there.';

  @override
  String get ltCopied => 'Copied';

  @override
  String get ltBlockedByMeeting =>
      'A meeting is being recorded. End it before starting Live Translation.';

  @override
  String get mnBlockedByLiveTranslation =>
      'Live Translation is running. End it before recording a meeting.';

  @override
  String get ltSignInRequired => 'Sign in to Audar to use Live Translation.';

  @override
  String get navClipboard => 'Clipboard';

  @override
  String get cbSubtitle => 'Everything you copy, in one place.';

  @override
  String get cbOffTitle => 'Clipboard manager is off';

  @override
  String get cbOffHint =>
      'Keep a searchable history of everything you copy — text, rich content, images and files — and paste it back anywhere.';

  @override
  String get cbTurnOn => 'Turn on';

  @override
  String get cbSearchPlaceholder => 'Search clipboard history…';

  @override
  String get cbFilterAll => 'All';

  @override
  String get cbFilterText => 'Text';

  @override
  String get cbFilterRich => 'Rich';

  @override
  String get cbFilterImage => 'Image';

  @override
  String get cbFilterFile => 'File';

  @override
  String get cbFilterPinned => 'Pinned';

  @override
  String get cbGroupPinned => 'Pinned';

  @override
  String get cbGroupToday => 'Today';

  @override
  String get cbGroupYesterday => 'Yesterday';

  @override
  String get cbGroupEarlier => 'Earlier';

  @override
  String get cbEmptyTitle => 'Your clipboard is empty';

  @override
  String get cbEmptyHint =>
      'Anything you copy — text, images or files — shows up here automatically.';

  @override
  String get cbEmptySearch => 'No matching clips';

  @override
  String get cbCopySample => 'Try copying this text';

  @override
  String get cbSampleText =>
      'Hello from Audar Capture — your clipboard history starts here.';

  @override
  String get cbSelectHint => 'Select a clip to see it here';

  @override
  String get cbViewList => 'List view';

  @override
  String get cbViewGrid => 'Grid view';

  @override
  String get cbCopy => 'Copy';

  @override
  String get cbCopyPlain => 'Copy as plain text';

  @override
  String get cbPaste => 'Paste';

  @override
  String get cbPastePlain => 'Paste as Plain Text';

  @override
  String get cbPin => 'Pin';

  @override
  String get cbUnpin => 'Unpin';

  @override
  String get cbDelete => 'Delete';

  @override
  String get cbCopied => 'Copied';

  @override
  String get cbCopyFailed => 'Copy failed';

  @override
  String get cbPasteFailed => 'Paste failed';

  @override
  String get cbPinFailed => 'Pin failed';

  @override
  String cbFooterCount(int count) {
    return '$count items';
  }

  @override
  String cbFooterPinned(int count) {
    return '$count pinned';
  }

  @override
  String get cbClearHistory => 'Clear history';

  @override
  String get cbClearConfirmTitle => 'Clear clipboard history?';

  @override
  String get cbClearConfirmMessage =>
      'This removes all unpinned clips. Pinned clips are kept. This cannot be undone.';

  @override
  String get cbClearAll => 'Clear All';

  @override
  String get cbConfirmClear => 'Click again to confirm';

  @override
  String get cbJustNow => 'just now';

  @override
  String cbMinutesAgo(int count) {
    return '${count}m ago';
  }

  @override
  String cbHoursAgo(int count) {
    return '${count}h ago';
  }

  @override
  String cbDaysAgo(int count) {
    return '${count}d ago';
  }

  @override
  String cbMonthsAgo(int count) {
    return '${count}mo ago';
  }

  @override
  String get cbNoClips => 'No clips yet';

  @override
  String cbOpenHint(String hotkey) {
    return 'Copy something, then press $hotkey to open this panel';
  }

  @override
  String cbClipCount(int count) {
    return '$count clips';
  }

  @override
  String cbPinnedCount(int count) {
    return '· $count pinned';
  }

  @override
  String get cbOpenApp => 'Open Audar Capture Clipboard';

  @override
  String get cbOpenPanel => 'Open panel';

  @override
  String get cbPanelShortcut => 'Open clipboard panel';

  @override
  String get cbPanelShortcutHint =>
      'Bring up your clipboard history anywhere, then press Return or 1–9 to paste.';

  @override
  String get cbPanelShortcutOff => 'Not set';

  @override
  String get cbCaptureSelectScroll =>
      'Drag to select the area to scroll-capture · Esc to cancel';

  @override
  String get cbCaptureScrollHint => 'Scroll the area, then click Done';

  @override
  String get cbCaptureSelectRecording =>
      'Drag to select an area to record, or click to record the whole screen · Esc to cancel';

  @override
  String get cbCaptureDone => 'Done';

  @override
  String get cbCaptureCancel => 'Cancel';

  @override
  String get cbCaptureStop => 'Stop';

  @override
  String get cbOpenFile => 'Open';

  @override
  String get cbRevealFile => 'Show in Finder';

  @override
  String get cbOpenFailed =>
      'Couldn\'t open the file. It may have been moved or deleted.';

  @override
  String get cbSettings => 'Settings';

  @override
  String get cbEnabled => 'Clipboard Manager';

  @override
  String get cbMaxClips => 'Maximum History Size';

  @override
  String get cbMaxClipsHint =>
      'Number of clips to keep (10–10,000). Oldest unpinned clips are removed first.';

  @override
  String get cbMaxClipsConfirmTitle => 'Reduce history size?';

  @override
  String cbMaxClipsConfirmMessage(int count) {
    return 'Lowering the limit to $count will immediately delete the oldest unpinned clips beyond the new limit. This cannot be undone.';
  }

  @override
  String get cbIgnoredApps => 'Ignored Applications';

  @override
  String get cbIgnoredAppsHint =>
      'Copies from these apps are never recorded (comma-separated, case-insensitive match)';

  @override
  String get cbShowOnCopy => 'Show Panel on Copy';

  @override
  String get cbShowOnCopyHint =>
      'Briefly open the panel whenever something new is copied';

  @override
  String get cbClearAllData => 'Clear All Data';

  @override
  String get cbClearAllDataConfirmTitle => 'Clear all clipboard data?';

  @override
  String get cbClearAllDataConfirmMessage =>
      'This deletes the entire clipboard history, including pinned clips. This cannot be undone.';

  @override
  String get cbClearAllDataDone => 'All clipboard data cleared';

  @override
  String get cbTextOnly => 'On this system only text copies are recorded.';

  @override
  String get cbKbdSelect => 'Select';

  @override
  String get cbKbdCopy => 'Copy';

  @override
  String get cbKbdDelete => 'Delete';

  @override
  String get cbKbdSearch => 'Search';

  @override
  String cbFiles(int count) {
    return '$count files';
  }

  @override
  String get cbReduce => 'Reduce';

  @override
  String get cbDone => 'Done';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'Match system';

  @override
  String appearanceTooltip(String mode) {
    return 'Appearance: $mode';
  }

  @override
  String get sidebarHide => 'Hide sidebar';

  @override
  String get sidebarShow => 'Show sidebar';

  @override
  String get accountMenu => 'Account';

  @override
  String get setupTitle => 'Finish setup';

  @override
  String get seTitle => 'Speech engine';

  @override
  String get seSubtitle =>
      'Choose where your dictation and meetings are turned into text.';

  @override
  String get seCloud => 'Audar Cloud';

  @override
  String get seCloudHint =>
      'Works on any Mac with nothing to install. Your audio is sent to Audar to be transcribed.';

  @override
  String get seLocal => 'On this Mac';

  @override
  String get seLocalHint =>
      'Audar-ASR-V2-Edge runs on your Mac. Unless you turn on the Audar Cloud fallback, your audio stays on it, and dictation and meeting transcripts work offline once you\'re signed in.';

  @override
  String get sePrivate => 'Private';

  @override
  String get seLocalUnsupported =>
      'Needs a Mac with Apple silicon and macOS 14 or later.';

  @override
  String get seLocalScope =>
      'Used for dictation and meetings recorded in Audar. Imported files, AI notes and Live Translation keep using Audar Cloud.';

  @override
  String edgeModelMeta(String size) {
    return 'Arabic and English · $size · by AudarAI';
  }

  @override
  String get edgeStatusNotInstalled => 'Not installed';

  @override
  String get edgeStatusDownloading => 'Downloading';

  @override
  String get edgeStatusPaused => 'Paused';

  @override
  String get edgeStatusSettingUp => 'Setting up';

  @override
  String get edgeStatusStopped => 'Not loaded';

  @override
  String get edgeStatusStarting => 'Loading';

  @override
  String get edgeStatusReady => 'Ready';

  @override
  String get edgeStatusFailed => 'Needs attention';

  @override
  String get edgeStatusUnsupported => 'Not available';

  @override
  String get edgeCheckChip => 'Apple silicon';

  @override
  String edgeCheckMemory(String size) {
    return '$size memory';
  }

  @override
  String edgeCheckDisk(String size) {
    return '$size free';
  }

  @override
  String edgeNeeds(String size) {
    return 'Needs about $size of disk space and 2 GB of memory while loaded.';
  }

  @override
  String get edgeLowMemory =>
      'This Mac has less than 8 GB of memory, so other apps may slow down while the model is loaded.';

  @override
  String get edgeDownload => 'Download model';

  @override
  String get edgeDetails => 'Model details';

  @override
  String edgeStep(int n) {
    return 'Step $n of 3';
  }

  @override
  String get edgeStepDownload => 'Downloading the model';

  @override
  String get edgeStepSetup => 'Setting up the speech runtime';

  @override
  String get edgeStepLoad => 'Loading the model';

  @override
  String edgeProgress(String done, String total) {
    return '$done of $total';
  }

  @override
  String edgeSpeed(String speed) {
    return '$speed/s';
  }

  @override
  String edgeEtaMinutes(int n) {
    return 'about $n min left';
  }

  @override
  String get edgeEtaSeconds => 'less than a minute left';

  @override
  String get edgeStarting => 'Getting the download ready…';

  @override
  String get edgeSetupTool => 'Getting the installer';

  @override
  String get edgeSetupPython => 'Installing Python for the model';

  @override
  String get edgeSetupPackages => 'Installing PyTorch, MLX and other packages';

  @override
  String edgeSetupPackage(String name) {
    return 'Downloading $name';
  }

  @override
  String get edgeSetupCheck => 'Checking the installation';

  @override
  String get edgeSetupFinish => 'Finishing up';

  @override
  String get edgeLoadingHint => 'The first load takes up to a minute.';

  @override
  String get edgePause => 'Pause';

  @override
  String get edgeResume => 'Resume';

  @override
  String get edgeCancel => 'Cancel';

  @override
  String get edgePausedHint => 'Paused. Resume to continue where it stopped.';

  @override
  String get edgeReadyActive =>
      'Ready. Dictation and meetings are transcribed on this Mac.';

  @override
  String get edgeReadyInactive =>
      'Installed. Choose On this Mac above to use it for dictation and meetings.';

  @override
  String get edgeStoppedHint =>
      'Installed but not loaded. It loads when On this Mac is chosen.';

  @override
  String get edgeLoad => 'Load';

  @override
  String get edgeUnload => 'Unload';

  @override
  String get edgeModeAr => 'Arabic';

  @override
  String get edgeModeGulf => 'Gulf Arabic (conversational)';

  @override
  String get edgeQuality => 'Accuracy';

  @override
  String get edgeQualityHint =>
      'Faster gives text sooner and may make more mistakes.';

  @override
  String get edgeQualityBest => 'Best';

  @override
  String get edgeQualityFast => 'Faster';

  @override
  String get edgeFallback => 'Use Audar Cloud when the model isn\'t available';

  @override
  String get edgeFallbackHint =>
      'Applies to dictation and new meetings. When off, they wait for the model or show an error instead of sending audio to Audar Cloud.';

  @override
  String get edgeTry => 'Try it on a file';

  @override
  String get edgeTryHint =>
      'Transcribe a WAV or FLAC recording of up to five minutes.';

  @override
  String get edgeTryButton => 'Choose file…';

  @override
  String get edgeTryWorking => 'Transcribing…';

  @override
  String get edgeTryEmpty => 'No speech was recognised in that file.';

  @override
  String get edgeTryFailed =>
      'That file couldn\'t be transcribed. Use a WAV or FLAC recording of up to five minutes.';

  @override
  String get edgeTryFileTypes => 'Audio';

  @override
  String edgeVersion(String v) {
    return 'Version $v';
  }

  @override
  String edgeOnDisk(String size) {
    return '$size on disk';
  }

  @override
  String edgeMemory(String size) {
    return '$size memory';
  }

  @override
  String get edgeCheckUpdates => 'Check for updates';

  @override
  String get edgeChecking => 'Checking…';

  @override
  String get edgeUpToDate => 'Up to date';

  @override
  String edgeUpdate(String size) {
    return 'Update ($size)';
  }

  @override
  String get edgeUpdateAvailable => 'A new version of the model is available.';

  @override
  String get edgeShowInFinder => 'Show in Finder';

  @override
  String get edgeRemove => 'Remove…';

  @override
  String get edgeRemoveTitle => 'Remove the on-device model?';

  @override
  String edgeRemoveMessage(String size) {
    return 'This deletes the model, its runtime and speaker labels from this Mac and frees $size. Dictation and meetings will use Audar Cloud.';
  }

  @override
  String get edgeRemoveConfirm => 'Remove';

  @override
  String get edgeInstallTitle => 'Download the on-device model?';

  @override
  String edgeInstallMessage(String model, String runtime) {
    return 'Audar-ASR-V2-Edge ($model) is downloaded from Hugging Face, and the runtime it needs (about $runtime) from GitHub and the Python Package Index. Both are installed in your Audar folder. Nothing else on your Mac is changed, and you can remove it at any time.';
  }

  @override
  String get edgeInstallTime =>
      'On a typical connection this takes 10 to 20 minutes. You can keep using Audar Capture meanwhile.';

  @override
  String get edgeLicenseAgree => 'I agree to the AudarAI Community License.';

  @override
  String get edgeLicenseRead => 'Read the license';

  @override
  String get edgeInstallConfirm => 'Download';

  @override
  String get edgeErrNetworkTitle => 'The download stopped';

  @override
  String get edgeErrNetwork =>
      'A download server couldn\'t be reached. Check your connection; the download continues from where it stopped.';

  @override
  String get edgeErrUnavailableTitle => 'The model isn\'t available right now';

  @override
  String get edgeErrUnavailable =>
      'Hugging Face didn\'t offer the model for download. Try again later.';

  @override
  String get edgeErrIntegrityTitle => 'A file arrived damaged';

  @override
  String get edgeErrIntegrity =>
      'A downloaded file didn\'t match its checksum and was deleted. Try again to download it again.';

  @override
  String get edgeErrDiskTitle => 'Not enough disk space';

  @override
  String get edgeErrDisk => 'Free up some space on this Mac, then try again.';

  @override
  String get edgeErrRuntimeTitle => 'The speech runtime couldn\'t be set up';

  @override
  String get edgeErrRuntime =>
      'Installing the runtime failed. Try again, or look at the install log.';

  @override
  String get edgeErrServerTitle => 'The model didn\'t load';

  @override
  String get edgeErrServer =>
      'The model stopped while loading. Try again, or look at the log.';

  @override
  String get edgeErrUnknownTitle => 'Something went wrong';

  @override
  String get edgeErrUnknown =>
      'Try again. If it keeps happening, look at the log.';

  @override
  String get edgeRetry => 'Try again';

  @override
  String get edgeViewLog => 'View log';

  @override
  String get mnSpeakerYou => 'You';

  @override
  String get mnSpeakerOthers => 'Others';

  @override
  String get mnOnThisMac => 'On this Mac';

  @override
  String get mnCloudFallback =>
      'The on-device model isn\'t ready, so this meeting uses Audar Cloud. Its audio is sent to Audar to be transcribed.';

  @override
  String get mnSpeakersLoading =>
      'Getting speaker labels ready. Lines will show who spoke in a moment.';

  @override
  String get mnSpeakersFallback =>
      'Speaker labels aren\'t available for this meeting, so lines show You or Others.';

  @override
  String get mnSpeakersNotInstalled =>
      'Lines show You or Others. To tell everyone apart, add speaker labels in Settings › Speech engine.';

  @override
  String get mnSystemAudioNotAllowed =>
      'Only your microphone is being recorded. Allow System Audio Recording to include the other people on the call.';

  @override
  String get mnSystemAudioFailed =>
      'System audio stopped, so only your microphone is being recorded now.';

  @override
  String get mnSystemAudioUnsupported =>
      'Only your microphone is being recorded. Including the other people on a call needs macOS 14.4 or later.';

  @override
  String get mnOpenSettings => 'Open Settings';

  @override
  String get mnFinishingOnDevice => 'Finishing the last lines on this Mac.';

  @override
  String get mnOnDeviceNoNotes =>
      'This meeting was transcribed on this Mac, so it has a transcript but no AI notes. AI notes are written by Audar Cloud.';

  @override
  String mnPolishing(int done, int total) {
    return 'Improving accuracy: $done of $total lines';
  }

  @override
  String get mnInterrupted =>
      'The app closed during this recording. Everything up to then was saved.';

  @override
  String get mnRecordSystemAudio => 'Record the other people on calls';

  @override
  String get mnRecordSystemAudioDesc =>
      'Adds what your Mac plays, such as a Zoom or Meet call, to meeting recordings. Needs the System Audio Recording permission.';

  @override
  String get spkTitle => 'Speaker labels';

  @override
  String spkDesc(String model) {
    return 'Tells people apart in meetings transcribed on this Mac, with $model. It runs on this Mac too, and only while an on-device meeting is recording.';
  }

  @override
  String get spkNeedsEdge => 'Install the on-device model first.';

  @override
  String spkSize(String download, String disk) {
    return 'About $download to download and $disk on disk.';
  }

  @override
  String get spkInstall => 'Add speaker labels';

  @override
  String get spkStageDownload => 'Downloading the speaker model';

  @override
  String get spkStagePackages => 'Installing its components';

  @override
  String get spkStageConvert => 'Preparing the model';

  @override
  String get spkStageCheck =>
      'Checking it works (the first start takes about a minute)';

  @override
  String get spkReady => 'Ready. Meetings recorded on this Mac show who spoke.';

  @override
  String get spkRunning => 'Labelling speakers in the current meeting.';

  @override
  String get spkStarting => 'Starting…';

  @override
  String get spkFailedInstall => 'Speaker labels couldn\'t be added.';

  @override
  String get spkFailedStart =>
      'Speaker labels couldn\'t start. Meetings show You or Others until it works again.';

  @override
  String get spkRemove => 'Remove';

  @override
  String get spkRemoveTitle => 'Remove speaker labels?';

  @override
  String spkRemoveMessage(String size) {
    return 'This deletes the speaker model and its components from this Mac and frees $size. Meetings on this Mac will show You or Others.';
  }

  @override
  String mnSpeakerYouNamed(String name) {
    return '$name (You)';
  }

  @override
  String mnSpeakerCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n speakers',
      one: '1 speaker',
    );
    return '$_temp0';
  }

  @override
  String get mnSearchTranscript => 'Search the transcript';

  @override
  String get mnRenameSpeakers => 'Rename speakers';

  @override
  String get mnPlay => 'Play';

  @override
  String get mnLive => 'Live';

  @override
  String get frTitle => 'Set up dictation';

  @override
  String frStepOf(int step, int total) {
    return '$step of $total';
  }

  @override
  String get frSkip => 'Skip setup';

  @override
  String get frBack => 'Back';

  @override
  String get frNextMicrophone => 'Check microphone';

  @override
  String get frNextPractice => 'Test shortcut';

  @override
  String get frDone => 'Done';

  @override
  String get frPermissionsTitle => 'Allow what dictation needs';

  @override
  String get frPermissionsBody =>
      'Dictation needs two permissions. Nothing else is asked for now.';

  @override
  String get frProcessingCloud => 'Processing in Audar Cloud';

  @override
  String get frProcessingCloudHint =>
      'What you say is sent to Audar Cloud to be transcribed. You can choose on-device processing in Settings.';

  @override
  String get frProcessingLocal => 'Processing on this Mac';

  @override
  String get frProcessingLocalHint =>
      'What you say is transcribed on this Mac and does not leave it.';

  @override
  String get frMicNeeded =>
      'So Audar can hear you while you hold the shortcut.';

  @override
  String get frAccessibilityNeeded =>
      'So Audar can notice the shortcut in any app and type the result where your cursor is.';

  @override
  String get frAllow => 'Allow';

  @override
  String get frMicDeniedHelp =>
      'Microphone access is off. In System Settings › Privacy & Security › Microphone, turn on Audar Capture, then come back. This page checks again when you return.';

  @override
  String get frCheckAgain => 'Check again';

  @override
  String get frChecking => 'Checking…';

  @override
  String get frMicTitle => 'Check your microphone';

  @override
  String get frMicBody =>
      'Say something at your normal volume. Nothing is recorded or sent during this check.';

  @override
  String get frInputLabel => 'Input';

  @override
  String get frInputDefault => 'Auto-detect (system default)';

  @override
  String get frLoadingInputs => 'Looking for inputs…';

  @override
  String get frLevelLabel => 'Input level';

  @override
  String get frLevelWaiting => 'Allow microphone access to test your input.';

  @override
  String get frLevelListening => 'Listening…';

  @override
  String get frLevelNoSound =>
      'No sound yet. Speak up, move closer or try another input.';

  @override
  String get frLevelDetected => 'Sound detected';

  @override
  String get frLevelUnavailable =>
      'This input could not be opened. Try another input.';

  @override
  String get frPracticeTitle => 'Try the shortcut';

  @override
  String frPracticeBody(String key) {
    return 'Hold $key, say a sentence, then let go. The text appears in the practice field below and is never typed into another app.';
  }

  @override
  String get frPracticeNoKey =>
      'No dictation shortcut is set. Hold the button below to practise, or set a shortcut in Shortcuts.';

  @override
  String get frKeyLabel => 'Dictation shortcut';

  @override
  String get frKeyReady => 'Ready';

  @override
  String get frKeyListening => 'Listening…';

  @override
  String get frKeyThinking => 'Transcribing…';

  @override
  String get frShortcutInactive =>
      'The shortcut starts working once Accessibility is allowed. Until then, hold the button below to practise.';

  @override
  String get frHoldToPractice => 'Hold to practise';

  @override
  String get frSampleLabel => 'Practice field';

  @override
  String get frSampleHint =>
      'Your practice text appears here. You can edit it.';

  @override
  String get frRetry => 'Try again';

  @override
  String get frDiscard => 'Clear';

  @override
  String get frChangeShortcut => 'Change shortcut';

  @override
  String get helpSection => 'Help';

  @override
  String get frReplay => 'Replay setup guide';

  @override
  String get frReplayHint =>
      'Go through permissions, the microphone check and shortcut practice again.';

  @override
  String get mnNotesCloudLabel => 'Notes by Audar Cloud';

  @override
  String get mnNotesCloudHint =>
      'AI notes are written in Audar Cloud from this meeting\'s transcript. The transcript stays on screen and can be exported whatever happens to the notes.';

  @override
  String get mnNotesGeneratingCloud =>
      'Audar Cloud is writing notes from your transcript. You can keep reading or export the transcript meanwhile.';

  @override
  String get mnNotesReady => 'Notes ready';

  @override
  String get mnNotesEmptyTitle =>
      'Notes couldn\'t be generated from this transcript';

  @override
  String get mnNotesEmptyBody =>
      'Audar Cloud finished but returned no notes. Try regenerating, or pick another notes language.';

  @override
  String get mnNotesFailedTitle => 'Couldn\'t generate notes';

  @override
  String mnNotesFailedReason(String reason) {
    return 'Audar Cloud said: $reason';
  }

  @override
  String get mnNotesFailedOffline =>
      'Couldn\'t reach Audar Cloud. Check your connection and try again.';

  @override
  String get mnNotesFailedGeneric =>
      'Audar Cloud couldn\'t generate notes this time.';

  @override
  String get mnNotesTranscriptSafe =>
      'Your transcript is saved and can still be exported.';

  @override
  String get mnRegenerateEmptyKept =>
      'Audar Cloud returned no notes. Your current notes are unchanged.';

  @override
  String get mnNoteOverview => 'Overview';

  @override
  String get mnNoteKeyPoints => 'Key points';

  @override
  String get mnNoteDecisions => 'Decisions';

  @override
  String get mnNoteActionItems => 'Action items';

  @override
  String get mnNoteNextSteps => 'Next steps';

  @override
  String get slTitle => 'Spoken languages';

  @override
  String get slHint =>
      'The languages you speak when dictating, in meetings and in Live Translation. Set separately from the interface language.';

  @override
  String get slChange => 'Change…';

  @override
  String get slAutomatic => 'Automatic';

  @override
  String get slAutomaticCloudHint =>
      'Audar Cloud detects the language as you speak.';

  @override
  String get slAutomaticEdgeHint =>
      'The on-device model detects whether each recording is in Arabic or English.';

  @override
  String get slMixedEdgeHint =>
      'With both selected, each recording is detected as Arabic or English. English words inside Arabic speech may be missed.';

  @override
  String slEngine(String engine) {
    return 'Showing what $engine supports. The speech engine is chosen in Settings › Speech engine.';
  }

  @override
  String get slSearch => 'Search languages';

  @override
  String slNoResults(String query) {
    return 'No languages match “$query”.';
  }

  @override
  String slNoResultsHint(String engine) {
    return '$engine supports only the languages listed here.';
  }

  @override
  String get slSelected => 'Selected';

  @override
  String get slMain => 'Main';

  @override
  String get slAlso => 'Also spoken';

  @override
  String get slAdd => 'Add';

  @override
  String get slChoose => 'Choose';

  @override
  String slRemove(String language) {
    return 'Remove $language';
  }

  @override
  String slOneAtATime(String engine) {
    return '$engine takes one language at a time. To switch between languages, choose Automatic.';
  }

  @override
  String slNotCombinable(String engine) {
    return 'Can\'t be combined on $engine';
  }

  @override
  String get slVariant => 'Regional variant';

  @override
  String get slKept => 'Kept from an earlier version';

  @override
  String slUnavailable(String engine) {
    return 'Not available with $engine';
  }

  @override
  String slIssueTitle(String engine) {
    return 'Spoken languages don\'t match $engine';
  }

  @override
  String slIssueUnsupported(String engine, String languages) {
    return '$engine can\'t use $languages. Speech is detected automatically until you choose again; the speech engine stays as it is.';
  }

  @override
  String slIssueTooMany(String engine) {
    return '$engine takes one spoken language at a time. Speech is detected automatically until you choose again; the speech engine stays as it is.';
  }

  @override
  String slIssueCombination(String engine, String languages) {
    return '$engine can\'t use $languages together. Speech is detected automatically until you choose again; the speech engine stays as it is.';
  }

  @override
  String get slUseAutomatic => 'Use automatic';

  @override
  String get slChooseLanguages => 'Choose languages';

  @override
  String get slKeepSupported => 'Remove unsupported';

  @override
  String get slLangAr => 'Arabic';

  @override
  String get slLangEn => 'English';

  @override
  String get slLangZh => 'Chinese';

  @override
  String get slLangJa => 'Japanese';

  @override
  String get slLangKo => 'Korean';

  @override
  String get slLangEs => 'Spanish';

  @override
  String get slLangFr => 'French';

  @override
  String get slLangDe => 'German';

  @override
  String get slLangPt => 'Portuguese';

  @override
  String get slLangRu => 'Russian';
}
