import 'package:flutter/material.dart';

import '../../app/settings_repository.dart';
import '../../services/flow/flow_client.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings, required this.flow});
  final SettingsRepository settings;
  final FlowClient flow;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(24), children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          Text('Dictation mode', style: Theme.of(context).textTheme.titleMedium),
          RadioGroup<String>(
            groupValue: settings.voiceInputMode,
            onChanged: (v) => settings.voiceInputMode = v!,
            child: const Column(children: [
              RadioListTile(
                  key: Key('mode-polish'),
                  value: 'polish',
                  title: Text('AI polish'),
                  subtitle: Text('Cleans up filler words and formatting (formatLevel 1)')),
              RadioListTile(
                  key: Key('mode-faithful'),
                  value: 'faithful',
                  title: Text('Faithful'),
                  subtitle: Text('Inserts what you said (formatLevel 0)')),
            ]),
          ),
          SwitchListTile(
            key: const Key('middle-result'),
            title: const Text('Show live transcript while dictating'),
            value: settings.showDictationMiddleResult,
            onChanged: (v) => settings.showDictationMiddleResult = v,
          ),
          SwitchListTile(
            title: const Text('Dictation enabled'),
            value: settings.dictationEnabled,
            onChanged: (v) => settings.dictationEnabled = v,
          ),
          SwitchListTile(
            key: const Key('agent-mode'),
            title: const Text('Double-press opens Ask Genspark'),
            value: settings.agentModeEnabled,
            onChanged: (v) => settings.agentModeEnabled = v,
          ),
          ListTile(
            title: const Text('Audio codec'),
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
          Text('Connection (developer)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: settings.serverBase,
            decoration: const InputDecoration(labelText: 'Voice server (wss://…)'),
            onFieldSubmitted: (v) => settings.serverBase = v.trim(),
          ),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: settings.sessionId,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'session_id cookie', helperText: 'Stored locally in plain text; never logged.'),
            onFieldSubmitted: (v) => settings.sessionId = v.trim(),
          ),
          const SizedBox(height: 8),
          StreamBuilder<FlowConnState>(
            stream: flow.states,
            initialData: flow.state,
            builder: (context, s) => Text('Connection: ${s.data?.name}'),
          ),
        ]),
      );
}
