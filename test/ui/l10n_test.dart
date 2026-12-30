import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audar/app/app_locale.dart';
import 'package:audar/app/app_services.dart';
import 'package:audar/app/settings_repository.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/errors/error_code.dart';
import 'package:audar/core/hotkeys/blacklist.dart';
import 'package:audar/core/hotkeys/hotkey_features.dart';
import 'package:audar/l10n/app_localizations.dart';
import 'package:audar/platform/platform_services.dart';
import 'package:audar/platform/system_permissions.dart';
import 'package:audar/ui/audar_app.dart';
import 'package:audar/ui/strings.dart';

import '../support/fake_audar_server.dart';
import '../support/test_home.dart';

class _Capture implements AudioCapture {
  @override
  String get codec => 'opus';
  @override
  Stream<AudioFrame> start({String? deviceId}) => const Stream.empty();
  @override
  Future<void> stop() async {}
}

class _Inserter implements TextInserter {
  @override
  Future<InsertResult> insert(String text) async => const InsertResult.ok();
}

Map<String, Object?> _arb(String name) =>
    (jsonDecode(File('lib/l10n/$name').readAsStringSync()) as Map)
        .cast<String, Object?>();

Set<String> _messageKeys(Map<String, Object?> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> _placeholders(String message) =>
    RegExp(r'\{(\w+)\}').allMatches(message).map((m) => m.group(1)!).toSet();

void main() {
  group('resolveAppLocale', () {
    test('explicit preference wins', () {
      expect(resolveAppLocale('en', 'zh_CN'), appLocaleEn);
      expect(resolveAppLocale('zh-CN', 'en_US'), appLocaleZhHans);
      expect(resolveAppLocale('zh-TW', 'en_US'), appLocaleZhHant);
    });
    test('system locale follows the UI-locale rule', () {
      expect(resolveAppLocale('', 'zh_CN'), appLocaleZhHans);
      expect(resolveAppLocale('', 'zh-Hans-CN'), appLocaleZhHans);
      expect(resolveAppLocale('', 'zh_TW'), appLocaleZhHant); // '_' accepted
      expect(
        resolveAppLocale('', 'zh_HK'),
        appLocaleZhHant,
      ); // HK/MO → Traditional
      expect(resolveAppLocale('', 'zh-MO'), appLocaleZhHant);
      expect(
        resolveAppLocale('', 'zh_Hant'),
        appLocaleZhHant,
      ); // script subtag honoured
      expect(resolveAppLocale('', 'en_GB'), appLocaleEn);
      expect(
        resolveAppLocale('', 'ja_JP'),
        appLocaleEn,
      ); // unsupported → English
      expect(resolveAppLocale('', ''), appLocaleEn);
    });
  });

  group('ARB catalogues', () {
    final en = _arb('app_en.arb'),
        zh = _arb('app_zh.arb'),
        zht = _arb('app_zh_Hant.arb');

    test('every locale has exactly the template keys', () {
      expect(_messageKeys(zh), _messageKeys(en));
      expect(_messageKeys(zht), _messageKeys(en));
    });

    test('placeholders match the template', () {
      for (final k in _messageKeys(en).where((k) => k != '@@locale')) {
        final want = _placeholders(en[k]! as String);
        expect(_placeholders(zh[k]! as String), want, reason: 'zh $k');
        expect(_placeholders(zht[k]! as String), want, reason: 'zh_Hant $k');
      }
    });

    test('Chinese catalogues are actually translated', () {
      // The product name is a brand and stays in English, so strings that are
      // nothing but the product name (the app title, login title and tray
      // tooltip) are the same in every catalogue.
      final same = _messageKeys(en)
          .where(
            (k) => k != '@@locale' && en[k] != en['appTitle'] && zh[k] == en[k],
          )
          .toList();
      expect(same, isEmpty, reason: 'untranslated zh keys');
    });
  });

  group('dotted i18n keys', () {
    for (final locale in AppLocalizations.supportedLocales) {
      test('all feature names and validation keys resolve in $locale', () {
        final l = lookupAppLocalizations(locale);
        for (final f in hotkeyFeatures) {
          expect(trKey(l, f.i18nKey), isNot(f.i18nKey), reason: f.i18nKey);
        }
        for (final k in [
          'shortcuts.validation.emptyShortcut',
          'shortcuts.validation.systemConflict',
          'settings.shortcuts.mouseTrigger.middle',
        ]) {
          expect(trKey(l, k), isNot(k));
        }
        expect(trKey(l, 'unknown.key'), 'unknown.key');
      });
    }

    test(
      'errors localize by errorMsgKey, falling back to the English default',
      () {
        final zh = lookupAppLocalizations(appLocaleZhHans);
        expect(
          localizedError(
            zh,
            createErrorFromCode(ErrorCode.voiceNoAudioDetected),
          ),
          '声音太小，请大声一点再试一次。',
        );
        expect(
          localizedError(zh, createErrorFromCode(ErrorCode.quotaExceeded)),
          contains('额度'),
        );
        // Unmapped key → original English message.
        expect(
          localizedError(zh, createErrorFromCode(ErrorCode.sessionExpired)),
          'Session expired',
        );
      },
    );
  });

  test('preferences.language is coerced to supported values', () {
    final s = SettingsRepository(UserConfigStore(MemoryConfigBackend()));
    expect(s.language, '');
    s.language = 'zh-TW';
    expect(s.store.get('preferences', 'language'), 'zh-TW');
    s.language = 'fr-FR';
    expect(s.language, '');
    s.store.set('preferences', 'language', 'garbage');
    expect(s.language, '');
    s.store.flush();
  });

  group('widgets in Chinese', () {
    Future<AppServices> pump(
      WidgetTester tester, {
      String systemLocale = 'zh_CN',
      String language = '',
    }) async {
      // Never the real ~/.audar.
      final home = TestHome();
      final services = AppServices.create(
        meetingsDir: home.meetings,
        liveTranslateDir: home.liveTranslate,
        clipboardDir: home.clipboard,
        edge: home.edge(),
        permissions: const UngatedPermissions(),
        backend: MemoryConfigBackend({
          ...signedInAudarConfig(),
          if (language.isNotEmpty) 'preferences': {'language': language},
        }),
        audarHttp: signedInAudarHttp().request,
        capture: _Capture(),
        inserter: _Inserter(),
        platform: HotkeyPlatform.mac,
        systemLocale: systemLocale,
        clock: () => tester.binding.clock.now(),
      );
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AudarApp(services: services));
      await tester.pumpAndSettle();
      return services;
    }

    testWidgets('system zh_CN renders Simplified Chinese', (tester) async {
      final s = await pump(tester);
      expect(find.text('首页'), findsOneWidget);
      expect(find.text('用声音，做更多。'), findsOneWidget);
      expect(find.text('按住 Fn 开始听写'), findsOneWidget);
      expect(find.textContaining('按住 Fn'), findsOneWidget);
      expect(find.text('最近的听写'), findsOneWidget);
      s.settings.store.flush();
    });

    testWidgets('system zh_HK renders Traditional Chinese', (tester) async {
      final s = await pump(tester, systemLocale: 'zh_HK');
      expect(find.text('首頁'), findsOneWidget);
      expect(find.text('按住 Fn 開始聽寫'), findsOneWidget);
      expect(find.text('最近的聽寫'), findsOneWidget);
      s.settings.store.flush();
    });

    testWidgets('switching the interface language in Settings updates the UI', (
      tester,
    ) async {
      final s = await pump(tester, systemLocale: 'en_US');
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ui-language')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('简体中文').last);
      await tester.pumpAndSettle();
      expect(s.settings.language, 'zh-CN');
      expect(find.text('设置'), findsWidgets);
      expect(find.text('听写时显示实时转写'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ui-language')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('繁體中文').last);
      await tester.pumpAndSettle();
      expect(find.text('聽寫時顯示即時轉寫'), findsOneWidget);
      s.settings.store.flush();
    });

    testWidgets(
      'shortcut validation messages are localized, including feature names',
      (tester) async {
        final s = await pump(tester, language: 'zh-CN');
        await tester.tap(find.text('快捷键'));
        await tester.pumpAndSettle();
        expect(find.text('剪贴板面板'), findsOneWidget);
        await tester.tap(find.byKey(const Key('add-handsFree')));
        await tester.pumpAndSettle();
        for (final k in [
          PhysicalKeyboardKey.metaLeft,
          PhysicalKeyboardKey.keyC,
        ]) {
          await tester.sendKeyDownEvent(
            LogicalKeyboardKey.keyA,
            physicalKey: k,
          );
        }
        await tester.pump();
        expect(find.text('该快捷键与系统快捷键冲突或已被保留'), findsOneWidget);
        for (final k in [
          PhysicalKeyboardKey.keyC,
          PhysicalKeyboardKey.metaLeft,
        ]) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA, physicalKey: k);
        }
        for (final k in [
          PhysicalKeyboardKey.shiftLeft,
          PhysicalKeyboardKey.metaLeft,
          PhysicalKeyboardKey.keyV,
        ]) {
          await tester.sendKeyDownEvent(
            LogicalKeyboardKey.keyA,
            physicalKey: k,
          );
        }
        await tester.pump();
        expect(find.text('该快捷键与 [剪贴板面板] 冲突'), findsOneWidget);
        s.settings.store.flush();
      },
    );
  });
}
