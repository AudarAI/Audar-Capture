# Evidence appendices

Static, read-only analysis of `GensparkSpeakly-mac-arm64-1.5.4809.dmg`
(extracted with 7z, `app.asar` unpacked). Citations are `path.js:LINE` relative
to `app.asar/dist/` (01) or `app.asar/dist/src/` (02, 03).

- `01-voice-pipeline.md`: dictation pipeline, wire protocol, audio containers, pure-function specs
- `02-features-ui.md`: feature inventory, hotkey model, settings schema, languages, layout math
- `03-auth-network.md`: login flows, HTTP API, request signing, error codes, telemetry and privacy, storage

Erratum: in 01 §1.1 the citation `VoiceModeService.js:244` should read `:179`
(where `CUSTOM_INSTRUCTION_PREFIX` is defined).

Secrets (signing key, Sentry DSN key, store encryption keys) are redacted as `<REDACTED>`.

## 04-native-helper.md

Added in the REA pass: `libNativeHelper.dylib` (arm64) decompiled with
REA + Ghidra 12.1.4 (symbols intact, ~70 functions). Covers the request
dispatcher, `insertText` (clipboard/keyboard/AX paths, rule levels,
verification), `getCursorState`, the hotkey event tap, and `panel_window.node`.
Citations are `function (0xADDR)`. REA also confirmed the Electron fuses and
the signing entitlements (see ANALYSIS.md §0).
