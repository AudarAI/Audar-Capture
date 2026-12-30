import '../config/text_operation_config.dart';

/// Options the native helper uses for one insert (SPEC N-1).
class ResolvedTextOperation {
  const ResolvedTextOperation({
    required this.insertMethod,
    required this.selectMethod,
    required this.verifyMode,
    required this.verifyFallback,
    this.matchedLevel,
    this.matchedKey,
  });

  final String insertMethod;
  final String selectMethod;
  final String verifyMode;
  final String verifyFallback;

  /// `level0`..`level3` of the entry that matched, or null for defaults only.
  final String? matchedLevel;
  final String? matchedKey;

  Map<String, String> toJson() => {
    'insertMethod': insertMethod,
    'selectMethod': selectMethod,
    'verifyMode': verifyMode,
    'verifyFallback': verifyFallback,
  };
}

const nativePlatformKey = 'darwin';

/// Rule lookup keys, most specific first: `darwin:<bundle>:<role>:<url>`,
/// `darwin:<bundle>:<role>`, `darwin:<bundle>`, `darwin`. All lower-cased;
/// level3 only when every component is non-empty.
List<(String level, String key)> textOperationLookupKeys({
  String bundleId = '',
  String role = '',
  String url = '',
}) {
  final b = bundleId.toLowerCase(),
      r = role.toLowerCase(),
      u = url.toLowerCase();
  return [
    if (b.isNotEmpty && r.isNotEmpty && u.isNotEmpty)
      ('level3', '$nativePlatformKey:$b:$r:$u'),
    if (b.isNotEmpty && r.isNotEmpty) ('level2', '$nativePlatformKey:$b:$r'),
    if (b.isNotEmpty) ('level1', '$nativePlatformKey:$b'),
    ('level0', nativePlatformKey),
  ];
}

/// Native `resolveNativeTextOperationOptions`: start from `rules.defaults`
/// (empty fields fall back to built-ins), then overlay the non-empty fields of
/// the single most specific matching entry. No cascading between levels.
///
/// [configured] mirrors the native "config was ever set" flag, which switches
/// the built-in `selectMethod` fallback from `none` to `clipboard`.
ResolvedTextOperation resolveTextOperation(
  TextOperationConfig? config, {
  String bundleId = '',
  String role = '',
  String url = '',
}) {
  final configured = config != null;
  String pick(String field, String builtIn) {
    final v = config?.defaults[field] ?? '';
    return v.isEmpty ? builtIn : v;
  }

  var insert = pick('insertMethod', 'clipboard');
  var select = pick('selectMethod', configured ? 'clipboard' : 'none');
  var verify = pick('verifyMode', 'auto');
  var fallback = pick('verifyFallback', 'success');
  String? level, key;
  if (config != null) {
    for (final (l, k) in textOperationLookupKeys(
      bundleId: bundleId,
      role: role,
      url: url,
    )) {
      final hit = config.levels[l]?[k];
      if (hit == null) continue;
      level = l;
      key = k;
      String over(String field, String cur) =>
          (hit[field] ?? '').isEmpty ? cur : hit[field]!;
      insert = over('insertMethod', insert);
      select = over('selectMethod', select);
      verify = over('verifyMode', verify);
      fallback = over('verifyFallback', fallback);
      break;
    }
  }
  return ResolvedTextOperation(
    insertMethod: insert,
    selectMethod: select,
    verifyMode: verify,
    verifyFallback: fallback,
    matchedLevel: level,
    matchedKey: key,
  );
}

/// `isBrowserBundleId`: lower-cased prefix match (gates URL extraction only).
bool isBrowserBundleId(String bundleId, List<String> browserBundleIds) {
  final b = bundleId.toLowerCase();
  return browserBundleIds.any(
    (p) => p.isNotEmpty && b.startsWith(p.toLowerCase()),
  );
}
