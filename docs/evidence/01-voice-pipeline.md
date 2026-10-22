# 01 — Voice Dictation Pipeline (Genspark Speakly v1.5.4809)

Static read-only analysis. All paths are relative to `/tmp/rea/asar/dist/`.
Legend: **[O]** = directly observed in code, **[I]** = inferred (not directly provable from JS).

---

## 0. Headline corrections to the brief

- **The live dictation socket is NOT `https://www.genspark.ai` + `/ws/voice`.** `/ws/voice` survives only in a stale doc comment (`src/config/EnvProvider.js:18`). The URL the code actually uses is the "flow" multiplex socket
  `wss://www.genspark.ai/api/voice-realtime/ws/flow?t={time}&gs-request-id={request_id}` (`src/config/EnvProvider.js:213`). [O]
  There is also a legacy `voiceWebSocketURL` (`.../api/voice-realtime/ws?...`, `src/config/EnvProvider.js:212`), but `VoiceRecognitionService` only reads `getVoiceFlowWebSocketURL()` (`src/services/VoiceRecognitionService.js:2178`, `:2188`), and `setWSURL` is marked deprecated (`:2184-2186`). [O]
- **Every frame is binary.** It uses TLV framing plus a session-id prefix. A text frame from the server is treated as a protocol violation and the socket is dropped (`src/services/flow/MultiplexClient.js:924-930`). [O]
- **The default audio is Opus, not PCM.** It is 24 kHz mono, in 60 ms Opus packets, encoded natively and delivered 2 frames per callback (`src/services/MicNativeService.js:65-71`, `src/config/constants.js:144-157`). PCM16 is user-selectable (`audioCodec` pref), and it is also the Linux renderer fallback. [O]
- **The JS side does not paste, send keystrokes, or restore the clipboard.** Text insertion is one JSON RPC, `insertText`, sent to a native dylib (`libNativeHelper.dylib`) through koffi (`src/services/NativeService.js:154`, `:243`, `:726-733`). The paste/keystroke/clipboard-restore logic lives in native code, and JS only supplies a rules config (§6). [O]
- `renderer/AudioRecorder.js` and `renderer/WavEncoder.js` do not exist at those paths. They are at `src/renderer/AudioRecorder.js` and `src/renderer/WavEncoder.js`. `selectionBlank.js` is at `src/main/selectionBlank.js`. [O]

---

## 1. End-to-end flow

### 1.1 Hotkey → mode decision
1. The native HotkeyService emits press/release with hotkey ids `voicemode:dictation`, `voicemode:hands-free`, `voicemode:hands-free-no-wake`, `voicemode:hands-free-no-wake:mouse`, `voicemode:screen-query`, and `custom_instruction_<id>` (`src/services/VoiceModeService.js:142-146`, `:244`). [O]
2. `handleHotkeyPressed` and `handleHotkeyReleased` wrap each event in an `NXAction` (`'dictation:pressed'`, etc.) and push it onto a serial action queue (`:642-707`, `:298-327`). `handleAction` dispatches the queue (`:329-362`). The hands-free and no-wake *released* events are ignored because those modes are toggles (`:340-354`). [O]
3. A press is ignored while `isKeyMonitoringPaused` is set (`:650`). If `isProcessing` is set, the press shows an info tip and returns (`:654-657`). [O]
4. **Dictation (hold-to-talk):** the press arms two timers. One is a hold timer, `PRESS_HOLD_THRESHOLD = 10` ms (`:187`). The comment says 300 ms but the value is 10. The other is a second-press timer, `SECOND_PRESS_THRESHOLD = 300` ms (`:191`, `:754-761`). When the hold timer fires with the key still down, it sets `recordingSource='fn'` and mode DICTATION, then calls `startRecording` (`:1290-1320`). A second press within 300 ms (by flag or by native timestamp) cancels any recording and emits `ask-genspark:show`, but only if agent mode is enabled (`:716-748`). On release: if the hold timer is still pending it is a short press and is ignored. Otherwise, if recording, a `STOP_DELAY_MS = 200` ms timer calls `stopAndProcess(false)` (`:780-798`, `:192`). [O]
5. A release watchdog polls every 500 ms (`:188`, `:1251-1276`). If the trigger key is up and no stop is scheduled, it forces `stopAndProcess`. [O]

### 1.2 Recording start (`startRecording`, `src/services/VoiceModeService.js:1336-1482`)
- Session id comes from the press registry, or else `du-node-utils.generateSessionId()`. The format is prefix + 13-digit ms timestamp + 5 random chars (`node_modules/du-node-utils/lib/id.js:150-154`). [O]
- The codec is locked once per session from `UserConfigService.getAudioCodec()` (default `'opus'`) (`:1378`, `src/config/constants.js:153`). [O]
- It emits `recording-tip:show-opening`, then starts the native mic (`MicNativeService.start`) (`:1411-1455`). Native config is `{deviceId, sampleRate:24000, channels:1, codec, bitrate:24000, frameDurationMs:60, framesPerCallback:2}` (`src/services/MicNativeService.js:211-220`). If a specific device fails, it retries once with `default` (`:224-233`). [O]
- `mic:started` reports `frameDurationMs` and `opusPreSkip48k`, which feed the on-disk OGG writer (`:1426-1432`). [O]
- `createRecognitionSession` (`:1514-1661`) builds the session context (§2.4) and creates a `VoiceRecognitionSession`. If a local STT client is active, it attaches it (`:1594-1597`). For a mode switch it replays saved audio chunks, then calls `session.start(...)`. [O]

