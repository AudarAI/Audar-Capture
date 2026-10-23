# Speakly (Flutter): functional specification

This spec was written from the behaviour analysis in [ANALYSIS.md](ANALYSIS.md) and [evidence/](evidence/). The Flutter code is a clean-room reimplementation, written from this spec rather than translated from the original source. Every requirement has an ID. Tests refer to these IDs, and requirements marked **(D)** are checked differentially against the original JS modules (see §9).

## 0. Scope

| In scope (implemented) | Out of scope (interface only / not implemented) |
|---|---|
| Wire protocol (TLV, flow framing, messages) | Native global key hook on Windows (LL hook) |
| Flow multiplex WebSocket client and STT session state machine | Native Opus capture and encoding (an interface is provided, PCM is used in the demo) |
| Ogg/Opus container, WAV | Text insertion via synthesized keystrokes / AX, selection verification |
| Hotkey binding model, display, blacklist, validation | Screenshots, ScreenCaptureKit, system-audio tap |
| Language variants, locale normalization, translation targets | Login UI flows, telemetry, Sentry, auto-update download |
| Settings store with user-config string semantics | Clipboard manager, local ASR, selection-translation popups |
| Error-code model, request signing (key injected, never bundled) | |
| Pure helpers: transcripts, context formatter, masking, deep links, update feed, release notes, etc. | |
| Flutter UI: dictation status / FloatBar, shortcuts, languages, settings | |
| macOS global hotkey tap (CGEventTap), menu bar tray, clipboard-paste insertion, floating bar (§8c) | |
| Meeting Notes on the Audar Meetings API (§8d) | |
| Live Translation on the Audar realtime translation WS (§8e) | |

Unlike the original, the port **does not** ship any signing secret, does not collect post-insert telemetry, and does not log session ids.

## 1. Protocol (`lib/core/protocol/`)

- **P-1 (D)** `BinaryType`: AUDIO=1, JSON=2, JSON_GZIP=3, DIAG_BLOB=4. `tlvHeaderSize`=8, `defaultMaxTlvFrameLen`=16 MiB.
- **P-2 (D)** `buildTlvFrame(type,payload)` produces `u32le type ‖ u32le len ‖ payload`. A type outside u32 throws `RangeError`.
- **P-3 (D)** `buildJsonTlvFrame(json, threshold)` encodes the JSON as UTF-8. When `len >= threshold` the bytes are gzipped and the type is 3, otherwise the type is 2.
- **P-4 (D)** `parseTlvFrame` returns null when the input is shorter than 8 bytes or than 8+len. Trailing bytes are ignored and there is no maximum-length check.
- **P-5 (D)** `TlvStreamDecoder.feed` returns the frames completed by that call. A frame with `len > max` throws `"TLV frame length L exceeds max M"`. The buffer is kept after a throw, so every later call throws again. `len == max` is allowed. `pendingBytes` reports the bytes currently buffered.
- **P-6 (D)** Flow value layout is `u16le sidLen ‖ sid(utf8) ‖ body`. A sid longer than 64 bytes throws `sid too long: N max:64`. Parsing returns null when the value is shorter than 2 bytes, when sidLen > 64, or when the value is truncated.
- **P-7 (D)** Flow JSON envelope `{name,payload}` is gzipped when the body is ≥ 4096 bytes. Parsing gunzips and decodes; `name` must be a string, and a payload that is not a truthy object becomes `{}`. A parse failure returns null. AUDIO frames come back as `audio`, and DIAG or unknown types return null.
- **P-8** Connection-level messages use the empty sid: `welcome{ts,protocol}`, `ping{timestamp}`, `pong{timestamp}`, `error{msg,error_code}`.

## 2. Flow client and STT session (`lib/services/flow/`)

- **S-1** URL: `{wsBase}/api/voice-realtime/ws/flow?t={unix seconds}&gs-request-id={connectionId}`. Headers: `GS-Request-Id`, `GS-Client-Id`, `GS-Version`, `GS-Channel`, `GS-AppId`, `User-Agent`, an optional `GS-Distribution`, an optional `GS-Genspark-Auth` (v2, GET, empty payload), and `Cookie: session_id=…`. Without a session the client refuses to connect and reports `AuthFailed403` (4).
- **S-2** The client waits up to 12 s for `welcome`. When it arrives the connection is ready and a `ping` is sent at once.
- **S-3** Ping interval is 3000 ms while any session is active and 5000 ms when idle. Liveness timeout is `max(interval*3+2000, 10000)`. When the timeout passes, every session is marked lost and the client reconnects.
- **S-4 (D)** Reconnect delay: attempts 1–3 wait 1000 ms. Attempt n > 3 waits `randInt[0, min(1000·2^(n−3), 30000)]`.
- **S-5** A text frame from the server is a protocol violation and closes the socket. Inbound AUDIO is ignored. An unknown sid is logged as an orphan.
- **S-6** The STT session sends `init{target:'stt', audio_source, audio_format}`, then `forward{type:'start', context}`, then AUDIO frames, then `forward{type:'commit',data:{}}`. It then waits for `finish`, and on dispose sends `forward{type:'close', reason:'release'}`. Cancel sends `forward{type:'cancel',data:{}}`.
- **S-7** Server `forward` dispatch:
  - `transcription_delta` carries the cumulative text and becomes a partial result.
  - `transcription_complete` sets the ASR text and moves the session to COMPLETED.
  - `computer` contributes its insert actions.
  - `finish` is terminal. `hasVoice` is true if any computer action arrived, otherwise it is `has_voice`.
  - `error` moves the session through ERROR to CANCELLED. Code `'7001'` sets the quota flag, and once quota is exceeded later `computer` messages are ignored.
