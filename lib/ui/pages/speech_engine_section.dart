import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/platform_services.dart';
import '../../services/edge/edge_hub.dart';
import '../../services/edge/edge_model_manager.dart';
import '../../services/edge/speaker_model_manager.dart';
import '../../services/stt/edge_stt_session.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Sizes the way Finder shows them (1 GB = 10⁹ bytes).
String formatBytes(num bytes) {
  if (bytes >= 1e9) return '${(bytes / 1e9).toStringAsFixed(1)} GB';
  if (bytes >= 1e6) {
    return '${(bytes / 1e6).toStringAsFixed(bytes >= 1e8 ? 0 : 1)} MB';
  }
  if (bytes >= 1e3) return '${(bytes / 1e3).toStringAsFixed(0)} KB';
  return '${bytes.toInt()} B';
}

/// Size of the model download when nothing is known yet (before the Hub
/// answers): the current snapshot is 1.89 GB.
const _modelBytesHint = 1890000000;

/// Settings › Speech engine: Audar Cloud or the on-device model, and
/// everything about installing and running that model.
class SpeechEngineSection extends StatelessWidget {
  const SpeechEngineSection({
    super.key,
    required this.settings,
    required this.edge,
    this.speakers,
    this.opener = const SystemUrlOpener(),
    this.fileDialogs = const NativeFileDialogs(),
  });

  final SettingsRepository settings;
  final EdgeModelManager edge;

  /// Speaker labels for on-device meetings; shown once the model is installed.
  final SpeakerModelManager? speakers;
  final UrlOpener opener;
  final FileDialogs fileDialogs;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([settings, edge]),
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final local = settings.speechEngine == 'edge';
      final unsupported = edge.phase == EdgePhase.unsupported;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupLabel(l.seTitle, description: l.seSubtitle),
          SettingsCard(
            margin: const EdgeInsets.only(bottom: AudarTokens.s3),
            children: [
              _EngineOption(
                key: const Key('engine-cloud'),
                icon: LucideIcons.cloud,
                title: l.seCloud,
                description: l.seCloudHint,
                selected: !local,
                onTap: () => settings.speechEngine = 'cloud',
              ),
              _EngineOption(
                key: const Key('engine-local'),
                icon: LucideIcons.laptop,
                title: l.seLocal,
                badge: l.sePrivate,
                description: unsupported ? l.seLocalUnsupported : l.seLocalHint,
                selected: local,
                onTap: unsupported
                    ? null
                    : () => unawaited(_chooseLocal(context)),
              ),
            ],
          ),
          if (!unsupported)
            _ModelCard(
              settings: settings,
              edge: edge,
              opener: opener,
              fileDialogs: fileDialogs,
            ),
          if (!unsupported && edge.isInstalled && speakers != null)
            _SpeakerCard(speakers: speakers!, opener: opener),
          Padding(
            padding: const EdgeInsets.only(
              left: 2,
              top: AudarTokens.s1,
              bottom: AudarTokens.s8,
            ),
            child: Text(
              l.seLocalScope,
              style: TextStyle(
                fontSize: AudarTokens.fsSm,
                color: AudarColors.of(context).muted,
                height: 1.45,
              ),
            ),
          ),
        ],
      );
    },
  );

  /// Choosing "On this Mac" before the model is installed asks to install it.
  Future<void> _chooseLocal(BuildContext context) async {
    if (edge.isInstalled ||
        const {
          EdgePhase.downloading,
          EdgePhase.paused,
          EdgePhase.settingUp,
          EdgePhase.failed,
        }.contains(edge.phase)) {
      settings.speechEngine = 'edge';
      return;
    }
    if (await confirmEdgeInstall(context, opener: opener) && context.mounted) {
      settings.speechEngine = 'edge';
      unawaited(edge.install());
    }
  }
}