### 1.3 Audio capture → session
- On each native `onData` event, `handleAudioChunk` (`src/services/VoiceModeService.js:2500-2546`) walks `ev.frames[]`. Every frame is `{data: base64, audioLevel, rawPcm?: base64}`. Each frame is forwarded as audio level to the FloatBar, pushed to `audioChunks`, appended to the streaming OGG file (`OpusDiskWriter`), and passed to `session.sendAudio(audioBuf, pcmBuf)`. **One frame is one Opus packet (60 ms) or one PCM chunk.** [O]
- `VoiceRecognitionSession.sendAudio` (`src/services/VoiceRecognitionService.js:985-1032`) accepts a base64 string, a Buffer, or an ArrayBuffer. It drops frames when the session is terminal or already committed. The first frame flips audioState to STREAMING. It appends to `_sentAudioChunks` and signals the run loop. [O]
- **Linux / renderer fallback:** the AudioWorklet emits Int16 PCM in blocks of `targetBufferSize = 2048` samples, which is 4096 bytes or about 85.3 ms at 24 kHz (`renderer/audio-recorder-processor.js`, minified single line). Those blocks are forwarded raw through `handleRendererAudioChunk` (`src/services/VoiceModeService.js:2114-2124`). [O]

### 1.4 Send run loop (`src/services/VoiceRecognitionService.js:1974-2031`)
Each iteration does this:
- Wait for both `context` and `stt` readiness. `stt` readiness means the transport was acquired with `openSttSession` (`:1794-1816`, `:1829-1866`).
- Send `start` (§2.3) (`:1910-1926`).
- Flush buffered audio, replaying at most the last 45 s after a reconnect (`:1927-1939`, `:641-648`, `src/config/constants.js:180`).
- Stream until committed. Each wait races commit, new audio, and a 200 ms timer (`:1948-1973`, `src/config/constants.js:220`).
- Send `commit`, then wait for `finish`.

`SttSendRunTransportLost` retries the iteration, up to 30 iterations (`src/config/constants.js:222`). [O]

### 1.5 Stop → commit → results
- `stopAndProcess` (`src/services/VoiceModeService.js:2554-2813`) does the following in order:
  - Stops the mic, racing a 5 s timeout (`:2582-2595`).
  - Sets audioState to STOPPED.
  - Runs the accidental-press check. If it trips, it emits a `VoiceCancelledBySystem` error and calls `userCancel()` (`:2612-2635`).
  - Finalizes the OGG file.
  - Calls `commitAndWait({finishTimeoutMs:30000, finishMaxWaitMs:120000})` (`:2646-2649`).
  - Records stats, writes history, emits `transcription-complete`, and calls `session.dispose()`.
  - If the mode was hands-free, custom-instruction, or no-wake, resets the mode to DICTATION (`:2796-2805`). [O]
- `_waitForFinish` resolves on the `Finish` event. It rejects on Error or Closed, on 30 s with no Partial or Transcription activity, or on the absolute 120 s cap (`src/services/VoiceRecognitionService.js:1408-1484`). [O]

### 1.6 Result → insertion
- The server message `computer` carries `{actions:[{type:'insert', value}]}`. Each `insert` action with a non-empty value goes to `insertTextCallback(text, sessionId)` (`src/services/VoiceModeService.js:2846-2853`). That callback calls `NativeService.insertText` (`src/main/index.js:3378-3388`). Debug override: if `debug.testTextEnabled` is set, `debug.testText` replaces the text. [O]
- If insertion fails, a result popup appears near the window centre. Error code 1001 means "focus changed" (`:2858-2878`). Any other failure or exception also falls back to the popup. Non-insert actions are logged as unsupported (`:2905-2908`). `recognition-finish` is always emitted (`:2954`). [O]
- The final inserted text is the concatenation of all `insert` action values in arrival order, with a null/empty value counting as `''`. If no inserts arrived the result is `null` (`src/services/VoiceRecognitionService.js:1530-1539`). This text overwrites `_transcriptionResult.text` (`:384-387`, `:516-519`). [O]
- Native `insertText` returns `{success, data:{errorCode, reason}}` (`src/services/NativeService.js:726-733`). Generic RPC timeout is 30 s (`:697-709`). [O]

---

## 2. Wire protocol

### 2.1 Transport / handshake
- **URL** [O]: `wss://www.genspark.ai/api/voice-realtime/ws/flow?t={time}&gs-request-id={request_id}` (`src/config/EnvProvider.js:213`). An alternate env uses `www.coswift.ai` (`:291`).
  - `{time}` is unix **seconds** (`:1281-1282`).
  - `{request_id}` is the per-physical-connection `connectionId` (a new `generateSessionId()` on each connect attempt) (`src/services/flow/MultiplexClient.js:688-689`).
  - Unknown placeholders become `''` (`src/config/EnvProvider.js:1260-1293`).
- **Headers** (`src/services/flow/flowWsAuth.js:27-59`) [O]:
  - `GS-Request-Id: <connectionId>`
  - `GS-Client-Id: <device CUID>`
  - `GS-Version: <appVersion>`
  - `GS-Channel: <channelName>`
  - `GS-AppId: <appId>`
  - `User-Agent: <custom UA>`
  - `GS-Distribution` (only if a distributionId exists)
  - `GS-Genspark-Auth: apiAuth.generateHeaderFromURL('GET', wsURL, clientId, '', 0, 2)`. The fallback literal is `'GS-2-abc'`. The v2 signature covers method + path?query + ak + clientId + timestamp with an empty payload, and its format is `gs-v2-{ak}-{sig}-{ts}` (`src/utils/ApiAuth.js:85-118`, `:158-168`, `:183-192`).
  - `Cookie: session_id=<sessionId>` (only when logged in). Header names are in `src/utils/HttpHeaders.js:28-56`.