- **S-8 (D)** `finalInsertedText(actions)` concatenates the `value` of every `insert` action in order, treating null as `''`. It returns null when there are no insert actions.
- **S-9** Finish wait fails after 30 s with no partial or transcription activity, or after 120 s in total.
- **S-10** Recognition states: idle → preparing → connecting → ready → recognizing → completed. The terminal states are completed, cancelled, error and destroyed. Audio states: idle → initializing → streaming → stopped.
- **S-11 (D)** `audioFormat(codec)` is `{encoding, sample_rate:24000, channels:1, frame_duration_ms:60}`, plus `opus_frame_duration_ms:60` and `opus_pre_skip_48k:312` when the codec is opus.

## 3. Dictation controller (`lib/services/dictation/`)

- **D-1** Hold-to-talk: recording starts once the key has been held for 10 ms. A second press within 300 ms emits Ask Genspark, but only when agent mode is enabled. On release, stop after a 200 ms delay. A press while processing is ignored.
- **D-2 (D)** `isAccidentalKeyPress(pressedAt, releasedAt, sessionLifeMs)`: with `kp = released − pressed` (0 when either is 0), the press is accidental when `(0 < kp < 700) || life < 700`.
- **D-3 (D)** `shouldShowDictationMiddleResult` and `wantsPartialResultsWireValue` follow 01 §4.1.
- **D-4** After a session ends, the hands-free, custom-instruction and no-wake modes revert to dictation.
- **D-5 (D)** `isFieldResetCapture`, `isBlankSelection` (01 §4.6).

## 4. Audio containers (`lib/core/audio/`)

- **A-1 (D)** Ogg CRC-32: polynomial 0x04C11DB7, initial value 0, no reflection, no final xor.
- **A-2 (D)** `buildOggOpusFile(packets, {channels, preSkip, inputRate, frameDurationMs=120, serial})`: one packet per page, BOS on OpusHead, EOS on the last page. The granule starts at preSkip and grows by `round(48·ms)` per packet. OpusTags vendor is `genspark-flow` with 0 comments.
- **A-3 (D)** `parseOggOpus` returns the OpusHead info, the frames, and `frameDurationMs` computed from the first two granules greater than 0. `isOggFile` and `isWavFile` check magic bytes.
- **A-4 (D)** `encodeWav(int16 samples, rate, channels)` writes a 44-byte RIFF header followed by the samples.

## 5. Hotkeys (`lib/core/hotkeys/`)

- **H-1 (D)** Binding helpers from 02 §2.2: `mouseButtonToCode`, `bindingCodes`, `codeSetsEqual` (the raw-length quirk is kept), `normalizeBindings`, `parseBindings`, `serializeBindings`, `primaryKeyCodes`, `allMouseButtons`, `hotkeyIdPrefix`, `hotkeyIdIndex` (JS `Number()` semantics).
- **H-2 (D)** Key display-name tables for mac and Windows. `shortcutDisplayName(codes, isMac)` joins names with `' + '`, and an unknown code shows as `Key N`.
- **H-3 (D)** Blacklists for mac and Windows (Linux has none). `checkHotkeyBlacklist` is an exact sorted match. `blacklistEntryForBinding` forgives a single-key hit when a mouse button is present.
- **H-4** Feature registry with 10 features in a fixed order, at most 3 bindings each, and platform defaults: dictation is mac [63], win [165], other [162]. Clipboard defaults are listed in 02 §2.3.
- **H-5** `validateHotkey(keyCodes, excludeId, mouseButtons)` applies the checks in the order empty → blacklist → Fn reservation → feature conflicts → custom-instruction conflicts. It returns `{valid, error, conflictWith}`.
- **H-6** `setFeatureBindings` normalizes, slices to 3, rejects the whole set on any blacklist hit or on Fn in screenQuery, then persists `*Bindings` and the legacy scalar.

## 6. Languages (`lib/core/i18n/`)

