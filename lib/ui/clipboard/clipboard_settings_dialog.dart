import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/settings_repository.dart';
import '../../core/clipboard/clip_list.dart';
import '../../l10n/app_localizations.dart';
import '../../services/clipboard/clipboard_manager.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// Clipboard settings: on/off,
/// history size, ignored apps, show on copy, clear all data.
Future<void> showClipboardSettings(
  BuildContext context, {
  required SettingsRepository settings,
  required ClipboardManager manager,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _ClipboardSettingsDialog(settings: settings, manager: manager),
);

class _ClipboardSettingsDialog extends StatefulWidget {
  const _ClipboardSettingsDialog({
    required this.settings,
    required this.manager,
  });
  final SettingsRepository settings;
  final ClipboardManager manager;

  @override
  State<_ClipboardSettingsDialog> createState() =>
      _ClipboardSettingsDialogState();
}

class _ClipboardSettingsDialogState extends State<_ClipboardSettingsDialog> {
  late final _maxClips = TextEditingController(
    text: '${widget.settings.clipboardMaxClips}',
  );
  late final _ignored = TextEditingController(
    text: widget.settings.clipboardIgnoredApps,
  );

  bool _applying = false;

  SettingsRepository get s => widget.settings;

  @override
  void dispose() {
    _maxClips.dispose();
    _ignored.dispose();
    super.dispose();
  }

  /// Lowering the cap below the history size asks first (it deletes).
  Future<void> _applyMaxClips() async {
    // Submitting and the focus loss it causes both land here.
    if (_applying) return;
    _applying = true;
    try {
      await _applyMaxClipsOnce();
    } finally {
      _applying = false;
    }
  }

  Future<void> _applyMaxClipsOnce() async {
    final parsed = int.tryParse(_maxClips.text.trim());
    if (parsed == null) {
      _maxClips.text = '${s.clipboardMaxClips}';
      return;
    }
    final v = parsed.clamp(minMaxClips, maxMaxClips);
    _maxClips.text = '$v';
    if (v == s.clipboardMaxClips) return;
    if (widget.manager.evictionCount(v) > 0) {
      final l = AppLocalizations.of(context);
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.cbMaxClipsConfirmTitle),
          content: Text(l.cbMaxClipsConfirmMessage(v)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              key: const Key('cb-max-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.cbReduce),
            ),
          ],
        ),
      );
      if (ok != true) {
        _maxClips.text = '${s.clipboardMaxClips}';
        return;
      }
    }
    s.clipboardMaxClips = v;
  }

  Future<void> _clearAll() async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.cbClearAllDataConfirmTitle),
        content: Text(l.cbClearAllDataConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('cb-clear-all-confirm'),
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AudarColors.of(context).danger,
            ),
            child: Text(l.cbClearAllData),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.manager.clearAll();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l.cbClearAllDataDone)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => AlertDialog(
        title: Text(l.cbSettings),
        contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SettingsCard(
              margin: EdgeInsets.zero,
              flat: true,
              children: [
                SettingsRow(
                  title: l.cbEnabled,
                  description: l.cbOffHint,
                  control: AudarSwitch(
                    key: const Key('cb-enabled'),
                    value: s.clipboardEnabled,
                    onChanged: (v) => s.clipboardEnabled = v,
                  ),
                ),
                SettingsRow(
                  title: l.cbMaxClips,
                  description: l.cbMaxClipsHint,
                  control: SizedBox(
                    width: 90,
                    child: Focus(
                      onFocusChange: (has) {
                        if (!has) unawaited(_applyMaxClips());
                      },
                      child: TextField(
                        key: const Key('cb-max-clips'),
                        controller: _maxClips,
                        textAlign: TextAlign.end,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onSubmitted: (_) => unawaited(_applyMaxClips()),
                        style: const TextStyle(fontSize: AudarTokens.fsBase),
                        decoration: const InputDecoration(isDense: true),
                      ),
                    ),
                  ),
                ),
                SettingsRow(
                  title: l.cbIgnoredApps,
                  description: l.cbIgnoredAppsHint,
                  child: TextField(
                    key: const Key('cb-ignored-apps'),
                    controller: _ignored,
                    onChanged: (v) => s.clipboardIgnoredApps = v,
                    style: const TextStyle(fontSize: AudarTokens.fsBase),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '1Password, Keychain Access, …',
                    ),
                  ),
                ),
                if (widget.manager.hasPanel)
                  SettingsRow(
                    title: l.cbShowOnCopy,
                    description: l.cbShowOnCopyHint,
                    control: AudarSwitch(
                      key: const Key('cb-show-on-copy'),
                      value: s.clipboardShowOnCopy,
                      onChanged: (v) => s.clipboardShowOnCopy = v,
                    ),
                  ),
                SettingsRow(
                  title: l.cbClearAllData,
                  description: l.cbClearAllDataConfirmMessage,
                  control: OutlinedButton(
                    key: const Key('cb-clear-all'),
                    onPressed: () => unawaited(_clearAll()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AudarColors.of(context).danger,
                    ),
                    child: Text(l.cbClearAllData),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            key: const Key('cb-settings-done'),
            onPressed: () async {
              await _applyMaxClips();
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(l.cbDone),
          ),
        ],
      ),
    );
  }
}