- No login session means connect is refused with `AuthFailed403` (`MultiplexClient.js:677-680`). HTTP 403 on upgrade maps to `AuthFailed403`, and any other status maps to `HttpStatusError` (`src/services/flow/flowConnect.js:184-197`). [O]
- Handshake [O]: open the WS with a 5 s timeout (`constants.js:249`). The server then sends a connection-level `welcome` with `{ts, protocol}` within 12 s (`constants.js:247`, `MultiplexClient.js:970-981`). `protocol` should be `'flow_tlv_v2'` (`src/services/flow/flowProtocol.js:12`); a mismatch is only logged. Once welcome arrives the connection is ready, and the client immediately sends `ping {timestamp: Date.now() ms}` (`MultiplexClient.js:894-911`, `:1004-1021`).
- **Keepalive** [O]: ping every 3 s while any session is active, otherwise every 5 s (`constants.js:238-240`). The inbound-silence limit is `T_conn = max(ping×3 + 2000, 10000)`, i.e. 11 s busy and 17 s idle (`constants.js:258-262`). Exceeding it marks every session lost, disconnects, and arms backoff (`MultiplexClient.js:586-600`).
- **Reconnect backoff** [O] (`MultiplexClient.js:642-670`): attempts 1–3 wait a fixed 1000 ms. For attempt n > 3 the ceiling is `min(1000 × 2^(n−3), 30000)`, and the delay is drawn uniformly as an integer in `[0, ceiling]` (full jitter).
- A single physical WS is shared by every business session, keyed by a session id (`sid`) (`MultiplexClient.js:949-968`). The STT `sid` is the voice `sessionId`. Reconnect attempts use `${sessionId}_r${n}` (`src/services/VoiceRecognitionService.js:558-560`). [O]

### 2.2 Framing
**Outer TLV** (`src/utils/BinaryTLV.js`) [O]:
- Header layout: `[type u32 LE][length u32 LE][payload length bytes]`. `TLV_HEADER_SIZE = 8` (`:42`).
- Types (`:24-40`):

  | Name | Value | Meaning |
  |---|---|---|
  | `AUDIO` | 1 | audio bytes |
  | `JSON` | 2 | plain UTF-8 JSON |
  | `JSON_GZIP` | 3 | gzipped JSON |
  | `DIAG_BLOB` | 4 | netdiag only |

- `DEFAULT_MAX_TLV_FRAME_LEN = 16*1024*1024` = 16 777 216 (`:44`).

**Flow value inside the TLV payload** (`src/services/flow/flowTlv.js:1-58`) [O]:
- Layout: `[sid_len u16 LE][sid UTF-8, ≤64 bytes][body]`. `FLOW_MAX_SID_LEN = 64` (`flowProtocol.js:13`).
- For AUDIO the body is raw codec bytes, one Opus packet or one PCM chunk per frame (`flowTlv.js:44-47`).
- For JSON the body is `{"name": <string>, "payload": <object>}` (`flowProtocol.js:63-68`). It is gzipped (type 3) when the UTF-8 body is **≥ 4096** bytes (`flowTlv.js:21`, `:48-58`). `AUDIO.JSON_GZIP_THRESHOLD = 10 KiB` (`constants.js:165`) is **not** used by the flow path.
- `buildFlowSessionValue` throws `sid too long: N max:64` (`flowTlv.js:24-26`).
- Connection-level messages (welcome, ping, pong, connection error) use an **empty sid** (`sid_len = 0`) (`MultiplexClient.js:1010`, `:960-962`).

**Inbound decoding** [O]:
- `MultiplexClient._handleMessage` concatenates Buffer, ArrayBuffer, or Buffer[] input. It feeds a single persistent `FlowTlvStreamDecoder`, so one WS message may hold several TLVs or a partial one (`MultiplexClient.js:912-948`).
- A decoder throw is only logged, and the frame is dropped (`:932-939`). The decoder's buffered bytes are kept as-is, so a frame with an oversized length keeps throwing on every later feed until reset. [I] This follows from the code; it is not documented anywhere.
- Inbound AUDIO is ignored (`:950-953`).
- An envelope whose sid is non-empty but unknown is logged as an orphan (`:963-967`).

### 2.3 Messages (client → server)
Every business message is `name:'forward'` with the v1-style payload `{type, ...}` (`src/services/flow/stt/SttSession.js`) [O]:

| Envelope `name` | payload | When |
|---|---|---|
| `init` | `{target:'stt', audio_source:'live'\|'file', audio_format:{...}, stt_option?}` | As soon as the STT session is opened. Sent at most once per physical connection (`SttSession.js:68-87`, `:313-323`). `stt_option` exists only through the dogfood debug override (`stt_provider`, `post_process`) (`:90-96`; `sttDebugConfig.js:36-80`). |
| `forward` | `{type:'start', context:{...}}` | After context capture is ready (§2.4) (`:100-111`) |
| AUDIO TLV | raw packet | streaming (`:115-120`) |
| `forward` | `{type:'commit', data:{}}` | stop (`:124-134`) |
| `forward` | `{type:'cancel', data:{}}` | user cancel. Afterwards the client waits 100 ms before closing (`VoiceRecognitionService.js:1291-1326`). |
| `forward` | `{type:'feedback', data:{lost, content}}` | error close. VMS sends `lost=1, content='error_<code>'` (`VoiceModeService.js:2764-2767`). |
| `forward` | `{type:'close', reason?, error_code?, error_message?}` | on session dispose; the default reason is `'release'` (`SttSession.js:161-193`) |
| `ping` (sid '') | `{timestamp}` | keepalive |

`audio_format` (`VoiceModeService.js:1564-1573`) [O]:
`{encoding:'opus'|'pcm', sample_rate:24000, channels:1, frame_duration_ms:60, opus_frame_duration_ms:60, opus_pre_skip_48k:312}`. The two `opus_*` fields are present only when the encoding is opus. The fallback default when a context lacks a format is `{encoding:'pcm', sample_rate:24000, channels:1}` (`VoiceRecognitionService.js:33`).

### 2.4 `start.context` payload (`src/services/VoiceRecognitionService.js:929-962`)
The context object is built in steps [O]:
- Start from the session context, minus `contextService`, `auth`, `overrideApp*`, `translateLanguage`/`translate_language`, `language_settings`, `spoken_languages`, `language`, `locale`, `audioFormat`, and `micDevice`. This base is included only if captured context is wanted.
- Then add, each only when present:
  - `language`, with `locale ?? language`
  - `language_settings`
  - `spoken_languages` (only if non-empty)
  - `translate_language`
  - `user_id`, `user_email`, `session_token` (if `auth`)
  - `recent_contexts` and `user_dictionary` (only with captured context)