- **L-1 (D)** `getDefaultVariantForBase`, `buildDefaultOutputLanguageMap`, `mergeOutputLanguageMap`, `getSystemLocaleVariantLabelKey`, `normalizeOsLocale`, `sanitizeSpokenLanguages`, `applyVariantsToSpokenLanguages`. There are 60 spoken languages.
- **L-2 (D)** `uiLocaleToTargetLang` covers 15 translation targets and defaults to `en`.
- **L-3 (D)** UI-locale normalization covers 19 locales, and HK/MO map to zh-TW.

## 7. Settings (`lib/core/config/`)

- **C-1** Every value is stored as a string. `getBool`: an empty string returns the default, otherwise `'true'` or `'1'` mean true. `getInt` uses parseInt with base 10 and falls back to the default.
- **C-2** Defaults are listed in 02 §3.2. `voiceInputMode` reads as `'faithful'` only on an exact match and otherwise as `polish`. `audioCodec` reads as `'opus'` only on an exact match and otherwise as `pcm`.
- **C-3 (D)** `TextOperationConfig`: local defaults, `validateOptions`, and the remote merge. Remote uses `rules.default` while local uses `defaults`. A remote config applies only when its version is strictly greater.
- **C-4 (D)** `resolveMainWindowSize`, the layout helpers (`floatBarSlot` floors toward −∞), and `clampPopupAutoHideSec`.

## 8. Misc pure helpers

Every helper below is checked differentially **(D)**:
- **M-1** `maskForLog`
- **M-2** `buildTranscriptTxt` / `buildTranscriptSrt` / `hasExportableTranscript` / `resolveSegmentSpeaker`
- **M-3** `formatContextForDisplay`
- **M-4** `mapErrorToCode` / `createErrorResponse` / `createErrorFromCode` / range predicates
- **M-5** `generateSignature` / `generateHeader` (injected test key)
- **M-6** PKCE challenge from a given verifier
- **M-7** `parseUpdateFeedManifest` / `pickInstallerUrl`
- **M-8** `normalizeReleaseNotes`
- **M-9** distribution resolver
- **M-10** `hasPromoBlockingLaunchArgs`
- **M-11** `interpretIsLoginResponse`
- **M-12** selection translate request, response and error helpers
- **M-13** deep link `normalizePath`
- **M-14** `parseSseFrames`
- **M-15** `parseProxyResult`
- **M-16** IM-style helpers
- **M-17** `flowConnTimeoutMs`

## 8a. Native helper model (`lib/core/native/`, `lib/core/hotkeys/chord_matcher.dart`)

Decompiled from `libNativeHelper.dylib` with REA + Ghidra (evidence
[`04-native-helper.md`](evidence/04-native-helper.md)). These are a pure Dart model
of the native algorithm — the same role `TextOperationConfig` plays — usable by a
future macOS plugin and exercised by `test/core/native_helper_test.dart`.

- **N-1** `resolveTextOperation` / `textOperationLookupKeys` / `isBrowserBundleId`:
  level keys `darwin[:bundle[:role[:url]]]`, most specific wins, non-empty fields
  overlay the defaults, no cascade; the `configured` flag flips the built-in
  `selectMethod` fallback from `none` to `clipboard`; `isBrowserBundleId` is a
  lower-cased prefix match.
- **N-2** `insertion.dart`: `keyboardChunks` (250 UTF-16 units, surrogate-agnostic),
  `clipboardPastePlan` (save → set → Cmd+V with a 10 ms lead → 200 ms → restore),
  `chooseInsertPath`, `shouldVerifyInsertion`, `verifyInsertion` (including the
  `"failure"` vs `"fail"` quirk).
- **N-3** `cursor_text.dart`: `beforeCaretText` / `afterCaretText` (2048-unit cap,
  orphan-surrogate trimming), `safeTruncate`, the `getCursorState` field list.
- **N-4** `chord_matcher.dart`: exact-set chord match with press/release edges,
  mouse-button encoding (`0x10000 + button`), `shouldSwallow`, and `suppressesFnKey`
  (Fn 63 / globe 179).

## 8b. System permissions (`lib/core/permissions/`, `lib/platform/system_permissions.dart`, `lib/services/permissions/`)

Ported from `services/PermissionService.js`, `services/nativeBridgeStatus.js`,
`services/screenQueryPermission.js`, the `permission:*` IPC handlers in
`main/index.js`, `renderer/components/PermissionsPanel.js` and
`renderer/components/PermissionBanner.js` (ANALYSIS §3a).