/// Asks before a 3 GB download, with the licence to accept.
Future<bool> confirmEdgeInstall(
  BuildContext context, {
  UrlOpener opener = const SystemUrlOpener(),
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _InstallDialog(opener: opener),
  );
  return ok ?? false;
}

class _InstallDialog extends StatefulWidget {
  const _InstallDialog({required this.opener});
  final UrlOpener opener;

  @override
  State<_InstallDialog> createState() => _InstallDialogState();
}

class _InstallDialogState extends State<_InstallDialog> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final body = TextStyle(
      fontSize: AudarTokens.fsBase,
      color: c.ink2,
      height: 1.5,
    );
    return AlertDialog(
      title: Text(l.edgeInstallTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.edgeInstallMessage(
                formatBytes(_modelBytesHint),
                formatBytes(EdgeModelManager.runtimeBytes),
              ),
              style: body,
            ),
            const SizedBox(height: AudarTokens.s3),
            Text(l.edgeInstallTime, style: body.copyWith(color: c.muted)),
            const SizedBox(height: AudarTokens.s4),
            InkWell(
              key: const Key('edge-license-agree'),
              borderRadius: BorderRadius.circular(AudarTokens.radiusChip),
              onTap: () => setState(() => _agreed = !_agreed),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 20,
                      child: Checkbox(
                        value: _agreed,
                        onChanged: (v) => setState(() => _agreed = v ?? false),
                      ),
                    ),
                    const SizedBox(width: AudarTokens.s2 + 2),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: '${l.edgeLicenseAgree} ',
                          style: body.copyWith(color: c.ink),
                          children: [
                            TextSpan(
                              text: l.edgeLicenseRead,
                              style: TextStyle(
                                color: c.accent,
                                decoration: TextDecoration.underline,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () => unawaited(
                                  widget.opener.open(Uri.parse(edgeLicenseUrl)),
                                ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.edgeCancel),
        ),
        FilledButton(
          key: const Key('edge-install-confirm'),
          onPressed: _agreed ? () => Navigator.pop(context, true) : null,
          child: Text(l.edgeInstallConfirm),
        ),
      ],
    );
  }
}