- Then always add `audio_format`, `audio_source`, and `mic_device?`.
- Finally `formatLevel` (0 = normal, 1 = AI polish) is recomputed from `voiceInputMode === 'polish'` (`:924-928`, `src/services/types/VoiceContext.js:12-13`).
- When commit happens before context capture finishes, `start` is sent *without* captured context (`:1132-1137`, `:1910-1916`).
- The `sessionId` inside the context is replaced with the current flow request id (`:561-569`).

Notable base fields from VMS (`VoiceModeService.js:1535-1578`):
- `sessionId`, `language`, `locale`, `enableAIPolish:true`, `formatLevel`
- `os:{type,version}`, `app:{version}`
- `mode`, `sessionType` (`'fresh'|'mode-switch'`)
- `wants_partial_results` (int, §4.1)
- `customInstruction:{instruction,name}|null`, `enableSpeedMode?`

Captured context adds:
- `appBundleId`, `appName`, `screenshot` (base64 PNG, only if `enableScreenshotInContext`)
- `cursorState{isEditable, hasCursor, hasSelection, selectedText, beforeText, afterText, url, window*, element*, windowCenterX/Y, debugInfo}`
- `audioState?` (`VoiceRecognitionService.js:814-847`)

`recent_contexts` items are `{session_id, timestamp, app, selected, before, after, result, mode, lang, after_input_before?, after_input_after?}` (`src/services/HistoryService/HistoryService.js:1293-1316`). `user_dictionary` holds the trimmed-non-empty dictionary words (`VoiceRecognitionService.js:906-923`). [O]

### 2.5 Messages (server → client)
- **Connection level** (sid ''): `welcome{ts,protocol}`, `pong{timestamp}`, `error{msg,error_code}` (`flowProtocol.js:25-62`). A connection `error` tears down the whole socket and every session (`MultiplexClient.js:986-994`). [O]
- **Session level:** `init_ack{ok,target,audio_source,audio_format,stt_option}` is only logged and emitted (`SttSession.js:266-270`). Session `error{msg,error_code}` becomes `VoiceRecognitionFailed` (`:271-276`). `forward` carries `{type, data}` and is dispatched by `_handleServerMessage` (`VoiceRecognitionService.js:246-293`) [O]:

| `type` | `data` fields used | Effect |
|---|---|---|
| `welcome` | `ts` | timing only |
| `transcription_delta` | `text` | **Cumulative** partial text, not incremental (`VoiceModeService.js:1723-1725`). Emits Partial. |
| `transcription_complete` | `text, language, duration, confidence` | Sets `asr`, state COMPLETED, emits Transcription (`:303-344`) |
| `computer` | `actions[] {type, value, coordinate?}`, `debug_user_prompt?` | Insert actions (§1.6) (`:364-395`). Ignored when quota is exceeded. |
| `gemini_processing_complete` | `task, success, result, error` | Emits GeminiComplete |
| `whisper_transcription` | — | debug log only |
| `finish` | `has_voice, error_code?, error_msg?` | Terminal (`:454-527`). `hasVoice` is true if any computer action arrived, else `has_voice`. |
| `error` | `code` (string), `msg` | Fatal. State becomes ERROR then CANCELLED; `code === '7001'` (QuotaExceeded, compared as a string) sets the quota flag (`:421-446`). |
| `debug` | `category, info` | `category === 'session_finish'` logs `info` |
| `pong` | `timestamp` | RTT = `now − timestamp` |
| `usage` | `lifetime{total_words,total_duration_seconds}` | Used for stats (`VoiceModeService.js:2670-2674`) |

### 2.6 Retry / reconnect rules (`src/services/VoiceRecognitionService.js:1590-1609`)
`_canRetrySttTransport(code)` returns false in these cases [O]:
- a close message was already sent
- the session is terminal or cancelled
- the run-loop checkpoint fails
- `4000 ≤ code < 5000`

In practice it is always called with 1006, so only the first three cases matter. Constants: `CONNECT_RETRY_BUDGET` and `RECONNECT_BUDGET` are both 60 s (`constants.js:199-205`).

---

## 3. Audio formats & containers

### 3.1 Native mic (macOS/Windows) [O]
24 000 Hz, mono, Opus at 24 kbps, 60 ms frames, with 2 frames per callback giving a 120 ms cadence (`src/services/MicNativeService.js:65-71`). Pre-skip fallback is 312 samples at 48 kHz (156 at 24 kHz lookahead) (`constants.js:158-163`). With dual-stream, raw PCM can travel alongside each packet as `frame.rawPcm` (`VoiceModeService.js:2536-2540`).

### 3.2 Renderer AudioWorklet (`renderer/audio-recorder-processor.js`) [O]
- `getUserMedia` constraints: `channelCount 1`, `sampleRate 24000`, `sampleSize 16`, with echo cancellation, noise suppression, and auto gain all **false** (`src/renderer/AudioRecorder.js:97-122`). The AudioContext runs at 24 kHz, or at 48 kHz when mixing system audio (`:145-146`).
- Float-to-Int16 conversion clamps to [-1, 1], multiplies negatives by 32768 and positives by 32767, and truncates when storing into the Int16Array.
- When `|ratio − 1| > 0.001` it resamples by linear interpolation. The ratio is `contextRate/outputRate`, and the fractional position carries across blocks.
- PCM accumulates in an 8192-sample ring. Every time ≥ 2048 samples are buffered it posts `{type:'audio-data', data:Int16Array(2048), timestamp}`.
- Level is `min(1, RMS×5)`. It sends the maximum level seen in each interval as `{type:'audio-level', level, timestamp}` every 500 ms.

