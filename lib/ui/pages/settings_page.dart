import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_locale.dart';
import '../../app/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/permission_helper_panel.dart';
import '../../platform/system_permissions.dart';
import '../../services/auth/audar_auth.dart';
import '../../services/permissions/drag_helper.dart';
import '../meetings/meeting_format.dart';
import '../permissions_ui.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.audarAuth,
    this.permissions = const UngatedPermissions(),
    this.dragHelper,
    this.launchDiagnostics = const NoPermissionHelper(),
    this.hasTray = false,
  });
  final SettingsRepository settings;
  final AudarAuth audarAuth;
  final SystemPermissions permissions;
  final PermissionDragHelper? dragHelper;
  final LaunchDiagnosticsSource launchDiagnostics;

  /// Shows the menu bar options (macOS runner only).
  final bool hasTray;

  /// Language names are shown in their own script so they stay recognisable
  /// whatever the current UI language is.
  static String _languageLabel(AppLocalizations l, String code) => switch (code) {
    'en' => 'English',
    'zh-CN' => '简体中文',
    'zh-TW' => '繁體中文',
    _ => l.followSystem,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([settings, audarAuth]),
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      return SpeaklyPage(
        title: l.settingsTitle,
        subtitle: Text(l.settingsSubtitle),
        children: [
          GroupLabel(l.settingsGeneral),
          SettingsCard(
            children: [
              SettingsRow(
                title: l.interfaceLanguage,
                control: SpeaklyDropdown<String>(
                  dropdownKey: const Key('ui-language'),
                  value: settings.language,
                  onChanged: (v) => settings.language = v ?? uiLanguageSystem,
                  items: [
                    for (final code in uiLanguageOptions)
                      DropdownMenuItem(value: code, child: Text(_languageLabel(l, code))),
                  ],
                ),
              ),
              if (hasTray)
                SettingsRow(
                  key: const Key('auto-hide-dock'),
                  title: l.settingsAutoHideDock,
                  description: l.settingsAutoHideDockHint,
                  onTap: () => settings.autoHideDockIcon = !settings.autoHideDockIcon,
                  control: SpeaklySwitch(
                    value: settings.autoHideDockIcon,
                    onChanged: (v) => settings.autoHideDockIcon = v,
                  ),
                ),
            ],
          ),
          GroupLabel(l.dictationMode),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              spacing: 12,
              children: [
                for (final (key, value, title, desc) in [
                  (const Key('mode-polish'), 'polish', l.modePolish, l.modePolishDesc),
                  (const Key('mode-faithful'), 'faithful', l.modeFaithful, l.modeFaithfulDesc),
                ])
                  Expanded(
                    child: _ModeCard(
                      key: key,
                      title: title,
                      description: desc,
                      icon: value == 'polish' ? Icons.auto_awesome_outlined : Icons.short_text_rounded,
                      selected: settings.voiceInputMode == value,
                      onTap: () => settings.voiceInputMode = value,
                    ),
                  ),
              ],
            ),
          ),
          SettingsCard(
            children: [
              _switchRow(
                const Key('middle-result'),
                l.showLiveTranscript,
                settings.showDictationMiddleResult,
                (v) => settings.showDictationMiddleResult = v,
              ),
              _switchRow(null, l.dictationEnabled, settings.dictationEnabled, (v) => settings.dictationEnabled = v),
              _switchRow(
                const Key('agent-mode'),
                l.agentModeSetting,
                settings.agentModeEnabled,
                (v) => settings.agentModeEnabled = v,
              ),
            ],
          ),
          GroupLabel(l.navMeetingNotes),
          SettingsCard(
            children: [
              SettingsRow(
                title: l.mnSettingsNotesLanguage,
                description: l.mnSettingsNotesLanguageHint,
                control: SpeaklyDropdown<String>(
                  dropdownKey: const Key('meeting-notes-language'),
                  value: notesLanguages.any((e) => e.$1 == settings.meetingNotesLanguage)
                      ? settings.meetingNotesLanguage
                      : 'auto',
                  onChanged: (v) => settings.meetingNotesLanguage = v ?? 'auto',
                  items: [
                    for (final (code, _) in notesLanguages)
                      DropdownMenuItem(value: code, child: Text(notesLanguageLabel(l, code))),
                  ],
                ),
              ),
              SettingsRow(
                key: const Key('meeting-auto-end'),
                title: l.mnSettingsAutoEnd,
                description: l.mnSettingsAutoEndHint,
                onTap: () => settings.meetingAutoEndEnabled = !settings.meetingAutoEndEnabled,
                control: SpeaklySwitch(
                  value: settings.meetingAutoEndEnabled,
                  onChanged: (v) => settings.meetingAutoEndEnabled = v,
                ),
              ),
            ],
          ),
          PermissionsPanel(permissions: permissions, dragHelper: dragHelper, launchDiagnostics: launchDiagnostics),
          GroupLabel(l.audarSection),
          SettingsCard(
            children: [
              _AudarAccountTile(auth: audarAuth),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        key: const Key('audar-api-base'),
                        initialValue: settings.audarApiBase,
                        style: const TextStyle(fontSize: SpeaklyTokens.fsBase),
                        decoration: InputDecoration(labelText: l.audarApiBase),
                        onFieldSubmitted: (v) => settings.audarApiBase = v,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        key: const Key('audar-language'),
                        initialValue: settings.audarLanguage,
                        style: const TextStyle(fontSize: SpeaklyTokens.fsBase),
                        decoration: InputDecoration(labelText: l.audarLanguage),
                        onFieldSubmitted: (v) => settings.audarLanguage = v,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    },
  );

  Widget _switchRow(Key? key, String title, bool value, ValueChanged<bool> onChanged) => SettingsRow(
    key: key,
    title: title,
    onTap: () => onChanged(!value),
    control: SpeaklySwitch(value: value, onChanged: onChanged),
  );
}

