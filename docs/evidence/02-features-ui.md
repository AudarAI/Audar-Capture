# 02 — Feature Inventory, UI Surfaces, Hotkeys, Settings

Target: Genspark Speakly v1.5.4809 (Electron). All paths are relative to `/tmp/rea/asar/dist/src/` unless they are prefixed `renderer/` (`/tmp/rea/asar/dist/renderer/`) or `native/` (`/tmp/rea/dmg/Genspark Speakly.app/Contents/Resources/native/`).
Legend: **[O]** = observed directly in code; **[I]** = inferred (from naming, comments, or i18n strings, without a full trace).
This was a static, read-only analysis. Nothing from the bundle was executed.

---

## 1. Feature inventory

| # | Feature | Trigger | UI surface | Backend | Settings keys |
|---|---|---|---|---|---|
| 1 | **Dictation (hold-to-talk)** | Hold the dictation binding (mac default Fn=63, win default RAlt=165). Hold detection fires after `PRESS_HOLD_THRESHOLD = 10` ms (`services/VoiceModeService.js:187`). Release, then 200 ms stop delay (`:192`). Audio shorter than 700 ms is cancelled (`:193`). [O] | FloatBar / RecordingTip (`main/RecordingTipWindow.js`, 700×100, `:79-80`), MicTip, ModeTip, ResultPopup when the target is not editable (`main/ResultPopupWindow.js:3-10`) | Cloud STT over the "flow" multiplex WS (`services/flow/*`). Local sherpa-onnx is optional (§1.14). | `shortcuts.dictationBindings`/`dictationShortcut`, `voiceModes.dictationEnabled` (default true, `services/UserConfigService.js:1025`), `voiceModes.voiceInputMode` `polish`/`faithful` (default `polish`, `:1073-1080`, `:1317`) |
| 2 | **AI polish vs faithful** | Setting only. In polish mode the polished text is inserted, falling back to the original (`services/VoiceModeService.js:4899-4904`). [O] | Settings › Dictation mode (i18n `settings.dictation.inputMode`) | Server returns `polishedText` [O] | `voiceModes.voiceInputMode` |
| 3 | **Hands-free (toggle)** | `handsFree` binding: press once to start, press again to stop and paste (`services/VoiceModeService.js:800-830` comments). A combo overrides the single trigger. [O] No default binding is seeded. [O: `services/HotkeyConfig.js:1101-1102`] | FloatBar | Same STT path | `shortcuts.handsFreeBindings`/`handsFree` |
| 4 | **Hands-free "no-wake"** | `handsFreeNoWake` binding, which also accepts mouse buttons via legacy `handsFreeMouseButtons` (`services/HotkeyFeatures.js:27-36`). The FloatBar has confirm (✓), cancel (✗) and undo buttons (`services/VoiceModeService.js:3130-3215`). [O] | FloatBar | STT | `voiceModes.noWakeModeEnabled`. When this key is absent, it is derived from whether a shortcut exists (`services/HotkeyConfig.js:673-683`). |
| 5 | **Ask Genspark / Agent mode** | Double-press the dictation trigger within `SECOND_PRESS_THRESHOLD = 300` ms (`services/VoiceModeService.js:191`, `:716-745`). This is ignored when `agentModeEnabled` is false (`:722-735`). [O] | `AskGensparkWindow`, 758×68 text box (`main/AskGensparkWindow.js:30-31`) | `GensparkService.askGenspark` opens `httpDomain/agents?type=super_agent&prompt=…` in the browser. When the URL is too long it falls back to a shared-prompt API (`services/GensparkService.js:39-70`, `main/index.js:622-633`). [O] | `voiceModes.agentModeEnabled` (default true, `services/UserConfigService.js:1038`) |
| 6 | **Custom Instructions ("AI skills")** | One hotkey per instruction. Presets are `option_1..9` = mac Opt+1..9 / win RCtrl+1..9 (`services/CustomInstructionConfigService.js:165-203`). The hotkey id is `custom_instruction_<id>` (`:438-458`). [O] | ModeTip above the capsule (`main/ModeTipWindow.js:3-10`), main-window "Custom Instructions" page | The instruction text is attached to the STT start context as `customInstruction` (`services/VoiceModeService.js:1534-1560`). [O] | File `userData/custom-instructions.json` `{version:1, instructions:[…]}` (`services/CustomInstructionConfigService.js:205`, `:348`). Five featured skills ship, all disabled by default (`:54-150`). |
| 7 | **Screen Query / "Screen-aware dictation" / Buddy** | `screenQuery` binding. On mac, the first run seeds `[59,58]` (LCtrl+LOpt) (`services/HotkeyConfig.js:656-666`). Fn is rejected (`:898-904`). Gated by an allowlist (`services/VoiceModeService.js:4211-4220`). [O] | FloatBar for listening; `BuddyWindow` result card 384w, max height 420 (`main/BuddyWindow.js:42-56`) with copy, insert and regenerate actions | SSE to `${webDomain}/api/voice/screen-assistant` or `/api/agent/ask_proxy` (`services/AgentSSEClient.js:172-176`). Multi-turn; context resets at 120k tokens (`services/VoiceModeService.js:99`). | `voiceModes.screenQueryEnabled` (default false, `services/UserConfigService.js:1060`), `debug.screenAssistantRoute` (device) |
| 8 | **User Memory** (screen assistant) | Automatic. Turns are buffered and flushed after 10 min idle (`services/VoiceModeService.js:100`, `:167-173`). [O] | Settings › memory row/editor (i18n `settings.memory`) | Stateless extraction call with a 60 s timeout (`services/UserMemoryService.js:25`, `:109-112`) | user-config `userMemory.memoryText:<userKey>`, `memoryMeta:<userKey>` (`services/UserMemoryService.js:24`, `:42-101`) |
| 9 | **IM style learning** | Onboarding overlay or Settings. OAuth sources are Teams, Slack and Google Chat (`services/imStyleSources.js:7-29`), plus pasted corpus and presets (`services/imStylePresets.js:13-19`). [O] | `ImStyleOnboardingWindow` (`main/ImStyleOnboardingWindow.js`) | Server analyze with a 180 s timeout (`services/ImStyleProfileService.js:31`). The style block is appended to buddy prompts (`services/imStyleBuddyPrompt.js:5-30`). | `imStyle.profileText:<user>:<source>`, `profileMeta:…`, `activeSource:<user>`, `activeMode:<user>` (`auto`/`pinned`) (`services/ImStyleProfileService.js:284-465`) |
| 10 | **Selection translate (hint dot + popup)** | A text selection shows a hint dot. Hovering 350 ms opens the popup (`config/constants.js:296-298`). Requires `translation.enablePopup` (default false, `main/TranslationManager.js:756-758`). [O] | `window/TranslationHintWindow.js` (`renderer/select/hint-dot.html`), `window/TranslationPopupWindow.js` (420–600 w, 160–440 h, `config/constants.js:304-312`) | POST `envProvider.getSelectionTranslateURL()`. Timeout = 30000 + len/40·1000 ms (`main/TranslationManager.js:823-850`). | `translation.enablePopup`, `translation.popupAutoHideSec` (default 5, 0 = never, clamp 1–10), `translation.secondaryTargetLang` (default `en`), `translation.recentLanguages` (max 5, MRU) (`main/TranslationManager.js:718-789`), device `preferences.hintDotSize` (16–32, default 20) (`main/ConfigIpc.js:678-691`) |
| 11 | **Hotkey translate (popup / replace)** | Bindings `selectionTranslatePopup` and `selectionTranslateReplace`. Both are empty (disabled) by default (`services/HotkeyConfig.js:579-581`). Native ids are `translation:popupTranslate` and `translation:replaceTranslate` (`main/TranslationManager.js:38-39`). Only one runs at a time (busy guard, `:142-162`). [O] | Popup; replace mode shows `TranslateStatusHud` (`main/TranslateStatusHud.js:3-9`) | Same API with `mode` | as above |
| 12 | **TTS** (translation popup "play") | IPC `queue-tts` (`main/TranslationManager.js:431`) | inside the popup | Cloud TTS via `envProvider.getTTSURL`. Cache key is `sha256(text|lang|ver)[:20].mp3` in `userData/tts-cache`, TTL 30 d, memory LRU of 10 (`services/TTSService.js:2-13`, `config/constants.js:323-337`) | — |
| 13 | **Meeting notes / recording** | Main-window "Meeting Notes" page or tray item (logged-in only, `main/TrayManager.js:355-363`). `MeetingDetectWindow` pops up when a meeting app holds the mic for 5 s sustained (`services/MeetingAppMonitorService.js:79`). [O] | Main window; `MeetingRecordingWidget` pill shown while the app is away (`main/MeetingRecordingWidget.js:3-9`); `MeetingEndReminderWindow` | Transcription, chat (SSE) and export (`services/MeetingNoteExporter.js:10-17`: md/txt/word via `export_text`, pdf, docx) | user-config `preferences.meetingRecordingMode` (default `realtime`), `recordingPreferences.{audioSource=mic, targetLanguage, rememberSettings, subtitleDisplay=both, notesLanguage, transcriptFontSize=standard}` (`main/meetingIpcHandlers.js:116-160`), `preferences.meetingAutoEndEnabled` (true), `meetingFloatingWindowEnabled` (true), `meetingAutoEndSnoozeUntilSec` (0) (`services/UserConfigService.js:668-705`) |
| 14 | **Meeting auto-end** | Tier 1: reminder after the app releases the mic for 5 s, grace 15 s (`config/constants.js:21-39`). No content for 60 s also counts (`:79-81`). Tier 2: hard stop after 5 min plus a 30 s countdown (`:66-71`). [O] | `MeetingEndReminderWindow` | — | see above |
| 15 | **Live translate / floating subtitles** | Subtitle mode during recording [I]. Idle reminder after 30 s (`config/constants.js:49-56`). | `FloatingSubtitleWindow`, 760×200, draggable and resizable, opacity/blur/font size (`main/FloatingSubtitleWindow.js:25-27`, `:163-174`) | Transcription session (translation) | `recordingPreferences.subtitleDisplay`, `targetLanguage` |
| 16 | **Clipboard manager** | `clipboardPanel` default Shift+Cmd+V / Shift+Ctrl+V; screenshot Shift+Cmd/Ctrl+A; scroll capture …+S; screen recording …+R (`services/HotkeyConfig.js:952-1083`). Active only when the dogfood flag is on and the setting is enabled (`services/ClipboardManager/ClipboardManagerGating.js:10-12`). [O] | `ClipboardPanelWindow`: bottom-docked, full width minus 2×8, height 260 (`main/ClipboardPanelWindow.js:3-9`, `:30-32`); ClipboardPreview 720×480; ScreenshotOverlay; capture chrome/keystroke overlay | Local store; temp share link uploader (`services/ClipboardManager/ClipShareUploader.js`) [I] | `clipboardManager.{enabled=false, maxClips=500, ignoredApps="1Password,Keychain Access,KeePassXC,Bitwarden,Dashlane,LastPass,Enpass", showOnCopy=false, keystrokeOverlay=false, screenshotEnabled=true, saveDir="", scrollshotTipShown=false}` (`services/UserConfigService.js:1124-1172`) |
| 17 | **Screenshot context for dictation** | Automatic. `ContextService` captures app info, cursor/AX state and an optional screenshot (`services/ContextService.js:2-4`, `:175-177`). [O] | — | Sent with the STT context | — |
| 18 | **Local ASR** (sherpa-onnx) | Setting | Settings › localAsr | Downloads models from CDN: sensevoice int8/fp32, whisper base/small/large-turbo/large (`services/BuiltinComponents.js:25-96`) | device `localStt.enabled` (false), `localStt.variant` (`sensevoice-int8`) (`services/LocalSTT/LocalSttManager.js:66-104`) |
| 19 | **History & Dictionary** | Main-window pages; tray item "Add Words to Dictionary" | Main window | Local DB (`services/HistoryService/schema.js`, `services/DictionaryService/schema.js`) [I] | — |
| 20 | **Audio import** | Main window | — | `services/AudioImportService.js`, `main/audioImportHandlers.js` [I] | — |
| 21 | **FloatBar tips** | Remote-configured tips, refreshed every 30 min (2 min for dogfood) (`services/FloatBarTipsService.js:26-27`). Actions limited to `update` and `settings`; external URLs limited to `.genspark.ai` and `.genspark.com` (`:30-33`). | Over the FloatBar | `envProvider.getFloatBarTipsURL` | device `floatbar_tips*.<tipId>.{shown_today,shown_date,shown_total,clicked_total,last_shown_ts}` (`:21`, `:423-437`) |
| 22 | **Config cloud sync** | Automatic; tray submenu "Sync Now" | Tray | `services/sync/SyncService.js` | Only three keys sync: `spoken_languages`, `language_variant_mode`, `output_language_map` (`services/sync/ConfigSyncBridge.js:11-34`). State lives in `configSync.state`. |
| 23 | **Mic management** | Auto-detect or a chosen mic; new-mic prompt; mic status toasts | `NewMicrophonePromptWindow`, `window/MicStatusTipWindow.js`, `window/MicTipWindow.js`, tray "Select Microphone" submenu | — | `preferences.selectedMicrophone`, `selectedMicrophoneLabel`, `showMicDeviceTip` (true), `promptNewMicrophone` (false) (`services/UserConfigService.js:820-873`) |
| 24 | **Permission helper** | Drag-the-app-icon helper anchored over System Settings | `main/PermissionDragHelperWindow.js:134-178` | — | — |

