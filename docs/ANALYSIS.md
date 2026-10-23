# Genspark Speakly 1.5.4809: behavior analysis

Target: `GensparkSpeakly-mac-arm64-1.5.4809.dmg` (172 MB, mac arm64;
sha256 `e388e487…d9ff433c`).
Method: static, read-only reverse engineering. No part of the app was launched.

Two passes were used:
1. The JS layer was read with `7z` (DMG unpack), a small asar reader, `plistlib`
   and `strings`.
2. The native helper was decompiled with **REA + Ghidra 12.1.4** (symbols intact;
   ~70 functions recovered). REA also confirmed the Electron fuses, the asar
   application graph, and the signing entitlements. The native findings are in
   [`evidence/04-native-helper.md`](evidence/04-native-helper.md).

Citations are `path:LINE` into `Genspark Speakly.app/Contents/Resources/app.asar`
→ `dist/src/…` for JS, and `function (0xADDR)` for native code. The full evidence
tables are in [`evidence/`](evidence/).

Legend: **[O]** = observed in code, **[I]** = inferred.

## 0. Native helper (REA + Ghidra)

The paste/keystroke/clipboard-restore logic that `strings` could not reach is now
decompiled (`libNativeHelper.dylib`, arm64). Highlights, all **[O]** unless noted:

- **Text insertion** (`NativeImpl::insertText` 0x104c4) picks one of three paths
  from the pushed `TextOperationStrategy` rules: `keyboard` (Unicode keystrokes in
  250-unit chunks, 5 ms apart), `ax` (native-only; set `AXSelectedText`/`AXValue`),
  or the default **clipboard paste**.
- **Clipboard paste** (0x22194 / 0xeebc / 0x22cd0): save every pasteboard type →
  set string → Cmd+V via CGEvents (Cmd↓, 10 ms, V↓ V↑, Cmd↑ to `kCGHIDEventTap`) →
  wait 200 ms → restore. Restore merges all saved types into **one** pasteboard
  item, so multi-item clipboards come back merged.
- **Rule levels** are keyed by lower-cased colon-joined strings:
  `darwin` / `darwin:<bundle>` / `darwin:<bundle>:<AXRole>` /
  `darwin:<bundle>:<AXRole>:<url>`. Most specific wins; only its non-empty fields
  override the defaults; **no cascading**. At insert time the URL is empty, so
  level3 never applies. (Reimplemented in `lib/core/native/text_operation_rules.dart`.)
- **Verification** (0x104c4): after 50 ms it re-reads the selection and compares.
  Native-side bug, preserved: it only treats `verifyFallback == "failure"` as a
  failure, but the JS validator only emits `"fail"` — so a configured `"fail"`
  behaves like `"success"`.
