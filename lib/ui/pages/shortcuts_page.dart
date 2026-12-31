import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/hotkeys/blacklist.dart';
import '../../core/hotkeys/hotkey_binding.dart';
import '../../core/hotkeys/hotkey_config.dart';
import '../../core/hotkeys/hotkey_features.dart';
import '../../core/hotkeys/keyboard.dart';
import '../../l10n/app_localizations.dart';
import '../key_mapping.dart';
import '../strings.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

class ShortcutsPage extends StatefulWidget {
  const ShortcutsPage({super.key, required this.hotkeys});
  final HotkeyConfigService hotkeys;

  @override
  State<ShortcutsPage> createState() => _ShortcutsPageState();
}

class _ShortcutsPageState extends State<ShortcutsPage> {
  HotkeyConfigService get hk => widget.hotkeys;

  Future<void> _add(HotkeyFeature f, {int? replaceIndex}) async {
    final excludeId = replaceIndex == null
        ? f.id
        : bindingHotkeyId(f.id, replaceIndex);
    final binding = await showDialog<HotkeyBinding>(
      context: context,
      builder: (_) => _RecordDialog(
        hotkeys: hk,
        excludeId: excludeId,
        title: trKey(AppLocalizations.of(context), f.i18nKey),
      ),
    );
    if (binding == null || !mounted) return;
    final list = hk.getFeatureBindings(f.id);
    if (replaceIndex != null) {
      list[replaceIndex] = binding;
    } else {
      list.add(binding);
    }
    if (!hk.setFeatureBindings(f.id, list) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).shortcutRejected)),
      );
    }
    setState(() {});
  }

  void _remove(HotkeyFeature f, int index) {
    final list = hk.getFeatureBindings(f.id)..removeAt(index);
    hk.setFeatureBindings(f.id, list);
    setState(() {});
  }

  /// The page's group for [f]; null for features not offered here
  /// (selection translation is not implemented, so its hotkeys would do nothing;
  /// hands-free (no wake) is merged into hands-free).
  static String? _group(HotkeyFeature f) => f.id.startsWith('clipboard')
      ? 'clipboard'
      : f.id.startsWith('selectionTranslate') || f.id == 'handsFreeNoWake'
      ? null
      : 'voice';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final groups = [
      ('voice', l.shortcutsGroupVoice),
      ('clipboard', l.shortcutsGroupClipboard),
    ];
    return AudarPage(
      title: l.shortcutsTitle,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.shortcutsSubtitle),
          if (hk.wantsFnSuppression) Text(l.fnSuppressed),
        ],
      ),
      children: [
        for (final (id, title) in groups) ...[
          GroupLabel(title),
          SettingsCard(
            children: [
              for (final f in hotkeyFeatures.where((f) => _group(f) == id))
                _featureRow(l, f),
            ],
          ),
        ],
      ],
    );
  }

  Widget _featureRow(AppLocalizations l, HotkeyFeature f) {
    final bindings = hk.getFeatureBindings(f.id);
    return _KeyRow(
      key: Key('feature-${f.id}'),
      title: trKey(l, f.i18nKey),
      children: [
        for (final (i, b) in bindings.indexed)
          _KbdPill(
            key: Key('binding-${f.id}-$i'),
            label: hk.displayLabel(
              b,
              mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key),
            ),
            onPressed: () => _add(f, replaceIndex: i),
            onDeleted: () => _remove(f, i),
          ),
        if (bindings.length < f.maxBindings)
          _AddPill(
            key: Key('add-${f.id}'),
            label: l.addShortcut,
            onPressed: () => _add(f),
          ),
      ],
    );
  }
}

