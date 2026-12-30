import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/permissions/permission_rules.dart';
import '../../l10n/app_localizations.dart';
import '../../services/dictation/dictation_controller.dart';
import '../../services/onboarding/first_run_controller.dart';
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// The first-run guide for dictation, shown over the whole window: what
/// dictation needs, an input check and a private practice field. All state
/// lives in [FirstRunController]; this only renders it.
class FirstRunFlow extends StatefulWidget {
  const FirstRunFlow({
    super.key,
    required this.controller,
    this.onChangeShortcut,
  });
  final FirstRunController controller;

  /// Leaves the guide for the Shortcuts page; null hides the button.
  final VoidCallback? onChangeShortcut;

  @override
  State<FirstRunFlow> createState() => _FirstRunFlowState();
}

class _FirstRunFlowState extends State<FirstRunFlow> {
  late final AppLifecycleListener _lifecycle;
  final _sample = TextEditingController();
  final _scroll = ScrollController();

  FirstRunController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    // Coming back from System Settings re-checks the permissions.
    _lifecycle = AppLifecycleListener(onResume: _c.appResumed);
    _c.addListener(_syncSample);
  }

  /// Dictated practice text lands in the field; the user's own edits flow
  /// back through [FirstRunController.editSample].
  void _syncSample() {
    if (_sample.text == _c.sample) return;
    _sample.value = TextEditingValue(
      text: _c.sample,
      selection: TextSelection.collapsed(offset: _c.sample.length),
    );
  }

  @override
  void dispose() {
    _c.removeListener(_syncSample);
    _lifecycle.dispose();
    _sample.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _stepTitle(AppLocalizations l, FirstRunStep step) => switch (step) {
    FirstRunStep.permissions => l.frPermissionsTitle,
    FirstRunStep.microphone => l.frMicTitle,
    FirstRunStep.practice => l.frPracticeTitle,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Scaffold(
      key: const Key('first-run'),
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) {
            final step = _c.step;
            return FocusTraversalGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    progress:
                        '${l.frStepOf(_c.stepNumber, FirstRunController.stepCount)} · ${_stepTitle(l, step)}',
                    onSkip: _c.skip,
                  ),
                  Expanded(
                    child: Scrollbar(
                      controller: _scroll,
                      child: SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AudarTokens.s8,
                          vertical: AudarTokens.s6,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: switch (step) {
                              FirstRunStep.permissions => _PermissionsStep(
                                controller: _c,
                              ),
                              FirstRunStep.microphone => _MicrophoneStep(
                                controller: _c,
                              ),
                              FirstRunStep.practice => _PracticeStep(
                                controller: _c,
                                sample: _sample,
                                onChangeShortcut: widget.onChangeShortcut,
                              ),
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  _Footer(controller: _c),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// App mark, where the user is ("2 of 3 · Check your microphone") and Skip.
class _Header extends StatelessWidget {
  const _Header({required this.progress, required this.onSkip});
  final String progress;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AudarTokens.s6,
        AudarTokens.s3,
        AudarTokens.s4,
        AudarTokens.s3,
      ),
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(bottom: BorderSide(color: c.hairline)),
      ),
      child: Row(
        children: [
          const AudarLogo(size: 24),
          const SizedBox(width: AudarTokens.s3),
          Expanded(
            child: Wrap(
              spacing: AudarTokens.s4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l.frTitle,
                  style: TextStyle(
                    fontFamily: AudarTokens.display,
                    fontSize: AudarTokens.fsLg,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    progress,
                    key: const Key('first-run-progress'),
                    style: TextStyle(
                      fontSize: AudarTokens.fsBase,
                      color: c.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AudarTokens.s3),
          TextButton(
            key: const Key('first-run-skip'),
            onPressed: onSkip,
            child: Text(l.frSkip),
          ),
        ],
      ),
    );
  }
}

/// Back and the step's primary action. Wraps instead of overflowing at
/// large text sizes.
class _Footer extends StatelessWidget {
  const _Footer({required this.controller});
  final FirstRunController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final step = controller.step;
    final (label, onPressed, key) = switch (step) {
      FirstRunStep.permissions => (
        l.frNextMicrophone,
        controller.next,
        'first-run-next',
      ),
      FirstRunStep.microphone => (
        l.frNextPractice,
        controller.next,
        'first-run-next',
      ),
      FirstRunStep.practice => (l.frDone, controller.finish, 'first-run-done'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AudarTokens.s6,
        vertical: AudarTokens.s3,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.end,
        overflowSpacing: AudarTokens.s2,
        spacing: AudarTokens.s3,
        children: [
          if (step != FirstRunStep.permissions)
            TextButton(
              key: const Key('first-run-back'),
              onPressed: controller.back,
              child: Text(l.frBack),
            )
          else
            const SizedBox.shrink(),
          FilledButton.icon(
            key: Key(key),
            autofocus: true,
            onPressed: onPressed,
            iconAlignment: IconAlignment.end,
            icon: Icon(
              step == FirstRunStep.practice
                  ? Icons.check_rounded
                  : Icons.arrow_forward_rounded,
              size: 18,
            ),
            label: Text(label),
          ),
        ],
      ),
    );
  }
}

TextStyle _titleStyle(AudarColors c) => TextStyle(
  fontFamily: AudarTokens.display,
  fontSize: AudarTokens.fsDisplayLg - 6,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.5,
  height: 1.2,
  color: c.ink,
);

TextStyle _bodyStyle(AudarColors c) =>
    TextStyle(fontSize: AudarTokens.fsMd, height: 1.5, color: c.muted);

/// Where dictation audio goes, from the selected speech engine.
class _ProcessingNotice extends StatelessWidget {
  const _ProcessingNotice({required this.onDevice});
  final bool onDevice;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AudarNotice(
      key: const Key('first-run-processing'),
      tone: NoticeTone.info,
      icon: onDevice ? LucideIcons.laptop : LucideIcons.cloud,
      title: onDevice ? l.frProcessingLocal : l.frProcessingCloud,
      message: onDevice ? l.frProcessingLocalHint : l.frProcessingCloudHint,
    );
  }
}

// ------------------------------------------------------------------ step 1
class _PermissionsStep extends StatelessWidget {
  const _PermissionsStep({required this.controller});
  final FirstRunController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final mic = controller.microphone;
    final ax = controller.accessibility;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.frPermissionsTitle, style: _titleStyle(c)),
        const SizedBox(height: AudarTokens.s2),
        Text(l.frPermissionsBody, style: _bodyStyle(c)),
        const SizedBox(height: AudarTokens.s6),
        _ProcessingNotice(onDevice: controller.processingOnDevice),
        const SizedBox(height: AudarTokens.s4),
        SettingsCard(
          margin: EdgeInsets.zero,
          children: [
            _PermissionItem(
              id: 'microphone',
              icon: LucideIcons.mic,
              title: l.permMicrophoneTitle,
              description: switch (mic) {
                PermissionState.denied => l.frMicDeniedHelp,
                PermissionState.restricted => l.bannerMicRestricted,
                _ => l.frMicNeeded,
              },
              state: mic,
              busy: controller.requesting,
              actionLabel: switch (mic) {
                PermissionState.notDetermined => l.frAllow,
                PermissionState.denied ||
                PermissionState.unknown => l.permActionOpenSettings,
                _ => null,
              },
              onAction: () => unawaited(controller.allowMicrophone()),
              onRecheck: mic == PermissionState.denied
                  ? () => unawaited(controller.refreshPermissions())
                  : null,
            ),
            _PermissionItem(
              id: 'accessibility',
              icon: LucideIcons.accessibility,
              title: l.permAccessibilityTitle,
              description: l.frAccessibilityNeeded,
              state: ax == null
                  ? null
                  : (ax
                        ? PermissionState.granted
                        : PermissionState.notDetermined),
              actionLabel: ax == false ? l.permActionOpenSettings : null,
              onAction: () => unawaited(controller.allowAccessibility()),
              onRecheck: ax == false
                  ? () => unawaited(controller.refreshPermissions())
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

/// One permission: what it is for, its state in words and its action. The
/// action sits under the text so nothing is clipped at large text sizes.
class _PermissionItem extends StatelessWidget {
  const _PermissionItem({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    required this.state,
    required this.onAction,
    this.actionLabel,
    this.onRecheck,
    this.busy = false,
  });
  final String id;
  final IconData icon;
  final String title;
  final String description;
  final PermissionState? state;
  final String? actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onRecheck;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final s = state;
    final status = s == null
        ? StatusPill(
            color: c.muted,
            label: l.frChecking,
            labelKey: Key('first-run-status-$id'),
          )
        : switch (s) {
            PermissionState.granted => StatusPill(
              color: c.ok,
              label: l.permStatusGranted,
              labelKey: Key('first-run-status-$id'),
            ),
            PermissionState.denied || PermissionState.restricted => StatusPill(
              color: c.danger,
              label: l.permStatusDenied,
              labelKey: Key('first-run-status-$id'),
            ),
            PermissionState.notDetermined => StatusPill(
              color: c.warn,
              label: l.permStatusNotDetermined,
              labelKey: Key('first-run-status-$id'),
            ),
            PermissionState.unknown => StatusPill(
              color: c.muted,
              label: l.permStatusUnknown,
              labelKey: Key('first-run-status-$id'),
            ),
          };
    return Padding(
      padding: const EdgeInsets.all(AudarTokens.s5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon, size: 34),
          const SizedBox(width: AudarTokens.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: AudarTokens.fsMd,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  key: Key('first-run-desc-$id'),
                  style: TextStyle(
                    fontSize: AudarTokens.fsBase,
                    color: c.muted,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: AudarTokens.s3),
                Wrap(
                  spacing: AudarTokens.s2,
                  runSpacing: AudarTokens.s2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    status,
                    if (actionLabel != null)
                      CompactButton(
                        key: Key('first-run-allow-$id'),
                        label: actionLabel!,
                        primary: true,
                        onPressed: busy ? null : onAction,
                      ),
                    if (onRecheck != null)
                      CompactButton(
                        key: Key('first-run-recheck-$id'),
                        label: l.frCheckAgain,
                        onPressed: onRecheck,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ step 2
class _MicrophoneStep extends StatelessWidget {
  const _MicrophoneStep({required this.controller});
  final FirstRunController controller;

  static String feedbackText(AppLocalizations l, LevelFeedback f) =>
      switch (f) {
        LevelFeedback.waiting => l.frLevelWaiting,
        LevelFeedback.listening => l.frLevelListening,
        LevelFeedback.noSound => l.frLevelNoSound,
        LevelFeedback.detected => l.frLevelDetected,
        LevelFeedback.unavailable => l.frLevelUnavailable,
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final granted = controller.microphone == PermissionState.granted;
    final feedback = granted ? controller.feedback : LevelFeedback.waiting;
    final selected = controller.selectedMicrophone;
    final devices = [
      ...controller.devices,
      // A remembered input that is not listed right now (unplugged).
      if (selected.isNotEmpty &&
          !controller.devices.any((d) => d.id == selected))
        (
          id: selected,
          label: controller.selectedMicrophoneLabel.isEmpty
              ? selected
              : controller.selectedMicrophoneLabel,
        ),
    ];
    final (icon, tone) = switch (feedback) {
      LevelFeedback.detected => (Icons.check_circle_outline_rounded, c.ok),
      LevelFeedback.noSound ||
      LevelFeedback.unavailable => (Icons.error_outline_rounded, c.warn),
      _ => (LucideIcons.audioLines, c.muted),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.frMicTitle, style: _titleStyle(c)),
        const SizedBox(height: AudarTokens.s2),
        Text(l.frMicBody, style: _bodyStyle(c)),
        const SizedBox(height: AudarTokens.s6),
        if (!granted && controller.microphone != null) ...[
          _PermissionItem(
            id: 'microphone',
            icon: LucideIcons.mic,
            title: l.permMicrophoneTitle,
            description: controller.microphone == PermissionState.denied
                ? l.frMicDeniedHelp
                : l.frMicNeeded,
            state: controller.microphone,
            busy: controller.requesting,
            actionLabel: switch (controller.microphone) {
              PermissionState.notDetermined => l.frAllow,
              PermissionState.denied ||
              PermissionState.unknown => l.permActionOpenSettings,
              _ => null,
            },
            onAction: () => unawaited(controller.allowMicrophone()),
            onRecheck: controller.microphone == PermissionState.denied
                ? () => unawaited(controller.refreshPermissions())
                : null,
          ),
          const SizedBox(height: AudarTokens.s4),
        ],
        Container(
          padding: const EdgeInsets.all(AudarTokens.s5),
          decoration: BoxDecoration(
            color: c.panel,
            borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.frInputLabel,
                style: TextStyle(
                  fontSize: AudarTokens.fsSm,
                  fontWeight: FontWeight.w500,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, box) {
                  // The dropdown sizes to its label; keep long names inside
                  // the card, and the control within the menu's 360 px limit.
                  final maxLabel = math.max(
                    80.0,
                    math.min(box.maxWidth, 350.0) - 60,
                  );
                  Widget label(String text) => ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxLabel),
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  return AudarDropdown<String>(
                    dropdownKey: const Key('first-run-input'),
                    value: selected,
                    onChanged: (id) {
                      if (id == null) return;
                      final d = devices.where((d) => d.id == id).firstOrNull;
                      controller.selectMicrophone(id, d?.label ?? '');
                    },
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: label(l.frInputDefault),
                      ),
                      for (final d in devices)
                        DropdownMenuItem(value: d.id, child: label(d.label)),
                    ],
                  );
                },
              ),
              if (controller.loadingDevices)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l.frLoadingInputs,
                    style: TextStyle(
                      fontSize: AudarTokens.fsSm,
                      color: c.muted,
                    ),
                  ),
                ),
              const SizedBox(height: AudarTokens.s5),
              Semantics(
                label: l.frLevelLabel,
                value: feedbackText(l, feedback),
                liveRegion: true,
                child: Wrap(
                  spacing: AudarTokens.s4,
                  runSpacing: AudarTokens.s2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ExcludeSemantics(
                      child: _LevelMeter(
                        level: granted ? controller.level : null,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16, color: tone),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            feedbackText(l, feedback),
                            key: const Key('first-run-level-text'),
                            style: TextStyle(
                              fontSize: AudarTokens.fsBase,
                              fontWeight: FontWeight.w500,
                              color: c.ink2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AudarTokens.s4),
        _ProcessingNotice(onDevice: controller.processingOnDevice),
      ],
    );
  }
}

/// Twelve bars filled up to the input level. They jump rather than glide, so
/// there is no motion to reduce; the words next to it carry the meaning.
class _LevelMeter extends StatelessWidget {
  const _LevelMeter({required this.level});
  final ValueListenable<double>? level;

  static const bars = 12;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    Widget meter(double v) {
      final lit = (v.clamp(0.0, 1.0) * bars).round();
      return Row(
        key: const Key('first-run-meter'),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < bars; i++)
            Container(
              width: 5,
              height: 6 + 14 * (i + 1) / bars,
              margin: const EdgeInsetsDirectional.only(end: 3),
              decoration: BoxDecoration(
                color: i < lit ? c.ink : c.panel3,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      );
    }

    final l = level;
    if (l == null) return meter(0);
    return ValueListenableBuilder<double>(
      valueListenable: l,
      builder: (context, v, _) => meter(v),
    );
  }
}

// ------------------------------------------------------------------ step 3
class _PracticeStep extends StatelessWidget {
  const _PracticeStep({
    required this.controller,
    required this.sample,
    this.onChangeShortcut,
  });
  final FirstRunController controller;
  final TextEditingController sample;
  final VoidCallback? onChangeShortcut;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final key = controller.shortcutLabel(
      mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key),
    );
    final shortcutOff =
        controller.accessibility == false ||
        controller.shortcutActive?.value == false;
    final status = controller.practiceStatus;
    final recording = controller.practiceRecording;
    final stateText = recording
        ? l.frKeyListening
        : status.phase == DictationPhase.thinking
        ? l.frKeyThinking
        : l.frKeyReady;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.frPracticeTitle, style: _titleStyle(c)),
        const SizedBox(height: AudarTokens.s2),
        Text(
          key == null ? l.frPracticeNoKey : l.frPracticeBody(key),
          style: _bodyStyle(c),
        ),
        const SizedBox(height: AudarTokens.s6),
        Container(
          padding: const EdgeInsets.all(AudarTokens.s5),
          decoration: BoxDecoration(
            color: c.panel,
            borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AudarTokens.s4,
                runSpacing: AudarTokens.s3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (key != null)
                    Semantics(
                      label: l.frKeyLabel,
                      value: '$key, $stateText',
                      child: ExcludeSemantics(
                        child: _ShortcutKey(label: key, lit: recording),
                      ),
                    ),
                  Text(
                    stateText,
                    key: const Key('first-run-key-state'),
                    style: TextStyle(
                      fontSize: AudarTokens.fsBase,
                      fontWeight: FontWeight.w500,
                      color: c.ink2,
                    ),
                  ),
                  if (onChangeShortcut != null)
                    TextButton(
                      key: const Key('first-run-change-shortcut'),
                      onPressed: onChangeShortcut,
                      child: Text(l.frChangeShortcut),
                    ),
                ],
              ),
              if (shortcutOff) ...[
                const SizedBox(height: AudarTokens.s4),
                AudarNotice(
                  key: const Key('first-run-shortcut-inactive'),
                  tone: NoticeTone.warning,
                  icon: LucideIcons.keyboard,
                  message: l.frShortcutInactive,
                  dense: true,
                ),
                if (controller.accessibility == false)
                  Padding(
                    padding: const EdgeInsets.only(top: AudarTokens.s2),
                    child: CompactButton(
                      key: const Key('first-run-allow-accessibility-practice'),
                      label: l.permActionOpenSettings,
                      onPressed: () =>
                          unawaited(controller.allowAccessibility()),
                    ),
                  ),
              ],
              const SizedBox(height: AudarTokens.s4),
              _HoldToPractise(controller: controller, recording: recording),
            ],
          ),
        ),
        const SizedBox(height: AudarTokens.s4),
        TextField(
          key: const Key('first-run-sample'),
          controller: sample,
          onChanged: controller.editSample,
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: l.frSampleLabel,
            hintText: l.frSampleHint,
            alignLabelWithHint: true,
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
        ),
        const SizedBox(height: AudarTokens.s3),
        Wrap(
          spacing: AudarTokens.s2,
          runSpacing: AudarTokens.s2,
          children: [
            OutlinedButton.icon(
              key: const Key('first-run-retry'),
              onPressed: controller.hasAttempt ? controller.retry : null,
              icon: const Icon(LucideIcons.rotateCcw, size: 15),
              label: Text(l.frRetry),
            ),
            TextButton.icon(
              key: const Key('first-run-discard'),
              onPressed: controller.sample.isEmpty ? null : controller.discard,
              icon: const Icon(LucideIcons.eraser, size: 15),
              label: Text(l.frDiscard),
            ),
          ],
        ),
      ],
    );
  }
}

