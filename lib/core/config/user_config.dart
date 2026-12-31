import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../js_compat.dart';

/// Persistence backend for [UserConfigStore].
abstract interface class ConfigBackend {
  Map<String, Map<String, String>> load();
  void save(Map<String, Map<String, String>> data);
}

class MemoryConfigBackend implements ConfigBackend {
  MemoryConfigBackend([Map<String, Map<String, String>>? initial])
    : data = initial ?? {};
  Map<String, Map<String, String>> data;
  int saves = 0;

  @override
  Map<String, Map<String, String>> load() => {
    for (final e in data.entries) e.key: {...e.value},
  };

  @override
  void save(Map<String, Map<String, String>> d) {
    saves++;
    data = {
      for (final e in d.entries) e.key: {...e.value},
    };
  }
}

/// Plain JSON file; nothing here pretends to be secret.
class JsonFileConfigBackend implements ConfigBackend {
  JsonFileConfigBackend(this.file);
  final File file;

  @override
  Map<String, Map<String, String>> load() {
    if (!file.existsSync()) return {};
    try {
      final raw = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      return {
        for (final s in raw.entries)
          if (s.value is Map)
            s.key: {
              for (final kv in (s.value as Map).entries)
                kv.key.toString(): kv.value.toString(),
            },
      };
    } catch (_) {
      return {};
    }
  }

  @override
  void save(Map<String, Map<String, String>> data) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  }
}

/// Sectioned string key/value settings with string coercion rules
/// (SPEC C-1): every value is stored as a string, writes are cached in memory
/// and flushed after [flushDelay].
class UserConfigStore {
  UserConfigStore(this._backend, {this.flushDelay = const Duration(seconds: 1)})
    : _data = _backend.load() {
    _applyDefaults();
  }

  final ConfigBackend _backend;
  final Duration flushDelay;
  final Map<String, Map<String, String>> _data;
  final _changes = StreamController<(String, String)>.broadcast();
  Timer? _flushTimer;

  /// Emits `(section, key)` after every write.
  Stream<(String, String)> get changes => _changes.stream;

  static const _initialDefaults = {
    'preferences': {
      'theme': 'system',
      'language': '',
      'autoStart_v2': 'true',
      'hardwareAcceleration': 'true',
    },
    'window': {'x': '100', 'y': '100', 'width': '1200', 'height': '800'},
  };

  void _applyDefaults() {
    _initialDefaults.forEach((section, kv) {
      final s = _data.putIfAbsent(section, () => {});
      kv.forEach((k, v) => s.putIfAbsent(k, () => v));
    });
  }

  String get(String section, String key, [String fallback = '']) =>
      _data[section]?[key] ?? fallback;

  bool has(String section, String key) =>
      _data[section]?.containsKey(key) ?? false;

  void set(String section, String key, Object? value) {
    final str = switch (value) {
      null => '',
      final String s => s,
      final bool b => b ? 'true' : 'false',
      _ => jsString(value),
    };
    (_data[section] ??= {})[key] = str;
    _changes.add((section, key));
    _scheduleFlush();
  }

  void remove(String section, String key) {
    _data[section]?.remove(key);
    _changes.add((section, key));
    _scheduleFlush();
  }

  /// `''` → [fallback]; otherwise `'true'` or `'1'` are true.
  bool getBool(String section, String key, bool fallback) {
    final v = get(section, key);
    if (v.isEmpty) return fallback;
    return v == 'true' || v == '1';
  }

  void setBool(String section, String key, bool value) =>
      set(section, key, value);

  /// JS `parseInt(v, 10)`: leading integer prefix, else [fallback].
  int getInt(String section, String key, int fallback) {
    final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(get(section, key));
    return m == null ? fallback : int.parse(m.group(1)!);
  }

  double getFloat(String section, String key, double fallback) {
    final m = RegExp(r'^\s*([+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)')
        .firstMatch(get(section, key));
    return m == null ? fallback : double.parse(m.group(1)!);
  }

  void _scheduleFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer(flushDelay, flush);
  }

  void flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _backend.save(_data);
  }

  Future<void> dispose() async {
    flush();
    await _changes.close();
  }
}
