import 'package:flutter/material.dart';

import '../../app/app_locale.dart';
import '../../app/settings_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../services/flow/flow_client.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings, required this.flow});
  final SettingsRepository settings;
  final FlowClient flow;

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
        listenable: settings,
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
