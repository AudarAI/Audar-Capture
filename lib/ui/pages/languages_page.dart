import 'package:flutter/material.dart';

import '../../app/settings_repository.dart';
import '../../core/data/tables.g.dart' as tables;
import '../../core/i18n/language_variants.dart';
import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import '../widgets/components.dart';

class LanguagesPage extends StatelessWidget {
  const LanguagesPage({super.key, required this.settings, required this.systemLocale});
  final SettingsRepository settings;
  final String systemLocale;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final mode = settings.languageVariantMode;
      final map = settings.outputLanguageMap(systemLocale);
      final spoken = settings.spokenLanguages;
      return SpeaklyPage(
        title: l.languagesTitle,
        subtitle: Text(l.languagesSubtitle),
        children: [
          GroupLabel(
            l.outputSpelling,
            trailing: SegmentedPills<String>(
              key: const Key('variant-mode'),
              segments: [('system', l.followSystem), ('manual', l.chooseManually)],
              selected: mode,
              onChanged: (v) => settings.languageVariantMode = v,
            ),
          ),
          SettingsCard(
            children: [
              for (final g in languageVariantGroups)
                SettingsRow(
                  title: g.baseCode == 'en' ? l.languageEnglish : l.languageChinese,
                  description: l.variantFromLocale(systemLocale, defaultVariantForBase(g.baseCode, systemLocale)),
                  control: SpeaklyDropdown<String>(
                    dropdownKey: Key('variant-${g.baseCode}'),
                    value: map[g.baseCode],
                    onChanged: mode == 'manual' ? (v) => settings.setOutputVariant(g.baseCode, v!) : null,
                    items: [for (final v in g.variants) DropdownMenuItem(value: v, child: Text(v))],
                  ),
                ),
            ],
          ),
          GroupLabel(l.spokenLanguagesTitle(spoken.length)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (code, name) in tables.spokenLanguages)
                _LanguageChip(
                  key: Key('spoken-$code'),
                  label: name,
                  tooltip: code,
                  selected: spoken.contains(code),
                  onSelected: (on) =>
                      settings.spokenLanguages = on ? [...spoken, code] : spoken.where((c) => c != code).toList(),
                ),
            ],
          ),
        ],
      );
    },
  );
}

/// Toggleable language pill: outlined when off, ink-filled when on.
class _LanguageChip extends StatelessWidget {
  const _LanguageChip({
    super.key,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onSelected,
  });
  final String label;
  final String tooltip;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = SpeaklyColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => onSelected(!selected),
          borderRadius: BorderRadius.circular(999),
          hoverColor: selected ? Colors.transparent : c.panel2,
          child: AnimatedContainer(
            duration: SpeaklyTokens.state,
            padding: EdgeInsets.fromLTRB(selected ? 10 : 14, 7, 14, 7),
            decoration: BoxDecoration(
              color: selected ? c.ink : c.bg,
              border: Border.all(color: selected ? c.ink : c.hairlineStrong),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[Icon(Icons.check_rounded, size: 14, color: c.bg), const SizedBox(width: 5)],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: SpeaklyTokens.fsBase,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? c.bg : c.ink2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