/// A selectable engine row with a radio mark.
class _EngineOption extends StatelessWidget {
  const _EngineOption({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback? onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.panelHover,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AudarTokens.s5,
            vertical: 16,
          ),
          child: Row(
            children: [
              IconTile(icon, size: 34),
              const SizedBox(width: AudarTokens.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: AudarTokens.fsMd,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.15,
                            color: c.ink,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: AudarTokens.s2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.okBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.shieldCheck,
                                  size: 12,
                                  color: c.ok,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  badge!,
                                  style: TextStyle(
                                    fontSize: AudarTokens.fsXs,
                                    fontWeight: FontWeight.w600,
                                    color: c.ok,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: AudarTokens.fsBase,
                        color: c.muted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AudarTokens.s6),
              _Radio(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return AnimatedContainer(
      duration: AudarTokens.state,
      curve: AudarTokens.ease,
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? c.accent : Colors.transparent,
        border: Border.all(
          color: selected ? c.accent : c.hairlineStrong,
          width: 1.5,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: c.onAccent,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}

/// The model itself: status, install progress, options and management.
class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.settings,
    required this.edge,
    required this.opener,
    required this.fileDialogs,
  });

  final SettingsRepository settings;
  final EdgeModelManager edge;
  final UrlOpener opener;
  final FileDialogs fileDialogs;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final p = edge.phase;
    final (Color dot, String status) = switch (p) {
      EdgePhase.checking => (c.muted2, l.edgeStatusStopped),
      EdgePhase.unsupported => (c.muted2, l.edgeStatusUnsupported),
      EdgePhase.notInstalled => (c.muted2, l.edgeStatusNotInstalled),
      EdgePhase.downloading => (c.info, l.edgeStatusDownloading),
      EdgePhase.paused => (c.warn, l.edgeStatusPaused),
      EdgePhase.settingUp => (c.info, l.edgeStatusSettingUp),
      EdgePhase.stopped => (c.muted2, l.edgeStatusStopped),
      EdgePhase.starting => (c.info, l.edgeStatusStarting),
      EdgePhase.ready => (c.ok, l.edgeStatusReady),
      EdgePhase.failed => (c.danger, l.edgeStatusFailed),
    };
    final size = edge.totalBytes > 0
        ? edge.totalBytes
        : (edge.installed?.totalBytes ?? _modelBytesHint);
    final installed = edge.isInstalled;
    return SettingsCard(
      margin: const EdgeInsets.only(bottom: AudarTokens.s2),
      children: [
        SettingsRow(
          key: const Key('edge-model'),
          leading: IconTile(
            LucideIcons.audioLines,
            size: 34,
            color: c.ink,
            background: c.panel2,
          ),
          title: edgeModelName,
          description: l.edgeModelMeta(formatBytes(size)),
          control: StatusPill(
            color: dot,
            label: status,
            labelKey: const Key('edge-status'),
          ),
          child: _body(context, l, c),
        ),
        if (installed) ..._options(context, l),
        if (installed) _footer(context, l, c),
      ],
    );
  }

  Widget? _body(BuildContext context, AppLocalizations l, AudarColors c) {
    final p = edge.phase;
    final updating =
        edge.isInstalled &&
        (p == EdgePhase.downloading || p == EdgePhase.settingUp);
    switch (p) {
      case EdgePhase.checking:
      case EdgePhase.unsupported:
        return null;
      case EdgePhase.notInstalled:
        return _NotInstalled(
          edge: edge,
          onInstall: () => unawaited(_install(context)),
          onDetails: _details,
        );
      case EdgePhase.downloading:
      case EdgePhase.paused:
        return _Progress(edge: edge, update: updating);
      case EdgePhase.settingUp:
        return _Progress(edge: edge, update: updating);
      case EdgePhase.starting:
        return _Line(
          spinner: true,
          text: '${l.edgeStep(3)} · ${l.edgeStepLoad}',
          hint: l.edgeLoadingHint,
        );
      case EdgePhase.ready:
        return _Line(
          icon: LucideIcons.circleCheck,
          iconColor: c.ok,
          text: settings.speechEngine == 'edge'
              ? l.edgeReadyActive
              : l.edgeReadyInactive,
          trailing: CompactButton(
            key: const Key('edge-unload'),
            label: l.edgeUnload,
            onPressed: () => unawaited(edge.stop()),
          ),
        );
      case EdgePhase.stopped:
        return _Line(
          icon: LucideIcons.circlePause,
          iconColor: c.muted,
          text: l.edgeStoppedHint,
          trailing: CompactButton(
            key: const Key('edge-load'),
            label: l.edgeLoad,
            onPressed: () =>
                unawaited(edge.start().then((_) {}, onError: (_) {})),
          ),
        );
      case EdgePhase.failed:
        return _Failure(edge: edge);
    }
  }

  void _details() => unawaited(opener.open(Uri.parse(edgeModelPage)));

  Future<void> _install(BuildContext context) async {
    if (!await confirmEdgeInstall(context, opener: opener)) return;
    settings.speechEngine = 'edge';
    unawaited(edge.install());
  }

  List<Widget> _options(BuildContext context, AppLocalizations l) => [
    SettingsRow(
      title: l.edgeLanguage,
      description: l.edgeLanguageHint,
      control: AudarDropdown<String>(
        dropdownKey: const Key('edge-mode'),
        value: settings.edgeMode,
        onChanged: (v) => settings.edgeMode = v ?? 'auto',
        items: [
          DropdownMenuItem(value: 'auto', child: Text(l.edgeModeAuto)),
          DropdownMenuItem(value: 'ar', child: Text(l.edgeModeAr)),
          DropdownMenuItem(value: 'en', child: Text(l.edgeModeEn)),
          DropdownMenuItem(value: 'emirati', child: Text(l.edgeModeGulf)),
        ],
      ),
    ),
    SettingsRow(
      title: l.edgeQuality,
      description: l.edgeQualityHint,
      control: SegmentedPills<String>(
        key: const Key('edge-quality'),
        segments: [('best', l.edgeQualityBest), ('fast', l.edgeQualityFast)],
        selected: settings.edgeQuality,
        onChanged: (v) => settings.edgeQuality = v,
      ),
    ),
    SettingsRow(
      key: const Key('edge-fallback'),
      title: l.edgeFallback,
      description: l.edgeFallbackHint,
      onTap: () => settings.edgeCloudFallback = !settings.edgeCloudFallback,
      control: AudarSwitch(
        value: settings.edgeCloudFallback,
        onChanged: (v) => settings.edgeCloudFallback = v,
      ),
    ),
    _TryIt(settings: settings, edge: edge, fileDialogs: fileDialogs),
  ];

  Widget _footer(BuildContext context, AppLocalizations l, AudarColors c) {
    final snap = edge.installed!;
    final facts = [
      l.edgeVersion(snap.shortRevision),
      if (edge.diskBytes != null && edge.diskBytes! > 0)
        l.edgeOnDisk(formatBytes(edge.diskBytes!)),
      if (edge.memoryGib != null && edge.phase == EdgePhase.ready)
        l.edgeMemory('${edge.memoryGib!.toStringAsFixed(1)} GB'),
    ];
    final update = edge.update;
    final busy =
        edge.phase == EdgePhase.downloading ||
        edge.phase == EdgePhase.settingUp;
    final checked = edge.lastUpdateCheck != null && update == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AudarTokens.s5,
        14,
        AudarTokens.s5,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (update != null && !busy)
            Padding(
              padding: const EdgeInsets.only(bottom: AudarTokens.s3),
              child: AudarNotice(
                dense: true,
                icon: LucideIcons.download,
                message: l.edgeUpdateAvailable,
                actions: [
                  CompactButton(
                    key: const Key('edge-update'),
                    primary: true,
                    label: l.edgeUpdate(formatBytes(edge.updateBytes)),
                    onPressed: () => unawaited(edge.installUpdate()),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  facts.join('  ·  '),
                  key: const Key('edge-facts'),
                  style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
                ),
              ),
              Wrap(
                spacing: AudarTokens.s1,
                children: [
                  TextButton(
                    key: const Key('edge-check-updates'),
                    onPressed: edge.checkingForUpdate || busy
                        ? null
                        : () => unawaited(edge.checkForUpdate()),
                    child: Text(
                      edge.checkingForUpdate
                          ? l.edgeChecking
                          : checked
                          ? l.edgeUpToDate
                          : l.edgeCheckUpdates,
                    ),
                  ),
                  TextButton(
                    key: const Key('edge-reveal'),
                    onPressed: () => unawaited(edge.reveal()),
                    child: Text(l.edgeShowInFinder),
                  ),
                  TextButton(
                    key: const Key('edge-remove'),
                    style: TextButton.styleFrom(foregroundColor: c.danger),
                    onPressed: busy ? null : () => unawaited(_remove(context)),
                    child: Text(l.edgeRemove),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.edgeRemoveTitle),
        content: SizedBox(
          width: 380,
          child: Text(l.edgeRemoveMessage(formatBytes(edge.diskBytes ?? 0))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.edgeCancel),
          ),
          FilledButton(
            key: const Key('edge-remove-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.edgeRemoveConfirm),
          ),
        ],
      ),
    );
    if (ok != true) return;
    settings.speechEngine = 'cloud';
    await edge.remove();
  }
}

class _NotInstalled extends StatelessWidget {
  const _NotInstalled({
    required this.edge,
    required this.onInstall,
    required this.onDetails,
  });
  final EdgeModelManager edge;
  final VoidCallback onInstall;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final r = edge.requirements;
    final need = _modelBytesHint + EdgeModelManager.runtimeBytes + 300000000;
    Widget check(bool ok, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? LucideIcons.check : LucideIcons.triangleAlert,
          size: 14,
          color: ok ? c.ok : c.warn,
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: AudarTokens.fsSm, color: c.ink2),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r != null)
          Wrap(
            spacing: AudarTokens.s4,
            runSpacing: AudarTokens.s1,
            children: [
              check(r.appleSilicon, l.edgeCheckChip),
              if (r.memoryBytes > 0)
                check(r.enoughMemory, l.edgeCheckMemory(_gib(r.memoryBytes))),
              if (r.freeBytes > 0)
                check(
                  r.freeBytes > need,
                  l.edgeCheckDisk(formatBytes(r.freeBytes)),
                ),
            ],
          ),
        const SizedBox(height: AudarTokens.s2),
        Text(
          l.edgeNeeds(formatBytes(need)),
          style: TextStyle(
            fontSize: AudarTokens.fsSm,
            color: c.muted,
            height: 1.45,
          ),
        ),
        if (r != null && !r.enoughMemory)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.edgeLowMemory,
              style: TextStyle(
                fontSize: AudarTokens.fsSm,
                color: c.warn,
                height: 1.45,
              ),
            ),
          ),
        const SizedBox(height: AudarTokens.s3),
        Row(
          children: [
            FilledButton.icon(
              key: const Key('edge-download'),
              onPressed: onInstall,
              icon: const Icon(LucideIcons.download, size: 16),
              label: Text(l.edgeDownload),
            ),
            const SizedBox(width: AudarTokens.s2),
            TextButton(
              key: const Key('edge-details'),
              onPressed: onDetails,
              child: Text(l.edgeDetails),
            ),
          ],
        ),
      ],
    );
  }

  static String _gib(int bytes) =>
      '${(bytes / (1024 * 1024 * 1024)).round()} GB';
}

