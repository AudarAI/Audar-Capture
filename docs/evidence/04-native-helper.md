# 04 - Native helper (libNativeHelper.dylib + panel_window.node), Genspark Speakly 1.5.4809

Static, read-only analysis. REA 6.7.0 with Ghidra 12.1.4 backend. The target binary was never executed.
Target: `Contents/Resources/native/libNativeHelper.dylib` (arm64 Mach-O, sha256 `1ff46ffd...25f63b9`, 3,577 procedures, C++ symbols intact).
Raw artifacts: `/tmp/rea/native-out/` (strings.txt, procs.tsv, `dec/*.c` pseudocode for about 70 functions, `panel/*.c`).

Legend: **[O]** observed directly in pseudocode/strings. **[I]** inferred from structure, names or partial decompile. **[unresolved]** Ghidra output was not enough to decide.

Method note: each REA CLI call re-imported the binary (about 2 min/call, and the snapshot only held metadata). So I drove `rea --mcp` over stdio from a small client (`/tmp/rea/scripts/mcpbatch.py`) to keep one Ghidra session open and batch-decompile.

---

## 0. Bridge / transport

- Exports used by JS through koffi: `init(void* cb)`, `sendRequest(const char* json)`, `shutdownNative()`, `setNativeLogFilePath(const char*)` [O].
- `NativeApp::handleRequest` (0x87904) parses the request JSON with jsoncpp. Fields are `id`, `action`, `args`. It then routes to one of four executors [O]:
  - `audioRecord.*`, `getMicrophoneDevices`, `startMicrophoneCapture`, `stopMicrophoneCapture` go to the `WorkerThread` (this+0x80).
  - `readClipboardMultiFormat`, `writeClipboardMultiFormat`, `listCaptureWindows`, `captureDisplayToFile` go to the "clipboard" asio io_context (this+0x170).
  - `recognizeText`, `ocrAvailable` go to the OCR io_context (this+0x1b0).
  - Everything else goes to the background io_context (this+0x130).
- Replies use `NativeApp::sendAck(id, success, data, error)` (0x78f7c), which goes through `JsonParser::stringify` to the callback. JS reads `{id, action:"ack", success, data, error}` [O for the JS side, I for the exact native key names].
- Unsolicited events use `sendMessageToTypeScript`. Event actions seen: `keyEvent`, `hotkeyTriggered`, `activeAppChanged`, `postInsertCursorContext`, `mic:*`, `audioRecord:start|chunk|state|error`, `meeting-app:mic-status`, `notification:action`, `textSelected` [O strings].

## 1. Request dispatcher

`NativeApp::processTask(int id, const std::string& action, const Json::Value& args)` at 0x827f8 is a linear chain of string compares. Each branch calls `NativeApp::on<Name>`. Anything else returns ack `success=false`, `error="Action not implemented: <action>"` [O]. `getClipboardChangeCount` is the only action that is not logged [O].

