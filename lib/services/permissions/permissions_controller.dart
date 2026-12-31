import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/permissions/permission_rules.dart';
import '../../platform/system_permissions.dart';

/// State behind Settings › Permissions.
///
/// Each row is fetched independently so its spinner stops as soon as its own
/// check returns; `null` means "still loading".
class PermissionsPanelModel extends ChangeNotifier {
  PermissionsPanelModel(this.permissions, {this.onSettingsOpened});
  final SystemPermissions permissions;

  /// Called after System Settings was opened for a kind, to show the drag
  /// helper.
  final void Function(PermissionKind kind)? onSettingsOpened;

  final Map<PermissionKind, PermissionState?> _rows = {
    for (final k in PermissionKind.values) k: null,
  };
  PermissionKind? _busy;
  bool _disposed = false;

  PermissionState? state(PermissionKind kind) => _rows[kind];
  PermissionKind? get busy => _busy;
  bool get anyLoading => _rows.values.any((s) => s == null);

  void _set(PermissionKind kind, PermissionState s) {
    if (_disposed) return;
    _rows[kind] = s;
    notifyListeners();
  }

  /// Resets every row to loading and re-checks all four. Fetches from an
  /// earlier refresh only ever patch their own row.
  void refresh() {
    if (_disposed) return;
    for (final k in PermissionKind.values) {
      _rows[k] = null;
    }
    notifyListeners();
    void row(PermissionKind kind, Future<PermissionState> f) => unawaited(
      f.then(
        (s) => _set(kind, s),
        onError: (Object _) => _set(kind, PermissionState.unknown),
      ),
    );
    row(PermissionKind.microphone, permissions.checkMicrophone());
    row(
      PermissionKind.accessibility,
      permissions.checkAccessibility().then(
        (v) => v ? PermissionState.granted : PermissionState.denied,
      ),
    );
    row(PermissionKind.systemAudio, permissions.checkSystemAudio());
    row(PermissionKind.screenRecording, permissions.checkScreenRecording());
  }

  Future<void> _openSettings(PermissionKind kind) async {
    await permissions.openSettings(kind);
    onSettingsOpened?.call(kind);
  }

  /// The row button. Prompts where the OS still can; otherwise (or after a
  /// declined prompt that the OS will not repeat) opens System Settings.
  Future<void> grant(PermissionKind kind) async {
    final current = _rows[kind] ?? PermissionState.unknown;
    _busy = kind;
    notifyListeners();
    try {
      switch (kind) {
        case PermissionKind.systemAudio:
          if (await permissions.requestSystemAudio() !=
              PermissionState.granted) {
            await _openSettings(kind);
          }
        case PermissionKind.screenRecording:
          // No prompt API exists for the Screen Recording slot.
          await _openSettings(kind);
        case _ when current == PermissionState.notDetermined:
          final granted = kind == PermissionKind.microphone
              ? await permissions.requestMicrophone()
              : await permissions.requestAccessibility();
          // A declined mic prompt leaves nothing on screen and is never shown again.
          if (!granted && kind == PermissionKind.microphone) {
            await _openSettings(kind);
          }
        case _:
          await _openSettings(kind);
      }
    } catch (e) {
      debugPrint('[PermissionsPanel] grant action failed: $e');
    } finally {
      _busy = null;
      // The OS prompt (when shown) blocked until dismissed; for the Settings
      // path, the refresh on app resume picks up the change later.
      refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// State behind the missing-permission banner:
/// microphone and accessibility only. It re-checks every [pollInterval] while
/// something is missing and stops polling once both are granted.
class PermissionBannerModel extends ChangeNotifier {
  PermissionBannerModel(
    this.permissions, {
    this.pollInterval = const Duration(seconds: 5),
  });
  final SystemPermissions permissions;
  final Duration pollInterval;

  PermissionState _microphone = PermissionState.granted;
  bool _accessibility = true;
  bool _visible = false;
  Timer? _poll;
  final _pending = <Timer>{};
  bool _disposed = false;

  PermissionState get microphone => _microphone;
  bool get accessibility => _accessibility;
  bool get visible => _visible;
  bool get polling => _poll != null;

  Future<void> check() async {
    if (_disposed || !permissions.gated) return;
    try {
      final (mic, ax) = await (
        permissions.checkMicrophone(),
        permissions.checkAccessibility(),
      ).wait;
      if (_disposed) return;
      _microphone = mic;
      _accessibility = ax;
      _visible = bannerVisible(mic, ax);
      _syncPoll(_visible);
      notifyListeners();
    } catch (_) {
      // Keep the last known state.
    }
  }

  void _syncPoll(bool needsPoll) {
    if (needsPoll && _poll == null) {
      _poll = Timer.periodic(pollInterval, (_) => unawaited(check()));
    } else if (!needsPoll && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  void _after(Duration d, FutureOr<void> Function() f) {
    late final Timer t;
    t = Timer(d, () {
      _pending.remove(t);
      if (!_disposed) unawaited(Future.sync(f));
    });
    _pending.add(t);
  }

  /// not-determined: show the OS prompt; if declined, open System Settings
  /// 500 ms later. denied: register with TCC via a request, then open System
  /// Settings. Either way re-check 2 s later.
  Future<void> requestMicrophone() async {
    try {
      switch (_microphone) {
        case PermissionState.notDetermined:
          if (await permissions.requestMicrophone()) {
            unawaited(check());
          } else {
            _after(
              const Duration(milliseconds: 500),
              () => permissions.openSettings(PermissionKind.microphone),
            );
          }
        case PermissionState.denied:
          await permissions.requestMicrophone();
          await permissions.openSettings(PermissionKind.microphone);
        case _:
      }
      _after(const Duration(seconds: 2), check);
    } catch (e) {
      debugPrint('[PermissionBanner] microphone request failed: $e');
    }
  }

  Future<void> requestAccessibility() async {
    try {
      await permissions.openSettings(PermissionKind.accessibility);
      _after(const Duration(seconds: 2), check);
    } catch (e) {
      debugPrint('[PermissionBanner] accessibility request failed: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    for (final t in _pending) {
      t.cancel();
    }
    super.dispose();
  }
}