Other windows: `TipWindow` (bottom tip, auto-closes after 20 s, `main/TipWindow.js:3-9`), `InfoTipWindow`, `TrayHintWindow` (shown once after the first close-to-tray), and `CaptureEngineWindow` (offscreen renderer for scroll capture/recording, `main/CaptureEngineWindow.js:44-51`). Hidden helper windows are destroyed after 5 min idle (`config/constants.js:89-93`, `main/IdleWindowReaper.js:9-15`). Renderer entry points are listed in `renderer/` (31 dirs/html: ask-genspark, buddy, capture-*, clipboard-*, floating-subtitle, im-style-onboarding, info-tip, keystroke-overlay, meeting-*, mic-*, mode-tip, new-microphone-prompt, permission-drag-helper, recording-tip, result-popup, screenshot-overlay, select, tip-window, translate-hud, tray-hint, index.html, login.html, diagnostics.html).

**Native capability evidence** (from `strings`) [O]:
- `native/panel_window.node` exports `MakePanel`, `MakeKeyWindow`, `SlideIn`, `CancelSlide`. Comment: it swizzles in a non-activating NSPanel (`main/ClipboardPanelWindow.js:7-9`).
- `native/libNativeHelper.dylib` contains:
  - a CGEventTap key callback (`keyEventCallback…CGEventTapProxy`);
  - AX APIs (`AXUIElementCopyAttributeValue`, `kAXSelectedTextAttribute`, `_onAXSelectionChanged`);
  - `AudioHardwareCreateProcessTap` (system audio, `GensparkRecordSystemTap`);
  - ScreenCaptureKit, `TCCAccessPreflight`, NSPasteboard;
  - request names `startKeyMonitoring`, `updateHotkeys`, `insertText`, `getCursorState`, `startTextSelectionMonitoring`.
- Fn suppression is a native request `setFnKeySuppression {suppress}` (`services/NativeService.js:1188-1197`).

---

## 2. Hotkey model

### 2.1 Data structures [O]
- **HotkeyBinding** `{ keyCodes: number[], mouseButtons: number[] }` (`services/types/HotkeyBinding.js:58-60`).
- **Feature registry** `HOTKEY_FEATURES` (`services/HotkeyFeatures.js:8-100`). Every feature has `maxBindings = DEFAULT_MAX_BINDINGS = 3` and `supportsMouse = true`. List order (this order matters for conflict reporting):