- **Focus-change guard** returns `errorCode 1001` (what the JS calls "focus
  changed") when the AX focused element's pid/role/title changed since capture.
- **`getCursorState`** (0x1959c) returns 26 AX-derived fields; before/after text
  is capped at **2048** UTF-16 units with orphan-surrogate trimming.
- **Hotkey tap** (`CGEventTapCreate`, session-level, active): **exact-set** chord
  match (order-independent, no timing window); own synthetic events pass through;
  Fn/globe (63/179) swallowed under Fn suppression; mouse buttons encoded as
  `0x10000 + button`; key-recording mode swallows every key. Timestamps are Unix
  epoch ms. (Reimplemented in `lib/core/hotkeys/chord_matcher.dart`.)
- **Privacy [O]:** every tapped key event — including the typed characters — is
  forwarded to JS as `keyEvent`, and the JS side logs each one.
- **Electron fuses [O]:** `RunAsNode`, `EnableNodeOptionsEnvironmentVariable` and
  `EnableNodeCliInspectArguments` are **enabled**, and `OnlyLoadAppFromAsar` /
  `EnableEmbeddedAsarIntegrityValidation` are **disabled** — so `ELECTRON_RUN_AS_NODE`
  and `--inspect` are honoured and the app.asar is not integrity-pinned at load.
- **Entitlements [O]:** `disable-library-validation`, `allow-unsigned-executable-memory`,
  `allow-jit`, plus audio-input, camera, apple-events, network client/server.

`panel_window.node`: `MakePanel` swizzles a non-activating NSPanel, `MakeKeyWindow`
fronts it, `SlideIn(handle, offset, ms)` animates in (ease-out), `CancelSlide` resets.

## 1. Packaging

| Item | Finding | Evidence |
|---|---|---|
| Runtime | Electron app with React 19 + MUI renderer. Main process is compiled TypeScript (readable, comments kept). | `package.json` deps; `dist/src/**` [O] |
| Bundle id / version | `ai.mainfunc.genspark.voice.beta`, 1.5.4809, min macOS 12.0 | `Info.plist` [O] |
| URL scheme | `gensparkspeakly://` | `Info.plist CFBundleURLTypes`; `config/EnvProvider.js:1189-1191` [O] |
| TCC permissions | Microphone, screen capture, system audio capture, AppleEvents ("insert text"), camera, Bluetooth | `Info.plist` usage strings [O] |
| Native code | `libNativeHelper.dylib` (CGEventTap, AX, NSPasteboard, ScreenCaptureKit, process tap; called through koffi JSON-RPC), `panel_window.node` (non-activating NSPanel) | `strings` output; `services/NativeService.js:154,243` [O] |
| On-device ASR | `sherpa-onnx-node` running in a utility process (SenseVoice / Whisper / Paraformer …) | `worker/localSttWorkerCore.js:27-72` [O] |
| Storage | electron-store (`user-config`, `device-config`, both encrypted with hard-coded keys), SQLite `genspark-flow.db` (unencrypted) | `services/UserConfigService.js:59-64`; `services/HistoryService/HistoryService.js:205` [O] |
| Telemetry | Sentry (on by default), signed `/api/v2/report` every 15 min, post-insert text telemetry | `main/index.js:54-59`; `services/ReportService.js:45-56`; `services/NativeService.js:454-572` [O] |

## 2. Core behavior: voice dictation

1. **Trigger.** On mac the default dictation key is Fn (keycode 63). On Windows it is Right Alt (165), although the comments still say LCtrl. The trigger is hold-to-talk: recording starts once the key has been held for 10 ms. A second press within 300 ms opens "Ask Genspark" instead. On release, the app waits 200 ms and then stops. — `services/HotkeyConfig.js:289-292`; `services/VoiceModeService.js:187-192,716-798` [O]
2. **Capture.** The native mic records 24 kHz mono and encodes Opus at 24 kbps in 60 ms packets, delivered two per callback. PCM16 in 2048-sample chunks is used as the fallback. — `services/MicNativeService.js:65-71,211-220`; `renderer/audio-recorder-processor.js` [O]
3. **Transport.** All sessions share one multiplexed WebSocket, `wss://www.genspark.ai/api/voice-realtime/ws/flow?t={unix_s}&gs-request-id={connId}`. Every frame is binary: a TLV header (`u32le type, u32le len`), then the flow value (`u16le sidLen, sid, body`). JSON bodies are `{name, payload}`, gzipped at 4096 bytes or more. — `config/EnvProvider.js:213`; `utils/BinaryTLV.js`; `services/flow/flowTlv.js` [O]
4. **Handshake and liveness.** The server must send `welcome {protocol:'flow_tlv_v2'}` within 12 s. The client pings every 3 s while busy and every 5 s when idle. The connection counts as dead after `max(3·ping+2000, 10000)` ms of inbound silence. Reconnects wait 1 s for the first three attempts, then use full-jitter backoff capped at 30 s. — `config/constants.js:238-262`; `services/flow/MultiplexClient.js:586-670,970-1021` [O]
5. **Session messages.** The client sends `init` → `forward{type:start, context}` → AUDIO frames → `forward{type:commit}` → (wait for `finish`) → `forward{type:close}`. The server sends `transcription_delta` (cumulative text), `transcription_complete`, `computer{actions:[{type:'insert', value}]}`, `finish{has_voice}` and `error{code,msg}`. Code `"7001"` means quota exceeded. — `services/flow/stt/SttSession.js`; `services/VoiceRecognitionService.js:246-527` [O]
6. **Result.** The text to insert is the concatenation of every `insert` value, or `null` if none arrived. It goes to native `insertText`. If that fails (code 1001 = focus changed), a result popup shows the text instead. — `services/VoiceRecognitionService.js:1530-1539`; `services/VoiceModeService.js:2846-2878` [O]
7. **Guards.** Sessions shorter than 700 ms are discarded as accidental presses. The finish wait times out after 30 s idle or 120 s total. Up to 45 s of audio is replayed after a reconnect. — `services/VoiceModeService.js:4829-4848`; `config/constants.js:171-180` [O]
8. **Context.** `start.context` carries the following [O] (`services/VoiceRecognitionService.js:929-962`):
   - the app bundle id and name;
   - the cursor state: editable, selected, before and after text, URL;
   - recent history and the user dictionary;
   - `formatLevel` (1 = AI polish);
   - `wants_partial_results`;
   - the custom instruction;
   - optionally a screenshot (off by default).

## 3. Feature surface

There are 24 features in total; see `evidence/02-features-ui.md §1`. The main ones are:
- dictation, with AI polish or faithful output;
- hands-free toggle, plus a "no-wake" variant with confirm, cancel and undo;
- Ask Genspark;
- custom-instruction hotkeys (Opt+1…9);
- screen query (a screenshot sent to an agent over SSE, with the answer shown in a "Buddy" card);
- selection translate (hint dot, popup, replace) and TTS;
- meeting notes with automatic end detection, and live subtitles;
- clipboard manager (behind a dogfood flag);
- local ASR, config sync, and IM-style learning.

## 3a. System permissions

All **[O]** unless noted. JS paths are relative to `dist/src/`.

- **Kinds and checks.** `services/PermissionService.js` checks the microphone with `systemPreferences.getMediaAccessStatus('microphone')` and screen recording with `getMediaAccessStatus('screen')` (no prompt). Off macOS both read as granted. The native helper (`libNativeHelper.dylib`) handles the rest: `checkAccessibilityPermission` is `AXIsProcessTrusted()` (0x5bc4); `requestAccessibilityPermission` is `AXIsProcessTrustedWithOptions({kAXTrustedCheckOptionPrompt: true})` (0x5c04); `getMicrophonePermissionStatus` maps `AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio` to a status string (0x64d4; exact table **[I]**); and `requestMicrophonePermission` (0x654c) prompts only when the status is 0 (not determined), waiting up to 30 s on a semaphore. Status 3 (authorized) returns true and anything else returns false.
- **System audio (macOS 14.4+).** `getSystemAudioRecordingPermissionStatus` (0x671c) checks `__isPlatformVersionAtLeast(14.4)`, then `dlopen`s the private `TCC.framework` once and calls `TCCAccessPreflight(kTCCServiceAudioCapture, NULL)`. `requestSystemAudioRecordingPermission` (0x6868) returns early when the status is already `"granted"`. Otherwise it creates a `CATapDescription initStereoGlobalTapButExcludeProcesses:@[]` named `GensparkSystemAudioPermissionProbe` (unmuted), calls `AudioHardwareCreateProcessTap`, destroys the tap, and re-reads the status. The JS comments say the status "collapses not-determined→denied", and the port maps preflight 0 → granted, else denied **[I]**. `isSystemAudioCaptureSupported` (0x6828) is the version check alone.
- **Panes.** `PermissionService.openSystemPreferences(kind)` opens `x-apple.systempreferences:com.apple.preference.security?Privacy_{ScreenCapture|AudioCapture|Microphone|Camera|Accessibility}`. The native `openSystemPreferences` (0x6c34) prefixes `x-apple.systempreferences:` to the pane and fails on an empty one.
- **IPC.** `main/index.js:1163-1310`: `permission:getAppSnapshot`, `checkSystemAudioState`, `checkScreenRecordingState`, `requestAppPermission(kind)` (system-audio and screen-recording just open Settings and return false), `openAppPermissionSettings(kind)`, `isSystemAudioCaptureSupported` (win32 → true) and `requestSystemAudio`. Non-darwin returns granted everywhere. At startup, `checkSystemPermissions` (`:3200`) only logs.
- **UI.** `renderer/components/PermissionsPanel.js` (Settings › Data › Permissions, macOS only) loads four rows independently, refreshes on window focus, and picks its actions per SPEC PM-3. `renderer/components/PermissionBanner.js` (mounted once in `App.js:956`) covers microphone + accessibility: it polls every 5 s while something is missing and refreshes on focus and visibility. Its timings are in SPEC PM-5. Onboarding (`flow-onboarding/PermissionsStep.js`) polls every 1 s and gates Continue on accessibility + microphone, with system audio optional.
- **Drag helper.** After opening Settings, the original shows `PermissionDragHelperWindow`, a 460×176 panel anchored to the bottom of the System Settings window (`main/permissionDragHelperPlacement.js`), from which the app icon is dragged into the list. Ported as SPEC PM-7. The original: a frameless, transparent, non-focusable `BrowserWindow` at `alwaysOnTop('screen-saver', 1)`, visible on all workspaces, with `setIgnoreMouseEvents(true, {forward:true})` except while the renderer reports the pointer over the chip or close button. `permission-drag-helper:startDrag` → `webContents.startDrag({file: resolveRunningAppBundlePath(), icon: app.getFileIcon(...)})` with mouse events re-enabled only for the hand-off. Placement: `getAppWindowFrame('/System Settings.app/Contents/MacOS/System Settings')` (`main/AppWindowFrame.js`, koffi → `CGWindowListCopyWindowInfo` + `proc_pidpath`) every 300 ms. The renderer polls `getAppPermissionsSnapshot` every 1.5 s and closes on `granted`. The port matches the System Settings process by bundle id (`com.apple.systempreferences`, which also covers macOS 12 System Preferences) instead of by executable path.
- **Entitlements.** The original ships with the hardened runtime and **without** `com.apple.security.app-sandbox` (`allow-jit`, `allow-unsigned-executable-memory`, `disable-library-validation`, `device.audio-input`, `device.camera`, `automation.apple-events`, `network.client/server`; read from the code signature).
- **Info.plist usage strings:** `NSMicrophoneUsageDescription`, `NSAudioCaptureUsageDescription`, `NSAppleEventsUsageDescription`, `NSCameraUsageDescription` and Bluetooth.

## 4. Hotkey model

- A binding is `{keyCodes:int[], mouseButtons:int[]}`. Each feature can have up to 3 bindings. A mouse button is encoded as `0x10000 + button`. — `services/types/HotkeyBinding.js:21-162` [O]
- Validation runs in this order [O] (`services/HotkeyConfig.js:1325-1424`):
  1. empty check;
  2. system blacklist, as an exact set match (a bare modifier is allowed when combined with a mouse button);
  3. Fn is reserved for dictation;
  4. conflicts with other features, checked in registry order;
  5. conflicts with custom instructions, disabled ones included.
- Display: key names are joined with `" + "` in the order given; an unknown code shows as `"Key N"`. — `services/Keyboard.js:93-283` [O]

## 5. Auth and network (summary)

- Every login method (QR, browser consent, B2C, Google/Apple, SSO+PKCE) ends with one opaque `session_id` cookie. There is no refresh token. Validation is `GET /api/is_login`. — `services/AuthService.js` [O]
- Request signing works like this [O] (`utils/ApiAuth.js:108-168,321-350`):
  - The signature is MD5 over `"v{n}\nMETHOD\npath?query\nak\nclientId\nts\nsk\n"`, with the payload appended for v1 non-GET requests.
  - The header is `GS-Genspark-Auth: gs-v{n}-{ak}-{sig}-{ts}`.
  - The secret is hard-coded in the client (redacted here).
- About 40 endpoints are listed in `evidence/03-auth-network.md §2.3`.

## 6. Privacy and security findings

| Finding | Evidence |
|---|---|
| After each insertion, the surrounding text, inserted text and page URL are posted to `/feedback/telemetry`. No consent check was found. | `services/NativeService.js:454-572` [O] |
| Deep link `/auth/callback?session_id=` is accepted with no state or PKCE binding, which allows login CSRF. | `services/DeepLinkAuthService.js:284-314` [O]/[I] |
| Full session ids are written to logs, and those logs can be uploaded to support. | `services/DeepLinkAuthService.js:310,563,739,823` [O] |
| The request-signing key and the store "encryption" keys are hard-coded in the client. | `config/EnvProvider.js:398-399`; `services/UserConfigService.js:59-64` [O] |
| History, clipboard and URLs are kept in unencrypted SQLite. | `services/HistoryService/HistoryService.js:205` [O] |
| Sentry is tagged with the user's id and email; the 15-min report includes user id, email and name. | `main/index.js:366`; `services/ReportService.js:397-412` [O] |
| Every physical key press (with typed characters) is forwarded from the native tap to JS and logged. | `libNativeHelper.dylib` `dispatchKeyEvent`; `NativeService.onKeyEvent` [O] |
| Electron fuses leave `RunAsNode`/`--inspect` enabled and the asar not integrity-pinned. | `inspect_electron_fuses` (REA) [O] |
| Of 542 `ipcMain` handlers, only ~52 (clipboard/capture) call `isTrustedSender`; `index.js` (196) and `ConfigIpc` (82) do not validate the sender. | grep of `dist/src` [O] |

## 7. Notable quirks, intentionally preserved in the port

- `codeSetsEqual([1,1],[1])` is `false`: the raw lengths are compared before deduplication.
- `hotkeyIdIndex('x#')` is `0`, following JS `Number('')`.
- `getDefaultVariantForBase` uses substring checks, so `'ca-ES'` gives `en-CA` and `'zh-Hant-HK'` gives `zh-TW`.
- `mapErrorToCode` returns `null` for an unmatched message when the fallback is off, so `createErrorResponse` reports code 0 ("Success") in that case.
- The batch Ogg writer starts the granule at preSkip; the streaming writer starts at 0.
- `TlvStreamDecoder` keeps throwing on every later feed once it has seen an oversized frame.
- In `interpretIsLoginResponse`, `{status:0,data:{is_login:false}}` is **accepted**.
- JS `trim()` / `\s` do not treat U+0085 as whitespace, but Dart's `String.trim()` does. The port uses explicit JS-compatible whitespace handling.

## 8. Not determinable statically

- The native insertion internals (paste vs. keystroke, clipboard restore, the level0–3 rules).
- How the server interprets `formatLevel`, `wants_partial_results` and `enableSpeedMode`.
