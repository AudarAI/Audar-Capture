import 'dart:convert';

import 'package:audar/app/settings_repository.dart';
import 'package:audar/app/spoken_language_controller.dart';
import 'package:audar/core/config/user_config.dart';
import 'package:audar/core/i18n/speech_languages.dart';
import 'package:flutter_test/flutter_test.dart';

SettingsRepository _repo([
  Map<String, Map<String, Object?>> config = const {},
  MemoryConfigBackend? backend,
]) => SettingsRepository(
  UserConfigStore(
    backend ??
        MemoryConfigBackend({
          for (final e in config.entries)
            e.key: {for (final v in e.value.entries) v.key: '${v.value}'},
        }),
  ),
);

void main() {
  group('engine tables', () {
    test('the cloud takes one language or automatic, no variants', () {
      expect(cloudSpeechLanguages.supportsAutomatic, isTrue);
      expect(cloudSpeechLanguages.maxLanguages, 1);
      expect(
        cloudSpeechLanguages.languages.every((l) => l.variants.isEmpty),
        isTrue,
      );
      expect(cloudSpeechLanguages.valueFor(const []), isNull);
      expect(cloudSpeechLanguages.valueFor(const ['ar']), 'ar');
      expect(cloudSpeechLanguages.valueFor(const ['zh']), 'zh');
      expect(
        cloudSpeechLanguages.check(const ['ar', 'en']),
        const SpeechLanguageIssue(SpeechLanguageProblem.tooMany, ['ar', 'en']),
      );
      expect(
        cloudSpeechLanguages.valueFor(const ['ar', 'en']),
        isNull,
        reason: 'incompatible → automatic',
      );
      expect(
        cloudSpeechLanguages.check(const ['ar-gulf']),
        const SpeechLanguageIssue(SpeechLanguageProblem.unsupported, [
          'ar-gulf',
        ]),
      );
    });

    test('on this Mac: exactly the four model modes', () {
      expect(edgeSpeechLanguages.modeFor(const []), 'auto');
      expect(edgeSpeechLanguages.modeFor(const ['ar']), 'ar');
      expect(edgeSpeechLanguages.modeFor(const ['en']), 'en');
      expect(edgeSpeechLanguages.modeFor(const ['ar-gulf']), 'emirati');
      expect(
        edgeSpeechLanguages.modeFor(const ['ar', 'en']),
        'auto',
        reason: 'mixed Arabic and English',
      );
      expect(edgeSpeechLanguages.modeFor(const ['en', 'ar']), 'auto');
      for (final sel in [
        const <String>[],
        const ['ar'],
        const ['en'],
        const ['ar-gulf'],
        const ['ar', 'en'],
        const ['ja'],
      ]) {
        expect(
          EdgeSpeechLanguages.modes,
          contains(edgeSpeechLanguages.modeFor(sel)),
        );
      }
    });

    test('on this Mac: what cannot be combined or is not offered', () {
      expect(
        edgeSpeechLanguages.check(const ['ar-gulf', 'en']),
        const SpeechLanguageIssue(SpeechLanguageProblem.combination, [
          'ar-gulf',
          'en',
        ]),
      );
      expect(
        edgeSpeechLanguages.check(const ['ja']),
        const SpeechLanguageIssue(SpeechLanguageProblem.unsupported, ['ja']),
      );
      expect(edgeSpeechLanguages.modeFor(const ['ja']), 'auto');
      expect(
        edgeSpeechLanguages.check(const ['zh-TW']),
        isNotNull,
        reason: 'kept cloud codes are cloud-only',
      );
    });

    test('old edge modes map back to the same mode', () {
      for (final m in EdgeSpeechLanguages.modes) {
        expect(
          edgeSpeechLanguages.modeFor(EdgeSpeechLanguages.selectionForMode(m)),
          m,
        );
      }
    });

    test('sanitising drops junk, repeats and extras', () {
      expect(sanitizeSpeechLanguages('ar'), isEmpty);
      expect(sanitizeSpeechLanguages(['ar', 'ar', 3, '', 'bad code', ' en ']), [
        'ar',
        'en',
      ]);
      expect(
        sanitizeSpeechLanguages(['a1', 'a2', 'a3', 'a4', 'a5']),
        hasLength(maxStoredSpeechLanguages),
      );
    });

    test(
      'an old free-text cloud value is kept unless it names an offered code',
      () {
        expect(selectionForLegacyCloudLanguage(''), isEmpty);
        expect(selectionForLegacyCloudLanguage(' ZH '), ['zh']);
        expect(selectionForLegacyCloudLanguage('zh-TW'), ['zh-TW']);
        expect(
          cloudSpeechLanguages.valueFor(const ['zh-TW']),
          'zh-TW',
          reason: 'still sent as before',
        );
        expect(selectionForLegacyCloudLanguage('two words'), isEmpty);
      },
    );
  });

  group('settings', () {
    test('a fresh install is automatic for both engines', () {
      final s = _repo();
      expect(s.speechLanguages, isEmpty);
      expect(s.cloudSpeechLanguage, isNull);
      expect(s.edgeSpeechMode, 'auto');
      expect(s.speechLanguageIssue, isNull);
    });

    test('the cloud value migrates when the cloud is selected', () {
      final s = _repo({
        'connection': {'audarLanguage': 'ar'},
        'speech': {'edgeMode': 'en'},
      });
      expect(s.speechLanguages, [
        'ar',
      ], reason: 'read through before migrating');
      s.migrateSpeechLanguages();
      expect(jsonDecode(s.store.get('speech', 'languages')), ['ar']);
      expect(s.cloudSpeechLanguage, 'ar');
      expect(
        s.store.get('speech', 'edgeMode'),
        'en',
        reason: 'old keys are left alone',
      );
    });

    test('the edge mode migrates when on-device is selected', () {
      final s = _repo({
        'connection': {'audarLanguage': 'zh'},
        'speech': {'engine': 'edge', 'edgeMode': 'emirati'},
      })..migrateSpeechLanguages();
      expect(s.speechLanguages, ['ar-gulf']);
      expect(s.edgeSpeechMode, 'emirati');
      // The engine itself is untouched by migration.
      expect(s.speechEngine, 'edge');
    });

    test('a broken old edge mode migrates to automatic', () {
      final s = _repo({
        'speech': {'engine': 'edge', 'edgeMode': 'klingon'},
      })..migrateSpeechLanguages();
      expect(s.speechLanguages, isEmpty);
    });

    test('migration runs once; a saved choice is never overwritten', () {
      final s = _repo({
        'connection': {'audarLanguage': 'ar'},
      })..speechLanguages = const ['en'];
      s.store.set('connection', 'audarLanguage', 'ja');
      s.migrateSpeechLanguages();
      expect(s.speechLanguages, ['en']);
    });

    test('saving round-trips through the store and mirrors the old keys', () {
      final backend = MemoryConfigBackend();
      final s = _repo(const {}, backend)..speechLanguages = const ['ar', 'en'];
      s.store.flush();
      final reopened = _repo(const {}, backend);
      expect(reopened.speechLanguages, ['ar', 'en']);
      expect(reopened.edgeSpeechMode, 'auto');
      expect(reopened.cloudSpeechLanguage, isNull);
      expect(reopened.store.get('speech', 'edgeMode'), 'auto');
      expect(reopened.store.get('connection', 'audarLanguage'), '');

      reopened.speechLanguages = const ['ar'];
      expect(reopened.store.get('connection', 'audarLanguage'), 'ar');
      expect(reopened.store.get('speech', 'edgeMode'), 'ar');
    });

    test(
      'the UI language and the spoken languages do not affect each other',
      () {
        final s = _repo()..language = 'zh-CN';
        expect(s.speechLanguages, isEmpty);
        s.speechLanguages = const ['ar'];
        expect(s.language, 'zh-CN');
        s.language = 'en';
        expect(s.speechLanguages, ['ar']);
      },
    );

    test('switching engines reports a mismatch and never changes the engine or the choice', () {
      final s = _repo()..speechLanguages = const ['ar', 'en'];
      expect(s.speechLanguageIssue?.problem, SpeechLanguageProblem.tooMany);
      s.speechEngine = 'edge';
      expect(s.speechLanguageIssue, isNull);
      s.speechLanguages = const ['ja'];
      expect(s.speechLanguageIssue?.problem, SpeechLanguageProblem.unsupported);
      expect(s.speechEngine, 'edge');
      expect(s.speechLanguages, ['ja']);
      expect(
        s.edgeSpeechMode,
        'auto',
        reason: 'automatic until the user picks again',
      );
    });

    test('a corrupt stored value reads as automatic', () {
      final s = _repo({
        'speech': {'languages': '{not json'},
      });
      expect(s.speechLanguages, isEmpty);
    });
  });

  group('picker controller', () {
    test(
      'search matches native, English and extra names; no match is empty',
      () {
        final c = SpokenLanguagePickerController(
          initial: const [],
          engine: 'cloud',
          extraSearchTerms: (l) => [if (l.code == 'ar') '阿拉伯语'],
        );
        c.query = 'العر';
        expect(c.results.map((l) => l.code), ['ar']);
        c.query = 'arab';
        expect(c.results.map((l) => l.code), ['ar']);
        c.query = '阿拉伯';
        expect(c.results.map((l) => l.code), ['ar']);
        c.query = 'xyz';
        expect(c.results, isEmpty);
        c.query = 'gulf';
        expect(c.results, isEmpty, reason: 'the cloud has no Gulf variant');
        c.dispose();
      },
    );

    test('on this Mac Arabic plus English is allowed, the Gulf variant is not mixed', () {
      final c = SpokenLanguagePickerController(
        initial: const [],
        engine: 'edge',
      );
      final ar = c.engine.languageOf('ar')!, en = c.engine.languageOf('en')!;
      c.add('ar');
      expect(c.rowState(en), SpokenLanguageRowState.add);
      c.add('en');
      expect(c.selection, ['ar', 'en']);
      expect(c.canSave, isTrue);
      c.remove('en');
      c.setVariant(ar, 'ar-gulf');
      expect(c.selection, ['ar-gulf']);
      expect(c.rowState(en), SpokenLanguageRowState.blocked);
      c.add('en');
      expect(c.selection, ['ar-gulf'], reason: 'blocked rows are ignored');
      c.dispose();
    });

    test('the cloud replaces its one language; cancel restores; save returns the draft', () {
      final c = SpokenLanguagePickerController(
        initial: const ['en'],
        engine: 'cloud',
      );
      c.add('ar');
      expect(c.selection, ['ar']);
      expect(c.dirty, isTrue);
      c.cancel();
      expect(c.selection, ['en']);
      c.add('ar');
      expect(c.save(), ['ar']);
      expect(c.dirty, isFalse);
      c.useAutomatic();
      expect(c.automatic, isTrue);
      c.dispose();
    });

    test('an unsupported carry-over blocks saving until fixed', () {
      final c = SpokenLanguagePickerController(
        initial: const ['ar-gulf', 'en'],
        engine: 'cloud',
      );
      expect(c.issue, isNotNull);
      expect(c.canSave, isFalse);
      c.keepSupported();
      expect(c.selection, ['en']);
      expect(c.canSave, isTrue);
      c.dispose();
    });
  });
}
