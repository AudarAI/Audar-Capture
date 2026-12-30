import 'package:flutter/foundation.dart';

import '../core/i18n/speech_languages.dart';

/// How a language row in the picker can be acted on.
enum SpokenLanguageRowState {
  /// Already chosen (as the main language or a variant of it, or as an extra one).
  selected,

  /// Can be added alongside what is chosen.
  add,

  /// The engine takes one language: choosing it replaces the current one.
  choose,

  /// Can't be combined with what is chosen on this engine.
  blocked,
}

/// State of the spoken-language picker: a draft of the choice, the search
/// and what the engine allows. Shared by Settings and onboarding; nothing is
/// stored until [save].
///
/// The engine is fixed for the picker's life: the picker never changes where
/// speech is processed, it only offers what that engine accepts.
class SpokenLanguagePickerController extends ChangeNotifier {
  SpokenLanguagePickerController({
    required List<String> initial,
    required String engine,
    this.extraSearchTerms,
  }) : engine = speechLanguagesFor(engine),
       _initial = List.unmodifiable(sanitizeSpeechLanguages(initial)) {
    _draft = [..._initial];
  }

  /// What the selected engine accepts.
  final SpeechEngineLanguages engine;

  /// Localised names to search by, besides the native and English names.
  final List<String> Function(SpokenLanguage language)? extraSearchTerms;

  List<String> _initial;
  late List<String> _draft;
  String _query = '';

  /// The choice being edited, main language first; empty = Automatic.
  List<String> get selection => List.unmodifiable(_draft);

  /// The choice as it was opened (or last saved).
  List<String> get initial => _initial;

  bool get automatic => _draft.isEmpty;

  bool get dirty => !_same(_draft, _initial);

  /// Null when the draft works with [engine].
  SpeechLanguageIssue? get issue => engine.check(_draft);

  bool get canSave => issue == null && (!automatic || engine.supportsAutomatic);

  String get query => _query;
  set query(String v) {
    if (v == _query) return;
    _query = v;
    notifyListeners();
  }

  /// The engine's languages matching [query] (native, English or localised
  /// name, code or variant terms), in the engine's order.
  List<SpokenLanguage> get results {
    final q = _fold(_query);
    if (q.isEmpty) return engine.languages;
    return [
      for (final l in engine.languages)
        if (_terms(l).any((t) => _fold(t).contains(q))) l,
    ];
  }

  Iterable<String> _terms(SpokenLanguage l) sync* {
    yield l.code;
    yield l.nativeName;
    yield l.englishName;
    for (final v in l.variants) {
      yield v.id;
      yield* v.searchTerms;
    }
    yield* extraSearchTerms?.call(l) ?? const [];
  }

  /// The chosen id for [language] (the base or one of its variants), if any.
  String? chosenIdFor(SpokenLanguage language) {
    for (final id in _draft) {
      if (language.ids.contains(id)) return id;
    }
    return null;
  }

  SpokenLanguageRowState rowState(SpokenLanguage language) {
    final chosen = chosenIdFor(language) != null;
    if (engine.maxLanguages == 1) {
      // Choosing a language that is one of several keeps only that one.
      return chosen && _draft.length == 1
          ? SpokenLanguageRowState.selected
          : SpokenLanguageRowState.choose;
    }
    if (chosen) return SpokenLanguageRowState.selected;
    final next = [..._draft, language.code];
    if (_draft.length >= engine.maxLanguages ||
        !engine.supportsCombination(next)) {
      return SpokenLanguageRowState.blocked;
    }
    return SpokenLanguageRowState.add;
  }

  /// Adds [code]: as the only language on a one-language engine, otherwise
  /// alongside the current ones. Ignored when the engine can't take it.
  void add(String code) {
    final language = engine.languageOf(code);
    if (language == null) return;
    switch (rowState(language)) {
      case SpokenLanguageRowState.selected || SpokenLanguageRowState.blocked:
        return;
      case SpokenLanguageRowState.choose:
        _draft = [code];
      case SpokenLanguageRowState.add:
        _draft = [..._draft, code];
    }
    notifyListeners();
  }

  /// Adds the first search result; true if something was added.
  bool addFirstResult() {
    for (final l in results) {
      final s = rowState(l);
      if (s == SpokenLanguageRowState.add ||
          s == SpokenLanguageRowState.choose) {
        add(l.code);
        return true;
      }
    }
    return false;
  }

  void remove(String id) {
    if (!_draft.contains(id)) return;
    _draft = [
      for (final d in _draft)
        if (d != id) d,
    ];
    notifyListeners();
  }

  /// Back to Automatic (the engine detects the language).
  void useAutomatic() {
    if (_draft.isEmpty) return;
    _draft = [];
    notifyListeners();
  }

  /// Keeps only the languages [engine] takes, in order and within its limit.
  void keepSupported() {
    final next = <String>[];
    for (final id in _draft) {
      final candidate = [...next, id];
      if (engine.check(candidate) == null) next.add(id);
    }
    if (_same(next, _draft)) return;
    _draft = next;
    notifyListeners();
  }

  /// Variants [language] can be switched between on this engine: the base
  /// first. Empty when it has none.
  List<String> variantsOf(SpokenLanguage language) => language.variants.isEmpty
      ? const []
      : [language.code, for (final v in language.variants) v.id];

  /// Swaps the chosen id of [language] for [variantId], keeping its place.
  void setVariant(SpokenLanguage language, String variantId) {
    final current = chosenIdFor(language);
    if (current == null ||
        current == variantId ||
        !language.ids.contains(variantId)) {
      return;
    }
    _draft = [for (final d in _draft) d == current ? variantId : d];
    notifyListeners();
  }

  /// Puts the draft back as it was opened.
  void cancel() {
    _query = '';
    if (_same(_draft, _initial)) {
      notifyListeners();
      return;
    }
    _draft = [..._initial];
    notifyListeners();
  }

  /// Returns the choice to store and makes it the new starting point.
  /// Throws if [canSave] is false.
  List<String> save() {
    if (!canSave) throw StateError('spoken languages: $issue');
    _initial = List.unmodifiable(_draft);
    notifyListeners();
    return _initial;
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static String _fold(String s) => s.trim().toLowerCase();
}