| action | handler (addr) | core impl |
|---|---|---|
| ping | onPing 0x79240 | |
| getActiveApp / isAppRunning / activateApp | 0x79360 / 0x7965c / 0x7982c | NativeImpl::getActiveApp etc. |
| checkAccessibilityPermission / requestAccessibilityPermission / enableSelfAccessibility | 0x799a4 / 0x79a9c / 0x79b94 | AXIsProcessTrusted(WithOptions); sets AXManualAccessibility + AXEnhancedUserInterface on own app |
| checkMicrophonePermission / requestMicrophonePermission | 0x79c90 / 0x79e74 | AVCaptureDevice auth |
| checkSystemAudioRecordingPermission / isSystemAudioCaptureSupported / requestSystemAudioRecordingPermission | 0x79ff4 / 0x7a1d8 / 0x7a358 | private TCC `TCCAccessPreflight(kTCCServiceAudioCapture)` + probe tap "GensparkSystemAudioPermissionProbe" |
| openSystemPreferences | 0x7a53c | opens `x-apple.systempreferences:<pane>` |
| captureScreenshot / captureDisplayToFile / listCaptureWindows | 0x7a6b4 / 0x7aaac / 0x7c5f0 | CGDisplayCreateImage / SCScreenshotManager / CGWindowList |
| recognizeText / ocrAvailable | 0x7c8b4 / 0x7d16c | Vision VNRecognizeTextRequest |
| getClipboardChangeCount / getClipboardText / setClipboardText / clearClipboard | 0x7b038 / 0x7b11c / 0x7b2a4 / 0x7b470 | NSPasteboard |
| readClipboardMultiFormat / writeClipboardMultiFormat | 0x7b56c / 0x7bb78 | multi-UTI copy with size budgets, concealed/transient types |
| getFrontmostAppRef / activateAppRef | 0x7d25c / 0x7d4f4 | |
| clipboardPaste.activate / .keystroke / .menuAction | 0x7d6f8 / 0x7d848 / 0x7d944 | JS-orchestrated paste primitives (see 2.6) |
| **insertText** | **onInsertText 0x7db38** | **NativeImpl::insertText 0x104c4** |
| simulatePaste / simulateCopy | 0x7f0f8 / 0x7f1f4 | Cmd+V / Cmd+C via CGEvent |
| **getCursorState** | **onGetCursorState 0x7f2f0** | **NativeImpl::getCursorState 0x1959c** |
| startAppMonitoring / stopAppMonitoring | 0x80498 / 0x80594 | NSWorkspace activation observer |
| **startKeyMonitoring** / stopKeyMonitoring | **0x807a8** / 0x808b8 | NativeImpl::startKeyMonitoring 0x2afac |
| **setFnKeySuppression** | 0x809b4 | NativeImpl::setFnKeySuppression 0x2b670 (arg `suppress`) |
| **setKeyRecordingMode** | 0x80b60 | NativeImpl::setKeyRecordingMode 0x2b7f0 (arg `enabled`) |
| exploreAccessibilityTree / readActiveWindowContext | 0x80d0c / 0x80e94 | AX tree dump / window text (`maxDepth`, `maxTextLength`) |
| muteSystemAudio / unmuteSystemAudio / isSystemAudioMuted | 0x83a94 / 0x83be0 / 0x83cdc | CoreAudio default output mute |
| **updateHotkeys** | **0x83e28** | NativeImpl::updateHotkeys 0x2b970 |
| getLastKeyActivityMs | 0x846dc | |
| getMicrophoneDevices / startMicrophoneCapture / stopMicrophoneCapture | 0x847c0 / 0x84c70 / 0x851fc | AudioQueue input |
| **setTextOperationConfig** | **0x854b0** | NativeImpl::setTextOperationConfig 0x9b754 |
| initializeNotifications / showNotification / removeNotification / getNotificationPermission | 0x85c58 / 0x85d54 / 0x86270 / 0x8647c | UNUserNotificationCenter |
| **startTextSelectionMonitoring** / stopTextSelectionMonitoring | 0x865a0 / 0x8669c | XSelectionMonitor (AX observer + mouse monitor) |
| audioRecord.start / setMode / pause / resume / stop | 0x86798 / 0x87558 / 0x876ac / 0x87774 / 0x8783c | RecordSession (mic + system tap, mixer, PCM/Opus chunker) |
| startMeetingAppMonitor / stopMeetingAppMonitor | 0x46420 / 0x47d60 (impl) | meeting detection |

Name mismatches [O]:
- The JS method `enableKeyRecordingMode` sends the action `setKeyRecordingMode`.
- JS also sends `getAppIcon` and `registerMicrophoneDeviceChangeListener`. Neither is in the dispatcher chain, so this build would answer them with "Action not implemented".

## 2. insertText

### 2.1 Entry: `NativeApp::onInsertText` (0x7db38) [O]
- Reads `args.text`, `args.sessionId`, and an optional `args.options.{insertMethod,selectMethod,verifyMode,verifyFallback}`. The JS sends only `{text, sessionId}`.
- Looks up `sessionId` in a global `unordered_map<string, TelemetryBeforeInputCacheEntry>` (DAT_00169400). `onGetCursorState` fills that map ("Cached before_input cursor snapshot for sessionId=") with a cursor snapshot and a retained AX focused-element handle.
- If a cached handle exists, it calls `NativeImpl::checkFocusChanged(handle, cachedBundleId, &why)` (0x1702c). If focus changed, it returns ack `success=false` with:
  - `data = {"errorCode": 1001, "reason": <why>}` (`Json::Value(0x3e9)`) and `error = "Focus changed: <why>"` [O].