### 3.3 WAV (`src/renderer/WavEncoder.js:19-60`) [O]
A 44-byte canonical RIFF header (PCM fmt=1), followed by LE int16 samples.

### 3.4 Ogg/Opus
**Pages** (`src/utils/OggOpusWriter.js:120-152`) [O]:
- Each page holds exactly one packet.
- Lacing values are 255 repeated, then the remainder; a remainder of 0 is still emitted for an exact multiple of 255.
- Header: version 0; flags BOS=0x02, EOS=0x04; granule as u64 LE; serial = random u32; page sequence numbers.
- CRC is Ogg CRC-32 with polynomial 0x04C11DB7, init 0, no reflection, no final xor, computed over the page with the CRC field zeroed (`:163-193`).

**OpusHead** (19 bytes) (`:70-80`) [O]: `'OpusHead'`, version 1, channels, preSkip u16, inputRate u32, gain 0, mapping family 0.

**OpusTags** (`:87-99`) [O]: vendor `'genspark-flow'` and 0 comments.

**Batch `buildOggOpusFile`** (`:40-63`) [O]: frameDurationMs defaults to **120**. The granule starts at preSkip and increases by `round(48000·ms/1000)` per packet. The last page gets EOS.

**Streaming writer** (`src/utils/OggOpusStreamWriter.js`) [O]:
- The granule starts at **0, not preSkip**, unlike the batch writer, and increases by `frameSamples48k` per packet (`:187-190`, `:211-222`).
- Header pages are written lazily before the first packet.
- `end()` sets the EOS bit on the last audio page in place and recomputes its CRC. If no packets were written it emits headers only (`:108-138`, `:330-348`).
- `open()` resumes an existing file: it scans the last 64 KiB for pages, truncates any trailing garbage, and either strips EOS or drops an empty EOS page (`:227-262`).
- The default frameDuration is 60, the vendor is `genspark-flow`, and the default preSkip is 312 (`:183-187`).

**Reader** (`src/utils/OggOpusReader.js:24-89`) [O]:
- Throws on a missing `OggS`. A truncated page ends parsing quietly.
- The BOS page with `OpusHead` and size ≥ 19 supplies channels (byte 9), preSkip (u16 at 10), and rate (u32 at 12).
- Non-BOS pages that start with `OpusTags` are skipped. Every other non-empty non-BOS page counts as one frame.
- `frameDurationMs = round((g2−g1)/48)`, taken from the first two audio pages that have a granule > 0.
- `info` is null if no OpusHead was found.
- `isOggFile` checks for a `OggS` prefix and `isWavFile` for `RIFF`, both on buffers of ≥ 4 bytes.

---

## 4. Pure functions — exact specs (for Dart port / differential tests)

### 4.1 `src/services/dictationMiddleResultGate.js`
- Constant `MIDDLE_RESULT_MODES = {'dictation','hands-free-no-wake','hands-free','custom-instruction'}` (`:16`).
- `shouldShowDictationMiddleResult({mode, screenQueryActive, settingEnabled}) → bool` (`:17-25`). Checks run in order:
  1. `!settingEnabled` → false
  2. `screenQueryActive` truthy → false
  3. otherwise → `MIDDLE_RESULT_MODES.has(mode)`
  These are JS truthiness tests, so `undefined` counts as falsy.
- `enum WantsPartialResults { UNKNOWN=-1, OFF=0, ON=1 }` (`:33-41`). The TS enum also has a reverse mapping.
- `wantsPartialResultsWireValue(params) → 1|0` (`:53-60`): returns ON if `screenQueryActive`, even when the setting is disabled. Otherwise it returns ON if `shouldShowDictationMiddleResult(params)`, else OFF. It never returns -1.

### 4.2 `src/utils/transcriptText.js`
- Exports: `HALLUCINATION_SPEAKER = 'Hallucination'` (`:36`), `resolveSegmentSpeaker`, `hasExportableTranscript`, `buildTranscriptTxt`, `buildTranscriptSrt`.
- `coerceMs(ms)` (`:42-48`): if `ms` is a number use it, else `Number(ms)`. A non-finite value gives 0. Otherwise the result is `max(0, trunc(v))`. Edge cases:
  - `Number(null)` = 0
  - `Number('')` = 0
  - `Number('12.9')` → 12
  - `undefined` → NaN → 0
- `formatHms(s)` gives `HH:MM:SS`, zero-padded to 2 digits. Hours can exceed 2 digits with no clamping (`:50-56`).
- `txtTimestamp(ms) = formatHms(floor((coerceMs(ms)+500)/1000))`, which rounds half-up (2500 → `00:00:03`, 1499 → `00:00:01`) (`:58-60`).
- `srtClock(ms) = formatHms(floor(v/1000)) + ',' + pad3(v % 1000)` (`:62-65`).
- `resolveSegmentSpeaker(raw, index, aliasMap)` (`:71-81`): `rawLabel = raw ?? ''` and `map = aliasMap ?? {}`. For each key in `['__index__'+index, rawLabel]`, take `(map[key] ?? '').trim()` and return it if non-empty. Otherwise return `rawLabel`, untrimmed. When `rawLabel = ''`, the second lookup is `map['']`.
- `isExportable(seg)` (`:83-91`) is false when:
  - the segment is falsy
  - `(seg.speaker ?? '').trim() === 'Hallucination'` (case-sensitive)
  - `(seg.text ?? '').trim()` is empty
- `hasExportableTranscript(segs)` is `(segs ?? []).some(isExportable)` (`:97-99`).
- `buildTranscriptTxt(segments, aliasMap, withTimestamps, withSpeakers)` (`:107-129`): iterates the **unfiltered** list, with index `i` being the original position. For each exportable segment it builds a line:
  - prefix `[HH:MM:SS] ` if `withTimestamps`
  - then `name + ': '` if `withSpeakers` and the resolved name is non-empty
  - then the trimmed text
  Lines are joined with `\n`, then trailing whitespace is stripped with `/\s+$/`.
