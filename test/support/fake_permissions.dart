import 'dart:async';

import 'package:speakly/core/permissions/permission_rules.dart';
import 'package:speakly/platform/system_permissions.dart';

/// Scriptable macOS-like permissions. Records every call in [calls].
class FakePermissions implements SystemPermissions {
  FakePermissions({
    this.microphone = PermissionState.notDetermined,
    this.accessibility = false,
    this.systemAudio = PermissionState.denied,
    this.screenRecording = PermissionState.denied,
  });

  PermissionState microphone;
  bool accessibility;
  PermissionState systemAudio;
  PermissionState screenRecording;

  /// What the microphone prompt answers (and the state it leaves behind).
  bool micPromptAnswer = false;

  /// State reported after the system-audio probe.
  PermissionState systemAudioAfterProbe = PermissionState.denied;

  final calls = <String>[];
  final opened = <PermissionKind>[];

  @override
  bool get gated => true;

  @override
  Future<PermissionState> checkMicrophone() async => microphone;
  @override
  Future<bool> checkAccessibility() async => accessibility;
  @override
  Future<PermissionState> checkSystemAudio() async => systemAudio;
  @override
  Future<PermissionState> checkScreenRecording() async => screenRecording;
  @override
  Future<bool> isSystemAudioCaptureSupported() async => true;

  @override
  Future<bool> requestMicrophone() async {
    calls.add('requestMicrophone');
    if (microphone == PermissionState.notDetermined) {
      microphone = micPromptAnswer ? PermissionState.granted : PermissionState.denied;
    }
    return microphone == PermissionState.granted;
  }

  @override
  Future<bool> requestAccessibility() async {
    calls.add('requestAccessibility');
    return accessibility;
  }

  @override
  Future<PermissionState> requestSystemAudio() async {
    calls.add('requestSystemAudio');
    return systemAudio = systemAudioAfterProbe;
  }

  @override
  Future<void> openSettings(PermissionKind kind) async {
    calls.add('open:${kind.id}');
    opened.add(kind);
  }
}