- No cached handle and request `insertMethod=="ax"`: fails with "No focused element handle (missing session cache); cannot insert via AX". Otherwise it logs "proceeding with insert without telemetry" and calls insertText with a null element [O].
- Calls `NativeImpl::insertText(elem, text, opts, &err)`.
  - On failure: ack `success=false`, `data=null`, `error=err`. No numeric code; the message is free text such as "insertText verification failed: ...".
  - On success: ack `success=true`, `data=null`. Then, if telemetry was cached, `startEditMonitor` runs. That is a post-insert edit tracker which later emits `postInsertCursorContext` from `onEditMonitorComplete` (string xref 0x7edb4) [O].
- JS response shape: `{success, errorCode: data?.errorCode, reason: data?.reason}` [O, JS].

### 2.2 Focus-change test (`checkFocusChanged`) [O]
- **Cached element present:** read its pid, then get the current `AXFocusedUIElement` from the system-wide element.
  - Different pid: "Focus moved from ... (pid=...) to ...".
  - Same pid: compare `AXRole` and `AXTitle` strings. Any difference gives "Focused element changed: was '...', now '...'".
- **No cached element:** compare the frontmost app bundle id with the cached one ("Active app changed from X to Y" / "App switched from").

### 2.3 Rule resolution (setTextOperationConfig, levels)
- `onSetTextOperationConfig` (0x854b0) parses the following and stores them in `g_text_operation_config` [O]:
  - `rules.defaults.{4 fields}`
  - `rules.level0..level3` (each an object map of `key -> options`)
  - `browserBundleIds[]` (lower-cased on input)
  - `postInsertDelayMs` (asInt)
  - It also sets a "configured" flag at +0x11c.
  - The ack data is `{level0:n, level1:n, level2:n, level3:n, browserBundleIds:n}` (entry counts).
- `NativeImpl::resolveNativeTextOperationOptions(cfg, platform, bundleId, role, url)` (0x9b878) [O]:
  - Every component is lower-cased with `toLowerStr`. `platform` is the literal `"darwin"`.
  - **Defaults** when a field is empty:
    - `insertMethod="clipboard"`.
    - `selectMethod="clipboard"` if a config was ever set, otherwise `"none"`.
    - `verifyMode="auto"`.
    - `verifyFallback="success"`.
  - **Lookup, most specific first; the first hit wins (no cascading):**
    - level3 key = `darwin:<bundleId>:<AXRole>:<url>` (only when all 4 parts are non-empty)
    - level2 key = `darwin:<bundleId>:<AXRole>`
    - level1 key = `darwin:<bundleId>`
    - level0 key = `darwin`
  - `applyEntry` (0x9c7cc) overlays only the non-empty fields of the hit onto the defaults.
  - **So the levels are keyed by platform + bundle id + AX role + URL.** Lookups are exact string matches on the colon-joined, lower-cased key.
- Inputs per caller [O]:
  - **insertText:** bundleId comes from the element pid's NSRunningApplication (`"_default"` if there is no element). role = the element's `AXRole`. url = **empty**, so **level3 never matches at insert time**.
  - **populateCursorState:** (bundleId, elementRole, url), from NXCursorState offsets +0x70/+0xb8/+0x88.
  - **getCursorState with no focused element:** (bundleId, "", url).
  - The URL is the raw address-bar string (see 3), so level3 keys would need the full URL [I].
- `browserBundleIds` is only used by `isBrowserBundleId` (0x9c894). That is a lower-cased prefix match [I from loop shape]. Its only caller is getCursorState, where it gates URL extraction [O]. It plays no part in choosing the insert method.
- `postInsertDelayMs`: parsed and stored at cfg+0x118, but no native reader was found. The callers of `getTextOperationConfig` are only insertText, getCursorState and populateCursorState, and none of them reads +0x118 [unresolved, probably unused natively]. The JS default is 5000.
- The per-request `options` parsed in onInsertText do not appear to be used inside insertText: param_3 is never referenced in the decompile and the log says "Native-resolved options" [I].

