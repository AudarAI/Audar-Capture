import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/settings_repository.dart';
import '../../app/spoken_language_controller.dart';
import '../../core/i18n/speech_languages.dart';
import '../../l10n/app_localizations.dart';
import '../meetings/meeting_format.dart' show transcriptDirection;
import '../theme/tokens.dart';
import 'components.dart';

/// A language's name in the interface language, shown under its native name.
String spokenLanguageLocalName(AppLocalizations l, String code) =>
    switch (spokenBaseCode(code)) {
      'ar' => l.slLangAr,
      'en' => l.slLangEn,
      'zh' => l.slLangZh,
      'ja' => l.slLangJa,
      'ko' => l.slLangKo,
      'es' => l.slLangEs,
      'fr' => l.slLangFr,
      'de' => l.slLangDe,
      'pt' => l.slLangPt,
      'ru' => l.slLangRu,
      _ => code,
    };

/// Name of a variant id (the base id is the plain language).
String spokenVariantLabel(AppLocalizations l, String id) => switch (id) {
  EdgeSpeechLanguages.gulfArabic => l.edgeModeGulf,
  'ar' => l.edgeModeAr,
  _ => spokenLanguageLocalName(l, id),
};

/// How an id reads in a summary: the native name, plus the variant if any.
String spokenIdLabel(AppLocalizations l, String id) {
  final info = spokenLanguageInfo(id);
  if (info == null) return id;
  return id == info.code
      ? info.nativeName
      : '${info.nativeName} – ${spokenVariantLabel(l, id)}';
}

/// One line for a choice: native names joined, or "Automatic".
String spokenSelectionSummary(AppLocalizations l, List<String> selection) =>
    selection.isEmpty
    ? l.slAutomatic
    : selection.map((id) => spokenIdLabel(l, id)).join(' · ');

String speechEngineName(AppLocalizations l, String engine) =>
    engine == speechEngineEdge ? l.seLocal : l.seCloud;

/// What is wrong with a choice on [engine], in words.
String spokenIssueMessage(
  AppLocalizations l,
  SpeechLanguageIssue issue,
  String engine,
) {
  final name = speechEngineName(l, engine);
  final languages = issue.languages
      .map((id) => spokenIdLabel(l, id))
      .join(' · ');
  return switch (issue.problem) {
    SpeechLanguageProblem.unsupported => l.slIssueUnsupported(name, languages),
    SpeechLanguageProblem.tooMany => l.slIssueTooMany(name),
    SpeechLanguageProblem.combination => l.slIssueCombination(name, languages),
  };
}

/// Localised names to search by, so "Arabic" or "阿拉伯语" find العربية.
List<String> Function(SpokenLanguage) spokenSearchTerms(AppLocalizations l) =>
    (language) => [
      spokenLanguageLocalName(l, language.code),
      for (final v in language.variants) spokenVariantLabel(l, v.id),
    ];

/// Opens the picker for the selected engine; resolves with the saved choice,
/// or null when cancelled.
Future<List<String>?> showSpokenLanguagePicker(
  BuildContext context, {
  required List<String> initial,
  required String engine,
}) {
  final l = AppLocalizations.of(context);
  final controller = SpokenLanguagePickerController(
    initial: initial,
    engine: engine,
    extraSearchTerms: spokenSearchTerms(l),
  );
  return showDialog<List<String>>(
    context: context,
    builder: (_) => SpokenLanguagePickerDialog(controller: controller),
  ).whenComplete(controller.dispose);
}

/// The picker in a dialog with Cancel and Save.
class SpokenLanguagePickerDialog extends StatelessWidget {
  const SpokenLanguagePickerDialog({super.key, required this.controller});
  final SpokenLanguagePickerController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => AlertDialog(
        scrollable: true,
        title: Text(l.slTitle),
        content: SizedBox(
          width: 480,
          child: SpokenLanguagePicker(controller: controller),
        ),
        actions: [
          TextButton(
            key: const Key('spoken-languages-cancel'),
            onPressed: () {
              controller.cancel();
              Navigator.pop(context);
            },
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const Key('spoken-languages-save'),
            onPressed: controller.canSave
                ? () => Navigator.pop(context, controller.save())
                : null,
            child: Text(l.save),
          ),
        ],
      ),
    );
  }
}

/// The searchable spoken-language picker without any frame, for a dialog
/// (Settings) or a page (onboarding). All state lives in [controller].
class SpokenLanguagePicker extends StatefulWidget {
  const SpokenLanguagePicker({
    super.key,
    required this.controller,
    this.autofocus = true,
  });
  final SpokenLanguagePickerController controller;
  final bool autofocus;

