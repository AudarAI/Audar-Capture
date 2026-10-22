import '../core/errors/error_code.dart';
import '../l10n/app_localizations.dart';

/// Translates the original client's dotted i18n keys (feature names, mouse
/// labels, validation errors) through the generated localizations. Unknown
/// keys fall back to the key itself, like the original's `t()`.
String trKey(AppLocalizations l, String key, [Map<String, String> params = const {}]) => switch (key) {
      'settings.shortcuts.voiceTrigger.title' => l.featureDictation,
      'settings.shortcuts.voiceTrigger.agentMode' => l.featureHandsFree,
      'settings.shortcuts.voiceTrigger.handsFreeNoWakeMode' => l.featureHandsFreeNoWake,
      'settings.shortcuts.screenQuery.title' => l.featureScreenQuery,
      'settings.clipboard.title' => l.featureClipboardPanel,
      'settings.clipboard.screenshotHotkey.title' => l.featureScreenshot,
      'settings.clipboard.scrollCaptureHotkey.title' => l.featureScrollCapture,
      'settings.clipboard.recordingHotkey.title' => l.featureScreenRecording,
      'settings.translation.popupHotkey' => l.featureTranslatePopup,
      'settings.translation.replaceHotkey' => l.featureTranslateReplace,
      'settings.shortcuts.mouseTrigger.left' => l.mouseLeft,
      'settings.shortcuts.mouseTrigger.right' => l.mouseRight,
      'settings.shortcuts.mouseTrigger.middle' => l.mouseMiddle,
      'settings.shortcuts.mouseTrigger.back' => l.mouseBack,
      'settings.shortcuts.mouseTrigger.forward' => l.mouseForward,
      'settings.shortcuts.bindings.mouseButtonN' => l.mouseButtonN(params['index'] ?? ''),
      'shortcuts.validation.emptyShortcut' => l.validationEmpty,
      'shortcuts.validation.systemConflict' => l.validationSystemConflict,
      'shortcuts.validation.internalConflict' => l.validationInternalConflict(params['mode'] ?? ''),
      _ => key,
    };

/// Localized message for an error, keyed by the original `errorMsgKey`;
/// falls back to the English default message.
String localizedError(AppLocalizations l, ErrorResponse e) => switch (e.errorMsgKey) {
      'error.voice.no_audio' => l.errNoAudio,
      'error.voice.cancelled_by_user' => l.errCancelledByUser,
      'error.voice.cancelled_by_system' => l.errCancelledBySystem,
      'error.voice.recognition_failed' => l.errRecognitionFailed,
      'error.auth.failed_403' => l.errAuthFailed,
      'error.connection.failed' => l.errConnectionFailed,
      'error.connection.timeout' => l.errConnectionTimeout,
      'error.connection.network' => l.errNetwork,
      'error.quota_exceeded' => l.errQuotaExceeded,
      'error.internal' => l.errInternal,
      _ => e.errorMsg,
    };