class _Progress extends StatelessWidget {
  const _Progress({required this.edge, required this.update});
  final EdgeModelManager edge;
  final bool update;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final p = edge.phase;
    final String title, detail;
    double? value;
    final List<Widget> actions;
    if (p == EdgePhase.settingUp) {
      title = '${l.edgeStep(2)} · ${l.edgeStepSetup}';
      final pkg = edge.stageDetail;
      detail = switch (edge.stage) {
        'tool' => l.edgeSetupTool,
        'python' => l.edgeSetupPython,
        'packages' =>
          pkg != null ? l.edgeSetupPackage(pkg) : l.edgeSetupPackages,
        'check' => l.edgeSetupCheck,
        _ => l.edgeSetupFinish,
      };
      value = edge.stage == 'packages' ? edge.stageFraction : null;
      actions = [
        CompactButton(
          key: const Key('edge-cancel'),
          label: l.edgeCancel,
          onPressed: () => unawaited(edge.cancelInstall()),
        ),
      ];
    } else {
      title = '${l.edgeStep(1)} · ${l.edgeStepDownload}';
      final total = edge.totalBytes;
      value = total > 0 ? edge.doneBytes / total : null;
      if (total == 0) {
        detail = l.edgeStarting;
      } else {
        final parts = [
          l.edgeProgress(formatBytes(edge.doneBytes), formatBytes(total)),
        ];
        if (p == EdgePhase.downloading) {
          if (edge.bytesPerSecond > 0) {
            parts.add(l.edgeSpeed(formatBytes(edge.bytesPerSecond)));
          }
          final eta = edge.eta;
          if (eta != null) {
            parts.add(
              eta.inSeconds < 60
                  ? l.edgeEtaSeconds
                  : l.edgeEtaMinutes((eta.inSeconds / 60).ceil()),
            );
          }
        } else {
          parts.add(l.edgePausedHint);
        }
        detail = parts.join('  ·  ');
      }
      actions = [
        if (p == EdgePhase.downloading)
          CompactButton(
            key: const Key('edge-pause'),
            label: l.edgePause,
            onPressed: edge.pause,
          )
        else
          CompactButton(
            key: const Key('edge-resume'),
            primary: true,
            label: l.edgeResume,
            onPressed: () => unawaited(edge.install()),
          ),
        CompactButton(
          key: const Key('edge-cancel'),
          label: l.edgeCancel,
          onPressed: () => unawaited(edge.cancelInstall()),
        ),
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
            ),
            Wrap(spacing: AudarTokens.s2, children: actions),
          ],
        ),
        const SizedBox(height: AudarTokens.s3),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            key: const Key('edge-progress'),
            value: value,
            minHeight: 6,
            backgroundColor: c.panel2,
            color: p == EdgePhase.paused ? c.muted2 : c.accent,
          ),
        ),
        const SizedBox(height: AudarTokens.s2),
        Text(
          detail,
          key: const Key('edge-progress-detail'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.text,
    this.icon,
    this.iconColor,
    this.spinner = false,
    this.hint,
    this.trailing,
  });
  final String text;
  final IconData? icon;
  final Color? iconColor;
  final bool spinner;
  final String? hint;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Row(
      children: [
        if (spinner)
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.ink2),
          )
        else if (icon != null)
          Icon(icon, size: 16, color: iconColor ?? c.ink2),
        const SizedBox(width: AudarTokens.s2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    hint!,
                    style: TextStyle(
                      fontSize: AudarTokens.fsSm,
                      color: c.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Speaker labels: tells people apart in meetings transcribed on this Mac.
class _SpeakerCard extends StatelessWidget {
  const _SpeakerCard({required this.speakers, required this.opener});
  final SpeakerModelManager speakers;
  final UrlOpener opener;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: speakers,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final c = AudarColors.of(context);
      final (Color dot, String status) = switch (speakers.phase) {
        SpeakerPhase.needsEdge ||
        SpeakerPhase.notInstalled => (c.muted2, l.edgeStatusNotInstalled),
        SpeakerPhase.installing => (c.info, l.edgeStatusSettingUp),
        SpeakerPhase.ready || SpeakerPhase.running => (c.ok, l.edgeStatusReady),
        SpeakerPhase.starting => (c.info, l.edgeStatusStarting),
        SpeakerPhase.failed => (c.danger, l.edgeStatusFailed),
      };
      return SettingsCard(
        margin: const EdgeInsets.only(bottom: AudarTokens.s2),
        children: [
          SettingsRow(
            key: const Key('speaker-model'),
            leading: IconTile(
              LucideIcons.users,
              size: 34,
              color: c.ink,
              background: c.panel2,
            ),
            title: l.spkTitle,
            description: l.spkDesc(speakerModelName),
            control: StatusPill(
              color: dot,
              label: status,
              labelKey: const Key('speaker-status'),
            ),
            child: _body(context, l, c),
          ),
        ],
      );
    },
  );

  Widget _body(BuildContext context, AppLocalizations l, AudarColors c) {
    switch (speakers.phase) {
      case SpeakerPhase.needsEdge:
        return _Line(
          icon: LucideIcons.info,
          iconColor: c.muted,
          text: l.spkNeedsEdge,
        );
      case SpeakerPhase.notInstalled:
        return _Line(
          icon: LucideIcons.hardDriveDownload,
          iconColor: c.muted,
          text: l.spkSize(
            formatBytes(speakerDownloadBytes),
            formatBytes(speakerInstallBytes),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CompactButton(
                label: l.edgeDetails,
                onPressed: () =>
                    unawaited(opener.open(Uri.parse(speakerModelPage))),
              ),
              const SizedBox(width: 6),
              CompactButton(
                key: const Key('speaker-install'),
                primary: true,
                label: l.spkInstall,
                onPressed: () => unawaited(speakers.install()),
              ),
            ],
          ),
        );
      case SpeakerPhase.installing:
        final stage = switch (speakers.stage) {
          'packages' => l.spkStagePackages,
          'convert' => l.spkStageConvert,
          'check' => l.spkStageCheck,
          _ => l.spkStageDownload,
        };
        final downloading =
            speakers.stage == 'download' && speakers.totalBytes > 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Line(
              spinner: true,
              text: downloading
                  ? '$stage · ${l.edgeProgress(formatBytes(speakers.doneBytes), formatBytes(speakers.totalBytes))}'
                  : stage,
              trailing: CompactButton(
                key: const Key('speaker-cancel'),
                label: l.edgeCancel,
                onPressed: speakers.cancelInstall,
              ),
            ),
            if (downloading) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                minHeight: 3,
                value: speakers.doneBytes / speakers.totalBytes,
                borderRadius: BorderRadius.circular(2),
              ),
            ],
          ],
        );
      case SpeakerPhase.ready:
      case SpeakerPhase.running:
        return _Line(
          icon: LucideIcons.circleCheck,
          iconColor: c.ok,
          text: speakers.phase == SpeakerPhase.running
              ? l.spkRunning
              : l.spkReady,
          trailing: CompactButton(
            key: const Key('speaker-remove'),
            label: l.spkRemove,
            onPressed: speakers.phase == SpeakerPhase.running
                ? null
                : () => unawaited(_remove(context)),
          ),
        );
      case SpeakerPhase.starting:
        return _Line(spinner: true, text: l.spkStarting);
      case SpeakerPhase.failed:
        final (_, message) = edgeFailureTexts(l, speakers.failure?.failure);
        final f = speakers.failure?.failure;
        return AudarNotice(
          key: const Key('speaker-failure'),
          tone: NoticeTone.danger,
          icon: LucideIcons.circleAlert,
          title: speakers.failedDuring == SpeakerPhase.starting
              ? l.spkFailedStart
              : l.spkFailedInstall,
          message: message,
          actions: [
            if (f != EdgeFailure.network && f != EdgeFailure.diskFull)
              CompactButton(
                label: l.edgeViewLog,
                onPressed: () => unawaited(speakers.openLog()),
              ),
            CompactButton(
              key: const Key('speaker-retry'),
              primary: true,
              label: l.edgeRetry,
              onPressed: () => unawaited(speakers.retry()),
            ),
          ],
        );
    }
  }

  Future<void> _remove(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.spkRemoveTitle),
        content: SizedBox(
          width: 380,
          child: Text(l.spkRemoveMessage(formatBytes(speakerInstallBytes))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('speaker-remove-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.edgeRemoveConfirm),
          ),
        ],
      ),
    );
    if (ok ?? false) await speakers.remove();
  }
}

