/// Spoken languages: what each speech engine accepts, and how the user's
/// choice turns into the value that engine receives.
///
/// The choice is a list of language ids, the main language first. An empty
/// list means Automatic. It is kept apart from the interface language
/// (`preferences.language`); see docs/SPEECH_LANGUAGES.md for the inventory
/// behind these tables.
library;

/// Speech engine ids, as stored in `speech.engine`.
const speechEngineCloud = 'cloud';
const speechEngineEdge = 'edge';

/// A regional variant of a [SpokenLanguage] that an engine accepts.
class SpokenVariant {
  const SpokenVariant(this.id, {this.searchTerms = const []});

  /// Internal id stored in settings, e.g. `ar-gulf`. Not a BCP-47 tag.
  final String id;

  /// Extra words that find this variant in search.
  final List<String> searchTerms;
}

/// One language as offered by an engine.
class SpokenLanguage {
  const SpokenLanguage(
    this.code,
    this.nativeName,
    this.englishName, {
    this.variants = const [],
  });

  /// Base id (`ar`, `en`, `zh` …).
  final String code;

  /// The name in its own script. Never translated.
  final String nativeName;
  final String englishName;

  /// Variants this engine accepts besides the base language.
  final List<SpokenVariant> variants;

  /// Every id that means this language: the base and its variants.
  Iterable<String> get ids => [code, for (final v in variants) v.id];
}

/// Base language of an id (`ar-gulf` → `ar`).
String spokenBaseCode(String id) => id.split('-').first.toLowerCase();

/// Why a choice can't be used with an engine as it stands.
enum SpeechLanguageProblem {
  /// A language (or variant) the engine doesn't take.
  unsupported,

  /// More languages than the engine takes at once.
  tooMany,

  /// Languages the engine takes one by one but not together.
  combination,
}

/// The outcome of [SpeechEngineLanguages.check].
class SpeechLanguageIssue {
  const SpeechLanguageIssue(this.problem, this.languages);
  final SpeechLanguageProblem problem;

  /// The ids at fault (all of them for [SpeechLanguageProblem.tooMany]).
  final List<String> languages;

  @override
  bool operator ==(Object other) =>
      other is SpeechLanguageIssue &&
      other.problem == problem &&
      _sameList(other.languages, languages);

  @override
  int get hashCode => Object.hash(problem, Object.hashAll(languages));

  @override
  String toString() => 'SpeechLanguageIssue(${problem.name}, $languages)';
}

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// What one engine accepts.
abstract class SpeechEngineLanguages {
  const SpeechEngineLanguages();

  /// `cloud` or `edge`.
  String get engine;

  /// Languages offered in the picker, in display order.
  List<SpokenLanguage> get languages;

  /// Whether the engine can detect the language itself.
  bool get supportsAutomatic => true;

  /// How many languages one recording may be in.
  int get maxLanguages;

  /// Whether [ids] can be used together (also checked for a single id).
  bool supportsCombination(List<String> ids);

  /// The [SpokenLanguage] an id belongs to, if this engine offers it.
  SpokenLanguage? languageOf(String id) {
    for (final l in languages) {
      if (l.ids.contains(id)) return l;
    }
    return null;
  }

  bool offers(String id) => languageOf(id) != null;

  /// Null when [selection] works with this engine as it is.
  SpeechLanguageIssue? check(List<String> selection) {
    final unsupported = [
      for (final id in selection)
        if (!_accepts(id)) id,
    ];
    if (unsupported.isNotEmpty) {
      return SpeechLanguageIssue(
        SpeechLanguageProblem.unsupported,
        unsupported,
      );
    }
    if (selection.length > maxLanguages) {
      return SpeechLanguageIssue(SpeechLanguageProblem.tooMany, selection);
    }
    if (selection.length > 1 && !supportsCombination(selection)) {
      return SpeechLanguageIssue(SpeechLanguageProblem.combination, selection);
    }
    return null;
  }

  bool _accepts(String id) => offers(id) || acceptsKeptCode(id);

  /// A code this engine still accepts though the picker doesn't offer it
  /// (one kept from an earlier version's free-text field).
  bool acceptsKeptCode(String id) => false;
}

/// Audar Cloud speech (`/v1/speech/audio/transcriptions/ws?language=…`,
/// also the translation socket's `source_lang`).
///
/// One `language` per connection; leaving it out lets the server detect the
/// language. Only bare codes the app already sends to Audar elsewhere (the
/// meeting `notes_language` values) are offered: which other values the
/// speech socket accepts isn't known from the client.
class CloudSpeechLanguages extends SpeechEngineLanguages {
  const CloudSpeechLanguages();

  @override
  String get engine => speechEngineCloud;

