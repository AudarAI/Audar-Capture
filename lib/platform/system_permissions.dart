import 'dart:io';

import 'package:flutter/services.dart';

import '../core/permissions/permission_rules.dart';
import 'platform_services.dart';

/// OS privacy permissions (microphone, accessibility, system audio, screen
/// recording). Only macOS gates these; elsewhere everything reads as granted,
/// as in the original.
abstract interface class SystemPermissions {
  /// Whether the permission UI applies at all (the original hides it off macOS).
  bool get gated;

  Future<PermissionState> checkMicrophone();
  Future<bool> checkAccessibility();
  Future<PermissionState> checkSystemAudio();
  Future<PermissionState> checkScreenRecording();
  Future<bool> isSystemAudioCaptureSupported();

  /// Shows the OS prompt when the state is not-determined; true when granted.
  Future<bool> requestMicrophone();

  /// `AXIsProcessTrustedWithOptions(prompt: true)`; true when already trusted.
  Future<bool> requestAccessibility();

  /// Probes a process tap to trigger the one-time System Audio prompt and
  /// returns the state afterwards.
  Future<PermissionState> requestSystemAudio();

  /// Opens System Settings at [kind]'s Privacy & Security pane.
  Future<void> openSettings(PermissionKind kind);
}

/// Everything granted: Windows, Linux and tests that don't care.
class UngatedPermissions implements SystemPermissions {
  const UngatedPermissions();
  @override
  bool get gated => false;
  @override
  Future<PermissionState> checkMicrophone() async => PermissionState.granted;
  @override
  Future<bool> checkAccessibility() async => true;
  @override
  Future<PermissionState> checkSystemAudio() async => PermissionState.granted;
  @override
  Future<PermissionState> checkScreenRecording() async => PermissionState.granted;
  @override
  Future<bool> isSystemAudioCaptureSupported() async => Platform.isWindows;
  @override
  Future<bool> requestMicrophone() async => true;
  @override
  Future<bool> requestAccessibility() async => true;
  @override
  Future<PermissionState> requestSystemAudio() async => PermissionState.granted;
  @override
  Future<void> openSettings(PermissionKind kind) async {}
}

/// macOS implementation over the `speakly/permissions` method channel
/// (`macos/Runner/PermissionsChannel.swift`). Every reply is a native-helper
/// style ack payload and goes through the same mapping as the original, so a
/// missing plugin degrades exactly like a missing native library.
class NativeSystemPermissions implements SystemPermissions {
  NativeSystemPermissions({MethodChannel? channel, UrlOpener? opener})
      : _channel = channel ?? const MethodChannel('speakly/permissions'),
        _opener = opener ?? const SystemUrlOpener();

  final MethodChannel _channel;
  final UrlOpener _opener;

  /// The original platform default: the permission UI is macOS-only.
  static SystemPermissions forCurrentPlatform({UrlOpener? opener}) =>
      Platform.isMacOS ? NativeSystemPermissions(opener: opener) : const UngatedPermissions();

  @override
  bool get gated => true;

  Future<NativeAck> _send(String action, [Map<String, Object?>? args]) async {
    try {
      final data = await _channel.invokeMapMethod<String, Object?>(action, args);
      return (success: true, data: data, error: null);
    } on MissingPluginException {
      return (success: false, data: null, error: nativeNotLoadedError);
    } on PlatformException catch (e) {
      return (success: false, data: null, error: e.message ?? e.code);
    }
  }

  @override
  Future<PermissionState> checkMicrophone() async => microphoneStatusFromAck(await _send('checkMicrophonePermission'));

  @override
  Future<bool> checkAccessibility() async =>
      flagFromAck(await _send('checkAccessibilityPermission'), 'hasPermission');

  @override
  Future<PermissionState> checkSystemAudio() async =>
      statusFromAck(await _send('checkSystemAudioRecordingPermission'));

  @override
  Future<PermissionState> checkScreenRecording() async => statusFromAck(await _send('checkScreenRecordingState'));

  @override
  Future<bool> isSystemAudioCaptureSupported() async =>
      flagFromAck(await _send('isSystemAudioCaptureSupported'), 'supported');

  @override
  Future<bool> requestMicrophone() async => flagFromAck(await _send('requestMicrophonePermission'), 'granted');

  @override
  Future<bool> requestAccessibility() async =>
      flagFromAck(await _send('requestAccessibilityPermission'), 'granted');

  @override
  Future<PermissionState> requestSystemAudio() async =>
      statusFromAck(await _send('requestSystemAudioRecordingPermission'));

  @override
  Future<void> openSettings(PermissionKind kind) async {
    final r = await _send('openSystemPreferences', {'pane': kind.pane});
    // Without the plugin, `open x-apple.systempreferences:…` does the same.
    if (!r.success) await _opener.open(kind.settingsUrl);
  }
}