- **PM-1** Four kinds, in panel order: `microphone`, `accessibility`, `system-audio`, `screen-recording`. Each opens `x-apple.systempreferences:com.apple.preference.security?Privacy_{Microphone|Accessibility|AudioCapture|ScreenCapture}`. Only macOS gates them; on other platforms every check reads as granted and the panel and banner are not shown.
- **PM-2 (D)** States are `granted | denied | restricted | not-determined | unknown`; anything else is `unknown`. `toMicrophonePermissionStatus(ack)`: a missing native library (`error == 'Native library not loaded'`) gives `unknown`; any other failed ack gives `denied`; a successful ack with an unrecognised status gives `unknown`. Accessibility is a boolean (`hasPermission === true`) and shows as granted/denied. `screenCaptureFailureMessageKey`: denied/restricted → `buddy.screenRecordingPermission`, otherwise `buddy.screenCaptureFailed`.
- **PM-3** Settings › Permissions: each row loads independently (spinner until its own check returns); all rows reload on Refresh, after every action, and when the app is resumed. A granted row has no button. Screen Recording always opens System Settings (no prompt API). System Audio first runs the probe prompt and opens System Settings only if the result is not granted. Microphone/Accessibility prompt while `not-determined`; a declined microphone prompt then opens System Settings (the OS never asks twice). Any other state opens System Settings.
- **PM-4** Banner: shown while the microphone is not granted or accessibility is missing (system audio and screen recording are optional). It re-checks on resume/show and every 5 s while visible, and stops polling once both are granted. Microphone line: not-determined → "Grant Permission" (warning); denied → "Open System Settings" (error); restricted → no button; unknown → native-module error, no button.
- **PM-5** Banner microphone action: not-determined → prompt; if declined, open System Settings 500 ms later. Denied → request once (registers the app with TCC), then open System Settings. Accessibility action → open its pane. Both re-check 2 s later.
- **PM-6** Native contract (`speakly/permissions` method channel, `macos/Runner/PermissionsChannel.swift`), with the original helper's reply payloads: `checkMicrophonePermission → {status}` (AVCaptureDevice), `requestMicrophonePermission → {granted}` (prompt only while not-determined), `check/requestAccessibilityPermission → {hasPermission}/{granted}` (`AXIsProcessTrusted[WithOptions(prompt)]`), `checkSystemAudioRecordingPermission → {status}` (private `TCCAccessPreflight(kTCCServiceAudioCapture)`: 0 → granted, else denied, `unknown` before macOS 14.4 or without the symbol), `isSystemAudioCaptureSupported → {supported}` (macOS ≥ 14.4), `requestSystemAudioRecordingPermission → {status}` (create and destroy a global process tap, then re-check), `checkScreenRecordingState → {status}` (`CGPreflightScreenCaptureAccess`, never prompts), `openSystemPreferences{pane}`. Without the plugin, `openSettings` falls back to opening the URL.
- **PM-7** Drag helper (`lib/services/permissions/drag_helper.dart`, `macos/Runner/PermissionDragHelper.swift`, channel `speakly/permissions/helper`). Every time the Settings panel opens System Settings for a kind, a 460×176 floating panel is shown. It says "Drag {app} to the list above to allow {permission}" and holds a chip that starts a file drag of the running `.app` bundle; System Settings adds an app dropped on a privacy list. **(D)** `dragHelperSlot(workArea, w, h, target)`: centred under the System Settings window (floored), bottom edge 20 px above the window's bottom edge; without a window, bottom-centre of the work area 28 px above its floor; clamped into the work area; a target with a non-positive size counts as absent. The panel re-aligns every 300 ms (skipped when the slot is unchanged). After it has been anchored to the window, a missing window keeps the last position. It polls the shown kind every 1.5 s and hides once that kind is granted; the close button hides it. Native side: a borderless non-activating `NSPanel` at screen-saver level + 1 on all Spaces that never takes focus. It is click-through except while the pointer is over the chip or the close button, and fully click-through during a drag so the drop reaches System Settings. The System Settings window is the largest on-screen layer-0 window owned by `com.apple.systempreferences` (`CGWindowListCopyWindowInfo`); rects cross the channel top-left-origin. The banner does not show the helper, as in the original.
- **PM-8** Launch diagnostics (`launchDiagnostics → {bundlePath, responsibleApp?, adHocSigned, sandboxed}`, Settings › Permissions card). These are not in the original; they explain debug runs in which grants cannot stick. `responsibleApp` is set when `responsibility_get_pid_responsible_for_pid(getpid())` is another process: `flutter run` starts the executable as a child of the terminal/IDE, so TCC checks and prompts charge that app. `adHocSigned` reports a `kSecCodeSignatureAdhoc` signature, which changes every build. `sandboxed` reports `APP_SANDBOX_CONTAINER_ID`.

## 8c. macOS desktop integration (`lib/platform/{global_hotkeys,app_tray,float_bar_panel}.dart`, `lib/services/{hotkeys,stats}/`, `lib/app/menu_bar.dart`, `lib/core/text/word_count.dart`)