### 2.4 Algorithm of `NativeImpl::insertText` (0x104c4)
1. Empty text returns success immediately [O].
2. Resolve options (2.3) and log `insert=%s select=%s verify=%s fallback=%s (bundleId, role)` [O].
3. **Capture the original selection** (used for verification) [O, exact branch order partly I]:
   - `verifyMode=="skip"`: no capture, verification skipped.
   - Element present, AX-editable (`checkElementEditable`), and mode is not `"force"`: no capture, and verification is skipped.
     - `checkElementEditable` is true if `AXSelectedTextRange` or `AXValue` is settable, or role is AXTextField/AXTextArea, or subrole is AXSearchField/AXSecureTextField.
   - Otherwise (null element, non-editable element, or `verifyMode=="force"`, a value the native code accepts but the JS validator rejects): call `getSelectedTextWithElement(..., maxLen 2048)` using the resolved `selectMethod`:
     - `none`: empty.
     - `ax`: `AXSelectedText` (falls back to clipboard if there is no element).
     - other: the clipboard method in 2.5.
4. **Choose the insert method** [O]:
   - `insertMethod=="keyboard"` gives **synthesized Unicode keystrokes**:
     - `CGEventSourceCreate(kCGEventSourceStatePrivate)`, then the text is split into **250-UTF-16-unit chunks**.
     - Each chunk is a keyDown/keyUp pair with virtual key 0 plus `CGEventKeyboardSetUnicodeString`, posted to `kCGHIDEventTap`.
     - It sleeps **5 ms** between chunks.
   - `insertMethod=="ax"` with an element: `validateCachedElementHandleUsable`, then **`insertViaAXAPIForElement`** (0x14e08):
     - First tries to set `kAXSelectedTextAttribute`.
     - Otherwise, if `AXValue` is settable, it splices the text into the value at `AXSelectedTextRange` and re-reads the value. Success only if the value actually changed.
     - `ax` with no element logs "falling back to clipboard paste".
     - The JS validator only allows `clipboard|keyboard`; `ax` is native-only.
   - Anything else gives the **clipboard paste** path (2.5).
5. **Verification** (only when not skipped and the insert returned OK) [O]:
   - `usleep(50 ms)`, then re-read the selection with the same selectMethod (max 2048).
   - Re-read text non-empty and equal to the original selection: **FAIL** "non-editable area (content unchanged)".
   - Original non-empty and now empty: PASS ("selection was replaced").
   - Text differs: PASS ("content changed").
   - Both empty/undetermined:
     - element role `AXWebArea`: FAIL.
     - role `AXStaticText`: FAIL.
     - otherwise `verifyFallback` decides. Only the exact string **`"failure"`** fails; anything else "assumes success".
   - **Mismatch [O]:** the native code compares against `"failure"`, but the JS validator only allows `"fail"|"success"`. A remote `verifyFallback:"fail"` therefore behaves like `success` natively.
   - Error strings come back as `"insertText verification failed: ..."`.

### 2.5 Clipboard paste details [O]
- Requires `AXIsProcessTrusted`, otherwise "Accessibility permission not granted".
- **Save:** `savePasteboard` (0x22194) walks every `NSPasteboardItem` of the general pasteboard. For each item it stores **every type** with its raw `dataForType:` bytes as a vector of (type, data).
- `clearContents`, then `setString:forType:NSPasteboardTypeString`. The changeCount is logged.
- **Paste keystroke:** `simulatePaste` calls `sendKeyCombo(0x100000 = kCGEventFlagMaskCommand, keycode 9 = 'V')` (0xeebc):
  - private CGEventSource;
  - posts Cmd-down, waits **10 ms**, posts V-down and V-up (flags = Cmd), then Cmd-up;
  - everything goes to `kCGHIDEventTap`.
  - No AppleScript.
- Waits **200 ms** (`usleep(200000)`), then **restores**. `restorePasteboard` (0x22cd0) clears the pasteboard and writes **all saved (type, data) pairs into one new NSPasteboardItem**. Multi-item clipboards come back merged into a single item [O]. A failed restore only logs a warning.
- **Clipboard-based selection read** (`getSelectedTextViaClipboard` 0x1c2b0):
  - save pasteboard, clear, Cmd+C (keycode 8);
  - poll `changeCount` up to **10 x 50 ms**;
  - read the string, truncate with `safeTruncate(max)` (surrogate-safe);
  - restore the pasteboard.
- Separate JS-driven primitives:
  - `clipboardPaste.activate` re-activates the target app via AX: `AXFrontmost`, then focused/main/first window `AXMain`/`AXRaise`.
  - `clipboardPaste.keystroke` posts the HID Cmd+V ("tap:hid source:app_simulated").
  - `clipboardPaste.menuAction` walks `AXMenuBar` children to find the item whose `AXMenuItemCmdChar`="V" with Cmd modifiers, and `AXPress`es it. It falls back to the keystroke [O strings, I flow].