/// Selectable card for one dictation mode (`--sc-tile-active` when chosen).
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.panel : c.bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
          side: BorderSide(color: selected ? c.ink : c.hairline, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          hoverColor: c.panelHover,
          borderRadius: BorderRadius.circular(SpeaklyTokens.radiusCard),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(icon, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: SpeaklyTokens.fsMd, fontWeight: FontWeight.w600, color: c.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        description,
                        style: TextStyle(fontSize: SpeaklyTokens.fsSm, color: c.muted, height: 1.45),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: SpeaklyTokens.state,
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? c.ink : Colors.transparent,
                    border: Border.all(color: selected ? c.ink : c.hairlineStrong, width: 1.5),
                  ),
                  child: selected ? Icon(Icons.check_rounded, size: 12, color: c.bg) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sign-in state of the Audar account, with the matching action.
class _AudarAccountTile extends StatelessWidget {
  const _AudarAccountTile({required this.auth});
  final AudarAuth auth;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = SpeaklyColors.of(context);
    Widget avatar(Widget child, {bool filled = false}) => Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? c.ink : c.panel2,
        borderRadius: BorderRadius.circular(SpeaklyTokens.radiusChip + 1),
      ),
      child: child,
    );
    switch (auth.status) {
      case AudarAuthStatus.signedOut:
        return SettingsRow(
          leading: avatar(Icon(Icons.person_outline_rounded, size: 18, color: c.muted)),
          title: l.audarSignedOut,
          control: FilledButton(
            key: const Key('audar-sign-in'),
            onPressed: () => unawaited(auth.signIn()),
            child: Text(l.audarSignIn),
          ),
        );
      case AudarAuthStatus.signingIn:
        return SettingsRow(
          leading: avatar(
            SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.ink)),
          ),
          title: l.audarSigningIn,
          control: TextButton(
            key: const Key('audar-cancel-sign-in'),
            onPressed: auth.cancelSignIn,
            child: Text(l.audarCancel),
          ),
        );
      case AudarAuthStatus.signedIn:
        final a = auth.account;
        final name = [
          a?.email,
          a?.displayName,
        ].whereType<String>().firstWhere((s) => s.isNotEmpty, orElse: () => 'Audar');
        final balance = a?.balance;
        return SettingsRow(
          leading: avatar(
            Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(color: c.bg, fontWeight: FontWeight.w600, fontSize: SpeaklyTokens.fsMd),
            ),
            filled: true,
          ),
          title: l.audarSignedInAs(name),
          description: balance == null ? null : l.audarBalance('${balance.toStringAsFixed(2)} ${a!.currency}'.trim()),
          control: OutlinedButton(
            key: const Key('audar-sign-out'),
            onPressed: () => unawaited(auth.signOut()),
            child: Text(l.audarSignOut),
          ),
        );
    }
  }
}
