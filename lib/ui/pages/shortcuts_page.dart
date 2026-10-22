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

class ShortcutsPage extends StatefulWidget {
  const ShortcutsPage({super.key, required this.hotkeys});
  final HotkeyConfigService hotkeys;

  @override
  State<ShortcutsPage> createState() => _ShortcutsPageState();
}

class _ShortcutsPageState extends State<ShortcutsPage> {
  HotkeyConfigService get hk => widget.hotkeys;

  Future<void> _add(HotkeyFeature f, {int? replaceIndex}) async {
    final excludeId = replaceIndex == null ? f.id : bindingHotkeyId(f.id, replaceIndex);
    final binding = await showDialog<HotkeyBinding>(
      context: context,
      builder: (_) => _RecordDialog(hotkeys: hk, excludeId: excludeId, title: trKey(AppLocalizations.of(context), f.i18nKey)),
    );
    if (binding == null || !mounted) return;
    final list = hk.getFeatureBindings(f.id);
    if (replaceIndex != null) {
      list[replaceIndex] = binding;
    } else {
      list.add(binding);
    }
    if (!hk.setFeatureBindings(f.id, list) && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).shortcutRejected)));
    }
    setState(() {});
  }

  void _remove(HotkeyFeature f, int index) {
    final list = hk.getFeatureBindings(f.id)..removeAt(index);
    hk.setFeatureBindings(f.id, list);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(l.shortcutsTitle, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          if (hk.wantsFnSuppression)
            Text(l.fnSuppressed),
          const SizedBox(height: 8),
          for (final f in hotkeyFeatures)
            Card(
              child: ListTile(
                key: Key('feature-${f.id}'),
                title: Text(trKey(l, f.i18nKey)),
                subtitle: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (i, b) in hk.getFeatureBindings(f.id).indexed)
                    InputChip(
                      key: Key('binding-${f.id}-$i'),
                      label: Text(hk.displayLabel(b, mouseLabel: (m) => trKey(l, mouseButtonLabelKey(m).key))),
                      onPressed: () => _add(f, replaceIndex: i),
                      onDeleted: () => _remove(f, i),
                    ),
                  if (hk.getFeatureBindings(f.id).length < f.maxBindings)
                    ActionChip(
                      key: Key('add-${f.id}'),
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(l.addShortcut),
                      onPressed: () => _add(f),
                    ),
                ]),
              ),
            ),
        ],
      );
  }
}

/// Records a key chord: keys held together are collected until all are released.
class _RecordDialog extends StatefulWidget {
  const _RecordDialog({required this.hotkeys, required this.excludeId, required this.title});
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
      _validation = widget.hotkeys.validateHotkey(_codes, excludeId: widget.excludeId);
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
    return AlertDialog(
      title: Text(widget.title),
      content: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_codes.isEmpty ? '—' : shortcutDisplayName(_codes, isMac: _isMac),
                key: const Key('recorded-keys'), style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(message,
                key: const Key('validation-message'),
                style: TextStyle(color: v == null || v.valid ? null : Theme.of(context).colorScheme.error)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          key: const Key('save-shortcut'),
          onPressed: v?.valid == true ? () => Navigator.pop(context, HotkeyBinding(_codes)) : null,
          child: Text(l.save),
        ),
      ],
    );
  }
}