| id | bindingsKey | legacyKey | legacyMouseKey | nativeIdPrefix | i18nKey |
|---|---|---|---|---|---|
| dictation | dictationBindings | dictationShortcut | – | voicemode:dictation | settings.shortcuts.voiceTrigger.title |
| handsFree | handsFreeBindings | handsFree | – | voicemode:hands-free | settings.shortcuts.voiceTrigger.agentMode |
| handsFreeNoWake | handsFreeNoWakeBindings | handsFreeNoWake | handsFreeMouseButtons | voicemode:hands-free-no-wake | settings.shortcuts.voiceTrigger.handsFreeNoWakeMode |
| screenQuery | screenQueryBindings | screenQueryShortcut | – | voicemode:screen-query | settings.shortcuts.screenQuery.title |
| clipboardPanel | clipboardPanelBindings | clipboardPanelShortcut | – | clipboardManager:togglePanel | settings.clipboard.title |
| clipboardScreenshot | screenshotBindings | screenshotShortcut | – | clipboardManager:screenshot | settings.clipboard.screenshotHotkey.title |
| clipboardScrollCapture | scrollCaptureBindings | scrollCaptureShortcut | – | clipboardManager:scrollCapture | settings.clipboard.scrollCaptureHotkey.title |
| clipboardScreenRecording | screenRecordingBindings | screenRecordingShortcut | – | clipboardManager:screenRecording | settings.clipboard.recordingHotkey.title |
| selectionTranslatePopup | selectionTranslatePopupBindings | selectionTranslatePopupShortcut | – | translation:popupTranslate | settings.translation.popupHotkey |
| selectionTranslateReplace | selectionTranslateReplaceBindings | selectionTranslateReplaceShortcut | – | translation:replaceTranslate | settings.translation.replaceHotkey |

- `HOTKEY_FEATURE_LIST = Object.values(HOTKEY_FEATURES)` (`:101`)
- `CUSTOM_INSTRUCTION_PREFIX = 'custom_instruction_'` (`:102`)
- `getHotkeyFeature(id) → feature|null` (`:103`)
- `featureByNativePrefix(prefix)` does a find on `nativeIdPrefix` (`:106`)
- `customInstructionPrefix(id) = prefix+id` (`:109`)

The handsFree i18n label is "Agent Mode", but the handler is a toggle (hands-free). Agent mode itself is the double-press (`locales/en/common.json` voiceTrigger.agentModeDesc). [O]

### 2.2 Pure functions in `services/types/HotkeyBinding.js` (exact) [O]
Constants (`:21-32`):
- `MOUSE_BUTTON_CODE_BASE = 0x10000`
- LEFT=0, RIGHT=1, MIDDLE=2, BACK=3, FORWARD=4, `MOUSE_BUTTON_MAX = 31`
- `SUPPORTED_MOUSE_BUTTONS = [2,3,4]`

Functions:
- `mouseButtonToCode(b) = 0x10000 + b`; `codeToMouseButton(c) = c - 0x10000`; `isMouseButtonCode(c) = c >= 0x10000` (`:33-41`).
- `mouseButtonLabelKey(b)`: 0–4 map to `{key:'settings.shortcuts.mouseTrigger.{left|right|middle|back|forward}'}`. Any other value gives `{key:'settings.shortcuts.bindings.mouseButtonN', params:{index:String(b+1)}}` (`:42-57`).
- `createBinding(keyCodes=[], mouseButtons=[])` shallow-copies both arrays (`:58`).
- `isBindingEmpty(b)`: both arrays are empty (`:61`).
- `bindingCodes(b)` = `[...keyCodes, ...mouseButtons.map(toCode)]`, then deduped (Set, first-occurrence order) and sorted numerically ascending (`:64-70`).
- `codeSetsEqual(a,b)` (`:71-81`):
  1. If the raw lengths differ, return **false**. This check runs *before* dedup, so `[1,1]` vs `[1]` is false.
  2. Dedup and sort each side.
  3. Compare the deduped lengths, then compare elementwise.
- `bindingsEqual(a,b) = codeSetsEqual(bindingCodes(a), bindingCodes(b))` (`:82`).
- `sanitizeCodes(v)` (private): a non-array becomes `[]`. Keep entries where `typeof==='number' && Number.isInteger`, then dedup preserving order. Not sorted (`:85-91`).
- `normalizeBindings(raw)` (`:92-115`):
  - A non-array returns `[]`.
  - Skip entries that are null or not objects.
  - Build `{keyCodes:sanitize(e.keyCodes), mouseButtons:sanitize(e.mouseButtons)}`.
  - Skip empty bindings, and skip any binding that is `bindingsEqual` to an earlier kept one.
  - Order is preserved and there is no length cap here.
- `parseBindings(json)`: a falsy input returns `[]`; otherwise `normalizeBindings(JSON.parse)`. A parse error returns `[]` (`:116-126`).
- `serializeBindings(b) = JSON.stringify(normalizeBindings(b))` (`:127`). JSON has no spaces, and key order is `keyCodes`, `mouseButtons`.
- `primaryKeyCodes(bs)`: a copy of the `keyCodes` of the first binding with `keyCodes.length>0`, else `[]` (`:130-133`).
- `allMouseButtons(bs)`: across bindings whose `keyCodes` is empty, the union of `mouseButtons` in first-seen order (`:134-147`). Mouse buttons in combo bindings are excluded.
- `bindingHotkeyId(prefix, i) = prefix + '#' + i` (`:148`).
- `hotkeyIdPrefix(id)` cuts at `lastIndexOf('#')`; with no `#` it returns the id unchanged (`:151-154`).
- `hotkeyIdIndex(id)` (`:155-162`): with no `#` it returns 0. Otherwise it parses `Number(suffix)` and returns it if it is an integer ≥0, else 0. JS `Number('')` is 0, so `'x#'` gives 0, and `' 2'` gives 2 because of whitespace trimming. A Dart port must mimic `Number()`.

### 2.3 Default bindings [O]
- **Dictation** (`services/HotkeyConfig.js:289-292`, `:592`):
  - darwin uses `'fn'` → `[63]`; win32 uses `'right_alt'` → `[165]`; any other platform uses `'left_ctrl'` → `[162]`.
  - Comments at `:7`, `services/VoiceModeService.js:10` and `services/DeviceConfigService.js:604-608` (`hotkeys.triggerKey` = `left_ctrl` on win) still say the Windows default is LCtrl. The live code uses RAlt. *Discrepancy.*
- **screenQuery**: mac first-run seed is `[59,58]` (LCtrl+LOpt). This seed applies when the raw stored value is `''` OR the current shortcut contains 63, and only on darwin (`:656-666`). Windows has no default.
- **clipboardPanel**: mac `[56,55,9]` (LShift, LCmd, V); win `[160,162,86]` (`:952-957`).
- **clipboardScreenshot**: mac `[56,55,0]`; win `[160,162,65]` (`:1022-1027`).
- **clipboardScrollCapture**: mac `[56,55,1]`; win `[160,162,83]` (`:1050-1055`).
- **clipboardScreenRecording**: mac `[56,55,15]`; win `[160,162,82]` (`:1078-1083`).
- These four clipboard defaults apply only when the stored scalar is empty (`seedKeyCodes`, `:1107-1122`).
- **handsFree, handsFreeNoWake, selectionTranslate\***: empty by default.
- **Custom-instruction presets** (`services/CustomInstructionConfigService.js:165-203`):
  - mac `[58, d]` with d ∈ {1:18, 2:19, 3:20, 4:21, 5:23, 6:22, 7:26, 8:28, 9:25}, displayed as `Opt + N`;
  - win `[163, 48+N]`, displayed as `RCtrl + N`.

### 2.4 Trigger key catalogue (`AVAILABLE_TRIGGER_KEYS`, `services/HotkeyConfig.js:80-285`) [O]
`TriggerKeyType` = `fn` | `modifier` | `regular` (`:61-66`).