/// The configured key as a key cap that lights up while it is held.
class _ShortcutKey extends StatelessWidget {
  const _ShortcutKey({required this.label, required this.lit});
  final String label;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      key: const Key('first-run-key'),
      duration: reduceMotion ? Duration.zero : AudarTokens.fast,
      constraints: const BoxConstraints(minWidth: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: lit ? c.rec.withValues(alpha: 0.14) : c.bg2,
        border: Border.all(
          color: lit ? c.rec : c.hairlineStrong,
          width: lit ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AudarTokens.mono,
          fontFamilyFallback: AudarTokens.monoFallback,
          fontSize: AudarTokens.fsXl,
          fontWeight: FontWeight.w600,
          color: c.ink,
        ),
      ),
    );
  }
}

/// Hold with the pointer, or with Space/Enter while focused, to practise
/// without the global shortcut. The focus ring stays visible.
class _HoldToPractise extends StatefulWidget {
  const _HoldToPractise({required this.controller, required this.recording});
  final FirstRunController controller;
  final bool recording;

  @override
  State<_HoldToPractise> createState() => _HoldToPractiseState();
}

class _HoldToPractiseState extends State<_HoldToPractise> {
  bool _focused = false, _keyHeld = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;
    if (k != LogicalKeyboardKey.space && k != LogicalKeyboardKey.enter) {
      return KeyEventResult.ignored;
    }
    if (e is KeyDownEvent && !_keyHeld) {
      _keyHeld = true;
      widget.controller.holdStart();
    } else if (e is KeyUpEvent && _keyHeld) {
      _keyHeld = false;
      widget.controller.holdEnd();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final live = widget.recording;
    return Semantics(
      button: true,
      label: l.frHoldToPractice,
      child: Focus(
        onKeyEvent: _onKey,
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Listener(
            key: const Key('first-run-hold'),
            onPointerDown: (_) => widget.controller.holdStart(),
            onPointerUp: (_) => widget.controller.holdEnd(),
            onPointerCancel: (_) => widget.controller.holdEnd(),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AudarTokens.s4,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: live ? c.rec : c.ink,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _focused ? c.info : Colors.transparent,
                  width: 2,
                ),
                boxShadow: _focused
                    ? [
                        BoxShadow(
                          color: c.info.withValues(alpha: 0.35),
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.mic,
                    size: 16,
                    color: live ? Colors.white : c.bg,
                  ),
                  const SizedBox(width: AudarTokens.s2),
                  Flexible(
                    child: Text(
                      l.frHoldToPractice,
                      style: TextStyle(
                        fontSize: AudarTokens.fsBase,
                        fontWeight: FontWeight.w600,
                        color: live ? Colors.white : c.bg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
