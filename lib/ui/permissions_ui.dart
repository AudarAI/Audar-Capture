import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/permissions/permission_rules.dart';
import '../l10n/app_localizations.dart';
import '../platform/permission_helper_panel.dart';
import '../platform/system_permissions.dart';
import '../services/permissions/drag_helper.dart';
import '../services/permissions/permissions_controller.dart';
import 'theme/tokens.dart';
import 'widgets/components.dart';

String permissionTitle(AppLocalizations l, PermissionKind k) => switch (k) {
  PermissionKind.microphone => l.permMicrophoneTitle,
  PermissionKind.accessibility => l.permAccessibilityTitle,
  PermissionKind.systemAudio => l.permSystemAudioTitle,
  PermissionKind.screenRecording => l.permScreenRecordingTitle,
};

String permissionDescription(AppLocalizations l, PermissionKind k) =>
    switch (k) {
      PermissionKind.microphone => l.permMicrophoneDesc,
      PermissionKind.accessibility => l.permAccessibilityDesc,
      PermissionKind.systemAudio => l.permSystemAudioDesc,
      PermissionKind.screenRecording => l.permScreenRecordingDesc,
    };

IconData _icon(PermissionKind k) => switch (k) {
  PermissionKind.microphone => Icons.mic_none_rounded,
  PermissionKind.accessibility => Icons.accessibility_new_rounded,
  PermissionKind.systemAudio => Icons.volume_up_outlined,
  PermissionKind.screenRecording => Icons.screenshot_monitor_outlined,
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
  late final PermissionsPanelModel _model = PermissionsPanelModel(
    widget.permissions,
    onSettingsOpened: _showDragHelper,
  );
  AppLifecycleListener? _lifecycle;
  LaunchDiagnostics? _diagnostics;

  void _showDragHelper(PermissionKind kind) {
    final helper = widget.dragHelper;
    if (helper == null || !mounted) return;
    final l = AppLocalizations.of(context);
    unawaited(
      helper.show(
        DragHelperContent(
          kind: kind,
          instruction: l.dragHelperInstruction(
            l.appTitle,
            permissionTitle(l, kind),
          ),
          hint: l.dragHelperAfterHint(l.appTitle),
          dragLabel: l.dragHelperDragLabel,
          appName: l.appTitle,
          closeLabel: l.dragHelperClose,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (!widget.permissions.gated) return;
    unawaited(
      widget.launchDiagnostics.diagnostics().then((d) {
        if (mounted && d != null) setState(() => _diagnostics = d);
      }),
    );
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
    final c = AudarColors.of(context);
    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupLabel(
            l.permissionsSection,
            description: l.permissionsDescription,
            trailing: IconButton(
              key: const Key('permissions-refresh'),
              tooltip: l.permissionsRefresh,
              onPressed: _model.anyLoading ? null : _model.refresh,
              icon: _model.anyLoading
                  ? SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.muted,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
            ),
          ),
          if (_diagnostics case final d? when d.hasIssues) _DiagnosticsCard(d),
          SettingsCard(
            children: [
              for (final kind in PermissionKind.values)
                _PermissionRow(kind: kind, model: _model),
            ],
          ),
        ],
      ),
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
    final c = AudarColors.of(context);
    final style = TextStyle(
      color: c.muted,
      fontSize: AudarTokens.fsSm + 0.5,
      height: 1.5,
    );
    Widget bullet(String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 8),
          child: Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(color: c.muted2, shape: BoxShape.circle),
          ),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    );
    return Container(
      key: const Key('permission-diagnostics'),
      margin: const EdgeInsets.only(bottom: AudarTokens.s3),
      padding: const EdgeInsets.all(AudarTokens.s4),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: c.warnBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.info_outline_rounded, size: 16, color: c.warn),
          ),
          const SizedBox(width: AudarTokens.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l.permDiagTitle,
                    style: style.copyWith(
                      fontSize: AudarTokens.fsBase,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                if (d.responsibleApp case final app?)
                  bullet(l.permDiagResponsible(app)),
                if (d.sandboxed) bullet(l.permDiagSandboxed),
                if (d.adHocSigned) bullet(l.permDiagAdHoc),
                if (d.bundlePath.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: c.bg2,
                      borderRadius: BorderRadius.circular(
                        AudarTokens.radiusChip,
                      ),
                    ),
                    child: SelectableText(
                      l.permDiagBundle(d.bundlePath),
                      style: TextStyle(
                        fontSize: AudarTokens.fsSm,
                        color: c.muted,
                        fontFamily: AudarTokens.mono,
                        fontFamilyFallback: AudarTokens.monoFallback,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
    final c = AudarColors.of(context);
    final state = model.state(kind);
    Widget trailing;
    if (state == null) {
      trailing = SizedBox.square(
        dimension: 14,
        child: CircularProgressIndicator(strokeWidth: 2, color: c.muted),
      );
    } else {
      final (color, label) = switch (state) {
        PermissionState.granted => (c.ok, l.permStatusGranted),
        PermissionState.denied ||
        PermissionState.restricted => (c.danger, l.permStatusDenied),
        PermissionState.notDetermined => (c.warn, l.permStatusNotDetermined),
        PermissionState.unknown => (c.muted, l.permStatusUnknown),
      };
      final action = panelAction(kind, state);
      // Actions sit in a fixed column so every status pill lines up.
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusPill(
            color: color,
            label: label,
            labelKey: Key('permission-status-${kind.id}'),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 200,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: action == null
                  ? null
                  : OutlinedButton(
                      key: Key('permission-action-${kind.id}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: model.busy == kind
                          ? null
                          : () => unawaited(model.grant(kind)),
                      child: model.busy == kind
                          ? SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.muted,
                              ),
                            )
                          : Text(
                              action == PermissionAction.grant
                                  ? l.permActionGrant
                                  : l.permActionOpenSettings,
                              maxLines: 1,
                              softWrap: false,
                            ),
                    ),
            ),
          ),
        ],
      );
    }
    return SettingsRow(
      leading: IconTile(_icon(kind), size: 34),
      title: permissionTitle(l, kind),
      description: permissionDescription(l, kind),
      control: trailing,
    );
  }
}