Entries, written as id → displayName/keyCode/press-release events/usesToggleState/platform/modifierFlagName:
- `fn` → Fn/63/flagschanged/true/darwin/'fn'
- Windows: `left_ctrl` LCtrl/162, `right_ctrl` RCtrl/163, `left_alt` LAlt/164, `right_alt` RAlt/165, `left_shift` LShift/160, `right_shift` RShift/161, `left_win` LWin/91, `right_win` RWin/92. All use keydown/keyup, are not toggle, and are win32.
- mac: `mac_left_control` 59, `mac_right_control` 62, `mac_left_option` 58, `mac_right_option` 61, `mac_left_command` 55, `mac_right_command` 54, `mac_left_shift` 56, `mac_right_shift` 60. All use flagschanged and are toggle; flag names are control/option/command/shift.
- Legacy aliases: `mac_control` (displayName `Ctrl`, 59) and `mac_option` (`Opt`, 58).

`getAvailableKeys()` filters by `platform === 'all' || === current` and maps to `{id, config:{displayName, keyCodes:[keyCode], platform}}` (`:764-776`). `SPACE_KEY_CODE = 49` is deprecated (`:561`).

### 2.5 Key codes and display formatting (`services/Keyboard.js`) [O]
- `MAC_KEY_CODES` (Carbon) are at `:20-53`; `WIN_KEY_CODES` (VK) at `:58-91`. `WIN FN = -1`. Mac `DELETE` and `BACKSPACE` are both 51.
- Display tables:
  - `MAC_KEY_DISPLAY_NAMES` (`:93-140`):
    - Modifiers: `LCmd`/`RCmd`/`LShift`/`RShift`/`LOpt`/`ROpt`/`LCtrl`/`RCtrl`.
    - Arrows are `← → ↓ ↑` (123–126).
    - Keypad names come from mac codes 65–92: `Num.`, `Num*`, … `Num9`. Note 91=`Num8` and 92=`Num9` on mac.
    - Extras: `Kana` 104, `Eisu` 102, `Yen` 93.
  - `WIN_KEY_DISPLAY_NAMES` (`:142-212`): includes generic 16/17/18 = `Shift`/`Ctrl`/`Alt`, 91/92 = `LWin`/`RWin`, F1–F24, media keys, and `IME` 229.
- `UNKNOWN_KEY_FALLBACK_PREFIX = 'Key '` (`:214`).
- `keyDisplayNameFor(code, isMac)` returns `names[code] ?? 'Key '+code` (`:215-218`).
- `getShortcutDisplayName(codes)` maps each code and joins with `' + '`, in the given order with no sorting (`:281-283`). `HotkeyConfig.generateDisplayName` is identical (`:732-735`).
- FloatBar tooltip (`main/index.js:232-256`):
  - Takes the dictation primary binding.
  - Label = `getShortcutDisplayName(keyCodes)` followed by the localized mouse labels, joined `' + '`, dropping empty strings. If nothing remains, it uses `'Fn'`.
  - The result is HTML-escaped (`&`, `<`, `>`) and wrapped in `<span class="tooltip-key">`. The surrounding text is i18n `settings.audio.floatBarTip` ("Click or hold {{key}} to dictate").

### 2.6 Persistence and serialization [O]
User-config section `shortcuts`.
- `setHotkeyBindings(featureId, bs)` (`services/UserConfigService.js:969-980`) writes three things:
  - `bindingsKey` = `JSON.stringify(normalizeBindings(bs))`;
  - **also** `legacyKey` = `JSON.stringify(primaryKeyCodes(...))`;
  - and, if the feature has one, `legacyMouseKey` = `JSON.stringify(allMouseButtons(...))`.
- `hasHotkeyBindings(id)`: the stored `bindingsKey` string is not `''` (`:951-957`).
- `getHotkeyBindings(id)` uses `parseBindings` on `bindingsKey` when it is non-empty. Otherwise it falls back to `_bindingsFromLegacy` (`:958-968`, `:994-1006`):
  - one keyboard binding from the legacy codes;
  - one mouse-only binding per legacy mouse button;
  - then normalize.
  - `_readLegacyCodes` does `JSON.parse`, then `map(Number).filter(Number.isInteger)`. On error it returns `[]` (`:981-993`).
- Legacy scalar getters (`getDictationShortcut` etc.) call plain `JSON.parse(value)` when the value is non-empty, else `[]`. These getters can throw on corrupt data (`:905-1121`).
- Legacy single-key migration (`services/HotkeyConfig.js:619-637`):
  1. Runs when `shortcuts.dictationShortcut` is empty and `shortcuts.dictationTrigger` holds a key id.
  2. Look up the id in `AVAILABLE_TRIGGER_KEYS`, write `[keyCode]`, then clear the legacy key.
- Unused legacy key: `shortcuts.translation` (`services/UserConfigService.js:1010-1019`). [O, no consumer found]

### 2.7 HotkeyConfigService binding logic (`services/HotkeyConfig.js`) [O]
- `getFeatureBindings(id)` (`:1148-1159`):
  - Unknown id returns `[]`.
  - Otherwise it reads the cache (`bindingCache`, a Map) or calls `loadFeatureBindings`.
  - Returns copies.
- `loadFeatureBindings(f)` (`:1134-1147`):
  - If the user has stored bindings, return them normalized.
  - Otherwise seed: `[createBinding(seedKeyCodes(id))]` if that is non-empty, then for handsFreeNoWake only, one mouse-only binding per `handsFreeMouseButtons` entry.
  - Normalize the result.
- `setFeatureBindings(id, bs)` (`:1160-1187`):
  1. Normalize, then `.slice(0, maxBindings=3)`.
  2. For each binding, reject the whole set if `_reservesDictationTrigger(id, keyCodes)` (screenQuery with 63) or `_blacklistEntryForBinding` returns non-null.
  3. Cache, persist and `syncScalarCache`.
  4. Call `updateFnKeySuppression`, emit `hotkey:changed`, return true.
- `syncScalarCache` (`:1188-1228`):
  - Scalar = keyCodes of the first binding that has keys.
  - For handsFreeNoWake, the mouse scalar = flatMap of the `mouseButtons` of keyless bindings.
- Legacy scalar setters (`setDictationShortcut`, `setScreenQueryShortcut`, `setClipboardPanelShortcut`, …) do three steps:
  1. Run the blacklist check, sync, on raw keys (`:705-1083`).
  2. Call `applyKeyboardBinding(id, keys)` (`:1249-1257`). It removes the **first keyboard-only** binding and, if `keys` is non-empty, unshifts `{keys, []}` to the front, then `persistBindings` (normalize, then slice 3).
  3. Persist the legacy scalar.

  Extra behaviour per setter:
  - The dictation and no-wake setters auto-enable their mode when keys are non-empty (`:719-721`, `:841-843`).
  - The screen-query setter also enables its mode (`:917-923`). It rejects 63 *before* the blacklist check (`:901-904`).
  - `setHandsFreeShortcut` has **no** blacklist check and returns void (`:798-809`).
- `applyMouseBindings(id, buttons)` drops mouse-only bindings and appends `{[], [b]}` for each button (`:1258-1264`). `setHandsFreeMouseButtons` applies to feature **handsFreeNoWake** (`:813-821`).
- `resetToDefault()` sets the scalar and user-config only. It does **not** call `applyKeyboardBinding` or invalidate `bindingCache` (`:746-759`), so the feature-binding cache can stay stale. *Quirk.*

