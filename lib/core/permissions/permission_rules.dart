/// System-permission vocabulary and decision rules (SPEC §8b, PM-1..PM-6).
///
/// Mirrors the original's `PermissionService`, `nativeBridgeStatus`,
/// `screenQueryPermission` and the action rules of the Settings › Permissions
/// panel and the missing-permission banner. Pure logic, no platform calls.
library;

/// The four macOS privacy slots the app surfaces, in panel order.
enum PermissionKind {
  microphone('microphone', 'Privacy_Microphone'),
  accessibility('accessibility', 'Privacy_Accessibility'),
  systemAudio('system-audio', 'Privacy_AudioCapture'),
  screenRecording('screen-recording', 'Privacy_ScreenCapture');

  const PermissionKind(this.id, this.privacyAnchor);

  /// Wire id used by the original IPC (`openAppPermissionSettings(kind)`).
  final String id;

  /// Anchor of the Privacy & Security sub-pane.
  final String privacyAnchor;

  /// Pane argument for the native `openSystemPreferences` action.
  String get pane => 'com.apple.preference.security?$privacyAnchor';

  /// URL opened to jump straight to this permission in System Settings.
  Uri get settingsUrl => Uri.parse('x-apple.systempreferences:$pane');

  static PermissionKind? fromId(String id) {
    for (final k in values) {
      if (k.id == id) return k;
    }
    return null;
  }
}

/// TCC authorisation state, as reported by the original's `PermissionState`.
enum PermissionState {
  granted('granted'),
  denied('denied'),
  restricted('restricted'),
  notDetermined('not-determined'),
  unknown('unknown');

  const PermissionState(this.wire);
  final String wire;

  /// `toPermissionState`: anything outside the five known strings is unknown.
  static PermissionState parse(Object? raw) {
    for (final s in values) {
      if (s.wire == raw) return s;
    }
    return unknown;
  }
}

/// Error text the original bridge reports when the native helper is absent.
const nativeNotLoadedError = 'Native library not loaded';

/// A native-helper acknowledgement: `{success, data, error}`.
typedef NativeAck = ({bool success, Map<String, Object?>? data, String? error});

bool isNativeBridgeUnavailable(NativeAck r) => !r.success && r.error == nativeNotLoadedError;

/// `toMicrophonePermissionStatus`: a missing bridge is `unknown`; a failed
/// call is `denied`; a successful call with an unrecognised status is `unknown`.
PermissionState microphoneStatusFromAck(NativeAck r) {
  if (isNativeBridgeUnavailable(r)) return PermissionState.unknown;
  final status = r.success ? (r.data?['status']) : null;
  if (status is String) {
    for (final s in PermissionState.values) {
      if (s.wire == status) return s;
    }
  }
  return r.success ? PermissionState.unknown : PermissionState.denied;
}

/// Native `checkSystemAudioRecordingPermission` / `request…`: only a
/// successful ack with a known status counts, everything else is unknown.
PermissionState statusFromAck(NativeAck r) => PermissionState.parse(r.success ? (r.data?['status']) : null);

/// Native boolean replies (`hasPermission`, `granted`, `supported`) must be
/// exactly `true` on a successful ack.
bool flagFromAck(NativeAck r, String key) => r.success && r.data?[key] == true;

/// i18n key of the Buddy message after a failed screen capture.
String screenCaptureFailureMessageKey(PermissionState state) =>
    state == PermissionState.denied || state == PermissionState.restricted
        ? 'buddy.screenRecordingPermission'
        : 'buddy.screenCaptureFailed';

// ------------------------------------------------------------ Settings panel

enum PermissionAction { grant, openSettings }

/// Button of a panel row, or null when the row needs none (already granted).
///
/// Screen Recording has no prompt API, so it always opens System Settings.
/// System Audio always tries its probe prompt first (the native status
/// collapses not-determined into denied). The others prompt only while
/// not-determined, because the OS never prompts twice.
PermissionAction? panelAction(PermissionKind kind, PermissionState state) {
  if (state == PermissionState.granted) return null;
  if (kind == PermissionKind.screenRecording) return PermissionAction.openSettings;
  if (kind == PermissionKind.systemAudio || state == PermissionState.notDetermined) return PermissionAction.grant;
  return PermissionAction.openSettings;
}

// ------------------------------------------------------------ banner

enum BannerSeverity { warning, error }

/// The microphone line of the missing-permission banner.
class MicBannerLine {
  const MicBannerLine({required this.messageKey, this.buttonKey, required this.severity});

  /// Original i18n key of the message.
  final String messageKey;

  /// Original i18n key of the button, or null when there is nothing to do.
  final String? buttonKey;
  final BannerSeverity severity;
}

/// `getMicPermissionConfig`: null when the microphone is granted.
MicBannerLine? micBannerLine(PermissionState state) => switch (state) {
      PermissionState.granted => null,
      PermissionState.notDetermined => const MicBannerLine(
          messageKey: 'permissions.microphone.notDetermined',
          buttonKey: 'permissions.microphone.grant',
          severity: BannerSeverity.warning),
      PermissionState.denied => const MicBannerLine(
          messageKey: 'permissions.microphone.denied',
          buttonKey: 'permissions.microphone.openSettings',
          severity: BannerSeverity.error),
      PermissionState.restricted =>
        const MicBannerLine(messageKey: 'permissions.microphone.restricted', severity: BannerSeverity.error),
      PermissionState.unknown =>
        const MicBannerLine(messageKey: 'error.system.native_module', severity: BannerSeverity.warning),
    };

/// The banner shows while the microphone is not granted or accessibility is
/// missing (system audio and screen recording are optional).
bool bannerVisible(PermissionState microphone, bool accessibility) =>
    microphone != PermissionState.granted || !accessibility;
