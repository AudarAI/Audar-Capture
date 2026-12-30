import 'package:flutter_test/flutter_test.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/hotkey_binding.dart';
import 'package:audar/core/hotkeys/hotkey_config.dart';
import 'package:audar/core/hotkeys/hotkey_features.dart';
import 'package:audar/core/hotkeys/keyboard.dart';

void main() {
  late UserConfigStore store;
  HotkeyConfigService svc(
    HotkeyPlatform p, {
    List<CustomInstruction> ci = const [],
  }) => HotkeyConfigService(
    store,
    platform: p,
    translate: (k) => 't($k)',
    customInstructions: () => ci,
  );

  setUp(() => store = UserConfigStore(MemoryConfigBackend()));

  group('H-4 defaults', () {
    test('dictation: mac Fn, windows RAlt, linux LCtrl', () {
      expect(
        svc(HotkeyPlatform.mac).getFeatureBindings('dictation').single.keyCodes,
        [MacKey.fn],
      );
      expect(
        svc(HotkeyPlatform.windows)
            .getFeatureBindings('dictation')
            .single
            .keyCodes,
        [WinKey.rightAlt],
      );
      expect(
        svc(HotkeyPlatform.linux)
            .getFeatureBindings('dictation')
            .single
            .keyCodes,
        [WinKey.leftControl],
      );
    });
    test('clipboard defaults and empty features', () {
      final mac = svc(HotkeyPlatform.mac);
      expect(mac.getFeatureBindings('clipboardPanel').single.keyCodes, [
        56,
        55,
        9,
      ]);
      expect(
        mac.getFeatureBindings('clipboardScreenRecording').single.keyCodes,
        [56, 55, 15],
      );
      expect(
        svc(HotkeyPlatform.windows)
            .getFeatureBindings('clipboardScreenshot')
            .single
            .keyCodes,
        [160, 162, 65],
      );
      expect(mac.getFeatureBindings('screenQuery').single.keyCodes, [59, 58]);
      expect(
        svc(HotkeyPlatform.windows).getFeatureBindings('screenQuery'),
        isEmpty,
      );
      expect(mac.getFeatureBindings('handsFree'), isEmpty);
      expect(mac.getFeatureBindings('nope'), isEmpty);
    });
    test('registry order and ids', () {
      expect(hotkeyFeatures.map((f) => f.id), [
        'dictation',
        'handsFree',
        'handsFreeNoWake',
        'screenQuery',
        'clipboardPanel',
        'clipboardScreenshot', //
        'clipboardScrollCapture',
        'clipboardScreenRecording',
        'selectionTranslatePopup',
        'selectionTranslateReplace',
      ]);
      expect(featureByNativePrefix('voicemode:hands-free')!.id, 'handsFree');
      expect(presetHotkeyInfo('option_5', HotkeyPlatform.mac)!.keyCodes, [
        58,
        23,
      ]);
      expect(presetHotkeyInfo('option_9', HotkeyPlatform.windows)!.keyCodes, [
        163,
        57,
      ]);
      expect(presetHotkeyInfo('option_0', HotkeyPlatform.mac), isNull);
    });
  });

  group('H-6 setFeatureBindings', () {
    test('normalises, caps at 3, persists bindings + legacy scalars', () {
      final s = svc(HotkeyPlatform.mac);
      final ok = s.setFeatureBindings('handsFreeNoWake', [
        HotkeyBinding([MacKey.rightOption]),
        HotkeyBinding([MacKey.rightOption]),
        HotkeyBinding(const [], [3]),
        HotkeyBinding([MacKey.rightCommand, MacKey.num1]),
        HotkeyBinding(const [], [4]),
      ]);
      expect(ok, isTrue);
      expect(s.getFeatureBindings('handsFreeNoWake').length, 3);
      expect(
        store.get('shortcuts', 'handsFreeNoWakeBindings'),
        '[{"keyCodes":[61],"mouseButtons":[]},{"keyCodes":[],"mouseButtons":[3]},{"keyCodes":[54,18],"mouseButtons":[]}]',
      );
      expect(store.get('shortcuts', 'handsFreeNoWake'), '[61]');
      expect(store.get('shortcuts', 'handsFreeMouseButtons'), '[3]');
      // A fresh service reads them back from the store.
      expect(
        svc(HotkeyPlatform.mac).getFeatureBindings('handsFreeNoWake').length,
        3,
      );
    });
    test('rejects the whole set on blacklist hit or Fn in screenQuery', () {
      final s = svc(HotkeyPlatform.mac);
      expect(
        s.setFeatureBindings('handsFree', [
          HotkeyBinding([61]),
          HotkeyBinding([55, 9]),
        ]),
        isFalse,
      );
      expect(s.getFeatureBindings('handsFree'), isEmpty);
      expect(
        s.setFeatureBindings('screenQuery', [
          HotkeyBinding([63, 59]),
        ]),
        isFalse,
      );
      // Bare LShift is blacklisted, but LShift + middle click is allowed.
      expect(
        s.setFeatureBindings('handsFree', [
          HotkeyBinding([56]),
        ]),
        isFalse,
      );
      expect(
        s.setFeatureBindings('handsFree', [
          HotkeyBinding([56], [2]),
        ]),
        isTrue,
      );
    });
    test('legacy scalar migrates when no *Bindings stored', () {
      store.set('shortcuts', 'dictationShortcut', '[61]');
      expect(
        svc(HotkeyPlatform.mac).getFeatureBindings('dictation').single.keyCodes,
        [61],
      );
    });
    test('moving one feature\'s bindings into another: appended, deduplicated, capped; the source cleared', () {
      final h = svc(HotkeyPlatform.mac);
      expect(
        h.moveFeatureBindings('handsFreeNoWake', 'handsFree'),
        isFalse,
        reason: 'nothing to move',
      );
      h.setFeatureBindings('handsFree', [
        HotkeyBinding([MacKey.leftOption, MacKey.space]),
      ]);
      h.setFeatureBindings('handsFreeNoWake', [
        HotkeyBinding([MacKey.leftOption, MacKey.space]),
        HotkeyBinding(const [], [3]),
        HotkeyBinding([MacKey.rightOption]),
        HotkeyBinding([MacKey.rightCommand]),
      ]);
      expect(h.moveFeatureBindings('handsFreeNoWake', 'handsFree'), isTrue);
      expect(h.getFeatureBindings('handsFree').map(bindingCodes), [
        [MacKey.space, MacKey.leftOption],
        [0x10000 + 3],
        [MacKey.rightOption],
      ]);
      expect(h.getFeatureBindings('handsFreeNoWake'), isEmpty);
      expect(
        svc(HotkeyPlatform.mac).getFeatureBindings('handsFreeNoWake'),
        isEmpty,
        reason: 'persisted, legacy keys too',
      );
    });

    test('Fn suppression only when dictation/hands-free use Fn (mac)', () {
      final s = svc(HotkeyPlatform.mac);
      expect(s.wantsFnSuppression, isTrue);
      s.setFeatureBindings('dictation', [
        HotkeyBinding([61]),
      ]);
      expect(s.wantsFnSuppression, isFalse);
      s.setFeatureBindings('handsFree', [
        HotkeyBinding([63]),
      ]);
      expect(s.wantsFnSuppression, isTrue);
      expect(svc(HotkeyPlatform.windows).wantsFnSuppression, isFalse);
    });
  });

  group('H-5 validateHotkey (check order)', () {
    test('empty → system → Fn reservation → feature conflict → instruction conflict', () {
      final s = svc(
        HotkeyPlatform.mac,
        ci: const [
          CustomInstruction(
            id: 'ci1',
            name: 'Translate',
            instruction: '…',
            hotkeyType: 'preset',
            hotkeyCode: 'option_1',
          ),
          CustomInstruction(
            id: 'ci2',
            name: 'X',
            instruction: '…',
            i18nKey: 'polish',
            hotkeyType: 'custom',
            macKeyCodes: [61, 12],
          ),
          CustomInstruction(
            id: 'ci3',
            name: 'Off',
            instruction: '…',
            hotkeyType: 'none',
            keyCodes: [61, 13],
          ),
        ],
      );
      expect(s.validateHotkey([]).error, 'shortcuts.validation.emptyShortcut');
      expect(
        s.validateHotkey([55, 9]).error,
        'shortcuts.validation.systemConflict',
      );
      expect(
        s.validateHotkey([9, 55]).error,
        'shortcuts.validation.systemConflict',
      ); // order-insensitive
      expect(s.validateHotkey([55, 9, 1]).valid, isTrue); // supersets are fine
      final fn = s.validateHotkey([63], excludeId: 'screenQuery#0');
      expect(fn.error, 'shortcuts.validation.internalConflict');
      expect(fn.conflictWith, 't(settings.shortcuts.voiceTrigger.title)');
      expect(
        s.validateHotkey([63]).conflictWith,
        't(settings.shortcuts.voiceTrigger.title)',
      );
      expect(s.validateHotkey([63], excludeId: 'dictation').valid, isTrue);
      expect(s.validateHotkey([63], excludeId: 'dictation#0').valid, isTrue);
      expect(s.validateHotkey([63], excludeId: 'dictation#1').valid, isFalse);
      expect(
        s.validateHotkey([56, 55, 9]).conflictWith,
        't(settings.clipboard.title)',
      );
      expect(s.validateHotkey([18, 58]).conflictWith, 'Translate');
      expect(
        s.validateHotkey([61, 12]).conflictWith,
        't(customInstruction.templates.polish.name)',
      );
      expect(
        s.validateHotkey([61, 13]).valid,
        isTrue,
      ); // hotkeyType none is skipped
      expect(s.validateHotkey([18, 58], excludeId: 'ci1').valid, isTrue);
      // A mouse-only binding counts as non-empty.
      expect(s.validateHotkey([], mouseButtons: [3]).valid, isTrue);
    });
  });

  group('H-2/H-3 display and blacklist', () {
    test('display names', () {
      final s = svc(HotkeyPlatform.mac);
      expect(s.displayLabel(HotkeyBinding([55, 56, 9])), 'LCmd + LShift + V');
      expect(
        s.displayLabel(HotkeyBinding([63], [2]), mouseLabel: (b) => 'Mouse$b'),
        'Fn + Mouse2',
      );
      expect(shortcutDisplayName([999], isMac: true), 'Key 999');
      expect(shortcutDisplayName([162, 86], isMac: false), 'LCtrl + V');
    });
    test('blacklists', () {
      expect(
        checkHotkeyBlacklist([56], HotkeyPlatform.mac)!.reason,
        'System modifier key',
      );
      expect(
        checkHotkeyBlacklist([54, 8], HotkeyPlatform.mac),
        isNull,
      ); // RCmd+C allowed
      expect(
        checkHotkeyBlacklist([91], HotkeyPlatform.windows),
        isNull,
      ); // bare Win not listed
      expect(
        checkHotkeyBlacklist([162, 160, 27], HotkeyPlatform.windows)!.reason,
        'Task Manager',
      );
      expect(checkHotkeyBlacklist([162, 67], HotkeyPlatform.linux), isNull);
      expect(
        blacklistEntryForBinding([162], [3], HotkeyPlatform.windows),
        isNull,
      );
      expect(
        blacklistEntryForBinding([162, 67], [3], HotkeyPlatform.windows),
        isNotNull,
      );
      expect(areKeyCodesEqual([1, 1, 2], [1, 2, 2]), isFalse);
    });
  });
}