### 2.8 Validation and conflict rules [O]
- **Blacklist match** `checkHotkeyBlacklist(codes)` (`:1284-1297`): sort both sides numerically (no dedup) and require equal length and elementwise equality. In other words, an exact set match. Subsets and supersets are allowed.
- **Blacklists**: macOS (`:296-419`), using `MAC_KEY_CODES`.

  | reason | key codes |
  |---|---|
  | System modifier key | LShift `[56]` |
  | Spotlight | `[55,49]` |
  | Screenshot (Selection) | `[55,56,21]` |
  | Screenshot (Full Screen) | `[55,56,20]` |
  | Screenshot & Recording Options | `[55,56,23]` |
  | App Switcher | `[55,48]` |
  | Quit | `[55,12]` |
  | Minimize | `[55,46]` |
  | Close | `[55,13]` |
  | Force Quit | `[55,58,53]` |
  | Copy / Paste / Cut / Undo | `[55,8]` / `[55,9]` / `[55,7]` / `[55,6]` |
  | Redo | `[55,56,6]` |
  | Select All | `[55,0]` |
  | Save / Open / New / Print / Find | `[55,1]` / `[55,31]` / `[55,45]` / `[55,35]` / `[55,3]` |
  | Mission Control | `[59,126]` |
  | Application Windows | `[59,125]` |

  Only the *left* Cmd/Shift codes appear, so RCmd+C is allowed.

  Windows (`:423-556`):

  | reason | key codes |
  |---|---|
  | System modifier key (single) | `[162]`, `[160]`, `[164]` |
  | Show Desktop / File Explorer / Lock Screen / Run / Quick Link / Task View | Win+D/E/L/R/X/Tab = `[91,68]` `[91,69]` `[91,76]` `[91,82]` `[91,88]` `[91,9]` |
  | Window Switcher / Close Window | Alt+Tab `[164,9]`, Alt+F4 `[164,115]` |
  | Start Menu | `[162,27]` |
  | Task Manager | `[162,160,27]` |
  | Copy / Paste / Cut / Undo / Redo / Select All / Save / Open / New / Print / Find | Ctrl+C/V/X/Z/Y/A/S/O/N/P/F with VK 65–90 |

  Bare `[91]` (Start Menu) is commented out. Linux: empty list (`:1269-1278`).
- `_blacklistEntryForBinding(keys, mouse)` (`:1301-1308`): empty keys return null. Otherwise a single-key blacklist hit (bare modifier) is **forgiven** when mouse buttons are present, so LShift+MiddleClick is allowed.
- `validateHotkey(keyCodes, excludeId?, mouseButtons=[])` (async, `:1325-1424`). It returns `{valid, error?, conflictWith?}`. Checks run in this order:
  1. **Empty check.** `candidate = bindingCodes({keyCodes, mouseButtons})`. If it is empty → `{valid:false, error:'shortcuts.validation.emptyShortcut'}`.
  2. **Blacklist.** If `_blacklistEntryForBinding(keyCodes, mouseButtons)` hits → `error:'shortcuts.validation.systemConflict'` with no `conflictWith`.
  3. **Parse the exclude id.** `excludedFeature = excludeId ? hotkeyIdPrefix(excludeId) : ''`. `excludedIndex = excludeId contains '#' ? hotkeyIdIndex(excludeId) : -1`.
  4. **Fn reservation.** If `excludedFeature==='screenQuery'` and keyCodes include 63 → `internalConflict`, with `conflictWith = t('settings.shortcuts.voiceTrigger.title')`.
  5. **Feature conflicts.** For each feature in `HOTKEY_FEATURE_LIST` order, and each of its effective bindings (including seeded platform defaults) at index i:
     - Skip if `feature.id===excludedFeature && (excludedIndex===-1 || excludedIndex===i)`.
     - Otherwise, if `codeSetsEqual(candidate, bindingCodes(b))` → `internalConflict`, `conflictWith = t(feature.i18nKey)`. The first hit wins.
  6. **Custom-instruction conflicts.** Checks **all** instructions, including disabled ones:
     - Skip `id === excludeId` or `=== excludedFeature`, and skip `hotkeyType==='none'`.
     - `preset` instructions use `getPresetHotkeyInfo(code).keyCodes`. `custom` instructions use `mac ? (macKeyCodes||keyCodes) : (winKeyCodes||keyCodes)`.
     - Compare with `codeSetsEqual(candidate, codes)`. On a match, `conflictWith = i18nKey ? t('customInstruction.templates.<i18nKey>.name') : name`.
     - Exceptions in this step are swallowed.
  7. Otherwise return `{valid:true}`.

  i18n strings: systemConflict "This shortcut conflicts with system shortcuts or is reserved"; internalConflict "This shortcut conflicts with [{{mode}}]"; emptyShortcut "Please press at least one key" (`locales/en/common.json` settings.shortcuts.validation).
- `areKeyCodesEqual(a,b)` (`:1312-1318`): compares lengths, then sorts and compares elementwise. No dedup.

### 2.9 Runtime dispatch [O]
- `HotkeyService.registerBindings(prefix, bs)` (`services/HotkeyService.js:103-116`) registers native ids `prefix#i`.
- Calls are debounced 500 ms (`SYNC_DELAY_MS`, `:26`) before `updateHotkeys({hotkeys:[{id,keyCodes,mouseButtons}]})`. Entries with no keys and no mouse buttons are skipped (`:156-169`).
- Native events are mapped back to `commandId = hotkeyIdPrefix(hotkeyId)` and emitted as `hotkey:pressed` or `hotkey:released` (`:55-71`).
- `restartKeyMonitoring` re-installs the hook after sleep/UAC (`:237-266`).
- Key recording for the settings UI uses native `enableKeyRecordingMode`, which swallows all keys, and forwards to `hotkey:keyEventRecorded` (`main/index.js:2210-2257`).
- IPC surface is `hotkey:*` (35 channels, `main/index.js:2133-2580`), including `hotkey:getFeatureBindings`, `hotkey:setFeatureBindings` and `hotkey:validateHotkey`.