/// Title and message for a failed install, load or check.
(String, String) edgeFailureTexts(AppLocalizations l, EdgeFailure? f) =>
    switch (f) {
      EdgeFailure.network => (l.edgeErrNetworkTitle, l.edgeErrNetwork),
      EdgeFailure.unavailable => (
        l.edgeErrUnavailableTitle,
        l.edgeErrUnavailable,
      ),
      EdgeFailure.integrity => (l.edgeErrIntegrityTitle, l.edgeErrIntegrity),
      EdgeFailure.diskFull => (l.edgeErrDiskTitle, l.edgeErrDisk),
      EdgeFailure.runtime => (l.edgeErrRuntimeTitle, l.edgeErrRuntime),
      EdgeFailure.server => (l.edgeErrServerTitle, l.edgeErrServer),
      _ => (l.edgeErrUnknownTitle, l.edgeErrUnknown),
    };

class _Failure extends StatelessWidget {
  const _Failure({required this.edge});
  final EdgeModelManager edge;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final (title, message) = edgeFailureTexts(l, edge.failure?.failure);
    final hasLog =
        edge.failure?.failure != EdgeFailure.network &&
        edge.failure?.failure != EdgeFailure.diskFull;
    return AudarNotice(
      key: const Key('edge-failure'),
      tone: NoticeTone.danger,
      icon: LucideIcons.circleAlert,
      title: title,
      message: message,
      actions: [
        if (hasLog)
          CompactButton(
            key: const Key('edge-log'),
            label: l.edgeViewLog,
            onPressed: () => unawaited(edge.openLog()),
          ),
        CompactButton(
          key: const Key('edge-retry'),
          primary: true,
          label: l.edgeRetry,
          onPressed: () => unawaited(edge.retry()),
        ),
        if (edge.failedDuring != EdgePhase.starting)
          CompactButton(
            key: const Key('edge-cancel'),
            label: l.edgeCancel,
            onPressed: () => unawaited(edge.cancelInstall()),
          ),
      ],
    );
  }
}

