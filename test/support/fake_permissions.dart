import 'dart:async';

import 'package:audar/core/layout/layout.dart';
import 'package:audar/core/permissions/permission_rules.dart';
import 'package:audar/platform/permission_helper_panel.dart';
import 'package:audar/platform/system_permissions.dart';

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
      microphone = micPromptAnswer
          ? PermissionState.granted
          : PermissionState.denied;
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

/// Records what the drag-helper panel was asked to do; [target] stands in for
/// the System Settings window (null = not on screen).
class FakeDragHelperPanel implements DragHelperPanel, LaunchDiagnosticsSource {
  Rect workArea = const Rect(0, 25, 1440, 875);
  Rect? target;
  LaunchDiagnostics? launch;
  final shown = <(DragHelperContent, Rect)>[];
  final frames = <Rect>[];
  int hides = 0;
  int probes = 0;
  final closes = StreamController<void>.broadcast();

  @override
  Future<DragHelperProbe?> probe() async {
    probes++;
    return (target: target, workArea: workArea);
  }

  @override
  Future<void> show(DragHelperContent content, Rect frame) async =>
      shown.add((content, frame));
  @override
  Future<void> setFrame(Rect frame) async => frames.add(frame);
  @override
  Future<void> hide() async => hides++;
  @override
  Stream<void> get closeRequests => closes.stream;
  @override
  Future<LaunchDiagnostics?> diagnostics() async => launch;
}
