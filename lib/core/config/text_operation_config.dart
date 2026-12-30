/// Rules that tell the native layer how to insert text into the focused app
/// (paste vs. typing, selection capture, verification) (SPEC C-3).
class TextOperationConfig {
  TextOperationConfig({
    required this.version,
    required this.defaults,
    required this.levels,
    required this.browserBundleIds,
    required this.postInsertDelayMs,
  });

  factory TextOperationConfig.localDefault() => TextOperationConfig(
    version: 0,
    // Selection capture via ^C stays off until the server allow-lists apps,
    // so terminals never receive a stray Ctrl+C.
    defaults: {
      'insertMethod': 'clipboard',
      'selectMethod': 'none',
      'verifyMode': 'auto',
      'verifyFallback': 'success',
    },
    levels: {for (final l in levelKeys) l: {}},
    browserBundleIds: const [
      'com.google.Chrome',
      'com.apple.Safari',
      'com.microsoft.edgemac',
      'org.chromium.Chromium',
      'com.brave.Browser',
      'com.vivaldi.Vivaldi',
      'com.operasoftware.Opera',
      'com.openai.atlas',
    ],
    postInsertDelayMs: 5000,
  );

  static const levelKeys = ['level0', 'level1', 'level2', 'level3'];

  final num version;
  final Map<String, String> defaults;
  final Map<String, Map<String, Map<String, String>>> levels;
  final List<String> browserBundleIds;
  final num postInsertDelayMs;

  Map<String, Object?> toJson() => {
    'version': version,
    'rules': {'defaults': defaults, ...levels},
    'browserBundleIds': browserBundleIds,
    'postInsertDelayMs': postInsertDelayMs,
  };
}

const _allowed = {
  'insertMethod': {'clipboard', 'keyboard'},
  'selectMethod': {'clipboard', 'ax', 'none'},
  'verifyMode': {'auto', 'skip'},
  'verifyFallback': {'success', 'fail'},
};

/// Keeps only known option fields with allowed string values; null if none.
Map<String, String>? validateTextOperationOptions(Object? raw) {
  if (raw is! Map) return null;
  final out = <String, String>{};
  _allowed.forEach((field, values) {
    final v = raw[field];
    if (v is String && values.contains(v)) out[field] = v;
  });
  return out.isEmpty ? null : out;
}

/// Merges a remote text-operation config response into [local]. Returns null when
/// the response is unusable or not strictly newer. Remote uses `rules.default`
/// (singular) while the local shape uses `defaults`.
TextOperationConfig? mergeRemoteTextOperationConfig(
  TextOperationConfig local,
  Object? response,
) {
  if (response is! Map || response['status'] != 0) return null;
  final data = response['data'];
  final remote = data is Map ? data['text_operation_config'] : null;
  if (remote is! Map) return null;
  final rv = remote['version'] is num ? remote['version'] as num : 0;
  if (rv <= local.version) return null;

  final defaults = {...local.defaults};
  final levels = {
    for (final e in local.levels.entries)
      e.key: {
        for (final r in e.value.entries) r.key: {...r.value},
      },
  };
  final rules = remote['rules'];
  if (rules is Map) {
    final d = validateTextOperationOptions(rules['default']);
    if (d != null) defaults.addAll(d);
    for (final l in TextOperationConfig.levelKeys) {
      final entries = rules[l];
      if (entries is! Map) continue;
      final target = levels.putIfAbsent(l, () => {});
      entries.forEach((k, v) {
        final opts = validateTextOperationOptions(v);
        if (opts != null) target[k.toString().toLowerCase()] = opts;
      });
    }
  }
  final browsers = remote['browserBundleIds'];
  final delay = remote['postInsertDelayMs'];
  return TextOperationConfig(
    version: rv,
    defaults: defaults,
    levels: levels,
    browserBundleIds: browsers is List
        ? [
            for (final b in browsers)
              if (b is String) b,
          ]
        : local.browserBundleIds,
    postInsertDelayMs: delay is num && delay >= 0
        ? delay
        : local.postInsertDelayMs,
  );
}
