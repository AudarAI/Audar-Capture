import 'dart:async';
import 'dart:convert';

import '../config/user_config.dart';
import '../js_compat.dart';
import 'blacklist.dart';
import 'hotkey_binding.dart';
import 'hotkey_features.dart';
import 'keyboard.dart';

/// A user-defined AI instruction that can be triggered by its own hotkey.
class CustomInstruction {
  const CustomInstruction({
    required this.id,
    required this.name,
    required this.instruction,
    this.i18nKey,
    this.enabled = false,
    this.hotkeyType = 'none',
    this.hotkeyCode,
    this.macKeyCodes,
    this.winKeyCodes,
    this.keyCodes,
  });

  final String id;
  final String name;
  final String instruction;
  final String? i18nKey;
  final bool enabled;

  /// `none` | `preset` | `custom`.
  final String hotkeyType;
  final String? hotkeyCode;
  final List<int>? macKeyCodes;
  final List<int>? winKeyCodes;
  final List<int>? keyCodes;
}

class HotkeyValidation {
  const HotkeyValidation.ok() : valid = true, error = null, conflictWith = null;
  const HotkeyValidation.fail(this.error, [this.conflictWith]) : valid = false;

  final bool valid;
  final String? error;
  final String? conflictWith;

  @override
  String toString() => valid ? 'valid' : 'invalid($error, $conflictWith)';
}

typedef Translate = String Function(String key);

/// Feature bindings: storage, defaults, validation (SPEC H-4..H-6).
class HotkeyConfigService {
  HotkeyConfigService(
    this._store, {
    required this.platform,
    Translate? translate,
    List<CustomInstruction> Function()? customInstructions,
  }) : _t = translate ?? ((k) => k),
       _customInstructions = customInstructions ?? (() => const []);

  static const _section = 'shortcuts';
  final UserConfigStore _store;
  final HotkeyPlatform platform;
  final Translate _t;
  final List<CustomInstruction> Function() _customInstructions;
  final Map<String, List<HotkeyBinding>> _cache = {};
  final _changed = StreamController<String>.broadcast();

  bool get isMac => platform == HotkeyPlatform.mac;

  /// Emits the feature id after its bindings change.
  Stream<String> get changes => _changed.stream;

  List<HotkeyBinding> getFeatureBindings(String featureId) {
    final f = hotkeyFeature(featureId);
    if (f == null) return [];
    return [...(_cache[featureId] ??= _load(f))];
  }

  List<HotkeyBinding> _load(HotkeyFeature f) {
    final stored = _store.get(_section, f.bindingsKey);
    if (stored.isNotEmpty) return parseBindings(stored);
    final legacy = _readLegacyCodes(f.legacyKey);
    final seed = legacy.isNotEmpty ? legacy : defaultKeyCodes(f.id, platform);
    return normalizeBindings([
      if (seed.isNotEmpty) HotkeyBinding(seed),
      if (f.legacyMouseKey != null)
        for (final b in _readLegacyCodes(f.legacyMouseKey!))
          HotkeyBinding(const [], [b]),
    ]);
  }

  List<int> _readLegacyCodes(String key) {
    final raw = _store.get(_section, key);
    if (raw.isEmpty) return [];
    try {
      final v = jsonDecode(raw);
      if (v is! List) return [];
      return [
        for (final e in v)
          if (jsIsInteger(jsNumber(e))) jsNumber(e).toInt(),
      ];
    } catch (_) {
      return [];
    }
  }

  /// Rejects the whole set if any binding is blacklisted or reserves Fn for a
  /// non-dictation feature. Returns false on rejection.
  bool setFeatureBindings(String featureId, List<HotkeyBinding> bindings) {
    final f = hotkeyFeature(featureId);
    if (f == null) return false;
    final next = normalizeBindings(bindings).take(f.maxBindings).toList();
    for (final b in next) {
      if (_reservesDictationTrigger(featureId, b.keyCodes)) return false;
      if (blacklistEntryForBinding(b.keyCodes, b.mouseButtons, platform) !=
          null) {
        return false;
      }
    }
    _cache[featureId] = next;
    _store.set(_section, f.bindingsKey, serializeBindings(next));
    _store.set(_section, f.legacyKey, jsonEncode(primaryKeyCodes(next)));
    if (f.legacyMouseKey != null) {
      _store.set(
        _section,
        f.legacyMouseKey!,
        jsonEncode(allMouseButtons(next)),
      );
    }
    _changed.add(featureId);
    return true;
  }

