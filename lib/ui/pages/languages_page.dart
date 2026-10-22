import 'package:flutter/material.dart';

import '../../app/settings_repository.dart';
import '../../core/data/tables.g.dart' as tables;
import '../../core/i18n/language_variants.dart';

class LanguagesPage extends StatelessWidget {
  const LanguagesPage({super.key, required this.settings, required this.systemLocale});
  final SettingsRepository settings;
  final String systemLocale;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final mode = settings.languageVariantMode;
          final map = settings.outputLanguageMap(systemLocale);
          final spoken = settings.spokenLanguages;
          return ListView(padding: const EdgeInsets.all(24), children: [
            Text('Languages', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            Text('Output spelling', style: Theme.of(context).textTheme.titleMedium),
            SegmentedButton<String>(
              key: const Key('variant-mode'),
              segments: const [
                ButtonSegment(value: 'system', label: Text('Follow system')),
                ButtonSegment(value: 'manual', label: Text('Choose')),
              ],
              selected: {mode},
              onSelectionChanged: (s) => settings.languageVariantMode = s.first,
            ),
            const SizedBox(height: 8),
            for (final g in languageVariantGroups)
              ListTile(
                title: Text(g.baseCode == 'en' ? 'English' : 'Chinese'),
                subtitle: Text('System locale $systemLocale → ${defaultVariantForBase(g.baseCode, systemLocale)}'),
                trailing: DropdownButton<String>(
                  key: Key('variant-${g.baseCode}'),
                  value: map[g.baseCode],
                  onChanged: mode == 'manual' ? (v) => settings.setOutputVariant(g.baseCode, v!) : null,
                  items: [for (final v in g.variants) DropdownMenuItem(value: v, child: Text(v))],
                ),
              ),
            const Divider(height: 32),
            Text('Languages I speak (${spoken.length})', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (code, name) in tables.spokenLanguages)
                FilterChip(
                  key: Key('spoken-$code'),
                  label: Text(name),
                  tooltip: code,
                  selected: spoken.contains(code),
                  onSelected: (on) =>
                      settings.spokenLanguages = on ? [...spoken, code] : spoken.where((c) => c != code).toList(),
                ),
            ]),
          ]);
        },
      );
}
