import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../meetings/meeting_format.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

/// "End this session?" with Cancel / End Session (also used for the
/// empty-session confirm).
Future<bool> showLtConfirm(
  BuildContext context, {
  required String message,
}) async {
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.ltEndTitle),
      content: SizedBox(width: 360, child: Text(message)),
      actions: [
        TextButton(
          key: const Key('lt-confirm-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('lt-confirm-end'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.ltEndSession),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The End dialog: the transcript is always
/// saved; "Generate AI notes" (on by default) also makes notes in
/// [notesLanguage], which defaults to the session's target language.
Future<({bool notes, String notesLanguage})?> showLtEndDialog(
  BuildContext context, {
  required String targetLanguage,
}) => showDialog(
  context: context,
  builder: (context) => _EndDialog(targetLanguage: targetLanguage),
);

/// Notes language that follows a translation target (`zh-CN` → `zh`).
String ltNotesLanguageFor(String target) {
  final bare = target.split('-').first;
  return notesLanguages.any((e) => e.$1 == bare) ? bare : 'auto';
}

class _EndDialog extends StatefulWidget {
  const _EndDialog({required this.targetLanguage});
  final String targetLanguage;

  @override
  State<_EndDialog> createState() => _EndDialogState();
}

class _EndDialogState extends State<_EndDialog> {
  bool _notes = true;
  String? _language;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = AudarColors.of(context);
    final language = _language ?? ltNotesLanguageFor(widget.targetLanguage);
    final followsTarget = _language == null && widget.targetLanguage.isNotEmpty;
    return AlertDialog(
      title: Text(l.ltEndTitle),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.ltEndSavedHint,
              style: TextStyle(fontSize: AudarTokens.fsBase, color: c.muted),
            ),
            const SizedBox(height: 16),
            SettingsCard(
              margin: EdgeInsets.zero,
              children: [
                SettingsRow(
                  title: l.ltGenerateNotes,
                  description: l.ltNotesInMeetingNotes,
                  onTap: () => setState(() => _notes = !_notes),
                  control: AudarSwitch(
                    key: const Key('lt-end-notes'),
                    value: _notes,
                    onChanged: (v) => setState(() => _notes = v),
                  ),
                ),
                if (_notes)
                  SettingsRow(
                    title: followsTarget
                        ? l.ltNotesLanguageTarget
                        : l.ltNotesLanguage,
                    control: AudarDropdown<String>(
                      dropdownKey: const Key('lt-end-notes-language'),
                      value: language,
                      onChanged: (v) => setState(() => _language = v),
                      items: [
                        for (final (code, _) in notesLanguages)
                          DropdownMenuItem(
                            value: code,
                            child: Text(notesLanguageLabel(l, code)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('lt-end-confirm'),
          onPressed: () =>
              Navigator.pop(context, (notes: _notes, notesLanguage: language)),
          child: Text(l.ltEndSession),
        ),
      ],
    );
  }
}