/// Warning shown under every page while the microphone or accessibility
/// permission is missing. Re-checks on resume and every 5 s while visible.
class PermissionBanner extends StatefulWidget {
  const PermissionBanner({
    super.key,
    required this.permissions,
    this.pollInterval = const Duration(seconds: 5),
    this.collapsed = false,
    this.onExpand,
  });
  final SystemPermissions permissions;
  final Duration pollInterval;

  /// The sidebar is a rail: show one icon that expands it.
  final bool collapsed;
  final VoidCallback? onExpand;

  @override
  State<PermissionBanner> createState() => _PermissionBannerState();
}

class _PermissionBannerState extends State<PermissionBanner> {
  late final PermissionBannerModel _model = PermissionBannerModel(
    widget.permissions,
    pollInterval: widget.pollInterval,
  );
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
      final c = AudarColors.of(context);
      final mic = micBannerLine(_model.microphone);
      final micTone =
          (mic?.severity ?? BannerSeverity.error) == BannerSeverity.warning
          ? NoticeTone.warning
          : NoticeTone.danger;
      if (widget.collapsed) {
        final (fg, bg, _) = AudarNotice.toneStyle(c, micTone);
        return Center(
          child: Tooltip(
            message: l.setupTitle,
            child: IconButton(
              key: const Key('permission-banner'),
              onPressed: widget.onExpand,
              style: IconButton.styleFrom(backgroundColor: bg),
              icon: Icon(LucideIcons.circleAlert, size: 18, color: fg),
            ),
          ),
        );
      }
      Widget row({
        required NoticeTone tone,
        required IconData icon,
        required String message,
        Widget? action,
      }) {
        final (fg, bg, _) = AudarNotice.toneStyle(c, tone);
        // The action sits under the whole row so its label never wraps.
        return Padding(
          padding: const EdgeInsets.only(top: AudarTokens.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, size: 13, color: fg),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        message,
                        style: TextStyle(
                          fontSize: AudarTokens.fsSm,
                          height: 1.4,
                          color: c.ink2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (action != null)
                Padding(
                  padding: const EdgeInsets.only(top: AudarTokens.s2),
                  child: action,
                ),
            ],
          ),
        );
      }

      final micButton = switch (mic?.buttonKey) {
        'permissions.microphone.grant' => l.bannerGrant,
        'permissions.microphone.openSettings' => l.bannerOpenSettings,
        _ => null,
      };
      // A setup checklist at the foot of the sidebar, not a strip under every
      // page. The bar shows how many of the two required permissions are done.
      final done = (mic == null ? 1 : 0) + (_model.accessibility ? 1 : 0);
      return Container(
        key: const Key('permission-banner'),
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        decoration: BoxDecoration(
          color: c.bg,
          border: Border.all(color: c.hairline),
          borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: c.shadow.a * 0.5),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.setupTitle,
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: done / 2),
                  duration: AudarTokens.slow,
                  curve: AudarTokens.ease,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 5,
                    color: c.ink,
                    backgroundColor: c.panel2,
                  ),
                ),
              ),
              if (mic != null)
                row(
                  tone: micTone,
                  icon: mic.messageKey.endsWith('restricted')
                      ? LucideIcons.lock
                      : LucideIcons.mic,
                  message: _micMessage(l, mic.messageKey),
                  action: micButton == null
                      ? null
                      : CompactButton(
                          key: const Key('banner-mic-action'),
                          label: micButton,
                          primary: true,
                          onPressed: () =>
                              unawaited(_model.requestMicrophone()),
                        ),
                ),
              if (!_model.accessibility)
                row(
                  tone: NoticeTone.warning,
                  icon: LucideIcons.accessibility,
                  message: l.bannerAccessibility,
                  action: CompactButton(
                    key: const Key('banner-accessibility-action'),
                    label: l.bannerOpenSettings,
                    onPressed: () => unawaited(_model.requestAccessibility()),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