  /// Moves [from]'s bindings to the end of [into]'s (dropping duplicates and
  /// any past [into]'s limit) and clears [from]. False when [from] had none
  /// or [into] rejected them, in which case nothing changes.
  bool moveFeatureBindings(String from, String into) {
    final moving = getFeatureBindings(from);
    if (moving.isEmpty) return false;
    final before = getFeatureBindings(into);
    // Cleared first: its bindings would otherwise conflict with themselves.
    setFeatureBindings(from, const []);
    if (setFeatureBindings(into, [...before, ...moving])) return true;
    setFeatureBindings(from, moving);
    return false;
  }

  bool _reservesDictationTrigger(String featureId, List<int> keyCodes) =>
      featureId == 'screenQuery' && keyCodes.contains(MacKey.fn);

  /// Fn suppression (mac only) is wanted when dictation or hands-free uses Fn.
  bool get wantsFnSuppression =>
      isMac &&
      ['dictation', 'handsFree'].any(
        (id) =>
            getFeatureBindings(id).any((b) => b.keyCodes.contains(MacKey.fn)),
      );

  HotkeyValidation validateHotkey(
    List<int> keyCodes, {
    String? excludeId,
    List<int> mouseButtons = const [],
  }) {
    final candidate = bindingCodes(HotkeyBinding(keyCodes, mouseButtons));
    if (candidate.isEmpty) {
      return const HotkeyValidation.fail('shortcuts.validation.emptyShortcut');
    }
    if (blacklistEntryForBinding(keyCodes, mouseButtons, platform) != null) {
      return const HotkeyValidation.fail('shortcuts.validation.systemConflict');
    }
    final hasExclude = excludeId != null && excludeId.isNotEmpty;
    final excludedFeature = hasExclude ? hotkeyIdPrefix(excludeId) : '';
    final excludedIndex = hasExclude && excludeId.contains('#')
        ? hotkeyIdIndex(excludeId)
        : -1;
    if (_reservesDictationTrigger(excludedFeature, keyCodes)) {
      return HotkeyValidation.fail(
        'shortcuts.validation.internalConflict',
        _t(hotkeyFeature('dictation')!.i18nKey),
      );
    }
    for (final f in hotkeyFeatures) {
      final bindings = getFeatureBindings(f.id);
      for (var i = 0; i < bindings.length; i++) {
        if (f.id == excludedFeature &&
            (excludedIndex == -1 || excludedIndex == i)) {
          continue;
        }
        if (codeSetsEqual(candidate, bindingCodes(bindings[i]))) {
          return HotkeyValidation.fail(
            'shortcuts.validation.internalConflict',
            _t(f.i18nKey),
          );
        }
      }
    }
    try {
      for (final ci in _customInstructions()) {
        if (ci.id == excludeId || ci.id == excludedFeature) continue;
        if (ci.hotkeyType == 'none') continue;
        List<int>? codes;
        if (ci.hotkeyType == 'preset' && ci.hotkeyCode != null) {
          codes = presetHotkeyInfo(ci.hotkeyCode!, platform)?.keyCodes;
        } else if (ci.hotkeyType == 'custom') {
          codes = isMac
              ? (ci.macKeyCodes ?? ci.keyCodes)
              : (ci.winKeyCodes ?? ci.keyCodes);
        }
        if (codes == null || codes.isEmpty) continue;
        if (codeSetsEqual(candidate, codes)) {
          final name = ci.i18nKey != null
              ? _t('customInstruction.templates.${ci.i18nKey}.name')
              : ci.name;
          return HotkeyValidation.fail(
            'shortcuts.validation.internalConflict',
            name,
          );
        }
      }
    } catch (_) {
      // Failures while scanning custom instructions are ignored.
    }
    return const HotkeyValidation.ok();
  }

  /// Display label for a binding, e.g. `LCmd + LShift + V` or `Fn`.
  String displayLabel(
    HotkeyBinding b, {
    String Function(int button)? mouseLabel,
  }) {
    final parts = [
      if (b.keyCodes.isNotEmpty) shortcutDisplayName(b.keyCodes, isMac: isMac),
      for (final m in b.mouseButtons)
        (mouseLabel ?? (x) => _t(mouseButtonLabelKey(x).key))(m),
    ].where((s) => s.isNotEmpty);
    return parts.join(' + ');
  }

  Future<void> dispose() => _changed.close();
}