### 2.10 Fn handling [O]
- Fn = mac code 63, delivered through `flagschanged` with toggle-state tracking (`services/HotkeyConfig.js:82-91`).
- On mac only, Fn suppression (so the system emoji/dictation popup doesn't fire) is enabled when the dictation **or** handsFree shortcut contains 63, and disabled otherwise (`services/VoiceModeService.js:4226-4254`). It is re-evaluated after every shortcut change (`services/HotkeyConfig.js:1088-1096`). The no-wake and screen-query shortcuts are not considered.
- screenQuery may never contain Fn (`:898-904`, `:1298-1300`).

---

## 3. Settings / config schema

### 3.1 Stores [O]
| Store | File | Encryption key | Notes |
|---|---|---|---|
| UserConfigService | electron-store `name:'user-config'`, `projectName:'genspark-flow'` | `'user-config-encryption-key-v1'` | All values are stored as strings. Writes go to an in-memory cache and are flushed after 1000 ms (`services/UserConfigService.js:51-64`). |
| DeviceConfigService | `device-config` (encrypted, `'device-config-encryption-key-v1'`) plus `device-config-public` (plain) | | The `login` section is public. `device.cuid` is dual-written (`services/DeviceConfigService.js:75-98`). |
| Custom instructions | `userData/custom-instructions.json` | none | `services/CustomInstructionConfigService.js:205` |
| TTS cache | `userData/tts-cache/` | | `services/TTSService.js:60` |

Typed accessors (`services/UserConfigService.js:153-238`; DeviceConfig mirrors them at `:165-245`):
- `getBool`: `''` returns the default; otherwise `v==='true' || v==='1'`.
- `getInt`: `parseInt(v,10)`, with the default on `''` or NaN.
- `getFloat`: `parseFloat`.
- `setBool` writes `'true'`/`'false'`.
- `setSection` stringifies values (booleans become `'true'`/`'false'`).

### 3.2 user-config keys (section.key → type, default) [O]
Initial defaults (`services/UserConfigService.js:1267-1282`): `preferences.{theme:'system', language:'', autoStart_v2:'true', hardwareAcceleration:'true'}`, `window.{x:100,y:100,width:1200,height:800}`. First-run writes (`:105-130`): `autoHideDockIcon=true`, `closeToTray=true`, `muteAudioWhenDictating=true`, `useRemoteBanner=false`.

**preferences**
- `theme` str `system`
- `language` str `''` (empty = auto-detect, §4.3)
- `autoStart_v2` bool true
- `autoHideDockIcon` bool true
- `closeToTray` bool true
- `hasSeenTrayHint` bool false
- `updateChannel` `stable`|`beta` (anything else reads as stable, `:624-626`)
- `muteAudioWhenDictating` bool true
- `showDictationMiddleResult` bool true
- `meetingAutoEndEnabled` bool true
- `meetingFloatingWindowEnabled` bool true
- `meetingAutoEndSnoozeUntilSec` int 0
- `useRemoteBanner` bool false
- `floatBarEnabled` bool false
- `selectedMicrophone` str ''
- `selectedMicrophoneLabel` str ''
- `showMicDeviceTip` bool true
- `promptNewMicrophone` bool false
- `audioCodec`: default `AUDIO.DEFAULT_CODEC='opus'`. The getter returns `'opus'` only for an exact match, else `'pcm'` (`:879-882`).
- `meetingRecordingMode` str `realtime`

**dictation**
- `languageVariantMode` `system`|`manual`. When missing it is derived from legacy `autoDetectLanguages` (default true → `system`) (`:418-428`).
- `autoDetectLanguages` bool. It is written as `mode==='system'`.
- `outputLanguageMap` JSON object, default `{}`. In system mode the getter ignores the stored value (`:492-507`).
- `spokenLanguages` JSON array, default `[]`, sanitized.

**voiceModes**
- `dictationEnabled` true
- `agentModeEnabled` true
- `noWakeModeEnabled` false
- `screenQueryEnabled` false
- `voiceInputMode` `polish`. Reads return `'faithful'` only on an exact match, otherwise `polish`; the setter normalizes the other way (`:1073-1080`).

**shortcuts**
- The `*Bindings` keys plus their legacy scalars (§2.6)
- `handsFreeMouseButtons`
- `dictationTrigger` (legacy)
- `translation` (legacy)

**Other sections**
- `clipboardManager.*` (§1 #16)
- `translation.{enablePopup=false, popupAutoHideSec=5, secondaryTargetLang='en', recentLanguages='[]'}`
- `recordingPreferences.*` (§1 #13)
- `reminders.lastVoiceUsedDate` `YYYY-MM-DD` in local time (`:739-770`)
- `promos.{handsFreePromoShown, screenAssistantPromoShown, audioSourceGuideShownCount}`. The guide is shown while count < `AUDIO_SOURCE_GUIDE.MAX_SHOWS=0`, i.e. never (`:805-808`, `config/constants.js:358-360`).
- `audio.interactionSounds` bool true (`services/SoundEffectService.js:45`)
- `imStyle.*`, `userMemory.*` (§1)
- `configSync.state`
- `debug.mockQuotaError`

### 3.3 device-config keys [O]
- `device.{cuid (32 hex chars from randomBytes(16)), appId, appVersion, firstInstallTime, lastUpdateTime, installCount=1, distributionId}` (`services/DeviceConfigService.js:553-583`, `:633-635`)
- `login.endpoint` (public store)
- `debug.{showDebugTip=false, testTextEnabled, testText, mockBenefitEnabled, mockBenefitType='premium', screenAssistantRoute='default', clipboardMonitoringEnabled=false}`
- `dogfood.debugEnabled`
- `audio.interactionSounds=true`
- `hotkeys.triggerKey` (mac `fn`, else `left_ctrl`; legacy, `:597-610`)
- `window.{mainWindowWidth, mainWindowHeight}`. Both are ints. Reads return null if ≤0; writes are rounded (`:247-258`).
- `preferences.translateLanguage` (dictation translate target; `''` deletes)
- `preferences.hintDotSize` (clamped to 16–32, no rounding, `main/ConfigIpc.js:687-691`)
- `localStt.{enabled=false, variant='sensevoice-int8'}`
- `remoteConfig.mobileApp`, `cache.textOperationConfig`, `cache.floatBarTipsConfig`, `floatbar_tips*`
- `apprentice*` cleanup flags (`main/index.js:4035-4062`)

### 3.4 constants.js (`config/constants.js`) [O]
- `MEETING_AUTO_END {APP_RELEASE_SUSTAIN_MS:5000, REMINDER_GRACE_MS:15000}` `:21`
- `LT_IDLE_REMINDER.IDLE_MS 30000` `:49`
- `IDLE_HARD_STOP {ESCALATION_MS:300000, COUNTDOWN_MS:30000}` `:66`
- `MEETING_NO_CONTENT.IDLE_MS 60000` `:79`
- `WINDOW_IDLE_TTL {DEFAULT_MS:300000, TICK_MS:60000}` `:89`
- `MEETING_END_POPUP {DURATION_MS:60000, RE_REMIND_CYCLE_MS:60000}` `:100`
- `RECORDING_TIP {ERROR_AUTO_HIDE_DELAY:3000, ERROR_WITH_RETRY_AUTO_HIDE_DELAY:10000, NOTICE_AUTO_HIDE_DELAY:3000, MAX_RETRY_ATTEMPTS:3}` `:107`
- `SECURITY.SESSION_ID_PREFIX_LEN 40`
- `MIC_TEST.MAX_CHUNKS 600`
- `AUDIO {MIN_FILE_SIZE:200, SAMPLE_RATE:24000, BITS:16, CHANNELS:1, CODEC_OPUS:'opus', CODEC_PCM:'pcm', DEFAULT_CODEC:'opus', ENCODING:'opus', OPUS_FRAME_DURATION_MS:60, OPUS_PRE_SKIP_48K:312, JSON_GZIP_THRESHOLD:10240, POST_RECORDING_WAIT_TIME:4000, RETRY_MAX_CONNECT_WAIT_TIME:15000, FINISH_IDLE_TIMEOUT:30000, FINISH_MAX_WAIT:120000, SENT_AUDIO_LOOKBACK_MAX_MS:45000}` `:140-181`
- `STT_FILE {120000, 90000, 60000}` `:185`
- `VOICE_TIMEOUT {…}` `:197-256`, including `FLOW_PING_INTERVAL_MS 5000`, `_BUSY_MS 3000`, multiplier 3, extra 2000, min 10000, welcome 12000, reconnect fast 3×1000 ms then max 30000
- `flowConnTimeoutMs(p) = max(p*3 + 2000, 10000)` `:258-262`
- `LOGIN_HTTP {TIMEOUT:30000, MAX_RETRIES:1}`
- `TRANSLATION {HINT_SIZE:20, MIN 16, MAX 32, HINT_RING_PADDING 5, RING_STROKE 2, RING_GAP 1, HINT_COUNTDOWN_TICK_MS 250, HINT_OFFSET 6, HINT_HOVER_DELAY_MS 350, POPUP_OFFSET 12, POPUP_AX_SANITY_THRESHOLD 200, SELECTION_POPUP_WIDTH 420, _MAX_WIDTH 600, _MIN_HEIGHT 160, _SHADOW_CLEARANCE 20, _MAX_HEIGHT 440, TIMEOUT_BASE_MS 30000, CHARS_PER_SEC 40, POPUP_AUTOHIDE_SEC_DEFAULT 5, MIN 1, MAX 10}` `:277-322`
- `TTS {CACHE_TTL_MS 2592000000, MEM_CACHE_MAX 10, TOKEN_MAP_MAX 1000, CHUNK_IDLE_MS 30000, TIMEOUT_BASE_MS 30000, TIMEOUT_S_PER_CHAR 0.2}` `:323`
- `MEETING_NOTES {SPEAKER_ALIAS_MAX_LENGTH 80, SPEAKER_UPDATE_MODE_DEFAULT 'all'}`
- `AUDIO_SOURCE_GUIDE.MAX_SHOWS 0`
- `WINDOW_SIZE {DEFAULT_WIDTH 1084, DEFAULT_HEIGHT 796, MIN_WIDTH 880, MIN_HEIGHT 660}` `:364-373`
- `TranslationEvent {ShowText:'translate:show-text', Updated:'translate:updated', Error:'translate:error'}`
- `TTSEvent.EstimatedDuration 'tts:estimated-duration'`

### 3.5 Small pure helpers worth porting [O]
- `_clampPopupAutoHideSec(sec)` (`main/TranslationManager.js:783-789`): `n = Math.round(sec)`. If n ≤ 0 return 0, else `clamp(n, 1, 10)`. JS `Math.round` rounds half up, so -0.5 → -0 → 0.
- `_addToRecentLanguages(code)`: remove the code, unshift it, slice to 5 (`:735-740`).
- `selectionTranslateRequest.js`:
  - `SELECTION_CONTEXT_MAX_CHARS_PER_SIDE=1000` (`:7`).
  - `buildSelectionTranslateRequest({text,targetLang,fallbackTargetLang,context,mode,requestId})` → `{text,target_lang,mode,request_id}` (`:41-56`). It adds `fallback_target_lang` only if it is truthy and differs from target. It adds `context` only if it is non-empty.
  - Context fields (`:20-40`): `before` = the last 1000 chars, kept only if `trim()` is non-empty; `after` = the first 1000 chars, same rule; `app` and `url` if truthy.
  - `parseSelectionTranslateResponse`: requires `status===0` and a non-blank string `translation`, else null (`:57-70`).
  - `parseSelectionTranslateError`: `status` must be a number other than 0 → `{status, errorKey, detail}`, with `''` for any non-string field (`:71-84`).
- `isValidPastedCorpus(msgs)` (`services/imStylePastedCorpus.js`): the array must have length 1..500. Every element must be a string with a non-blank trim and length ≤2000. `PASTE_MIN_MESSAGES=10` is **not** enforced here.
- `matchImStyleSourceByApp({bundleId, appName})` (`services/imStyleSources.js:52-66`):
  1. Lowercased bundleId exact match: `com.microsoft.teams2` and `com.microsoft.teams` → teams; `com.tinyspeck.slackmacgap` → slack.
  2. Otherwise lowercased appName exact match on `ms-teams`, `ms-teams.exe`, `teams.exe`, `slack`, `slack.exe`, or the prefix `microsoft teams`.
  3. Otherwise null.
- `presetBodyLanguage(outputLang)`: `zh-Hans` → `zh-CN`, `zh-Hant` → `zh-TW`, anything else → `en` (`services/imStylePresets.js`). Preset ids are `concise-direct`, `casual-with-emoji`, `formal-business`, `warm-supportive`, `bilingual-mixed`.

---

## 4. Languages

### 4.1 `utils/languageVariants.js` (exact) [O]
`LANGUAGE_VARIANT_GROUPS` (`:17-39`):
- `en`: default `en-US`; variants `en-US`, `en-GB`, `en-AU`, `en-CA`
- `zh`: default `zh-CN`; variants `zh-CN`, `zh-HK`, `zh-TW`

In both groups `labelKey == code`.

Functions:
- `getLanguageVariantGroup(base)`: find by `baseCode`, else undefined (`:40`).
- `getDefaultVariantForBase(base, hint)` (`:46-77`):
  - No group returns `''`.
  - `l = hint.toLowerCase()`. Every check below is a **substring** check.
  - zh: `tw`/`hant` → zh-TW; else `hk`/`mo` → zh-HK; else `cn`/`hans`/`==='zh'` → zh-CN; else zh-CN.
  - en: `gb` → en-GB; else `au` → en-AU; else `ca` → en-CA; else en-US.
  - The final fallback at `:76` is unreachable.
  - Substring quirks: `'ca-ES'` (Catalan) → en-CA. `'zh-Hant-HK'` → zh-TW. `'fr-CA'` → en-CA. `'zh-Hans-MO'` → zh-HK.
- `buildDefaultOutputLanguageMap(hint)` → `{en: getDefault('en',hint), zh: getDefault('zh',hint)}`. Key order is en, zh (`:81-87`).
- `mergeOutputLanguageMap(saved, hint)`: start from the defaults. For each group, use `saved[base]` only if it is truthy **and** one of that group's variant codes (case-sensitive). Extra keys in `saved` are dropped (`:91-101`).
- `getSystemLocaleVariantLabelKey(loc)`: case-insensitive exact match against all variant codes → labelKey, else null (`:105-114`).
- `normalizeOsLocale(raw)` (`:119-144`):
  1. `trim`. If empty, return `'en'`.
  2. Replace every `_` with `-` to get `bcp`.
  3. If `bcp` exactly matches a variant (case-insensitive), return the canonical code.
  4. `lang` = first `-` segment of the lowercased string.
  5. zh: `hant` substring or regex `\btw\b` → zh-TW; `\bhk\b` or `\bmo\b` → zh-HK; else zh-CN.
  6. en: `getDefaultVariantForBase('en', lower)`.
  7. Otherwise return `bcp` with its **original case** preserved.

  Examples: `'en_gb'`→`en-GB`; `'zh-Hant-HK'`→`zh-TW`; `'ja_JP'`→`ja-JP`; `'en'`→`en-US`; `'  '`→`en`.
- `SPOKEN_LANGUAGES`: 60 entries `{code, nativeName}` in fixed order (`:152-213`): en-US, zh-CN, es-ES, fr-FR, de-DE, ja-JP, ko-KR, pt-PT, ru-RU, ar-SA, hi-IN, it-IT, nl-NL, tr-TR, vi-VN, th-TH, id-ID, ms-MY, uk-UA, pl-PL, sv-SE, da-DK, no-NO, fi-FI, cs-CZ, el-GR, he-IL, hu-HU, ro-RO, bg-BG, hr-HR, sk-SK, sl-SI, sr-RS, bs-BA, mk-MK, sq-AL, et-EE, lv-LV, lt-LT, be-BY, az-AZ, kk-KZ, fa-IR, ur-PK, bn-BD, ta-IN, te-IN, kn-IN, ml-IN, mr-IN, gu-IN, pa-IN, tl-PH, sw-KE, af-ZA, ca-ES, eu-ES, gl-ES, cy-GB.
- `sanitizeSpokenLanguages(raw)`: a non-array returns `[]`. Keep strings that are in the set, dedup, preserve order (`:219-230`).
- `applyVariantsToSpokenLanguages(codes, map)`: for each code, `base = code.split('-')[0]`. If `map[base]` is truthy and the code is in `SPOKEN_LANGUAGES`, return `map[base]`; else keep the code (`:235-241`). Examples: `cy-GB` has base `cy`, so it is unaffected. `en-US` with `{en:'en-GB'}` becomes `en-GB`.

### 4.2 Wire usage [O]
- `buildLanguageSettings()` (`services/UserConfigService.js:515-531`) always sends `auto_detect_languages:false`.
  - system mode: `output_language_map = buildDefault(systemLocale)`.
  - manual mode: the stored map if it is non-empty, else `buildDefault(normalizeLanguage(systemLocale))`.
- `buildSpokenLanguagesPayload` returns `[]` when nothing is declared; otherwise `applyVariants` is applied (`:557-563`).

### 4.3 UI locale normalization (shared rule) [O]
`UserConfigService.normalizeLanguage` (`services/UserConfigService.js:368-408`) and `I18nService._detectLanguage` (`services/I18nService.js:230-260`) follow the same rule:
- An exact (case-insensitive) match among the 19 locales returns that locale with canonical casing.
- Otherwise the base language maps as: zh → zh-TW if the string contains `tw`/`hk`/`mo`, else zh-CN; ja-JP, ko-KR, es-ES, pt-BR, fr-FR, de-DE, it-IT, ru-RU, ar-EG, he-IL, hi-IN, id-ID, ms-MY, nl-NL, pl-PL, th-TH, en.
- Anything unknown → `en`.

This differs from languageVariants: here HK/MO map to zh-TW, not zh-HK. When the language is unset, `getLanguage()` uses `app.getLocale()`, then `LANG`/`LC_ALL` parsed with `/^([a-z]{2})[-_]?([A-Z]{2})?/i`, then `'en'` (`:328-363`).

### 4.4 Translation target languages (`main/TranslationLanguages.js`) [O]
- `SUPPORTED_LANGUAGES` (15 entries, `:13-29`): zh, en, ja, ko, es, fr, de, pt, it, ru, ar, hi, th, vi, id. Each has a name, nativeName and flag.
- `DEFAULT_TARGET_LANGUAGE='en'` (`:33`).
- `uiLocaleToTargetLang(ui)`: take the first two lowercase letters via `/^[a-z]{2}/` on the lowercased string. Return them if supported, else `'en'` (`:59-65`). So nl, pl, ms and he map to en.
- `resolveSystemTargetLanguage()` applies the same rule to `app.getLocale()||LC_ALL||LANG` (`:39-53`).
- `getLanguageByCode` is a find (`:69`).
- The popup's base target is the UI language. The secondary language is the fallback (`main/TranslationManager.js:715-724`, `:823-826`).

### 4.5 i18n locales [O]
- `src/locales/`: `ar-EG de-DE en es-ES fr-FR he-IL hi-IN id-ID it-IT ja-JP ko-KR ms-MY nl-NL pl-PL pt-BR ru-RU th-TH zh-CN zh-TW` (19). Loaders are at `services/I18nService.js:54-72`.
- `DOCUMENT_LANGUAGES` maps zh-CN → `zh-Hans`, zh-TW → `zh-Hant`, others → their base (`:74-94`). RTL = {ar-EG, he-IL} (`:95`).
- `t(key, params)` (`:265-312`):
  1. Dotted lookup in the current bundle.
  2. On a miss, the English fallback is used **only if** the English value is a string.
  3. If there is still no string, return the key itself.
  4. Interpolation replaces `{{\w+}}`; a missing or null param leaves the placeholder as-is.
- `tIn(lang, key)` reads a specific bundle, with an English fallback (`:320-333`).

---

## 5. Layout pure functions (exact math) [O]

### 5.1 `utils/RecordingTipStackLayout.js`
Constants (`:14-29`):
- `RECORDING_TIP_WINDOW_WIDTH=700`, `RECORDING_TIP_FLOAT_BAR_HEIGHT=100`, `RECORDING_TIP_BOTTOM_OFFSET=106`
- `FLOATBAR_BOTTOM_PADDING=2`, `FLOATBAR_CAPSULE_HEIGHT=36`
- `CAPSULE_TOP_OFFSET_FROM_RECORDING_TIP_Y = 100-2-36 = 62`
- `FLOATBAR_OPERATION_TIP_BOTTOM_OFFSET=86`, `FLOATBAR_DEFAULT_ANCHOR_BOTTOM_OFFSET=38`
- `MIC_TIP_GAP_ABOVE_ANCHOR_PX=4`, `MIC_TIP_WINDOW_HEIGHT=32`, `MODE_TIP_GAP_ABOVE_ANCHOR_PX=10`

Functions, with `b = {x,y,width,height}`:
- `getCapsuleTopY(b) = b.y + 62` (`:30`)
- `getMicTipAnchorTopY(b, op) = b.y + b.height - (op ? 86 : 38)` (`:34-39`)
- `getMicTipAnchorOffsetAboveRecordingTipY(b, op) = anchorTop - b.y = b.height - (op?86:38)` (`:41-43`)
- `getMicTipTopOffsetAboveRecordingTipY(b, op) = anchorTop - 4 - 32 - b.y = b.height - (op?86:38) - 36` (`:45-48`)
- `getModeTipAnchorOffsetAboveRecordingTipY(b, mic, op) = mic ? getMicTipTopOffset(b, op) : 62` (`:52-57`). `MODE_TIP_GAP` is not used here.

### 5.2 `main/recordingTipBoundsLayout.js`
- `boundsEqual(a,b)`: strict equality of x, y, width and height (`:4-6`).
- `floatBarSlot(workArea, width, height, bottomOffset)` (`:20-27`) returns `{ x: wa.x + Math.floor((wa.width - width)/2), y: wa.y + wa.height - bottomOffset, width, height }`.
  - `Math.floor` rounds toward −∞. For negative odd differences, a Dart `~/` would differ, so use `(..)/2).floor()`.
- Callers pass the intended size and `bottomOffset = floatBarHeight+6 = 106` by default (`main/RecordingTipWindow.js:779-780`, `:862`). The `resizeWindow` default parameter is 100 (`:1291`).

### 5.3 `main/pointerGeometry.js`
- `cursorInsideBounds(p, b)`: `p.x >= b.x && p.x < b.x+b.width && p.y >= b.y && p.y < b.y+b.height`. Half-open on the right and bottom edges (`:5-10`).

### 5.4 `main/mainWindowSize.js`
`resolveMainWindowSize(saved|null, workArea)` (`:4-19`):
1. `usable = saved!==null && isFinite(w) && isFinite(h) && w>0 && h>0`.
2. `base = usable ? saved : {1084, 796}`.
3. `maxW = max(wa.width, 880)`, `maxH = max(wa.height, 660)`.
4. Return `{width: Math.round(min(max(base.w, 880), maxW)), height: Math.round(min(max(base.h, 660), maxH))}`.

The minimum wins over a small work area. Values are always ≥ 880 > 0, so JS round-half-up and Dart `round()` agree. An `undefined` input (not null) would throw in JS.

Window size is read from device `window.mainWindowWidth/Height` (`main/index.js:259-261`) and written on resize (`main/MainApp.js:222`).

---

## 6. Main window, tray, menus

### 6.1 Main window [O] (`main/index.js:258-285`)
- Window options: `BrowserWindow`, size from §5.4, `minWidth 880`/`minHeight 660`, `show:false`, `frame:true`, `resizable`, `maximizable`, `fullscreenable:false`.
- `titleBarStyle` is `'hidden'` on win32 and `'hiddenInset'` on mac. `autoHideMenuBar` is on for win32.
- `backgroundColor` is `#121212` in dark mode, else `#FFFFFF`.
- Preload `preload/index.js` with `contextIsolation:true`, `nodeIntegration:false`, `sandbox:false`.
- Navigation guard: external http(s) and mailto links open in the system browser; only file:// and localhost are owned (`:287-330`).
- Theme is broadcast via `theme:set` → `theme-changed`. The renderer persists it in `localStorage['app-theme']` (`:2258-2273`).
- Renderer navigation (i18n `nav`): Home, History, Dictionary, Custom Instructions, Shortcuts, Account, Settings, Help, Clipboard, plus "Invite"/"Get a free month" promos. [I: from `locales/en/common.json` keys]
- Settings tabs: Account, About, Permissions, App, Features, Data & Permissions, Network, Debug. Sections include general, audio, dictation, shortcuts, translation, clipboard, meeting, localAsr, memory, imStyle and dataManagement. [O: locale keys; I: tab→section mapping]
- Single-instance lock (`main/index.js:4084-4094`). URL scheme `gensparkspeakly://`, e.g. `oauth/redirect` (`:2670`).

### 6.2 Tray (`main/TrayManager.js`) [O]
- Icon: a mac template icon, falling back to the app icon resized to 16 px; a Windows .ico; a Linux png. Tooltip `tray.tooltip` "Speakly - AI Voice Assistant" (`:132-196`).
- Badge icons are used for notifications (`:504-547`).
- Clicks (`:450-475`): on mac, left click toggles the window. On win, click and double-click show it. Right click pops up the menu built fresh each time.
- Menu (`:327-397`), top to bottom:
  1. Show/Hide Window
  2. Open Settings
  3. Add Words to Dictionary
  4. [logged in] Meeting Notes
  5. separator
  6. Select Microphone ▸ (Auto-detect, separator, device list with "(Default)") (`:251-270`)
  7. separator
  8. [logged in] Config Sync ▸ (status: Syncing / failed / Last synced / Not synced yet, then Sync Now) followed by a separator
  9. "Time Saved: N min" (disabled)
  10. "Word Count: N words" (disabled)
  11. separator
  12. Version label, which is clickable only when an update is downloaded (install update)
  13. separator
  14. Quit Speakly. Routed through MainApp's recording guard.

### 6.3 Application menu (`main/AppMenuManager.js:78-130`) [O]
- **App**: About; Preferences… (`CmdOrCtrl+,`); Services; Hide, Hide Others, Show All; Quit (`CmdOrCtrl+Q`, custom handler rather than `role:'quit'`).
- **Tools**: Select Microphone ▸ and Add Words to Dictionary.
- **Edit** and **Window**: standard roles.
