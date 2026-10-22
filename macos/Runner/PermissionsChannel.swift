import AVFoundation
import ApplicationServices
import Cocoa
import CoreAudio
import FlutterMacOS

/// `speakly/permissions`: macOS privacy checks for lib/platform/system_permissions.dart.
///
/// Replies carry the same payloads as the original native helper's acks
/// (`{status}`, `{hasPermission}`, `{granted}`, `{supported}`); failures are
/// FlutterErrors, which the Dart side treats like a failed ack.
final class PermissionsChannel {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "speakly/permissions", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      PermissionsChannel.handle(call, result)
    }
  }

  private static func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "checkMicrophonePermission":
      result(["status": microphoneStatus()])
    case "requestMicrophonePermission":
      requestMicrophone { granted in result(["granted": granted]) }
    case "checkAccessibilityPermission":
      result(["hasPermission": AXIsProcessTrusted()])
    case "requestAccessibilityPermission":
      let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
      result(["granted": AXIsProcessTrustedWithOptions(options)])
    case "checkSystemAudioRecordingPermission":
      result(["status": systemAudioStatus()])
    case "isSystemAudioCaptureSupported":
      result(["supported": systemAudioSupported])
    case "requestSystemAudioRecordingPermission":
      DispatchQueue.global(qos: .userInitiated).async {
        let status = requestSystemAudio()
        DispatchQueue.main.async { result(["status": status]) }
      }
    case "checkScreenRecordingState":
      // Non-prompting check of the Screen Recording slot.
      result(["status": CGPreflightScreenCaptureAccess() ? "granted" : "denied"])
    case "openSystemPreferences":
      let pane = (call.arguments as? [String: Any])?["pane"] as? String ?? ""
      guard !pane.isEmpty, let url = URL(string: "x-apple.systempreferences:\(pane)") else {
        result(FlutterError(code: "invalid_pane", message: "Pane is empty", details: nil))
        return
      }
      NSWorkspace.shared.open(url)
      result([String: Any]())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Microphone

  private static func microphoneStatus() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "not-determined"
    @unknown default: return "unknown"
    }
  }

  /// Prompts only while not-determined; the OS never prompts twice.
  private static func requestMicrophone(_ done: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { granted in
        DispatchQueue.main.async { done(granted) }
      }
    case .authorized:
      done(true)
    default:
      done(false)
    }
  }

  // MARK: System audio (macOS 14.4+ kTCCServiceAudioCapture)

  private static var systemAudioSupported: Bool {
    if #available(macOS 14.4, *) { return true }
    return false
  }

  private typealias TCCAccessPreflight = @convention(c) (CFString, CFDictionary?) -> Int32

  /// Private TCC.framework entry point, resolved once (as the original does).
  private static let tccPreflight: TCCAccessPreflight? = {
    let path = "/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC"
    guard let handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL) ?? dlopen(path, RTLD_LAZY),
      let sym = dlsym(handle, "TCCAccessPreflight")
    else { return nil }
    return unsafeBitCast(sym, to: TCCAccessPreflight.self)
  }()

  /// 0 = granted; anything else reads as denied (this slot cannot tell
  /// not-determined apart). Unknown before 14.4 or without the symbol.
  private static func systemAudioStatus() -> String {
    guard systemAudioSupported, let preflight = tccPreflight else { return "unknown" }
    return preflight("kTCCServiceAudioCapture" as CFString, nil) == 0 ? "granted" : "denied"
  }

  /// Creating (and immediately destroying) a process tap triggers the
  /// one-time OS prompt for the System Audio Recording slot.
  private static func requestSystemAudio() -> String {
    guard systemAudioSupported else { return "unknown" }
    let before = systemAudioStatus()
    if before == "granted" { return before }
    if #available(macOS 14.4, *) {
      let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
      description.uuid = UUID()
      description.muteBehavior = .unmuted
      description.name = "SpeaklySystemAudioPermissionProbe"
      var tap = AudioObjectID(kAudioObjectUnknown)
      let status = AudioHardwareCreateProcessTap(description, &tap)
      NSLog("[Permissions] system audio probe status: %d tap: %u", status, tap)
      if tap != AudioObjectID(kAudioObjectUnknown) { AudioHardwareDestroyProcessTap(tap) }
    }
    return systemAudioStatus()
  }
}
