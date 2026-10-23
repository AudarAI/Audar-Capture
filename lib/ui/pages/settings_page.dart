import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_locale.dart';
import '../../app/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/permission_helper_panel.dart';
import '../../platform/system_permissions.dart';
import '../../services/auth/audar_auth.dart';
import '../../services/flow/flow_client.dart';
import '../../services/permissions/drag_helper.dart';
import '../permissions_ui.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.flow,
    required this.audarAuth,
    this.permissions = const UngatedPermissions(),
    this.dragHelper,
    this.launchDiagnostics = const NoPermissionHelper(),
    this.hasTray = false,
  });
  final SettingsRepository settings;
  final FlowClient flow;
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

  static String _connState(AppLocalizations l, FlowConnState? s) => switch (s) {
        FlowConnState.connecting => l.connConnecting,
        FlowConnState.ready => l.connReady,
        FlowConnState.backoff => l.connBackoff,
        FlowConnState.closed => l.connClosed,
        _ => l.connIdle,
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([settings, audarAuth]),
        builder: (context, _) {
          final l = AppLocalizations.of(context);
          return ListView(padding: const EdgeInsets.all(24), children: [
            Text(l.settingsTitle, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            ListTile(
              title: Text(l.interfaceLanguage),
              trailing: DropdownButton<String>(
                key: const Key('ui-language'),
                value: settings.language,
                onChanged: (v) => settings.language = v ?? uiLanguageSystem,
                items: [
                  for (final code in uiLanguageOptions)
                    DropdownMenuItem(value: code, child: Text(_languageLabel(l, code))),
                ],
              ),
            ),
            if (hasTray)
              SwitchListTile(
                key: const Key('auto-hide-dock'),
                title: Text(l.settingsAutoHideDock),
                subtitle: Text(l.settingsAutoHideDockHint),
                value: settings.autoHideDockIcon,
                onChanged: (v) => settings.autoHideDockIcon = v,
              ),
            const SizedBox(height: 8),
            Text(l.dictationMode, style: Theme.of(context).textTheme.titleMedium),
            RadioGroup<String>(
              groupValue: settings.voiceInputMode,
              onChanged: (v) => settings.voiceInputMode = v!,
              child: Column(children: [
                RadioListTile(
                    key: const Key('mode-polish'),
                    value: 'polish',
                    title: Text(l.modePolish),
                    subtitle: Text(l.modePolishDesc)),
                RadioListTile(
                    key: const Key('mode-faithful'),
                    value: 'faithful',
                    title: Text(l.modeFaithful),
                    subtitle: Text(l.modeFaithfulDesc)),
              ]),
            ),
            SwitchListTile(
              key: const Key('middle-result'),
              title: Text(l.showLiveTranscript),
              value: settings.showDictationMiddleResult,
              onChanged: (v) => settings.showDictationMiddleResult = v,
            ),
            SwitchListTile(
              title: Text(l.dictationEnabled),
              value: settings.dictationEnabled,
              onChanged: (v) => settings.dictationEnabled = v,
            ),
            SwitchListTile(
              key: const Key('agent-mode'),
              title: Text(l.agentModeSetting),
              value: settings.agentModeEnabled,
              onChanged: (v) => settings.agentModeEnabled = v,
            ),
            ListTile(
              title: Text(l.audioCodec),
              trailing: DropdownButton<String>(
                value: settings.audioCodec,
                onChanged: (v) => settings.audioCodec = v!,
                items: const [
                  DropdownMenuItem(value: 'opus', child: Text('Opus')),
                  DropdownMenuItem(value: 'pcm', child: Text('PCM16')),
                ],
              ),
            ),
            PermissionsPanel(
                permissions: permissions, dragHelper: dragHelper, launchDiagnostics: launchDiagnostics),
            const Divider(height: 32),
            Text(l.audarSection, style: Theme.of(context).textTheme.titleMedium),
            ListTile(
              title: Text(l.sttBackend),
              trailing: DropdownButton<String>(
                key: const Key('stt-backend'),
                value: settings.sttBackend,
                onChanged: (v) => settings.sttBackend = v!,
                items: const [
                  DropdownMenuItem(value: 'genspark', child: Text('Genspark')),
                  DropdownMenuItem(value: 'audar', child: Text('Audar')),
                ],
              ),
            ),
            _AudarAccountTile(auth: audarAuth),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('audar-api-base'),
              initialValue: settings.audarApiBase,
              decoration: InputDecoration(labelText: l.audarApiBase),
              onFieldSubmitted: (v) => settings.audarApiBase = v,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('audar-language'),
              initialValue: settings.audarLanguage,
              decoration: InputDecoration(labelText: l.audarLanguage),
              onFieldSubmitted: (v) => settings.audarLanguage = v,
            ),
            const Divider(height: 32),
            Text(l.connectionSection, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: settings.serverBase,
              decoration: InputDecoration(labelText: l.voiceServer),
              onFieldSubmitted: (v) => settings.serverBase = v.trim(),
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: settings.sessionId,
              obscureText: true,
              decoration: InputDecoration(labelText: l.sessionCookie, helperText: l.sessionCookieHelp),
              onFieldSubmitted: (v) => settings.sessionId = v.trim(),
            ),
            const SizedBox(height: 8),
            StreamBuilder<FlowConnState>(
              stream: flow.states,
              initialData: flow.state,
              builder: (context, s) => Text(l.connectionState(_connState(l, s.data))),
            ),
          ]);
        },
      );
}

/// Sign-in state of the Audar account, with the matching action.
class _AudarAccountTile extends StatelessWidget {
  const _AudarAccountTile({required this.auth});
  final AudarAuth auth;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    switch (auth.status) {
      case AudarAuthStatus.signedOut:
        return ListTile(
          title: Text(l.audarSignedOut),
          trailing: FilledButton(
            key: const Key('audar-sign-in'),
            onPressed: () => unawaited(auth.signIn()),
            child: Text(l.audarSignIn),
          ),
        );
      case AudarAuthStatus.signingIn:
        return ListTile(
          leading: const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          title: Text(l.audarSigningIn),
          trailing: TextButton(
            key: const Key('audar-cancel-sign-in'),
            onPressed: auth.cancelSignIn,
            child: Text(l.audarCancel),
          ),
        );
      case AudarAuthStatus.signedIn:
        final a = auth.account;
        final name = [a?.email, a?.displayName].whereType<String>().firstWhere((s) => s.isNotEmpty, orElse: () => 'Audar');
        final balance = a?.balance;
        return ListTile(
          title: Text(l.audarSignedInAs(name)),
          subtitle: balance == null ? null : Text(l.audarBalance('${balance.toStringAsFixed(2)} ${a!.currency}'.trim())),
          trailing: OutlinedButton(
            key: const Key('audar-sign-out'),
            onPressed: () => unawaited(auth.signOut()),
            child: Text(l.audarSignOut),
          ),
        );
    }
  }
}