## 3. getCursorState

**Request options** (`onGetCursorState` 0x7f2f0) [O]:

| option | default |
|---|---|
| `includeEditable` | true |
| `includeBeforeText` | true |
| `includeAfterText` | true |
| `includeUrl` | false |
| `includeSelection` | true (false forces selectMethod `none`) |
| `selectMethod` | none given |
| `elementTextMaxChars` | 2048 |
| `selectedTextMaxChars` | 2048 |
| `sessionId` | none |

After a successful read it caches the snapshot plus the focused handle per sessionId for insertText. It also stops any running EditMonitor.

**Response `data` fields** [O]: selectedText, beforeText, afterText, startIndex, endIndex, isEditable, hasCursor, hasSelection, windowCenterX, windowCenterY, appName, appBundleId, url, windowX, windowY, windowWidth, windowHeight, elementX, elementY, elementWidth, elementHeight, elementTitle, elementRole, elementDesc, elementText, debugInfo.

**How the fields are obtained** (`getCursorState` 0x1959c, `populateCursorStateFromEffectiveElement` 0x1dfd8) [O unless marked]:
- **appName / appBundleId:** from the active app context (NSWorkspace / AppMonitor). If there is none, the error is "No active app context at getCursorState time".
- **url:** only when `isBrowserBundleId(bundleId)` matches and the frontmost app is the same app:
  - `findURLInWindow(AXFocusedWindow)` recursively scans `AXChildren` for an `AXValue` starting with `http://`, `https://` or `www.`;
  - for `com.apple.Safari*` it falls back to `getSafariURL` (`AXDocument` / `AXURL`).
- **Focused element:** system-wide `AXFocusedUIElement`. If that fails, it goes through `ensureAppAccessibilityActive` and the retry loop:
  - sets `AXManualAccessibility` and `AXEnhancedUserInterface` on the target app, once per PID;
  - on first activation it waits **500 ms**, then makes **3 attempts** with **300 ms** gaps. Each attempt tries the app's `AXFocusedUIElement`, then the `AXFocusedWindow` -> `AXFocusedUIElement`;
  - if the app was already activated, only 1 attempt.
- **No focused element:** it resolves selectMethod (level lookup with role "") and may still do a clipboard select (`getSelectedTextViaClipboard`, 2048). debugInfo reads "No focused element - clipboard select attempted, will use clipboard paste".
- **Effective element:** `resolveEffectiveElementRetained` / `findEditableElement` decide between the element itself and an editable descendant ("Depth %d: element is directly editable").
- **elementRole / elementTitle / elementDesc:** `AXRole`, `AXTitle`, `AXDescription`.
- **elementX / Y / Width / Height:** `AXPosition` + `AXSize` (or `AXFrame`).
- **windowX..H and windowCenterX / Y:** `calculateWindowCenterForCursorState` uses `AXWindow`, then the app's focused window, then its main window (`AXPosition` / `AXSize`).
- **isEditable:** `checkElementEditable` (see 2.4 step 3).
- **startIndex / endIndex / hasCursor / hasSelection:** `AXSelectedTextRange` (CFRange via `AXValueGetValue` type 4).
- **selectedText:** via the resolved selectMethod (`ax` = `AXSelectedText`, falling back to `AXSelectedChildren` / `AXStringForRange`; `clipboard` = Cmd+C), limited by `selectedTextMaxChars`.
- **beforeText:** `AXStringForRange` over `[loc - min(loc, 2048), loc)`. A leading orphan low surrogate is trimmed. **Cap: 2048 UTF-16 units** (`if (0x7ff < n) n = 0x800`).
- **afterText:** `AXValue` length, then `AXStringForRange` over `[loc+len, +min(rest, 2048))`. A trailing orphan high surrogate is trimmed. **Cap: 2048.**
- **elementText:** `getElementTextWithChildren` (`AXValue` / `AXAttributedStringValue` / `AXContents` / children), limited by `elementTextMaxChars` (default 2048) [I for the exact attribute order].

## 4. Hotkey engine