/// Transcribe a file with the loaded model, to see it work.
class _TryIt extends StatefulWidget {
  const _TryIt({
    required this.settings,
    required this.edge,
    required this.fileDialogs,
  });
  final SettingsRepository settings;
  final EdgeModelManager edge;
  final FileDialogs fileDialogs;

  @override
  State<_TryIt> createState() => _TryItState();
}

class _TryItState extends State<_TryIt> {
  bool _busy = false;
  String? _result;
  bool _error = false;

  Future<void> _pick() async {
    final l = AppLocalizations.of(context);
    final path = await widget.fileDialogs.openFile(
      label: l.edgeTryFileTypes,
      extensions: const ['wav', 'flac'],
    );
    if (path == null || !mounted) return;
    setState(() {
      _busy = true;
      _result = null;
      _error = false;
    });
    try {
      final base = await widget.edge.ensureRunning();
      final text = await edgeTranscribeFile(
        base,
        File(path),
        EdgeSttOptions(
          mode: widget.settings.edgeMode,
          beams: widget.settings.edgeQuality == 'fast' ? 1 : 4,
        ),
      );
      if (mounted) setState(() => _result = text);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final ready =
        widget.edge.phase == EdgePhase.ready ||
        widget.edge.phase == EdgePhase.stopped;
    final result = _result;
    return SettingsRow(
      key: const Key('edge-try'),
      title: l.edgeTry,
      description: l.edgeTryHint,
      control: _busy
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: c.ink2,
                  ),
                ),
                const SizedBox(width: AudarTokens.s2),
                Text(
                  l.edgeTryWorking,
                  style: TextStyle(fontSize: AudarTokens.fsSm, color: c.muted),
                ),
              ],
            )
          : CompactButton(
              key: const Key('edge-try-button'),
              label: l.edgeTryButton,
              onPressed: ready ? () => unawaited(_pick()) : null,
            ),
      child: _error
          ? Text(
              l.edgeTryFailed,
              style: TextStyle(fontSize: AudarTokens.fsSm, color: c.danger),
            )
          : result == null
          ? null
          : Container(
              key: const Key('edge-try-result'),
              width: double.infinity,
              padding: const EdgeInsets.all(AudarTokens.s3),
              decoration: BoxDecoration(
                color: c.panel2,
                borderRadius: BorderRadius.circular(AudarTokens.radiusChip + 2),
              ),
              child: SelectableText(
                result.isEmpty ? l.edgeTryEmpty : result,
                textDirection: RegExp(r'[\u0600-\u06FF]').hasMatch(result)
                    ? TextDirection.rtl
                    : null,
                style: TextStyle(
                  fontSize: AudarTokens.fsBase,
                  color: result.isEmpty ? c.muted : c.ink,
                  height: 1.6,
                ),
              ),
            ),
    );
  }
}