- `buildTranscriptSrt(segments, aliasMap, withSpeakers)` (`:135-153`): emits a block `${cue}\n${srtClock(start)} --> ${srtClock(end)}\n${body}\n` for each exportable segment. The cue counter starts at 1 and increments only on emitted cues. `body` is `name: text` when `withSpeakers` and a name exists. Blocks are joined with `\n`, so blocks are separated by a blank line, and then right-trimmed.

### 4.3 `src/utils/contextFormatter.js`
- Only export: `formatContextForDisplay(context, sessionId) → string` (`:45-94`).
- `escapeSpecialChars`: falsy → `''`; replaces `\n`→`\\n`, `\t`→`\\t`, `\r`→`\\r`, in that order (`:13-20`).
- `truncateText(text, max)` (`:28-38`):
  1. falsy → `'null'`
  2. trim; if empty → `'null'`
  3. escape (after trimming)
  4. if the escaped length ≤ max, return it; else return `substring(0,max) + '...'`
  Length is in UTF-16 code units and is measured on the escaped string.
- Output lines, in order:
  1. `Session ID: X`, only if `context.sessionId || sessionId` is truthy
  2. `App: ${appName||'null'}`
  3. `Bundle ID: ${appBundleId||'null'}`
  4. If `cursorState` is present:
     - `Editable: Yes|No|null`, `Has Cursor: ...`, `Has Selection: ...`. These are strict `=== true` / `=== false` tests, and anything else prints `null`.
     - `Selected: trunc(selectedText,50)`, `Before: trunc(beforeText,50)`, `After: trunc(afterText,50)`
     - `Window Center: (${windowCenterX ?? 'null'}, ${windowCenterY ?? 'null'})`. Uses `??`, so 0 is kept.
     - the raw `debugInfo` line, if truthy
  5. If `cursorState` is absent: `Cursor State: null`
  6. If `transcriptionText` is truthy: `\nTranscription (len=${raw.length}): ${trunc(...,200)}`. `len` is the raw untrimmed length.
  7. If `finalInsertedText` is truthy: `\nFinal Insert (len=N): ${trunc(...,200)}`
  All lines are joined with `\n`, and the leading `\n` in items 6 and 7 produces blank lines.

### 4.4 `src/utils/BinaryTLV.js`
- Exports: `BinaryType{AUDIO:1, JSON:2, JSON_GZIP:3, DIAG_BLOB:4}`, `TLV_HEADER_SIZE=8`, `DEFAULT_MAX_TLV_FRAME_LEN=16777216`, `buildTLVFrame`, `buildJsonTLVFrame`, `parseTLVFrame`, `TlvStreamDecoder`.
- `buildTLVFrame(type, payload)` gives `u32le(type) ‖ u32le(payload.length) ‖ payload` (`:55-61`). `writeUInt32LE` throws a RangeError for type outside [0, 2^32−1].
- `buildJsonTLVFrame(json, gzipThreshold)` (`:70-77`): computes UTF-8 bytes, and if `bytes.length >= gzipThreshold` produces type 3 with `zlib.gzipSync` at default level; otherwise type 2. A threshold of 0 always compresses. Gzip output is not byte-stable across zlib implementations, so differential tests should compare after gunzip. [I]
- `parseTLVFrame(frame)` (`:84-95`): returns null if `len < 8` or `len < 8 + declaredLength`. Otherwise returns `{type, payload: frame[8 : 8+length]}`. **Trailing bytes are ignored** and there is no max-length check.
- `TlvStreamDecoder(maxFrameLen = 16 MiB)` (`:100-129`):
  - `feed(data)` appends data if non-empty, then loops while the buffer holds ≥ 8 bytes. It reads the type and length. If `length > maxFrameLen` it **throws** `Error('TLV frame length ${length} exceeds max ${max}')`. If the buffer has fewer than `8+length` bytes it breaks. Otherwise it emits `{type, payload}` and consumes the bytes.
  - It returns the frames emitted *during this call*. Frames found before a throw in the same call are lost, because the throw prevents the return value.
  - The buffer is not cleared on throw. Every later `feed` re-throws until a new decoder is built.
  - `length == maxFrameLen` is allowed.
  - Zero-length frames are valid and yield an empty payload.
  - `pendingBytes()` returns the buffered byte count.
- Flow layer (`src/services/flow/flowTlv.js`):
  - `parseFlowSessionValue(v)`: null if `len < 2`, or `sidLen > 64`, or `len < 2+sidLen`. Otherwise returns `{sessionId: utf8 or '' when sidLen==0, body}`.
  - `parseFlowTlvPayload(type, value)`:
    - AUDIO → `{kind:'audio', type, sessionId, body}`
    - JSON or JSON_GZIP → gunzip if needed (null on failure), JSON.parse (null on failure), then `parseMessage`. That requires the object's `name` to be a string; `payload` falls back to `{}` when it is not a truthy object. Arrays pass this check because typeof is 'object'. The result is `{kind:'envelope', type, envelope:{sid, name, payload}}`.
    - any other type, including DIAG_BLOB → null
  - `FlowTlvStreamDecoder.feed` silently drops frames that parse to null (`:123-141`).
  - `parseFlowFrame(frame)` is the non-streaming equivalent (`:143-181`).

### 4.5 `src/services/TextOperationStrategy.js`
- Only export: `loadRemoteConfig()` (`:275-289`). It pushes the local or cached config to native, fetches remote, pushes again with retry (3 attempts, 3 s apart, `:235-269`), and then refreshes every 24 h (`:156`).
- Local default config (`:45-73`):
  - `version: 0`
  - `rules.defaults = {insertMethod:'clipboard', selectMethod:'none', verifyMode:'auto', verifyFallback:'success'}`
  - `level0` through `level3` = `{}`
  - `browserBundleIds` = Chrome, Safari, Edge, Chromium, Brave, Vivaldi, Opera, `ai.mainfunc.genspark.browser.beta`, `com.openai.atlas`
  - `postInsertDelayMs: 5000`
