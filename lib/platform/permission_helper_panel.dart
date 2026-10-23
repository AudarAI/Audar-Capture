import 'dart:async';

import 'package:flutter/services.dart';

import '../core/layout/layout.dart';
import '../core/permissions/permission_rules.dart';

/// Texts and target permission of the drag helper (already localised).
class DragHelperContent {
  const DragHelperContent({
    required this.kind,
    required this.instruction,
    required this.hint,
    required this.dragLabel,
    required this.appName,
    required this.closeLabel,
  });
  final PermissionKind kind;
  final String instruction, hint, dragLabel, appName, closeLabel;

  Map<String, Object?> toJson() => {
        'kind': kind.id,
        'instruction': instruction,
        'hint': hint,
        'dragLabel': dragLabel,
        'appName': appName,
        'closeLabel': closeLabel,
      };
}

/// Where the helper can go, in global points with a top-left origin (y down):
/// the largest on-screen System Settings window, if any, and the work area of
/// the display it is on (or of the display under the pointer).
typedef DragHelperProbe = ({Rect? target, Rect workArea});

/// The floating "drag the app into the list" panel (original
/// `PermissionDragHelperWindow`). The native side only draws it and runs the
/// drag; placement and closing are decided in Dart.
abstract interface class DragHelperPanel {
  /// Null when no native panel exists (non-macOS, tests, missing plugin).
  Future<DragHelperProbe?> probe();
  Future<void> show(DragHelperContent content, Rect frame);
  Future<void> setFrame(Rect frame);
  Future<void> hide();

  /// The user clicked the panel's close button.
  Stream<void> get closeRequests;
}

/// Facts about this process that decide whether macOS can grant it anything.
class LaunchDiagnostics {
  const LaunchDiagnostics({
    required this.bundlePath,
    this.responsibleApp,
    this.adHocSigned = false,
    this.sandboxed = false,
  });

  /// The `.app` that is dragged into System Settings.
  final String bundlePath;

  /// Name of the app TCC charges our requests to when that is not us — e.g.
  /// Terminal or VS Code under `flutter run`, which starts the executable as
  /// its own child. Null when we are responsible for ourselves.
  final String? responsibleApp;

  /// Ad-hoc signatures change on every build, so earlier grants stop matching.
  final bool adHocSigned;

  /// Sandboxed apps are not added to the Accessibility list by the prompt.
  final bool sandboxed;

  bool get hasIssues => responsibleApp != null || adHocSigned || sandboxed;
}

abstract interface class LaunchDiagnosticsSource {
  Future<LaunchDiagnostics?> diagnostics();
}

/// `speakly/permissions/helper` (macos/Runner/PermissionDragHelper.swift).
class NativePermissionHelper implements DragHelperPanel, LaunchDiagnosticsSource {
  NativePermissionHelper({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('speakly/permissions/helper') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'dragHelperClosed') _closes.add(null);
    });
  }

  final MethodChannel _channel;
  final _closes = StreamController<void>.broadcast();

  static Rect? _rect(Object? v) {
    if (v is! Map) return null;
    final m = v.cast<String, Object?>();
    return Rect(m['x'] as num, m['y'] as num, m['width'] as num, m['height'] as num);
  }

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<DragHelperProbe?> probe() async {
    final r = await _call<Map<Object?, Object?>>('dragHelperProbe');
    final workArea = _rect(r?['workArea']);
    return workArea == null ? null : (target: _rect(r!['target']), workArea: workArea);
  }

  @override
  Future<void> show(DragHelperContent content, Rect frame) =>
      _call<void>('dragHelperShow', {...content.toJson(), 'frame': frame.toJson()});

  @override
  Future<void> setFrame(Rect frame) => _call<void>('dragHelperSetFrame', frame.toJson());

  @override
  Future<void> hide() => _call<void>('dragHelperHide');

  @override
  Stream<void> get closeRequests => _closes.stream;

  @override
  Future<LaunchDiagnostics?> diagnostics() async {
    final r = (await _call<Map<Object?, Object?>>('launchDiagnostics'))?.cast<String, Object?>();
    if (r == null) return null;
    return LaunchDiagnostics(
      bundlePath: r['bundlePath'] as String? ?? '',
      responsibleApp: r['responsibleApp'] as String?,
      adHocSigned: r['adHocSigned'] == true,
      sandboxed: r['sandboxed'] == true,
    );
  }
}

/// No panel and nothing to diagnose (non-macOS, tests).
class NoPermissionHelper implements DragHelperPanel, LaunchDiagnosticsSource {
  const NoPermissionHelper();
  @override
  Future<DragHelperProbe?> probe() async => null;
  @override
  Future<void> show(DragHelperContent content, Rect frame) async {}
  @override
  Future<void> setFrame(Rect frame) async {}
  @override
  Future<void> hide() async {}
  @override
  Stream<void> get closeRequests => const Stream.empty();
  @override
  Future<LaunchDiagnostics?> diagnostics() async => null;
}