- **GH-1** Native tap (`speakly/hotkeys`, `macos/Runner/HotkeyChannel.swift`): `startKeyMonitoring → {success, error?}` fails with `accessibility` while `AXIsProcessTrusted` is false; `updateHotkeys {hotkeys:[{id, keyCodes, mouseButtons}]} → {success, count}`; `setFnKeySuppression {suppress}`; `stopKeyMonitoring`. Events arrive as `hotkeyTriggered {hotkeyId, eventType: pressed|released, timestamp}`. The tap is an active session tap on its own thread (keyDown/keyUp/flagsChanged/otherMouse) and implements N-4: modifiers tracked by their device flag bits (left/right distinct, Fn = `maskSecondaryFn`), exact-set match on a press, release when the chord is no longer a subset, keys of an active chord swallowed, Fn/globe swallowed whenever a chord contains Fn. A disabled tap is re-enabled. App Nap is held off while it runs.
- **GH-2** `GlobalHotkeyService` registers the `dictation`, `handsFree` and `handsFreeNoWake` bindings as `<nativeIdPrefix>#<index>` (mac default: `voicemode:dictation#0` = Fn), re-registers when one of them changes, and routes triggers: dictation press/release → `dictationPressed`/`dictationReleased` (hold-to-talk, D-1); the toggle features → `togglePressed(mode)` on press. Until the tap starts it retries every 3 s, so granting Accessibility needs no restart; the home page says the shortcut is inactive meanwhile.
- **GH-3** Tray (`speakly/tray`, `macos/Runner/TrayController.swift`, original `TrayManager`): a template SF Symbol (`mic`, `mic.fill` while recording or processing). Left click toggles the window; right/ctrl click opens a menu built fresh each time: Show/Hide Window, Open Settings · Select Microphone ▸ · Time Saved: N min, Word Count: N words (disabled) · Version (disabled) · Quit Speakly (the original's dictionary, meeting-notes and config-sync items are omitted with those features). Texts, stats and the selected microphone come from Dart (`setMenu`, `TrayPresenter`) in the UI language. Select Microphone lists Auto-detect, a separator, then the `AVCaptureDevice` inputs found with the `record` plugin's discovery (so ids are its `InputDevice.id`), the system default suffixed "(Default)", or a disabled "No microphone devices"; a remembered device that is unplugged shows Auto-detect checked. A pick is sent as `selectMicrophone {id, label}` and stored in `preferences.selectedMicrophone` / `selectedMicrophoneLabel` (`''` = auto); recording uses it from the next utterance.
- **GH-4** Window ↔ tray: the close button and the minimise button (and Cmd+W / Cmd+M) hide the window to the tray; with `preferences.autoHideDockIcon` (default true, Settings switch "Hide Dock Icon when window is closed") the Dock icon goes too. Showing the window restores the Dock icon and de-minimises. The app does not quit when its last window closes; a Dock click reopens it; Quit / Cmd+Q quit. "Open Settings" shows the window and switches to the Settings page. The first time the user sends the window to the tray (`hiddenToTray`) and `preferences.hasSeenTrayHint` is false, the flag is set and a 300 pt bubble points at the tray icon (title, mac description, "You can change this behavior in Settings.", Open Settings / Got it), closing by itself after 8 s (original `TrayHintWindow`).
- **GH-5** Insertion (`speakly/native` `insertText {text} → {success} | {success:false, data:{errorCode, reason}}`, `macos/Runner/TextInsertion.swift`): the original clipboard-paste path (N-2, evidence 04 §2.5) — needs Accessibility; save every pasteboard type, set the string, Cmd↓ · 10 ms · V↓ V↑ · Cmd↑ from a private `CGEventSource` to the HID tap, wait 200 ms, restore all types into one item. Refused while Speakly is frontmost. The hotkey tap passes events from that source through untouched. `FallbackInserter` falls back to `ClipboardInserter` on any failure, so the text stays on the clipboard and the result card shows.
- **GH-6** Floating bar (`speakly/floatbar` `update {phase, label, level}` / `hide`, `macos/Runner/FloatBarPanel.swift`): a 36 pt click-through, non-activating capsule on every Space, centred 8 pt above the work-area floor of the screen under the pointer (the original capsule sits 2 pt above the bottom of its 100 pt tip window placed at `floatBarSlot(…, 106)`). It shows the same icon/label as the in-app FloatBar plus the level meter while recording, and only while Speakly's window is not frontmost. `FloatBarPresenter` sends phase changes and level steps ≥ 0.04; final states (done/popup/cancelled/error) stay 1.5 s, then it hides.
- **T-3 (D)** `countWords` = the original `XWordsCount({ignorePunctuation: true})` (`du-node-utils`): each CJK ideograph/kana/Hangul is one word, CJK punctuation skipped; other text split on JS `\s`, a token counts if anything is left after stripping non-word characters. `RecordStats` (original `RecordStatsService`, local accumulation) adds words and recording seconds per non-empty result into the `stats` config section; `timeSaved = max(0, round(words / 40 − seconds / 60))`.

## 8d. Meeting Notes (`lib/services/meetings/`, `lib/ui/pages/meeting_notes_page.dart`, `lib/ui/meetings/`)

Behaviour follows the original's Meeting Notes page (`renderer/components/MeetingNotesPage.js`, `meetingnotes/*`, `services/Meeting/*`). As in the original, the client records and uploads, and the **server** transcribes (with speakers) and writes the notes. The backend is the Audar Meeting Notes API (`/v1/speech/meetings`) instead of Genspark's `/api/transcription/*`; requests carry the signed-in user's Bearer token and retry once after a forced refresh on 401/403.

- **MN-1** Navigation: sidebar item "Meeting Notes" after Home. The page swaps list → recording → detail without a router. Signed out of Audar, it only offers sign-in. While a meeting records, the sidebar item shows a red dot and the timer, and the list shows a card that leads back to the recording.
- **MN-2** List: "New Note" and "Import File" cards, then "Notes" with a search toggle (server-side `q`, 300 ms debounce). Rows are newest first, 30 per page with load-more on scroll, and show title (or "New Note"), "Today/Yesterday h:mm" or "MMM d h:mm", the duration, and "Uploading… / Generating notes… / Processing failed". The list polls every 5 s while a meeting is processing, every 30 s otherwise. Delete asks first and removes the row optimistically (refetch on failure). A failed fetch shows "Couldn't reach the server…" with Retry while local items stay visible.
- **MN-3** Recording (`MeetingRecorder`): its own mic capture (24 kHz s16le) → resampled to 16 kHz → `<id>.wav` under `~/.speakly/meetings` (header patched on close) and → the live transcript. Pause stops the microphone and the clock (`elapsed = accumulated + running`); End (or Back, as in the original) stops, closes the WAV, waits for the live `final` (≤ 8 s) and uploads. Under 1 s of audio is not uploaded ("Nothing was recorded"). There is no length limit (as in the original).
- **MN-4** Upload: `POST /meetings {filename: meeting-YYYY-MM-DD-HHmm.wav, content_type: audio/wav, source_type: recording, notes_language, title?, personal_notes?}` → PUT the WAV to the presigned `upload_url` (refused above `max_bytes`) → `POST /meetings/{id}/start`, then back to the list. A blank title is omitted so the server names the meeting. The recording is a `MeetingDraft` (`drafts.json`) from the first second; it is deleted only after `start` succeeded. If the upload fails, the half-created meeting is deleted and the draft stays as "Upload failed" with Retry / Delete; once uploaded, a retry only re-sends `start`. On launch, drafts left mid-recording are recovered as "Unfinished recording" with a repaired WAV header; stubs under 45 KB are dropped (original rule).
- **MN-5** Live transcript (`MeetingLiveTranscriber`, preview only — the notes come from the upload): one Audar realtime WS session (`start` after `ready`, 16 kHz PCM). `partial` replaces the line being spoken; `segment` appends a sentence, stamped with the recording time at which it first appeared. A dropped connection reconnects after 1, 2, 4 … 30 s, keeping the half-said sentence; `error` 402/1008 or a dead token stops it for good and the panel says so (original `transcriptError.meetingNotes.*` texts) while recording continues. While paused, 100 ms of silence goes out every 15 s (the server ends sessions after 60 s without input).
- **MN-6** End reminder (`MeetingEndWatcher`, original `MeetingEndDetector` + no-content detector + v3 end countdown), when `preferences.meetingAutoEndEnabled` (default on, read when a recording starts). Triggers: **no content** — 60 s without live transcript while it is connected; **app release** — a meeting app (MN-11, held ≥ 5 s) was on the microphone during this recording and none has held it for 5 s, once per release. The reminder ("Recording will stop automatically · Idle for too long — your notes will be saved.") counts down 60 s, frozen while hovered; at zero, or on **Stop now**, the meeting stops, uploads and Speakly's window comes forward. **Keep recording** hides it: the no-content clock restarts (asks again after another idle minute) and an app-release reminder stays quiet until a meeting app takes the microphone again; speech while it shows does the same; a meeting app reacquiring the microphone dismisses an app-release reminder; pausing hides it. The caret menu mutes reminders for 15 min / 30 min / 1 h / 1 day (`preferences.meetingAutoEndSnoozeUntilSec`); while muted they are settled without showing. On macOS the reminder is a floating card in the detect popup's top-right slot (400 pt wide, on every Space, non-activating, `showEndReminder`/`hideEndReminder`, events `endStop`/`endKeep`/`endSnooze`/`endHover`; Dart owns the countdown, `MeetingEndPresenter`); elsewhere the recording screen shows it.
- **MN-7** Detail: Back, Notes | Transcript, save status, Export, and a menu (Regenerate notes, Copy, Delete). Polls `GET /meetings/{id}` every 2 s until `done`/`failed`. Notes tab: editable title (saved 1 s after the last keystroke, `PATCH {title}`), "June 26 Fri 14:05 · duration", then the server's `summary_md` rendered as Markdown with an Edit mode (`PATCH /notes/{version} {summary_md}`, 1 s debounce), and the user's own notes under "My notes". While processing: "Summarizing…"; failed: the error with Retry (`POST /start`); transcript but no note: "Generate AI notes" with a notes-language picker (`POST /notes`). Transcript tab: one card per segment with speaker name (rename → `PUT /speakers/{label}`, 80 chars max; unnamed `SPEAKER_00` shows as "Speaker 1") (no timestamps on screen, as in the original).
- **MN-8** Export: Notes as TXT or Markdown (server `GET /export?format=`), Transcript as TXT (optional `[HH:MM:SS]` timestamps) or SRT built locally with M-2 and the speaker names. File names follow the original: `sanitizeFilename(title,'meeting_notes').md|txt`, `…(title,'recording')-transcript.txt|srt`, saved through the native save panel (`file_selector`; Downloads if unavailable).
- **MN-9** Import: an audio/video file (m4a, mp3, mp4, wav, ogg, flac, mov, mkv, webm…, ≤ 1 GB) is created with `source_type: upload`, uploaded with progress, started, and listed.
- **MN-10** Settings › Meeting Notes: notes language (`recordingPreferences.notesLanguage`, `auto` = the spoken language) and "Meeting auto-end detection" (`preferences.meetingAutoEndEnabled`, original wording).
- **MN-11** Meeting detection (original `MeetingAppMonitorService`, `MeetingDetectWindow`, native `startMeetingAppMonitor`). Native (`speakly/meetings/detect`, `macos/Runner/MeetingDetectChannel.swift`, macOS 14.2+): every 1 s, list the CoreAudio process objects (`kAudioHardwarePropertyProcessObjectList`) with `kAudioProcessPropertyIsRunningInput`, map each pid to its responsible app (`responsibility_get_pid_responsible_for_pid`, so Chrome Helper → Chrome, WebKit → Safari), skip Speakly itself, and send `micApps {apps:[{bundleId, name, pid}]}` when the set changes. Dart (`MeetingDetector`): keep whitelisted apps (the original's meeting clients — Zoom `us.zoom.*`, Teams, Webex, FaceTime, Loom, Lark/Feishu, Tencent Meeting, WeChat, Slack, Discord, Telegram, WhatsApp — and browsers); each app holding the mic is a session `bundleId@startMs` (a new pid or a release starts a new one); a session must hold the mic 5 s; each session pops up once, never while Speakly records or dictates, only while signed in to Audar (always on, as in the original). Popup: 400×92 card at the top right of the screen under the pointer, on every Space, non-activating — app icon, "Meeting Detected", app name, **Start Recording** "& open Speakly", ×; it closes itself after 15 s (paused while hovered) with a progress bar. Start Recording shows the window, switches to Meeting Notes and starts a recording; a recording that starts hides the popup.

Not ported: calendar ("Coming Up"), system-audio capture, AI chat about the meeting, sharing and DOCX/PDF export. Live translation and the floating subtitle window are §8e.

## 8e. Live Translation (`lib/services/live_translate/`, `lib/ui/pages/live_translation_page.dart`, `lib/ui/live_translate/`)

Behaviour follows the original's Live Translation page (`renderer/components/LiveTranslationPage.js`, `meetingnotes/live-transcript/*`, `services/LiveTranslateIdleDetector.js`, `main/FloatingSubtitleWindow.js`, `renderer/floating-subtitle`). The backend is Audar: `/v1/speech/audio/translations/ws` when a target language is set, `/v1/speech/audio/transcriptions/ws` when translation is Off.

- **LT-1** Navigation: sidebar item "Live Translation" after Meeting Notes, with a green dot and the timer while a session runs. Landing: mode cards **Transcript** (in the window) / **Subtitle** (floating, macOS only), Source (Microphone only — system audio is not ported), Translate to (Off, English, 中文, 日本語, 한국어, Español, Français, Deutsch, Русский, Português; values `en-US`, `zh-CN` … as in the original `LANGUAGE_CATALOG`, stored in `recordingPreferences.targetLanguage`, default Off), **Start session**, then History. Signed out of Audar, Start is disabled and the page offers sign-in. A session cannot start while a meeting records, and vice versa (original `meetingRecordingGate`); the meeting-detected popup is suppressed during a session.
- **LT-2** Translation WS (`LiveTranslator`): `?token=stk_…&target_lang=<value>&tts_enabled=false[&source_lang=<connection.audarLanguage>]`, 16 kHz s16le after `ready` (no `start` frame on this endpoint). Server frames: `stt_partial {text, segment}` replaces the line being spoken; `stt_segment {text, segment_index}` appends a sentence (stamped with the session time it first appeared) awaiting its translation; `translation_complete {text, segment_index}` fills it in; `segment_complete {translated_text}` settles one whose translation never came; `error {stage: translation, segment_index}` leaves that sentence untranslated and the session running; `pipeline_complete` ends a stopped connection. The gateway's untyped `{code: 1008|402, message}` (bad token, no balance) stops the session's translation for good (banner); any other drop reconnects after 1, 2, 4 … 30 s, keeping the half-said sentence. Paused: 100 ms of silence every 15 s.
- **LT-3** Switching the language mid-session (header chip "Auto → <target>", also stored as the next default) opens a new connection at once; audio goes only there. The old one gets `stop` and keeps delivering translations of what it already heard for up to 12 s.
- **LT-4** Transcript (original `TranscriptBlock`/`WorkingView`): per sentence the original is a small gray line (14/16 of the size) over the translation; with no translation the original takes the large line; a sentence awaiting translation, and the one being spoken, end with a blinking "••". Display options (not persisted): Show Original / Show Translation. Font size "Aa": Extra small 12 · Small 14 · Standard 17 · Large 21 · Extra large 26 px (`recordingPreferences.transcriptFontSize`). Follows the newest line unless scrolled up ("Back to live"). Empty: "Start speaking — the translation will appear here…", then "Recognizing…" once the microphone hears speech (≥ −40 dBFS). Above the toolbar: a five-bar level meter with "Listening…" / "Translating…". Toolbar: timer, Pause/Resume (stops the microphone and the clock), End, Aa, display options, "Collapse into subtitles".
- **LT-5** Ending (`LiveTranslateSession.end`): End with nothing heard asks "No speech was captured. Nothing will be saved…" and discards; otherwise the End dialog ("Your transcript will be saved to History.", **Generate AI notes** on by default, notes language defaulting to the target language) saves the session. Back asks the same "End this session?" and saves without notes. Saving waits (≤ 12 s) for the last translations; an unfinished sentence is kept. Sessions are JSON files in `~/.speakly/live-translate/history` and open in a detail view (timestamps, bilingual rows, Copy, Delete).
- **LT-6** AI notes: Audar has no notes-from-text endpoint (the original's `create-from-text`), so a session also records a 16 kHz WAV (`~/.speakly/live-translate/audio`, deleted when not needed and swept at launch). With Generate AI notes it is moved to `~/.speakly/meetings` as a Meeting Notes draft and uploaded like a recording (MN-4); the history entry then links to the meeting ("Open notes"). A failed upload stays in the Meeting Notes list with Retry.
- **LT-7** Idle end (`LtIdleWatcher`, original `LiveTranslateIdleDetector` + v3 end countdown): armed by the first transcript activity; 30 s without a new partial or sentence shows "Live Translation will stop automatically · No speech for a while — your transcript will be saved." with a 60 s countdown (frozen while hovered) — on macOS on the floating end card shared with Meeting Notes (`LtEndPresenter`), elsewhere in the window. Speech dismisses it; **Keep translating** asks again after 60 s if still idle; pausing hides it; a broken connection is not idleness; the snooze menu and `preferences.meetingAutoEndSnoozeUntilSec` are shared with MN-6. At zero, or on **Stop now**, the session ends and saves (no notes) and the window comes forward.
- **LT-8** Subtitles (`speakly/live_translate/subtitle`, `macos/Runner/SubtitleChannel.swift`, `LtSubtitlePresenter`): a 760×200 dark translucent strip, bottom centre of the screen 120 pt up, on every Space, non-activating, movable and resizable (360–1400 × 100–600). It shows the last 6 sentences (original gray, translation white, scaled with the font size, honouring the display options), the line being spoken, the empty hint, a status dot and the timer, and Pause/Resume, End, Open app, close. Entering subtitle mode (Subtitle card, or the toolbar button) hides the main window; End brings the window back and opens the End dialog; Open app / close return to the in-window transcript.

Not ported: system-audio and mic+system sources, the video mode, the opacity control of the subtitles, creating notes from the transcript text, and summary handoff into a Live Translation note.

## 9. Verification strategy

1. **Differential oracle.** `tool/oracle/oracle.js` loads only the dependency-free original modules (the list is in the script) from the extracted bundle path given as an argument. It runs under Node's permission model, with read access limited to that bundle, no child processes and no network. It runs a fixed set of hand-written edge cases plus seeded random vectors, then writes `test/fixtures/oracle.json` with `{inputs, outputs}`. The Dart tests replay the same inputs and require identical outputs. Gzip output is compared after decompression, because zlib byte streams can legitimately differ.
2. **Behavioural tests** cover the stateful parts the oracle cannot run in Node, because they depend on Electron: the flow client and STT session against an in-process fake server, the dictation controller with a fake clock, and the settings store.
3. **Widget tests** cover the UI.