- Validation (`:119-152`): allowed values are `insertMethod ∈ {clipboard,keyboard}`, `selectMethod ∈ {clipboard,ax,none}`, `verifyMode ∈ {auto,skip}`, `verifyFallback ∈ {success,fail}`. `validateOptions(raw)` works like this:
  - Returns null if raw is not a truthy object.
  - Keeps only the known fields whose value is a string in the allowed set; undefined fields are skipped silently, invalid ones are skipped with a warning.
  - Returns null if nothing survives.
- Merge, in `fetchRemoteConfig` (`:158-234`):
  1. Needs HTTP ok, `json.status === 0`, and `json.data.speakly_config` as an object.
  2. Applies only if `remote.version` (a number, else 0) is strictly greater than the local version (a number, else 0).
  3. Sets `config.version = remote`.
  4. `remote.rules.default` (**singular key on the wire**, while the local key is `defaults`) is validated and shallow-merged into `rules.defaults`.
  5. For each `level0..3`, every entry is validated and stored under `ruleKey.toLowerCase()`, merged into the existing level map without replacing it.
  6. `browserBundleIds`, if an array, is replaced by its string elements only.
  7. `postInsertDelayMs` is taken if it is a number ≥ 0.
  8. The result is cached to DeviceConfig `cache/textOperationConfig`.
  9. `mobile_app` is saved separately.
- Native consumes the config through `setTextOperationConfig(config)` (`src/services/NativeService.js:1246-1249`). The meanings of the levels and of `verifyMode` are native-side. [I] Likely per-app or per-role override tiers, but this is not visible in JS.

### 4.6 Other small predicates
- `isFieldResetCapture(before, after, captured)` (`src/services/EditFieldReset.js:4-11`): `collapse(s) = s.replace(/\s+/g,' ').trim()`. Returns true if `collapse(captured) === ''`, or if `collapse(captured) === collapse(before + after)`. The concatenation has no separator.
- `isBlankSelection(text)` (`src/main/selectionBlank.js:21-24`): tests `/^[\s\u0085​‌‍⁠]*$/u`, so the empty string returns true. JS `\s` covers Unicode White_Space plus U+FEFF.
- `flowConnTimeoutMs(p) = max(p*3+2000, 10000)` (`src/config/constants.js:258-262`).
- Reconnect delay: see §2.1.
- `getFinalInsertedText`: see §1.6.
- `isAccidentalKeyPress` (`VoiceModeService.js:4829-4848`): with `kp = released−pressed` (0 if either timestamp is 0), `life` = ms since the session object was created, and `T = 700`, the press is accidental when `(kp > 0 && kp < T) || life < T`.

---

## 5. Modes & state machines

### 5.1 Modes (`src/services/VoiceModeService.js:113-120`) [O]

| Mode | Trigger | Interaction | Notes |
|---|---|---|---|
| `dictation` | Fn/trigger hold ≥ 10 ms | hold-to-talk, release + 200 ms stops | default mode |
| `hands-free` | combo hotkey or FloatBar click | toggle; a second press stops (+200 ms) | Combo overrides pending dictation timers. Switching from another mode keeps the audio (`:810-857`). |
| `hands-free-no-wake` | hotkey / mouse | toggle; UI ✓ confirms, ✗ cancels with an Undo option | Cancel persists audio as a `dismissed` history row. Undo re-runs recognition from disk through `retryRecognition` (`:3134-3262`). |
| `custom-instruction` | `custom_instruction_<id>` hold | hold-to-talk. Selected text is captured within a 100 ms race. The instruction `{instruction,name}` is sent as `context.customInstruction`. | This is the "command/edit" mode. A re-press guard of 350 ms applies (`:94`, `:4468-4606`). There is also a non-voice "Mode 1" HTTP path through `getCustomInstructionURL()` with `{selected_text, style_description, command_name}` (`:4736-4771`). |
| `screen-query` | hotkey hold (allowlisted users only) | Screenshot of the cursor's display, then ASR. The final text is `Transcription.asr` or the last cumulative delta, with a 5 s fallback timeout (`:3496-3531`). Then an agent SSE call; the result is inserted or shown on a buddy card. | Always gets partials (§4.1). Context estimate: 1600 tokens per image, reset at 120k, memory idle 10 min (`:98-100`). |
| Ask Genspark | dictation double-press within 300 ms | opens a window; no recording | requires agent mode (`:721-747`) |
| `translation` | — | — | Appears only in VR telemetry switches (`VoiceRecognitionService.js:333`, `:758`). It is not in the enum. Live/selection translate are separate subsystems (TranslationManager). [O] |

After any session ends, hands-free, custom-instruction, and no-wake revert to dictation (`:2796-2805`, `:1029-1034`). [O]

### 5.2 `VoiceRecognitionSession` states (`src/types/recording.js:16-54`) [O]
- RecognitionState: `idle → preparing (start) → connecting (_connect) → ready (transport ready) → recognizing (commitAudio) → completed (transcription_complete | finish ok)`.
- `reconnecting` is entered on transport loss and restores the previous state, or `recognizing`/`ready`, afterwards (`VoiceRecognitionService.js:1610-1622`).
- Terminal states are `completed`, `cancelled` (userCancel, server `error`), `error` (finish error, closeAndFeedback), and `destroyed` (dispose) (`:189-194`). Server `error` passes ERROR → CANCELLED.
- AudioState: `idle → initializing (start) → streaming (first frame) → stopped`.
- UI states: `opening, recording, thinking, cancelled, notice, error, error-with-retry, pill, pill-expanded` (`src/types/recording.js:63-79`).

### 5.3 Timeouts & limits [O]

