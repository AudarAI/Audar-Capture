import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_locale.dart';
import '../../app/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../../platform/permission_helper_panel.dart';
import '../../platform/system_permissions.dart';
import '../../services/auth/audar_auth.dart';
import '../../services/edge/edge_model_manager.dart';
import '../../services/edge/speaker_model_manager.dart';
import '../../services/permissions/drag_helper.dart';
import '../meetings/meeting_format.dart';
import '../permissions_ui.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';
import 'speech_engine_section.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.audarAuth,
    this.permissions = const UngatedPermissions(),
    this.dragHelper,
    this.launchDiagnostics = const NoPermissionHelper(),
    this.hasTray = false,
    this.edge,
    this.speakers,
    this.fileDialogs = const NativeFileDialogs(),
    this.onReplaySetup,
  });

  /// Help › Replay setup guide; null hides the Help section.
  final VoidCallback? onReplaySetup;

  /// The on-device model; null hides the speech engine choice.
  final EdgeModelManager? edge;

  /// Speaker labels for on-device meetings (shown with [edge]).
  final SpeakerModelManager? speakers;
  final FileDialogs fileDialogs;
  final SettingsRepository settings;
  final AudarAuth audarAuth;
  final SystemPermissions permissions;
  final PermissionDragHelper? dragHelper;
  final LaunchDiagnosticsSource launchDiagnostics;

  /// Shows the menu bar options (macOS runner only).
  final bool hasTray;

  /// Language names are shown in their own script so they stay recognisable
  /// whatever the current UI language is.
  static String _languageLabel(AppLocalizations l, String code) =>
      switch (code) {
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
      return AudarPage(
        title: l.settingsTitle,
        subtitle: Text(l.settingsSubtitle),
        children: [
          GroupLabel(l.settingsGeneral),
          SettingsCard(
            children: [
              SettingsRow(
                title: l.interfaceLanguage,
                control: AudarDropdown<String>(
                  dropdownKey: const Key('ui-language'),
                  value: settings.language,
                  onChanged: (v) => settings.language = v ?? uiLanguageSystem,
                  items: [
                    for (final code in uiLanguageOptions)
                      DropdownMenuItem(
                        value: code,
                        child: Text(_languageLabel(l, code)),
                      ),
                  ],
                ),
              ),
              if (hasTray)
                SettingsRow(
                  key: const Key('auto-hide-dock'),
                  title: l.settingsAutoHideDock,
                  description: l.settingsAutoHideDockHint,
                  onTap: () =>
                      settings.autoHideDockIcon = !settings.autoHideDockIcon,
                  control: AudarSwitch(
                    value: settings.autoHideDockIcon,
                    onChanged: (v) => settings.autoHideDockIcon = v,
                  ),
                ),
            ],
          ),
          GroupLabel(l.featureDictation),
          SettingsCard(
            children: [
              _switchRow(
                const Key('middle-result'),
                l.showLiveTranscript,
                settings.showDictationMiddleResult,
                (v) => settings.showDictationMiddleResult = v,
              ),
              _switchRow(
                null,
                l.dictationEnabled,
                settings.dictationEnabled,
                (v) => settings.dictationEnabled = v,
              ),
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
                control: AudarDropdown<String>(
                  dropdownKey: const Key('meeting-notes-language'),
                  value:
                      notesLanguages.any(
                        (e) => e.$1 == settings.meetingNotesLanguage,
                      )
                      ? settings.meetingNotesLanguage
                      : 'auto',
                  onChanged: (v) => settings.meetingNotesLanguage = v ?? 'auto',
                  items: [
                    for (final (code, _) in notesLanguages)
                      DropdownMenuItem(
                        value: code,
                        child: Text(notesLanguageLabel(l, code)),
                      ),
                  ],
                ),
              ),
              SettingsRow(
                key: const Key('meeting-auto-end'),
                title: l.mnSettingsAutoEnd,
                description: l.mnSettingsAutoEndHint,
                onTap: () => settings.meetingAutoEndEnabled =
                    !settings.meetingAutoEndEnabled,
                control: AudarSwitch(
                  value: settings.meetingAutoEndEnabled,
                  onChanged: (v) => settings.meetingAutoEndEnabled = v,
                ),
              ),
              SettingsRow(
                key: const Key('meeting-system-audio'),
                title: l.mnRecordSystemAudio,
                description: l.mnRecordSystemAudioDesc,
                onTap: () => settings.meetingRecordSystemAudio =
                    !settings.meetingRecordSystemAudio,
                control: AudarSwitch(
                  value: settings.meetingRecordSystemAudio,
                  onChanged: (v) => settings.meetingRecordSystemAudio = v,
                ),
              ),
            ],
          ),
          PermissionsPanel(
            permissions: permissions,
            dragHelper: dragHelper,
            launchDiagnostics: launchDiagnostics,
          ),
          if (edge != null)
            SpeechEngineSection(
              settings: settings,
              edge: edge!,
              speakers: speakers,
              fileDialogs: fileDialogs,
            ),
          if (onReplaySetup != null) ...[
            GroupLabel(l.helpSection),
            SettingsCard(
              children: [
                SettingsRow(
                  key: const Key('replay-setup'),
                  title: l.frReplay,
                  description: l.frReplayHint,
                  onTap: onReplaySetup,
                  control: const Icon(Icons.chevron_right_rounded, size: 20),
                ),
              ],
            ),
          ],
          GroupLabel(l.audarSection),
          SettingsCard(
            children: [
              _AudarAccountTile(auth: audarAuth),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Row(
                  spacing: 12,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (settings.audarApiBaseEditable)
                      Expanded(
                        flex: 3,
                        child: _LabeledField(
                          label: l.audarApiBase,
                          child: TextFormField(
                            key: const Key('audar-api-base'),
                            initialValue: settings.audarApiBase,
                            style: const TextStyle(
                              fontSize: AudarTokens.fsBase,
                            ),
                            onFieldSubmitted: (v) => settings.audarApiBase = v,
                          ),
                        ),
                      ),
                    Expanded(
                      flex: 2,
                      child: _LabeledField(
                        label: l.audarLanguage,
                        child: TextFormField(
                          key: const Key('audar-language'),
                          initialValue: settings.audarLanguage,
                          style: const TextStyle(fontSize: AudarTokens.fsBase),
                          onFieldSubmitted: (v) => settings.audarLanguage = v,
                        ),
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

  Widget _switchRow(
    Key? key,
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SettingsRow(
    key: key,
    title: title,
    onTap: () => onChanged(!value),
    control: AudarSwitch(value: value, onChanged: onChanged),
  );
}

/// A small label above an input, like a native form.
class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AudarTokens.fsSm,
              fontWeight: FontWeight.w500,
              color: c.muted,
            ),
          ),
        ),
        child,
      ],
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
    final c = AudarColors.of(context);
    Widget avatar(Widget child, {bool filled = false}) => Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? c.ink : c.panel2,
        shape: BoxShape.circle,
      ),
      child: child,
    );
    switch (auth.status) {
      case AudarAuthStatus.signedOut:
        return SettingsRow(
          leading: avatar(
            Icon(Icons.person_outline_rounded, size: 18, color: c.muted),
          ),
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
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: c.ink),
            ),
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
        final name = [a?.email, a?.displayName].whereType<String>().firstWhere(
          (s) => s.isNotEmpty,
          orElse: () => 'Audar',
        );
        final balance = a?.balance;
        return SettingsRow(
          leading: avatar(
            Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(
                color: c.bg,
                fontWeight: FontWeight.w600,
                fontSize: AudarTokens.fsMd,
              ),
            ),
            filled: true,
          ),
          title: l.audarSignedInAs(name),
          description: balance == null
              ? null
              : l.audarBalance(
                  '${balance.toStringAsFixed(2)} ${a!.currency}'.trim(),
                ),
          control: OutlinedButton(
            key: const Key('audar-sign-out'),
            onPressed: auth.signOut,
            child: Text(l.audarSignOut),
          ),
        );
    }
  }
}