**Start** (`NativeImpl::startKeyMonitoring` 0x2afac and its thread proxy 0x2dbe8) [O]:
- Requires `AXIsProcessTrusted`.
- Creates the shared "simulated" `CGEventSource(Private)` and records its sourceStateID.
- Spawns a dedicated std::thread that calls `CGEventTapCreate(kCGSessionEventTap=1, kCGHeadInsertEventTap=0, kCGEventTapOptionDefault=0 /*active, can swallow*/, mask 0x6001c00, keyEventCallback)`, adds it to its own CFRunLoop (common modes) and runs.
- Mask 0x6001c00 = keyDown(10), keyUp(11), flagsChanged(12), **otherMouseDown(25), otherMouseUp(26)**. So only middle/extra mouse buttons are tapped, never left or right.

**Callback** (`keyEventCallback` 0x28d9c) [O]:
- **Tap re-enable:** on `kCGEventTapDisabledByTimeout` / `ByUserInput` it logs, clears the pressed-key map and re-enables the tap.
- **Own events:** an event whose `kCGEventSourceStateID` (field 45) equals the simulated source ID is passed through untouched ("PASSING THROUGH"). This is how its own Cmd+V and unicode typing avoid triggering hotkeys.
- **Key identity:** the virtual keycode (field 9). Mouse buttons become `0x10000 + buttonNumber` (field 3); `onUpdateHotkeys` adds 0x10000 to each `mouseButtons` entry [O].
- **Mouse events:** dropped from processing unless the button belongs to some hotkey (`hotkeyIdToKeyCodes`).
- **Pressed-state tracking:** a `map<int keycode, steady_clock time>` called `keyPressInfo`.
  - keyDown / mouseDown insert; keyUp / mouseUp erase.
  - flagsChanged sets or clears modifiers by keycode, using the device flag bits: Cmd 0x37/0x36, Shift 0x38/0x3c, Option 0x3a/0x3d, Ctrl 0x3b/0x3e, **Fn 0x3f**.
  - Modifiers whose flag is clear are force-removed on every event.
- **Stale keys:** non-modifier keys held for **more than 8 s** are re-checked with `CGEventSourceKeyState` / `ButtonState(HIDSystemState)` and dropped if not physically down.
- **lastKeyActivityMs:** steady_clock ms, updated on keyDown/keyUp. `getLastKeyActivityMs` returns it.

**Matching** [O]:
- `hotkeyWhitelist` is a `map<set<int>, string id>`. On keyDown, mouseDown or a modifier *press*, the **current pressed set is looked up exactly** (`find(set)`).
- So it is an **exact-set** match: order-independent, no extra keys allowed, no timing window. The modifier side (left/right) is significant, because the keycodes differ.
- A hit not already in `triggeredHotkeys` is inserted and emits `hotkeyTriggered {hotkeyId, eventType:"pressed", timestamp}`. The event is **swallowed** (callback returns NULL).

**Release** [O]:
- On keyUp, mouseUp or a modifier release, every triggered hotkey whose key set is no longer a subset of the pressed set is removed and emits `eventType:"released"`.
- While a hotkey is active, any key/button event that belongs to it is swallowed ("Intercepting ... belongs to active hotkey").
- A modifier-release flagsChanged skips the press check "to prevent false triggers".

**Timestamps:** `std::chrono::system_clock::now()/1000`, i.e. **Unix epoch milliseconds** [O, libc++ system_clock is microseconds].

**`keyEvent` stream** [O]:
- `dispatchKeyEvent` / `sendKeyEvent` forward **every tapped key event** to JS, not just hotkeys: down, up and flagsChanged.
- Fields: eventType, keyCode, **characters** (from `CGEventKeyboardGetUnicodeString`), command, shift, option, control, fn, eventSourceID, simulatedEventSourceID, rawFlags, rawType, ignore, currentPressedKeys.
- keydowns with characters also feed `EditMonitor::onUserActivity` when an edit monitor is running.
- The JS `onKeyEvent` logs each event's JSON at log level [O, JS].
- Privacy note: typed characters cross the bridge and can reach the main-process logs.

**updateHotkeys** (`onUpdateHotkeys` 0x83e28, `updateHotkeys` 0x2b970 + block 0x2be98) [O]:
- Input: `{hotkeys:[{id, keyCodes:[int], mouseButtons:[int]}]}`. A hotkey needs at least one key or button. The ack data is `{success, count, error}`.
- Pre-processing builds the whitelist, `hotkeyIdToKeyCodes`, `hotkeyRelevantKeys` and `anyHotkeyContainsFn`.
- It is applied **on the keyboard thread**. Applying replaces the maps, **clears triggeredHotkeys and keyPressInfo**, and sets `shouldSuppressFnKey = anyHotkeyContainsFn`.