| Item | Value | Ref |
|---|---|---|
| Hold threshold / double-press | 10 ms / 300 ms | `VoiceModeService.js:187`, `:191` |
| Stop delay after release | 200 ms | `:192` |
| Min audio (accidental) | 700 ms | `:193` |
| Release watchdog | 500 ms | `:188` |
| Mute delay / unmute-sound delay | 500 / 100 ms | `:195-196` |
| Mic stop timeout | 5 s | `:2586-2590` |
| Context capture | 10 s total. Active-app probe 500 ms; getCursorState 3 s; skipped for terminals (Terminal, iTerm2, Warp, Hyper, WezTerm, kitty, Alacritty). | `VoiceRecognitionService.js:799`; `ContextService.js:16-24`, `:42-70` |
| Finish idle / absolute | 30 s / 120 s | `constants.js:171-173` |
| Replay lookback | 45 s → `ceil(45000/60)=750` frames | `constants.js:180`; `VoiceRecognitionService.js:638-640` |
| Send-run iterations | 30 | `constants.js:222` |
| Local STT PCM window / interim | 60 s (2 880 000 B) / 1000 ms | `VoiceRecognitionService.js:135`; `constants.js:218` |
| Native RPC timeout | 30 s | `NativeService.js:697-709` |
| Max recording duration | **none found** for dictation. [O]: grep for max-duration/max-record found nothing in services/main. | — |

### 5.4 `IdleHardStopController` (meeting-notes / live-translate only, not dictation) (`src/services/IdleHardStopController.js`) [O]
- States: `idle`, `armed`, `card-shown`. `tickMs` defaults to 1000 (`:31`). Escalation is `IDLE_HARD_STOP.ESCALATION_MS = 5 min` and the card countdown is 30 s (`constants.js:66-70`).
- `tier1Fired(flow)`: ignored if disposed, `card-shown`, or already `armed`. The clock anchors at the first fire. Otherwise it sets the flow and arms (`:46-63`).
- `_arm`: clears the tick, sets state `armed`, elapsed 0, emits `armed{flow, escalationMs}`, and starts an interval. Each tick adds a **fixed** `tickMs`, so sleep time is excluded. When elapsed reaches escalationMs it shows the card (`:122-138`).
- `activeEvent()`: re-arms only when `armed` (`:69-74`). It never cancels.
- `activityReturned`, `pause`, `errorSuspend`, `sessionStopped` → `_cancel(reason)` with the reasons `activity`, `paused`, `error`, `session-stopped`. `_cancel` is a no-op when idle. It emits `cancelled{flow, reason, state}` and calls `onHideCard(flow, cause)` only if the state was `card-shown` (`:150-167`).
- `userKeepRecording()` (only in card-shown): emits `keep_recording`, then re-arms (`:92-98`).
- `userStopNow` / `countdownExpired()` (only in card-shown): `_autoStop('user-stop-now' | 'countdown-expired')`. That sets idle, emits `auto_stopped`, and calls `onAutoStop` (`:100-112`, `:168-179`).
- `dispose()` is idempotent: `sessionStopped()` then disposed (`:114-120`).
- Callback and telemetry exceptions are swallowed.

---

## 6. Text insertion strategy (summary)
- JS hands `{text, sessionId}` to native `insertText` (`src/services/NativeService.js:726`). [O]
- The native side resolves `insertMethod` (`clipboard` = paste vs `keyboard` = typed keystrokes), `selectMethod`, and verification using the pushed `TextOperationStrategy` config (`src/services/TextOperationStrategy.js:45-73`). [O]
- Clipboard save/restore and the paste keystroke are implemented in native code and are **not visible in JS**. [I] `postInsertDelayMs = 5000` most likely controls the native post-insert AX capture, which fires `onPostInsertCursorContext` (`NativeService.js:451-455`).
- Selection capture through Ctrl/Cmd+C is deliberately disabled (`selectMethod:'none'`) until the server whitelist arrives, to avoid sending ^C to terminals (`TextOperationStrategy.js:47-50`, `:276-280`). [O]

---

## 7. Local (on-device) STT — dogfood
- If `LocalSttManager.getActiveClient()` returns a client, the session never opens the flow transport. PCM is buffered in a sliding 60 s window and decoded at commit. A successful decode produces a synthetic `insert` action, then a `Finish` with `hasVoice = text.length > 0` (`src/services/VoiceRecognitionService.js:782-789`, `:1033-1042`, `:1222-1272`). [O]
- Interim results come from re-decoding the whole buffer every 1 s, only for engines that support interim and only when new PCM has arrived (`:1050-1099`). [O]
- The worker is an Electron utilityProcess running sherpa-onnx-node (`src/worker/localSttWorker.js:43-68`). Its messages are [O]:
  - `init{id, payload:{engine, modelDir, modelFiles, language='auto', numThreads=4}}` → `ready`
  - `decode{id, payload:{pcm: Int16 bytes, sampleRate}}` → `result{text, lang, inferenceMs}`
  - otherwise `error{id, message}`
- Engines: senseVoice (the default, with ITN on), whisper, dolphin, paraformer, qwen3Asr, nemo transducer (`src/worker/localSttWorkerCore.js:27-72`). PCM is converted as `int16/32768` (`:119-125`). For qwen3Asr, `_cleanText` strips everything up to and including `<asr_text>`, then trims (`:148-155`). [O]
- IPC channels: `localAsr:getStatus`, `:setEnabled`, `:startDownload(modelKey)`, `:cancelDownload`, and the push channel `localAsr:status` (`src/main/LocalAsrIpc.js:53-75`). [O]

---

## 8. Open questions / not determinable statically
- The native insertion internals (clipboard restore timing, keystroke synthesis) and the semantics of the level0–3 rules. [I]
- The server-side meaning of `wants_partial_results`, `formatLevel`, and `enableSpeedMode`; only the client-side emission is observed.
- The ack/flow-control semantics of the `init_ack.ok=false` path: the client ignores `ok` (`SttSession.js:266-270`). [O]