  @override
  State<SpokenLanguagePicker> createState() => _SpokenLanguagePickerState();
}

class _SpokenLanguagePickerState extends State<SpokenLanguagePicker> {
  // Text-field plumbing only; the query itself lives in the controller.
  late final _text = TextEditingController(text: widget.controller.query);
  final _searchFocus = FocusNode(debugLabel: 'spoken-language-search');

  SpokenLanguagePickerController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_syncText);
  }

  @override
  void didUpdateWidget(SpokenLanguagePicker old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_syncText);
      widget.controller.addListener(_syncText);
      _syncText();
    }
  }

  void _syncText() {
    if (_text.text != _c.query) _text.text = _c.query;
  }

  @override
  void dispose() {
    _c.removeListener(_syncText);
    _text.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _submit() {
    if (_c.addFirstResult()) _c.query = '';
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final c = AudarColors.of(context);
      final engine = _c.engine.engine;
      final engineName = speechEngineName(l, engine);
      final issue = _c.issue;
      final results = _c.results;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.slEngine(engineName),
            key: const Key('spoken-languages-engine'),
            style: TextStyle(
              fontSize: AudarTokens.fsBase,
              color: c.muted,
              height: 1.45,
            ),
          ),
          if (issue != null) ...[
            const SizedBox(height: AudarTokens.s3),
            _IssueBox(
              key: const Key('spoken-languages-issue'),
              message: spokenIssueMessage(l, issue, engine),
              actions: [
                CompactButton(
                  key: const Key('spoken-languages-keep-supported'),
                  label: l.slKeepSupported,
                  onPressed: _c.keepSupported,
                ),
              ],
            ),
          ],
          const SizedBox(height: AudarTokens.s4),
          _SectionLabel(l.slSelected),
          SettingsCard(
            margin: EdgeInsets.zero,
            children: [
              if (_c.engine.supportsAutomatic)
                _OptionRow(
                  key: const Key('spoken-language-automatic'),
                  selected: _c.automatic,
                  radio: true,
                  title: l.slAutomatic,
                  subtitle: engine == speechEngineEdge
                      ? l.slAutomaticEdgeHint
                      : l.slAutomaticCloudHint,
                  onTap: _c.useAutomatic,
                ),
              for (final (i, id) in _c.selection.indexed)
                _selectedRow(l, i, id),
            ],
          ),
          if (_c.engine.maxLanguages == 1)
            _Hint(l.slOneAtATime(engineName))
          else if (_c.selection.length == 2 &&
              issue == null &&
              engine == speechEngineEdge)
            _Hint(l.slMixedEdgeHint),
          const SizedBox(height: AudarTokens.s4),
          TextField(
            key: const Key('spoken-language-search'),
            controller: _text,
            focusNode: _searchFocus,
            autofocus: widget.autofocus,
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontSize: AudarTokens.fsBase),
            decoration: InputDecoration(
              hintText: l.slSearch,
              prefixIcon: const Icon(LucideIcons.search, size: 16),
              isDense: true,
            ),
            onChanged: (v) => _c.query = v,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: AudarTokens.s3),
          if (results.isEmpty)
            EmptyState(
              icon: LucideIcons.searchX,
              message: l.slNoResults(_c.query.trim()),
              messageKey: const Key('spoken-language-no-results'),
              hint: l.slNoResultsHint(engineName),
            )
          else
            SettingsCard(
              margin: EdgeInsets.zero,
              children: [
                for (final language in results)
                  _resultRow(l, language, engineName),
              ],
            ),
        ],
      );
    },
  );

  Widget _selectedRow(AppLocalizations l, int index, String id) {
    final info = _c.engine.languageOf(id) ?? spokenLanguageInfo(id);
    final offered = _c.engine.offers(id);
    final kept = info == null;
    final unavailable = !offered && !(kept && _c.engine.acceptsKeptCode(id));
    final language = _c.engine.languageOf(id);
    final variants = language == null
        ? const <String>[]
        : _c.variantsOf(language);
    final role = index == 0 ? l.slMain : l.slAlso;
    final secondary = [
      role,
      if (info != null &&
          spokenLanguageLocalName(l, info.code) != info.nativeName)
        spokenLanguageLocalName(l, info.code),
      if (kept) l.slKept,
    ].join(' · ');
    return _SelectedRow(
      key: Key('spoken-language-selected-$id'),
      native: info?.nativeName ?? id,
      secondary: secondary,
      warning: unavailable
          ? l.slUnavailable(speechEngineName(l, _c.engine.engine))
          : null,
      removeKey: Key('spoken-language-remove-$id'),
      removeLabel: l.slRemove(info?.nativeName ?? id),
      onRemove: () => _c.remove(id),
      variantLabel: l.slVariant,
      variants: [for (final v in variants) (v, spokenVariantLabel(l, v))],
      variant: id,
      onVariant: language == null ? null : (v) => _c.setVariant(language, v),
    );
  }

  Widget _resultRow(
    AppLocalizations l,
    SpokenLanguage language,
    String engineName,
  ) {
    final state = _c.rowState(language);
    final local = spokenLanguageLocalName(l, language.code);
    final parts = [
      if (local != language.nativeName) local,
      if (state == SpokenLanguageRowState.blocked)
        l.slNotCombinable(engineName),
    ];
    return _OptionRow(
      key: Key('spoken-language-option-${language.code}'),
      selected: state == SpokenLanguageRowState.selected,
      radio: state == SpokenLanguageRowState.choose,
      native: true,
      title: language.nativeName,
      subtitle: parts.isEmpty ? null : parts.join(' · '),
      trailing: switch (state) {
        SpokenLanguageRowState.add => (LucideIcons.plus, l.slAdd),
        SpokenLanguageRowState.blocked => (LucideIcons.ban, null),
        _ => null,
      },
      onTap: switch (state) {
        SpokenLanguageRowState.add || SpokenLanguageRowState.choose => () {
          _c.add(language.code);
          _searchFocus.requestFocus();
        },
        _ => null,
      },
    );
  }
}