**Fn suppression** [O]:
- `setFnKeySuppression {suppress}` sets `shouldSuppressFnKey` on the keyboard thread.
- When it is set, events with keycode **0x3f (Fn)** or **0xb3 (globe key)** are swallowed. This keeps the emoji/dictation globe action from firing.
- It is also enabled automatically whenever any hotkey contains Fn.

**Key recording mode** [O]:
- `setKeyRecordingMode {enabled}` sets `isKeyRecordingMode`.
- While it is on, every tapped event is still dispatched as `keyEvent` but **always swallowed** ("Key recording mode: intercepting key"). JS uses this to capture a new shortcut without side effects.

## 5. Mic / system audio / screen (short list)

- **Mic:** AudioQueue input (`startMicrophoneCapture`, `audioQueueInputCallback`). Device enumeration plus a CoreAudio property listener for device changes; events `mic:started/stopped/data/deviceChanged` [O].
- **Recording session** (`audioRecord.*`): `RecordSession` with `RecordMicCapture` and `SystemAudioCapture`, plus `RecordMixer` (ring buffers, gains). Output via `PcmChunker` or `OpusChunker` (bundled libopus; `opusBitrate`, `frameDurationMs`, `opusPreSkip48k`). Modes are mic / system / mic+system; events `audioRecord:chunk` (base64) [O].
- **System audio:** CoreAudio **process taps** (`AudioHardwareCreateProcessTap` with `initStereoGlobalTapButExcludeProcesses:`), an aggregate device and an IOProc (`tapIOProc`). Permission is checked via private TCC `kTCCServiceAudioCapture` [O].
- **Output control:** mute/unmute/isMuted on the default output device.
- **Screen:** `CGDisplayCreateImage`; `SCScreenshotManager captureImageWithFilter` (needs macOS 14); `CGWindowListCopyWindowInfo` / `CreateImage` for window lists; Vision OCR (`VNRecognizeTextRequest`) on saved images (path must stay under `baseDir`, no `..`) [O].
- **Meeting detection:**
  - mic-in-use listeners on input devices; `isCameraInUse`;
  - `IOPMCopyAssertionsByProcess`; `proc_listpids` and responsible-pid lookups;
  - a whitelist (Zoom, Teams, Webex, FaceTime, Loom, Tencent Meeting, Slack, Discord, Telegram, browsers);
  - emits `meeting-app:mic-status` [O].
- **Notifications:** UNUserNotificationCenter with confirm/info templates; `notification:action` [O].

## 6. panel_window.node (N-API addon, 5 functions) [O]

All functions take an Electron `getNativeWindowHandle()` Buffer, resolved to an NSWindow (`gf_windowFromHandle`).
- **MakePanel** (0xfd8): saves the original `-styleMask` IMP of the window's class and **swizzles it** (`method_setImplementation`) to `gf_nonActivatingStyleMask`. It then sets `styleMask = (old & ~NSWindowStyleMaskResizable) | NSWindowStyleMaskNonactivatingPanel (0x80)`. The window can now take clicks and key input without activating Speakly, so the target app stays frontmost for paste. Returns a bool.
- **MakeKeyWindow** (0x1444): `makeKeyAndOrderFront:nil`, then returns `isKeyWindow`.
- **SlideIn(handle, offset, durationMs)** (0x1514):
  - On `contentView.layer`, adds a `CABasicAnimation("transform")` from a Y translation of `offset` (sign flipped when the layer is not geometry-flipped) to identity.
  - Duration is `durationMs/1000`, timing EaseOut, animation key `"gfSlideIn"`.
  - Actions are disabled inside a CATransaction.
- **CancelSlide** (0x1bc0): removes the `"gfSlideIn"` animation and resets the layer transform to `CATransform3DIdentity`.

## 7. Open items

- `postInsertDelayMs`: no native consumer located [unresolved].
- The exact precedence of per-request `options` versus native rules inside insertText: the parameter looks unused in the decompile [I].
- The `isBrowserBundleId` match semantics are read off a decompiled substring loop; it looks like a prefix match [I].
- `elementText` attribute order and the exact `getElementTextWithChildren` truncation [I].
- Ghidra mangled some long branches in insertText. The ordering of the original-selection capture versus the editable check is reconstructed [I]; the individual conditions are [O].