  @override
  List<SpokenLanguage> get languages => const [
    SpokenLanguage('ar', 'العربية', 'Arabic'),
    SpokenLanguage('en', 'English', 'English'),
    SpokenLanguage('zh', '中文', 'Chinese'),
    SpokenLanguage('ja', '日本語', 'Japanese'),
    SpokenLanguage('ko', '한국어', 'Korean'),
    SpokenLanguage('es', 'Español', 'Spanish'),
    SpokenLanguage('fr', 'Français', 'French'),
    SpokenLanguage('de', 'Deutsch', 'German'),
    SpokenLanguage('pt', 'Português', 'Portuguese'),
    SpokenLanguage('ru', 'Русский', 'Russian'),
  ];

  @override
  int get maxLanguages => 1;

  @override
  bool supportsCombination(List<String> ids) => ids.length <= 1;

  /// A value typed into the old free-text field is still sent as it was,
  /// unless another engine's table claims it.
  @override
  bool acceptsKeptCode(String id) => !isOfferedByAnyEngine(id);

  /// The `language` query value: null = automatic (the server detects it).
  /// An incompatible choice also falls back to automatic.
  String? valueFor(List<String> selection) =>
      selection.isEmpty || check(selection) != null ? null : selection.single;
}

/// The on-device model (`POST /v1/audio/transcriptions`, form field `mode`).
///
/// `mode` takes exactly `auto` (Arabic or English, detected), `ar`, `en` and
/// `emirati` (Gulf Arabic, conversational). Arabic and English together is
/// what `auto` does.
class EdgeSpeechLanguages extends SpeechEngineLanguages {
  const EdgeSpeechLanguages();

  static const gulfArabic = 'ar-gulf';

  /// `mode` values the model server takes.
  static const modes = {'auto', 'ar', 'en', 'emirati'};

  @override
  String get engine => speechEngineEdge;

  @override
  List<SpokenLanguage> get languages => const [
    SpokenLanguage(
      'ar',
      'العربية',
      'Arabic',
      variants: [
        SpokenVariant(
          gulfArabic,
          searchTerms: [
            'gulf',
            'emirati',
            'khaleeji',
            'الخليجية',
            'خليجي',
            '海湾',
            '海灣',
          ],
        ),
      ],
    ),
    SpokenLanguage('en', 'English', 'English'),
  ];

  @override
  int get maxLanguages => 2;

  /// Only plain Arabic with English; the Gulf variant has no mixed mode.
  @override
  bool supportsCombination(List<String> ids) {
    if (ids.length <= 1) return true;
    final set = ids.toSet();
    return set.length == 2 && set.contains('ar') && set.contains('en');
  }

  /// The `mode` form value. An incompatible choice falls back to `auto`.
  String modeFor(List<String> selection) {
    if (selection.isEmpty || check(selection) != null) return 'auto';
    if (selection.length == 2) return 'auto';
    return switch (selection.single) {
      'ar' => 'ar',
      'en' => 'en',
      gulfArabic => 'emirati',
      _ => 'auto',
    };
  }

  /// The choice an old `speech.edgeMode` value stood for.
  static List<String> selectionForMode(String mode) => switch (mode) {
    'ar' => const ['ar'],
    'en' => const ['en'],
    'emirati' => const [gulfArabic],
    _ => const [],
  };
}

const cloudSpeechLanguages = CloudSpeechLanguages();
const edgeSpeechLanguages = EdgeSpeechLanguages();

/// The table for an engine id (anything but `edge` is the cloud).
SpeechEngineLanguages speechLanguagesFor(String engine) =>
    engine == speechEngineEdge ? edgeSpeechLanguages : cloudSpeechLanguages;

bool isOfferedByAnyEngine(String id) =>
    cloudSpeechLanguages.offers(id) || edgeSpeechLanguages.offers(id);

/// Native and English names for any id the app knows (`null` for a kept code).
SpokenLanguage? spokenLanguageInfo(String id) =>
    edgeSpeechLanguages.languageOf(id) ?? cloudSpeechLanguages.languageOf(id);

final _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,34}$');

/// Most languages a stored choice keeps.
const maxStoredSpeechLanguages = 4;

/// A stored choice made safe: well-formed ids, no repeats, a few at most.
List<String> sanitizeSpeechLanguages(Object? raw) {
  if (raw is! List) return const [];
  final seen = <String>{};
  final out = <String>[];
  for (final e in raw) {
    if (e is! String) continue;
    final id = e.trim();
    if (!_idPattern.hasMatch(id) || !seen.add(id)) continue;
    out.add(id);
    if (out.length == maxStoredSpeechLanguages) break;
  }
  return out;
}

/// The choice an old free-text `connection.audarLanguage` stood for. A
/// value that matches an offered code (ignoring case) becomes that code;
/// anything else is kept verbatim so the cloud keeps receiving it.
List<String> selectionForLegacyCloudLanguage(String raw) {
  final v = raw.trim();
  if (v.isEmpty) return const [];
  final lower = v.toLowerCase();
  if (cloudSpeechLanguages.offers(lower)) return [lower];
  return sanitizeSpeechLanguages([v]);
}