/// A warning with its actions underneath, so long labels at large text
/// sizes wrap instead of squeezing the message.
class _IssueBox extends StatelessWidget {
  const _IssueBox({
    super.key,
    required this.message,
    this.title,
    this.actions = const [],
  });
  final String? title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: c.warnBorder),
        borderRadius: BorderRadius.circular(AudarTokens.radiusCard - 2),
      ),
      padding: const EdgeInsets.only(bottom: AudarTokens.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AudarNotice(tone: NoticeTone.warning, title: title, message: message),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AudarTokens.s4),
            child: Wrap(
              spacing: AudarTokens.s2,
              runSpacing: AudarTokens.s2,
              children: actions,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AudarTokens.s2, left: 2, right: 2),
    child: Text(text, style: monoCaps(AudarColors.of(context))),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AudarTokens.s2, left: 2, right: 2),
    child: Text(
      text,
      style: TextStyle(
        fontSize: AudarTokens.fsSm,
        color: AudarColors.of(context).muted,
        height: 1.45,
      ),
    ),
  );
}

/// A tappable row with a check or radio mark. Native names keep their own
/// reading direction whatever the interface language.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.selected,
    required this.title,
    this.subtitle,
    this.radio = false,
    this.native = false,
    this.trailing,
    this.onTap,
  });
  final bool selected;
  final bool radio;
  final bool native;
  final String title;
  final String? subtitle;
  final (IconData, String?)? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    final mark = radio || selected
        ? Icon(
            radio
                ? (selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded)
                : LucideIcons.check,
            size: 18,
            color: selected ? c.accent : c.muted,
          )
        : const SizedBox(width: 18);
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.panelHover,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AudarTokens.s4,
            vertical: AudarTokens.s3,
          ),
          child: Row(
            children: [
              mark,
              const SizedBox(width: AudarTokens.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      textDirection: native ? transcriptDirection(title) : null,
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: AudarTokens.fsSm,
                            color: c.muted,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing case (final icon, final label)) ...[
                const SizedBox(width: AudarTokens.s2),
                Tooltip(
                  message: label ?? '',
                  child: Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? c.muted2 : c.ink2,
                    semanticLabel: label,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A chosen language: native name, its role, a remove button and, where the
/// engine has them, its regional variants.
class _SelectedRow extends StatelessWidget {
  const _SelectedRow({
    super.key,
    required this.native,
    required this.secondary,
    required this.removeKey,
    required this.removeLabel,
    required this.onRemove,
    required this.variantLabel,
    required this.variants,
    required this.variant,
    this.warning,
    this.onVariant,
  });
  final String native;
  final String secondary;
  final String? warning;
  final Key removeKey;
  final String removeLabel;
  final VoidCallback onRemove;
  final String variantLabel;
  final List<(String, String)> variants;
  final String variant;
  final ValueChanged<String>? onVariant;

  @override
  Widget build(BuildContext context) {
    final c = AudarColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AudarTokens.s4,
        AudarTokens.s2,
        AudarTokens.s2,
        AudarTokens.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                warning == null ? LucideIcons.check : LucideIcons.triangleAlert,
                size: 18,
                color: warning == null ? c.accent : c.warn,
              ),
              const SizedBox(width: AudarTokens.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      native,
                      textDirection: transcriptDirection(native),
                      style: TextStyle(
                        fontSize: AudarTokens.fsMd,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        secondary,
                        style: TextStyle(
                          fontSize: AudarTokens.fsSm,
                          color: c.muted,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (warning != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          warning!,
                          style: TextStyle(
                            fontSize: AudarTokens.fsSm,
                            color: c.warn,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: removeKey,
                tooltip: removeLabel,
                onPressed: onRemove,
                icon: Icon(
                  LucideIcons.x,
                  size: 16,
                  color: c.ink2,
                  semanticLabel: removeLabel,
                ),
              ),
            ],
          ),
          if (variants.isNotEmpty && onVariant != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 18 + AudarTokens.s3,
                top: AudarTokens.s1,
                bottom: 4,
              ),
              // The label sits above the chips so they wrap as one group.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    variantLabel,
                    style: TextStyle(
                      fontSize: AudarTokens.fsSm,
                      color: c.muted,
                    ),
                  ),
                  const SizedBox(height: AudarTokens.s1),
                  Wrap(
                    spacing: AudarTokens.s2,
                    runSpacing: AudarTokens.s1,
                    children: [
                      for (final (id, label) in variants)
                        ChoiceChip(
                          key: Key('spoken-language-variant-$id'),
                          label: Text(label),
                          selected: id == variant,
                          onSelected: (_) => onVariant!(id),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shown where the saved languages don't suit the selected engine: says so
/// and offers a way back, without touching the engine.
class SpokenLanguageIssueNotice extends StatelessWidget {
  const SpokenLanguageIssueNotice({
    super.key,
    required this.settings,
    this.padding = EdgeInsets.zero,
  });
  final SettingsRepository settings;

  /// Space around the notice, only while it shows.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final issue = settings.speechLanguageIssue;
      if (issue == null) return const SizedBox.shrink();
      final l = AppLocalizations.of(context);
      final engine = settings.speechEngine;
      return Padding(
        padding: padding,
        child: _IssueBox(
          title: l.slIssueTitle(speechEngineName(l, engine)),
          message: spokenIssueMessage(l, issue, engine),
          actions: [
            CompactButton(
              key: const Key('spoken-languages-issue-choose'),
              label: l.slChooseLanguages,
              onPressed: () =>
                  unawaited(editSpokenLanguages(context, settings)),
            ),
            CompactButton(
              key: const Key('spoken-languages-issue-automatic'),
              label: l.slUseAutomatic,
              onPressed: () => settings.speechLanguages = const [],
            ),
          ],
        ),
      );
    },
  );
}

/// Opens the picker for the selected engine and stores what is saved.
Future<void> editSpokenLanguages(
  BuildContext context,
  SettingsRepository settings,
) async {
  final picked = await showSpokenLanguagePicker(
    context,
    initial: settings.speechLanguages,
    engine: settings.speechEngine,
  );
  if (picked != null) settings.speechLanguages = picked;
}

/// Settings row: the current choice and a button that opens the picker.
class SpokenLanguagesSettingsRow extends StatelessWidget {
  const SpokenLanguagesSettingsRow({super.key, required this.settings});
  final SettingsRepository settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final c = AudarColors.of(context);
      return SettingsRow(
        key: const Key('spoken-languages'),
        title: l.slTitle,
        description: l.slHint,
        control: CompactButton(
          key: const Key('spoken-languages-edit'),
          label: l.slChange,
          onPressed: () => unawaited(editSpokenLanguages(context, settings)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              spokenSelectionSummary(l, settings.speechLanguages),
              key: const Key('spoken-languages-summary'),
              style: TextStyle(
                fontSize: AudarTokens.fsBase,
                fontWeight: FontWeight.w500,
                color: c.ink2,
              ),
            ),
            SpokenLanguageIssueNotice(
              key: const Key('spoken-languages-row-issue'),
              settings: settings,
              padding: const EdgeInsets.only(top: AudarTokens.s3),
            ),
          ],
        ),
      );
    },
  );
}
