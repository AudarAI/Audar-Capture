import 'dart:async';

import 'package:flutter/material.dart';

import '../core/permissions/permission_rules.dart';
import '../l10n/app_localizations.dart';
import '../platform/permission_helper_panel.dart';
import '../platform/system_permissions.dart';
import '../services/permissions/drag_helper.dart';
import '../services/permissions/permissions_controller.dart';

String permissionTitle(AppLocalizations l, PermissionKind k) => switch (k) {
      PermissionKind.microphone => l.permMicrophoneTitle,
      PermissionKind.accessibility => l.permAccessibilityTitle,
      PermissionKind.systemAudio => l.permSystemAudioTitle,
      PermissionKind.screenRecording => l.permScreenRecordingTitle,
    };

String permissionDescription(AppLocalizations l, PermissionKind k) => switch (k) {
      PermissionKind.microphone => l.permMicrophoneDesc,
      PermissionKind.accessibility => l.permAccessibilityDesc,
      PermissionKind.systemAudio => l.permSystemAudioDesc,
      PermissionKind.screenRecording => l.permScreenRecordingDesc,
    };

IconData _icon(PermissionKind k) => switch (k) {
      PermissionKind.microphone => Icons.mic,
      PermissionKind.accessibility => Icons.accessibility,
      PermissionKind.systemAudio => Icons.volume_up,
      PermissionKind.screenRecording => Icons.screen_share,
    };

/// Settings › Permissions: status and action for each macOS privacy slot.
/// Renders nothing where the OS does not gate these.
class PermissionsPanel extends StatefulWidget {
  const PermissionsPanel({
    super.key,
    required this.permissions,
    this.dragHelper,
    this.launchDiagnostics = const NoPermissionHelper(),
  });
  final SystemPermissions permissions;

  /// Shown next to System Settings whenever a row opens it.
  final PermissionDragHelper? dragHelper;
  final LaunchDiagnosticsSource launchDiagnostics;

  @override
  State<PermissionsPanel> createState() => _PermissionsPanelState();
}

class _PermissionsPanelState extends State<PermissionsPanel> {
  late final PermissionsPanelModel _model = PermissionsPanelModel(widget.permissions, onSettingsOpened: _showDragHelper);
  AppLifecycleListener? _lifecycle;
  LaunchDiagnostics? _diagnostics;

  void _showDragHelper(PermissionKind kind) {
    final helper = widget.dragHelper;
    if (helper == null || !mounted) return;
    final l = AppLocalizations.of(context);
    unawaited(helper.show(DragHelperContent(
      kind: kind,
      instruction: l.dragHelperInstruction(l.appTitle, permissionTitle(l, kind)),
      hint: l.dragHelperAfterHint(l.appTitle),
      dragLabel: l.dragHelperDragLabel,
      appName: l.appTitle,
      closeLabel: l.dragHelperClose,
    )));
  }

  @override
  void initState() {
    super.initState();
    if (!widget.permissions.gated) return;
    unawaited(widget.launchDiagnostics.diagnostics().then((d) {
      if (mounted && d != null) setState(() => _diagnostics = d);
    }));
    // Coming back from System Settings re-checks every row.
    _lifecycle = AppLifecycleListener(onResume: _model.refresh);
    _model.refresh();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.permissions.gated) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(height: 32),
        Row(children: [
          Expanded(child: Text(l.permissionsSection, style: theme.textTheme.titleMedium)),
          IconButton(
            key: const Key('permissions-refresh'),
            tooltip: l.permissionsRefresh,
            onPressed: _model.anyLoading ? null : _model.refresh,
            icon: _model.anyLoading
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
          ),
        ]),
        Text(l.permissionsDescription, style: theme.textTheme.bodySmall),
        if (_diagnostics case final d? when d.hasIssues) _DiagnosticsCard(d),
        for (final kind in PermissionKind.values) _PermissionRow(kind: kind, model: _model),
      ]),
    );
  }
}

