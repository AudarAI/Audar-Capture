import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/layout/layout.dart';
import '../../core/permissions/permission_rules.dart';
import '../../platform/permission_helper_panel.dart';
import '../../platform/system_permissions.dart';

/// Drives the "drag the app into the list" panel shown after System Settings
/// is opened for a permission (SPEC PM-7).
///
/// System Settings is opened by a deep link, so its window is usually not on
/// screen yet when the panel appears: every [alignInterval] the panel is
/// re-anchored to the window's bottom edge. Once it has been anchored and the
/// window goes away (closed, minimised), it holds its last position instead of
/// falling back to the screen floor. Every [pollInterval] the permission is
/// re-checked; once granted the panel closes itself.
class PermissionDragHelper {
  PermissionDragHelper({
    required this.panel,
    required this.permissions,
    this.alignInterval = const Duration(milliseconds: 300),
    this.pollInterval = const Duration(milliseconds: 1500),
  }) {
    _closeSub = panel.closeRequests.listen((_) => unawaited(hide()));
  }

  final DragHelperPanel panel;
  final SystemPermissions permissions;
  final Duration alignInterval;
  final Duration pollInterval;

  late final StreamSubscription<void> _closeSub;
  Timer? _align;
  Timer? _poll;
  PermissionKind? _kind;
  Rect? _frame;
  bool _placedByTarget = false;
  bool _aligning = false;

  /// The permission the panel is currently shown for.
  PermissionKind? get kind => _kind;
  bool get visible => _kind != null;

  Future<void> show(DragHelperContent content) async {
    if (!permissions.gated) return;
    final probe = await panel.probe();
    if (probe == null) return; // No native panel.
    _stopTimers();
    _kind = content.kind;
    _placedByTarget = false;
    final frame = _frame = _slot(probe)!;
    await panel.show(content, frame);
    _align = Timer.periodic(alignInterval, (_) => unawaited(_realign()));
    _poll = Timer.periodic(pollInterval, (_) => unawaited(_checkGranted()));
  }

  Future<void> hide() async {
    if (_kind == null) return;
    _stopTimers();
    _kind = null;
    await panel.hide();
  }

  Rect? _slot(DragHelperProbe probe) {
    final target = probe.target;
    if (target == null && _placedByTarget) return null;
    _placedByTarget = target != null;
    return dragHelperSlot(
      probe.workArea,
      dragHelperWidth,
      dragHelperHeight,
      target,
    );
  }

  Future<void> _realign() async {
    if (_aligning || _kind == null) return;
    _aligning = true;
    try {
      final probe = await panel.probe();
      if (probe == null || _kind == null) return;
      final frame = _slot(probe);
      if (frame == null || frame == _frame) return;
      _frame = frame;
      await panel.setFrame(frame);
    } finally {
      _aligning = false;
    }
  }

  Future<void> _checkGranted() async {
    final kind = _kind;
    if (kind == null) return;
    try {
      final granted = switch (kind) {
        PermissionKind.microphone =>
          await permissions.checkMicrophone() == PermissionState.granted,
        PermissionKind.accessibility => await permissions.checkAccessibility(),
        PermissionKind.systemAudio =>
          await permissions.checkSystemAudio() == PermissionState.granted,
        PermissionKind.screenRecording =>
          await permissions.checkScreenRecording() == PermissionState.granted,
      };
      if (granted && _kind == kind) await hide();
    } catch (e) {
      debugPrint('[PermissionDragHelper] permission check failed: $e');
    }
  }

  void _stopTimers() {
    _align?.cancel();
    _poll?.cancel();
    _align = _poll = null;
  }

  Future<void> dispose() async {
    await hide();
    await _closeSub.cancel();
  }
}
