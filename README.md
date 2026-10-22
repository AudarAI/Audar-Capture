# Speakly (Flutter): a clean-room reimplementation

This is a Flutter port of the observable behaviour of **Genspark Speakly 1.5.4809**, a macOS Electron voice-dictation client. It was built in three steps:

1. The behaviour was reverse-engineered statically from `GensparkSpeakly-mac-arm64-1.5.4809.dmg`. The findings and their evidence are in [`docs/ANALYSIS.md`](docs/ANALYSIS.md) and [`docs/evidence/`](docs/evidence/).
2. A functional spec was written from those findings: [`docs/SPEC.md`](docs/SPEC.md). Requirement IDs such as `P-5` and `H-5` are referenced from the code and the tests.
3. The spec was implemented in Dart/Flutter. No original source was copied. The only things reproduced verbatim are data facts: key names, error messages and language lists, generated into `lib/core/data/tables.g.dart`.

## Layout

```
lib/core/        pure logic: protocol (TLV/flow), audio containers, hotkeys, languages,
                 errors, auth helpers, settings store, text-op config, misc helpers
lib/services/    flow multiplex WebSocket client, STT session, dictation controller,
                 permission panel/banner models
lib/platform/    interfaces for mic / text insertion / global hotkeys / OS permissions (+ fallbacks)
lib/ui/          Material 3 app: Home (FloatBar, hold-to-talk), Shortcuts, Languages, Settings
lib/l10n/        ARB catalogues (en, zh, zh_Hant) + generated AppLocalizations
tool/oracle/     differential oracle: runs the ORIGINAL JS modules on recorded inputs
test/differential/  replays oracle inputs against the Dart port (2,246 cases, 73 suites)
test/services/   flow client / STT session / dictation controller vs. an in-process fake server
test/core/, test/ui/  unit and widget tests
```

## Running

```bash
flutter pub get
flutter test          # 159 tests
flutter run -d macos  # or linux / windows
```

To dictate against a real backend, enter a `session_id` cookie in Settings → Connection. Without a native plugin the app records a synthetic PCM tone and copies the result to the clipboard (see Limitations below).

## Localization

The UI ships in English, Simplified Chinese and Traditional Chinese, using
`flutter_localizations` and `gen-l10n`. The catalogues are `lib/l10n/app_*.arb`;
the generated code lives in `lib/l10n/app_localizations*.dart` and is rebuilt by
`flutter gen-l10n` (it also runs automatically on `flutter run`/`build`).

- **Settings → Interface language** offers Follow system / English / 简体中文 /
  繁體中文. The choice is stored in `preferences.language`, as in the original
  client: `''` means follow the system.
- **Following the system** applies the original UI-locale rule: HK/MO map to
  Traditional and unsupported languages fall back to English. Two small
  extensions: a `Hant` script subtag also selects Traditional, and `_`
  separators are accepted.
- **Original dotted i18n keys** (feature names, validation errors) are mapped to
  the generated getters in `lib/ui/strings.dart`. Shortcut-conflict messages are
  produced in the selected language.
- **Tests:** `test/ui/l10n_test.dart` checks that all three catalogues have
  identical keys and placeholders, and renders the app in each language.

To add a language, add `lib/l10n/app_<locale>.arb` with the same keys, run
`flutter gen-l10n`, and extend `resolveAppLocale` and `uiLanguageOptions` in
`lib/app/app_locale.dart`.

## How behaviour equivalence is checked

- **Differential (byte/value exact).** `tool/run_oracle.sh <app.asar/dist/src>` loads 32 dependency-free original modules. It runs them under Node's permission model, with read access limited to the bundle, write access limited to `test/fixtures`, and no child processes. The modules are fed hand-picked edge cases plus seeded random inputs, and the inputs and outputs are recorded in `test/fixtures/oracle.json`. `test/differential/oracle_test.dart` requires the Dart port to produce identical outputs:
  - gzip payloads are compared after decompression;
  - JS `undefined` and `NaN` are preserved in the recorded inputs.
- **Harness self-check.** `harness_selfcheck_test.dart` corrupts expected outputs in memory and asserts that every suite detects the change, so the differential test cannot pass vacuously.
- **Behavioural tests.** Some logic is coupled to Electron in the original: the multiplex client, the STT session state machine and the hold-to-talk timing. These are tested against the spec with `fake_async` and a fake flow server.

Original quirks are preserved on purpose and listed in `docs/ANALYSIS.md §7`. Examples: `codeSetsEqual([1,1],[1]) == false`, the `'ca-ES' → en-CA` variant mapping, and "unmatched error → code 0".

## Limitations (not ported)

- **Native layers.** The CGEventTap global hotkeys, the Opus mic encoder, AX/clipboard text insertion and screen capture are not ported. Each is behind an interface in `lib/platform/`. `NativeBridge` defines the method-channel contract, but no macOS/Windows plugin code is included. The fallbacks are `SyntheticPcmCapture` and `ClipboardInserter`.
- **Permissions** are the exception: `macos/Runner/PermissionsChannel.swift` implements the checks, prompts and System Settings links behind Settings → Permissions and the missing-permission banner (SPEC §8b). The original's drag-the-app-icon helper window is not ported. The Runner stays sandboxed: macOS can still grant it Accessibility, but posting keystrokes to other apps needs an unsandboxed build.
- **Other subsystems.** Login flows, meetings, clipboard manager, translation popup windows, local ASR, telemetry and auto-update are not ported.
- **Deliberate deviations from the original:**
  - no signing secret is bundled (`ApiSigner` takes an injected key);
  - no post-insert text telemetry;
  - session ids are never logged;
  - deep-link query values are decoded once instead of twice.