/// Feature card (`.key-row`): name on the left, its bindings on the right.
class _KeyRow extends StatelessWidget {
  const _KeyRow({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AudarTokens.s4,
        vertical: 11,
      ),
      constraints: const BoxConstraints(minHeight: 54),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: AudarTokens.fsBase + 0.5,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.05,
                color: c.ink,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            flex: 2,
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// A recorded binding (`.kbd-pill`): click to re-record, × to remove.
class _KbdPill extends StatelessWidget {
  const _KbdPill({
    super.key,
    required this.label,
    required this.onPressed,
    required this.onDeleted,
  });
  final String label;
  final VoidCallback onPressed;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Material(
      color: c.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton - 2),
        side: BorderSide(color: c.hairlineStrong),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AudarTokens.radiusButton - 2),
        hoverColor: c.panelHover,
        child: Container(
          height: 28,
          padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontFamily: AudarTokens.mono,
                  fontFamilyFallback: AudarTokens.monoFallback,
                  fontSize: AudarTokens.fsSm,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: onDeleted,
                borderRadius: BorderRadius.circular(AudarTokens.radiusChip - 2),
                hoverColor: c.panel2,
                child: SizedBox.square(
                  dimension: 20,
                  child: Icon(Icons.close_rounded, size: 13, color: c.muted2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashed "+ Add" affordance next to the bindings.
class _AddPill extends StatelessWidget {
  const _AddPill({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AudarTokens.radiusButton - 2),
      hoverColor: c.panel2,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: c.hairlineStrong),
          borderRadius: BorderRadius.circular(AudarTokens.radiusButton - 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 14, color: c.muted),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: AudarTokens.fsSm,
                fontWeight: FontWeight.w500,
                color: c.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Records a key chord: keys held together are collected until all are released.
class _RecordDialog extends StatefulWidget {
  const _RecordDialog({
    required this.hotkeys,
    required this.excludeId,
    required this.title,
  });
  final HotkeyConfigService hotkeys;
  final String excludeId;
  final String title;

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final List<int> _codes = [];
  final Set<int> _down = {};
  HotkeyValidation? _validation;
  final _focus = FocusNode();

  bool get _isMac => widget.hotkeys.platform == HotkeyPlatform.mac;

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final code = platformKeyCode(e.physicalKey, isMac: _isMac);
    if (code == null) return KeyEventResult.handled;
    setState(() {
      if (e is KeyDownEvent) {
        if (_down.isEmpty) _codes.clear();
        _down.add(code);
        if (!_codes.contains(code)) _codes.add(code);
      } else if (e is KeyUpEvent) {
        _down.remove(code);
      }
      _validation = widget.hotkeys.validateHotkey(
        _codes,
        excludeId: widget.excludeId,
      );
    });
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final v = _validation;
    final message = v == null
        ? l.recordPrompt
        : v.valid
        ? l.shortcutAvailable
        : trKey(l, v.error!, {'mode': v.conflictWith ?? ''});
    final c = AudarColors.of(context);
    final error = v != null && !v.valid;
    final ok = v != null && v.valid;
    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      content: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedContainer(
                duration: AudarTokens.state,
                constraints: const BoxConstraints(minHeight: 120),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.panel,
                  border: Border.all(
                    color: error ? c.danger : (ok ? c.ok : c.hairlineStrong),
                    width: error || ok ? 1.2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(AudarTokens.radiusCard),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_codes.isEmpty)
                      Text(
                        '—',
                        key: const Key('recorded-keys'),
                        style: TextStyle(
                          fontSize: AudarTokens.fsXl,
                          color: c.muted2,
                        ),
                      )
                    else
                      KeyCap(
                        shortcutDisplayName(_codes, isMac: _isMac),
                        key: const Key('recorded-keys'),
                        large: true,
                      ),
                    const SizedBox(height: 12),
                    Text(
                      l.recordHint.toUpperCase(),
                      style: monoCaps(c, color: c.muted2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    error
                        ? Icons.error_outline_rounded
                        : (ok
                              ? Icons.check_circle_outline_rounded
                              : Icons.keyboard_rounded),
                    size: 15,
                    color: error ? c.danger : (ok ? c.ok : c.muted),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      message,
                      key: const Key('validation-message'),
                      style: TextStyle(
                        fontSize: AudarTokens.fsBase,
                        color: error ? c.danger : (ok ? c.ok : c.muted),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('save-shortcut'),
          onPressed: v?.valid == true
              ? () => Navigator.pop(context, HotkeyBinding(_codes))
              : null,
          child: Text(l.save),
        ),
      ],
    );
  }
}