/// Explains why grants cannot stick for this build (typically a debug run).
class _DiagnosticsCard extends StatelessWidget {
  const _DiagnosticsCard(this.d);
  final LaunchDiagnostics d;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(color: scheme.onTertiaryContainer);
    return Card(
      key: const Key('permission-diagnostics'),
      color: scheme.tertiaryContainer,
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
          Row(children: [
            Icon(Icons.info_outline, size: 18, color: scheme.onTertiaryContainer),
            const SizedBox(width: 6),
            Expanded(child: Text(l.permDiagTitle, style: style.copyWith(fontWeight: FontWeight.w600))),
          ]),
          if (d.responsibleApp case final app?) Text('• ${l.permDiagResponsible(app)}', style: style),
          if (d.sandboxed) Text('• ${l.permDiagSandboxed}', style: style),
          if (d.adHocSigned) Text('• ${l.permDiagAdHoc}', style: style),
          if (d.bundlePath.isNotEmpty)
            SelectableText(l.permDiagBundle(d.bundlePath), style: style.copyWith(fontSize: 12)),
        ]),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.kind, required this.model});
  final PermissionKind kind;
  final PermissionsPanelModel model;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = model.state(kind);
    Widget trailing;
    if (state == null) {
      trailing = const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2));
    } else {
      final (icon, color, label) = switch (state) {
        PermissionState.granted => (Icons.check_circle, Colors.green.shade600, l.permStatusGranted),
        PermissionState.denied || PermissionState.restricted => (Icons.cancel, scheme.error, l.permStatusDenied),
        PermissionState.notDetermined => (Icons.help_outline, Colors.orange.shade700, l.permStatusNotDetermined),
        PermissionState.unknown => (Icons.help_outline, scheme.onSurfaceVariant, l.permStatusUnknown),
      };
      final action = panelAction(kind, state);
      trailing = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(label, key: Key('permission-status-${kind.id}'), style: TextStyle(color: color)),
        if (action != null) ...[
          const SizedBox(width: 12),
          OutlinedButton(
            key: Key('permission-action-${kind.id}'),
            onPressed: model.busy == kind ? null : () => unawaited(model.grant(kind)),
            child: model.busy == kind
                ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(action == PermissionAction.grant ? l.permActionGrant : l.permActionOpenSettings),
          ),
        ],
      ]);
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(_icon(kind)),
      title: Text(permissionTitle(l, kind)),
      subtitle: Text(permissionDescription(l, kind)),
      trailing: trailing,
    );
  }
}

/// Warning shown under every page while the microphone or accessibility
/// permission is missing. Re-checks on resume and every 5 s while visible.
class PermissionBanner extends StatefulWidget {
  const PermissionBanner({super.key, required this.permissions, this.pollInterval = const Duration(seconds: 5)});
  final SystemPermissions permissions;
  final Duration pollInterval;

  @override
  State<PermissionBanner> createState() => _PermissionBannerState();
}

class _PermissionBannerState extends State<PermissionBanner> {
  late final PermissionBannerModel _model = PermissionBannerModel(widget.permissions, pollInterval: widget.pollInterval);
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (!widget.permissions.gated) return;
    void check() => unawaited(_model.check());
    _lifecycle = AppLifecycleListener(onResume: check, onShow: check);
    check();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _model.dispose();
    super.dispose();
  }

  static String _micMessage(AppLocalizations l, String key) => switch (key) {
        'permissions.microphone.notDetermined' => l.bannerMicNotDetermined,
        'permissions.microphone.denied' => l.bannerMicDenied,
        'permissions.microphone.restricted' => l.bannerMicRestricted,
        _ => l.bannerNativeModule,
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          if (!_model.visible) return const SizedBox.shrink();
          final l = AppLocalizations.of(context);
          final scheme = Theme.of(context).colorScheme;
          final mic = micBannerLine(_model.microphone);
          final warning = (mic?.severity ?? BannerSeverity.error) == BannerSeverity.warning;
          final bg = warning ? Colors.orange.shade100 : scheme.errorContainer;
          final fg = warning ? Colors.orange.shade900 : scheme.onErrorContainer;
          Widget line(Key key, IconData icon, String text, String? button, VoidCallback onPressed) => Row(children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w500))),
                if (button != null) TextButton(key: key, onPressed: onPressed, child: Text(button)),
              ]);
          return Material(
            key: const Key('permission-banner'),
            color: bg,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: Icon(Icons.warning_amber_rounded, size: 18, color: fg),
                ),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (mic != null)
                      line(
                          const Key('banner-mic-action'),
                          mic.messageKey.endsWith('restricted') ? Icons.lock : Icons.mic,
                          _micMessage(l, mic.messageKey),
                          switch (mic.buttonKey) {
                            'permissions.microphone.grant' => l.bannerGrant,
                            'permissions.microphone.openSettings' => l.bannerOpenSettings,
                            _ => null,
                          },
                          () => unawaited(_model.requestMicrophone())),
                    if (!_model.accessibility)
                      line(const Key('banner-accessibility-action'), Icons.security_update, l.bannerAccessibility,
                          l.bannerOpenSettings, () => unawaited(_model.requestAccessibility())),
                  ]),
                ),
              ]),
            ),
          );
        },
      );
}
