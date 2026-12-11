# Audar Capture (Flutter): a clean-room reimplementation

This is a Flutter port of the observable behaviour of **Genspark Speakly 1.5.4809**, a macOS Electron voice-dictation client. It was built in three steps:

1. The behaviour was reverse-engineered statically from `GensparkSpeakly-mac-arm64-1.5.4809.dmg`. The findings and their evidence are in [`docs/ANALYSIS.md`](docs/ANALYSIS.md) and [`docs/evidence/`](docs/evidence/).
2. A functional spec was written from those findings: [`docs/SPEC.md`](docs/SPEC.md). Requirement IDs such as `P-5` and `H-5` are referenced from the code and the tests.
3. The spec was implemented in Dart/Flutter. No original source was copied. The only things reproduced verbatim are data facts: key names, error messages and language lists, generated into `lib/core/data/tables.g.dart`.

## Layout

```
lib/core/        pure logic: protocol (TLV/flow), audio containers, hotkeys, languages,
                 errors, auth helpers, settings store, text-op config, misc helpers
lib/services/    Audar sign-in and realtime STT session, dictation controller,
                 permission panel/banner models, meeting notes (recorder, live
                 transcript, Audar Meetings API client, list/detail controllers),
                 live translation (translation WS client, session, idle end, history),
                 clipboard manager (monitor, history store, paste, panel presenter)
lib/platform/    interfaces for mic / text insertion / global hotkeys / OS permissions /
                 open-save panels (+ fallbacks)
lib/ui/          Flutter UI in the original's monochrome design tokens (theme/, widgets/):
                 Home (FloatBar, hold-to-talk, stats, history), Meeting Notes,
                 Live Translation, Clipboard, Shortcuts,
                 Settings, Logs
lib/l10n/        ARB catalogues (en, zh, zh_Hant) + generated AppLocalizations
tool/oracle/     differential oracle: runs the ORIGINAL JS modules on recorded inputs
test/differential/  replays oracle inputs against the Dart port (3,303 cases, 91 suites,
                 plus 7 scroll-capture stitching sessions)
test/services/   Audar auth / STT session / dictation controller vs. in-process fakes
test/core/, test/ui/  unit and widget tests
```

## Running

```bash
flutter pub get
flutter test          # 370 tests
flutter run -d macos  # or linux / windows
```

Speech recognition runs on Audar only: sign in under Settings → Audar to dictate.

**Meeting Notes** (sidebar, SPEC §8d) records a meeting with a live transcript, then uploads the recording to the Audar Meetings API (`/v1/speech/meetings`), which transcribes it with speakers and writes the notes. Recordings stay in `~/.audar/meetings` until the upload succeeds, so a failed upload or a crash can be retried from the list. Notes and transcripts can be edited, speakers renamed, and both exported (TXT / Markdown / SRT). Audio or video files can be imported too. On macOS 14.2+, when Zoom, Teams, a browser or another meeting app keeps the microphone for 5 s, a "Meeting Detected" card offers to start recording; during a recording, a floating card offers to stop once nobody has spoken for a minute or the meeting app has let go of the microphone. Without a native plugin the app records a synthetic PCM tone and copies the result to the clipboard (see Limitations below).

**Live Translation** (sidebar, SPEC §8e) transcribes the microphone and translates each sentence as you talk, on Audar's realtime translation WebSocket (`/v1/speech/audio/translations/ws`; with translation Off, the transcription WebSocket). The original is shown small and gray above its translation; the target language can change mid-session. Sessions are saved to History (`~/.audar/live-translate`); "Generate AI notes" hands the session's recording to Meeting Notes. After 30 s without speech a countdown offers to end the session. On macOS, **Subtitle** mode floats the latest sentences over every app (`macos/Runner/SubtitleChannel.swift`).

**Clipboard** (sidebar, SPEC §8f; off until turned on) keeps a searchable history of everything you copy — text, rich text, images and files — under `~/.audar/clipboard`, skipping password managers and concealed copies. The page lists it by Pinned / Today / Yesterday / Earlier with copy, pin and delete. On macOS, ⇧⌘V opens a floating panel at the bottom of the screen over any app: type to search, ←/→ or 1–9 to pick, Return to paste into the app you were in (`macos/Runner/ClipboardPanel.swift`, `ClipboardChannel.swift`; pasting needs Accessibility). Elsewhere only plain text is recorded.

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

- **Differential (byte/value exact).** `tool/run_oracle.sh <app.asar/dist/src>` loads 32 dependency-free original modules. It runs them under Node's permission model, with read access limited to the bundle, write access limited to `test/fixtures`, and no child processes. The modules are fed hand-picked edge cases plus seeded random inputs, and the inputs and outputs are recorded in `test/fixtures/oracle.json`. `test/differential/oracle_test.dart` requires the Dart port to produce identical outputs (the scroll-capture stitcher has its own oracle, `tool/oracle/scroll_stitch_oracle.js`, which records the original engine on synthetic scroll sessions — sidebars, sticky bars, scrolling up, flings — for `scroll_stitch_oracle_test.dart`):
  - gzip payloads are compared after decompression;
  - JS `undefined` and `NaN` are preserved in the recorded inputs.
- **Harness self-check.** `harness_selfcheck_test.dart` corrupts expected outputs in memory and asserts that every suite detects the change, so the differential test cannot pass vacuously.
- **Behavioural tests.** The Audar STT session state machine and the hold-to-talk timing are tested with `fake_async` against a fake Audar server.

Original quirks are preserved on purpose and listed in `docs/ANALYSIS.md §7`. Examples: `codeSetsEqual([1,1],[1]) == false`, the `'ca-ES' → en-CA` variant mapping, and "unmatched error → code 0".

## Limitations (not ported)

- **Native layers.** The Opus mic encoder, keystroke/AX text insertion and screen capture are not ported. Each is behind an interface in `lib/platform/`; the fallbacks are `SyntheticPcmCapture` and `ClipboardInserter`.
- **Global hotkeys, insertion, tray (macOS).** `macos/Runner/HotkeyChannel.swift` is a CGEventTap with the original's exact-set chord matching, so holding **Fn** dictates from any app; `TextInsertion.swift` pastes the result into the frontmost app like the original (clipboard saved and restored). Both need Accessibility. `FloatBarPanel.swift` shows the recording capsule over other apps. `TrayController.swift` adds the menu bar item (microphone choice, time saved / word count); closing or minimising the window hides it there (SPEC §8c).
- **Permissions** are the exception. `macos/Runner/PermissionsChannel.swift` implements the checks, prompts and System Settings links behind Settings → Permissions and the missing-permission banner. `PermissionDragHelper.swift` implements the original's "drag the app into the list" panel (SPEC §8b). Like the original, the Runner is **not sandboxed**: sandboxed apps are not added to the Accessibility list and cannot type into other apps.
- **Other subsystems.** Login flows, selection-translation popup windows, local ASR, telemetry and auto-update are not ported. Meeting Notes is ported without calendar sync, system-audio capture, the AI chat panel, sharing and DOCX/PDF export; Live Translation without system-audio sources, the video mode and notes generated from the transcript text (Audar has no such endpoint, so AI notes come from the recording); the clipboard manager without OCR, the image editor, temporary share links, multi-select paste and JSON import/export.
- **Deliberate deviations from the original:**
  - no signing secret is bundled (`ApiSigner` takes an injected key);
  - no post-insert text telemetry;
  - session ids are never logged;
  - deep-link query values are decoded once instead of twice.

## macOS permissions while debugging

`flutter run` starts `Audar Capture.app/Contents/MacOS/Audar Capture` directly, as a child of your terminal or IDE. macOS charges TCC permissions to the responsible process, so prompts and checks apply to **Terminal / VS Code / Android Studio**, not to Audar Capture, and Audar Capture never shows up in the list. Settings → Permissions shows this in a diagnostics card. You can either:

- grant Microphone and Accessibility to the terminal or IDE you run from, or
- launch the built app through LaunchServices and attach to it:
  ```bash
  flutter build macos --debug
  open --stdout /tmp/audar.log "build/macos/Build/Products/Debug/Audar Capture.app"
  # the log contains "The Dart VM service is listening on http://127.0.0.1:…/"
  flutter attach -d macos --debug-url "$(grep -o 'http://127.0.0.1:[^ ]*' /tmp/audar.log | tail -1)"
  ```
  Then use **Open System Settings**: a panel appears under the System Settings window, and dragging its chip into the list adds this exact `.app`.

Debug builds are ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`), so each rebuild changes the signature and an earlier grant stops matching, even though the switch still looks on. Remove Audar Capture with **−** and drag it in again, or run `tccutil reset Accessibility com.audarai.audar`. Setting a development team in Xcode gives a stable signature.
