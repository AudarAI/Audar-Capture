# 03 — Auth, Network, Backend API, Storage, Updates, Telemetry/Privacy

Target: Genspark Speakly v1.5.4809 (macOS, Electron). Source root for all citations: `/tmp/rea/asar/dist/src/`.
Legend: **[O]** = observed directly in code; **[I]** = inferred (reasoned from code, not directly proven).
Secrets are redacted as `<REDACTED>`.

---

## 0. Environment / base URLs

- Three environments: Prod (`https://www.genspark.ai`), Dev (`https://www.coswift.ai`), Localhost (`GS_SERVER`/`GS_WEB`, default `http://localhost:3000`). **[O]** `config/EnvProvider.js:111-113`, `:169-247`, `:248-325`, `:326-375`.
- Packaged builds select Prod; unpackaged or `NODE_ENV=development` selects Localhost; `APP_ENV=prod|dev|localhost` overrides. **[O]** `config/EnvProvider.js:523-549`.
- Login "endpoint" regions: `default` and `wwj` (Japan); `wwj` rewrites every host string `www.genspark.ai -> wwj.genspark.ai` (dev: `www.coswift.ai -> wwj.coswift.ai`) by recursive string split/join over the config object. **[O]** `config/LoginEndpoints.js:7-10`, `config/EnvProvider.js:596-617`, `:1448-1451`.
- `wwj` is SSO-only: available methods `['sso','browser','qr']` vs consumer `['qr','browser','other']`. **[O]** `config/loginMethods.js:4-11`; enforced in `services/AuthService.js:460-469`.
- package.json `config.backendURL` / `config.wsPath` do not appear to be read anywhere; all URLs come from EnvProvider tables. **[I]** (grep for `backendURL` finds only a local variable in `main/index.js:3232`).
- `<userData>/test_config.json` may override `appVersion` (must match `^\d+\.\d+\.\d+`), which then flows into GS-Version and the update check. **[O]** `config/EnvProvider.js:493-519`.
- Deep link scheme is hard-coded `gensparkspeakly://`. **[O]** `config/EnvProvider.js:1189-1191`.
- Placeholder expansion `replacePlaceholders` replaces every `{name}` from options, falling back to built-ins: `time`=unix seconds, `timestamp`=ms, `os`=`mac|win|linux|<platform>`, `arch`=`process.arch`, `request_id`=random session id; unknown → `''`. **[O]** `config/EnvProvider.js:1260-1294`, `:1300-1318`.

---

## 1. Login flows

All flows end with the same artifact: a **`session_id` cookie value** (opaque string). There is no OAuth access/refresh token pair stored client-side, and no client-side refresh logic. "Refresh" amounts to re-checking `/api/is_login` (§1.7).

### 1.0 Dispatcher
`AuthService.login({provider, email?})` refuses if a session already exists (`login_superseded`), checks method availability for the endpoint, then dispatches: `sso | qr | azure | google | apple | browser`. **[O]** `services/AuthService.js:445-459`, `:583-601`. Overall login timeout 180 s **[O]** `config/EnvProvider.js:1182-1184`. Login HTTP: timeout 30 s, 1 retry **[O]** `config/constants.js:266-271`.

### 1.1 QR login (consumer default)
1. `POST /api/qr_auth/device_code?app_type=speakly`, JSON body = requester device `{device_name, os_name, os_version, os_arch}`. `device_name` is the hostname's first label, at most 64 code points; falls back to the OS name. **[O]** `services/QRAuthService.js:34-43`, `:67-76`, `config/EnvProvider.js:204`.
2. The response must contain `device_code` and `poll_secret`. `expires_in` is clamped to [30 s, 600 s] (default 600 s). `poll_interval` is clamped to [1 s, 10 s] (default 2 s). **[O]** `services/QRAuthService.js:77-88`, `:19-23`.
3. QR content: `genspark_qr_login://speakly_app?device_code=<enc>&expire_at=<sec>`, plus `&endpoint=<enc>` when the endpoint is not `default`. **[O]** `services/QRAuthService.js:17`, `:28-31`.
4. Poll `GET /api/qr_auth/token?code=<enc>&poll_secret=<enc>&consumer_app_type=speakly`. Status values: `approved` (session taken from the `Set-Cookie: session_id=`), `scanned`, `cancelled`, `expired`, `consumed`. Transient errors keep polling. **[O]** `services/QRAuthService.js:98-115`, `:135-200`.
5. Up to 3 codes per login. A code auto-refreshes when ≤10 s remain and it hasn't been scanned yet. A phone-side cancel shows a notice for 1.5 s, then refreshes. **[O]** `services/QRAuthService.js:24-26`, `:116-134`, `:147-149`, `:181-189`.
6. The session is validated via `/api/is_login` (§1.7), then saved. **[O]** `services/AuthService.js:822-841`.

### 1.2 Browser consent (device-code via "office_addin_auth")
1. `POST {webDomain}/api/office_addin_auth/device_code?app_type=speakly` with body `{}`. The response needs `device_code` and `auth_url`, and uses the same clamps as QR. **[O]** `config/EnvProvider.js:765-767`, `services/BrowserConsentAuth.js:58-79`.
2. `shell.openExternal(auth_url)`. **[O]** `services/AuthService.js:655-656`.
3. Poll `GET /api/office_addin_auth/token?code=<enc>` until `{status:'approved', access_token}` or `expired`. **[O]** `services/BrowserConsentAuth.js:80-117`, `config/EnvProvider.js:768-770`.
4. `POST /api/office_addin_auth/session` with `Authorization: Bearer <access_token>` and body `{}`. The session_id comes from Set-Cookie. **[O]** `services/BrowserConsentAuth.js:118-131`, `config/EnvProvider.js:771-773`.
5. Validate, then save. The access token is held only in memory. **[O]** `services/AuthService.js:671-695`.

### 1.3 Azure AD B2C ("other" / legacy)
1. `GET /api/login?_from=speakly&json_response=1`. A temporary `session_id` is pulled from the Set-Cookie header. JSON `redirect_url` is opened in the browser. **[O]** `services/AuthService.js:911-972`, `config/EnvProvider.js:200`.
2. The browser returns `gensparkspeakly://adb2c/api/auth?code=…&state=…`. **[O]** `services/DeepLinkAuthService.js:203-204`, `:448`.
3. `GET /api/auth?json_response=1&code=…&state=…` with `Cookie: session_id=<temp>`. The final session_id comes from Set-Cookie (HTTP mode is the default; the hidden-BrowserWindow mode is legacy). **[O]** `services/DeepLinkAuthService.js:528-543`, `:58`, `:686-755`.

### 1.4 Google / Apple
1. `GET /api/app_login?provider=google|apple&from=speakly`. Requires `status===0` and `redirect_url` (a relative path, prefixed with httpDomain). A temp session_id is taken from Set-Cookie. **[O]** `services/AuthService.js:1415-1443`, `:1542-1570`, `config/EnvProvider.js:201-202`.
2. Deep link `…/adb2c/api/auth?code&provider=google|apple[&state][&user]` → `GET /api/app_auth?json_response=1&from=speakly&provider={provider}&code={code}` with `state`/`user` appended. **[O]** `services/DeepLinkAuthService.js:514-527`, `config/EnvProvider.js:203`.
3. Uses `fetchUserInfo`, not the strict validator. Its return value `null` (transport error) is treated as failure. **[O]** `services/AuthService.js:1486-1496`.
4. A callback whose `provider` differs from the expected provider is ignored. **[O]** `services/DeepLinkAuthService.js:456-459`.

### 1.5 Enterprise SSO (SAML) with PKCE
1. Email must match `/^[^\s@]+@[^\s@]+\.[^\s@]+$/`. **[O]** `services/AuthService.js:66`, `:475`.
2. `GET /api/saml/check-sso?email=<enc>`. Rejection keys: `host_not_authorized` → ssoHostNotAuthorized; `requires_org_selection` → ssoOrgSelectionRequired; `!sso_required || region_login_url` → ssoNotConfigured. **[O]** `services/AuthService.js:492-501`, `:566-577`.
3. PKCE pair (§4.2). The browser opens `{httpDomain}/login_sso?email&platform=speakly&code_challenge=<S256>&redirect_url=/[&org_id]`. **[O]** `services/AuthService.js:502-510`. No `code_challenge_method` param is sent; S256 is implied **[I]**.
4. Deep link `…/adb2c/api/auth?token=<one-time>[&api_host=]`. If a verifier is active and `api_host` ≠ current host, the callback is rejected. **[O]** `services/DeepLinkAuthService.js:461-466`.
5. `GET /api/auth?json_response=1&token=…&code_verifier=…` with no retries when PKCE is used. session_id is read from `getSetCookie()`, then the `set-cookie` header, then JSON `session_id`. **[O]** `services/DeepLinkAuthService.js:579-630`.

### 1.6 Deep link routing (`gensparkspeakly://`)
- Sources: macOS `open-url`, the `second-instance` argv, and the first-launch argv on win/linux (handled after a 1 s delay). Every URL is queued as "pending" (expires after 60 s) and replayed when `login()` starts. **[O]** `services/DeepLinkAuthService.js:97-128`, `:834-839`, `utils/DeepLinkManager.js:76`, `:100-112`, `:502-523`.
- Routes: `/auth/callback` (accepts a raw `session_id` param), `/auth/logout` (TODO no-op), `/auth/refresh` (TODO no-op), `/adb2c/login` (`type=azure` or `redirect_url`), `/adb2c/api/auth`, `/test`. Custom routes are registered via `.on()`, e.g. `/oauth/redirect`. **[O]** `services/DeepLinkAuthService.js:187-222`, `:284-334`, `main/index.js:2672`.
- Per-flow timeout of 5 min in DeepLinkAuthService, raced against AuthService's 180 s. **[O]** `services/DeepLinkAuthService.js:49`, `services/AuthService.js:1022-1029`.
- Security observations **[I]**:
  - `/auth/callback?session_id=X` is accepted with no state or PKCE binding while any login is waiting, so an external page could inject a session (login-CSRF / session fixation). It is still validated server-side, but it would log the user into the attacker's account. `services/DeepLinkAuthService.js:284-314`.
  - An unknown path with no custom handler calls `resolveAuthPromise(null)`, so any stray deep link aborts a pending login. `services/DeepLinkAuthService.js:217-219`.

### 1.7 Session validation ("refresh")
- `GET /api/is_login?t=<unix-sec>` with `Cookie: session_id=…`, `Accept: application/json`. **[O]** `config/EnvProvider.js:206`, `services/AuthService.js:1193-1215`.
- Strict validator (used right after login): requires HTTP 2xx, `status===0`, and `data.is_login` truthy. It copies `cogen_id`, `cogen_email`, `cogen_name`, and `gk_speakly_web_realtime`. **[O]** `services/AuthService.js:1122-1185`.
- Lenient validator (startup/periodic) uses the pure `interpretIsLoginResponse` **[O]** `services/authIsLogin.js:18-30`:
  - `!httpOk` → keep.
  - `body.status===0 && body.data` → accept.
  - else `body.data.is_login===false` → invalidate (deletes the stored session).
  - else keep.
  - Edge case: `{status:0, data:{is_login:false}}` hits **accept** first, because the accept branch precedes invalidate **[O]**.
- `isLoggedIn()` reuses a successful validation for 10 s and de-duplicates in-flight calls. **[O]** `services/AuthService.js:94`, `:304-339`.
- A network error or 5xx keeps the session ("offline use"). **[O]** `services/AuthService.js:396-400`, `:428-432`.

### 1.8 Token storage
- `KeychainStorage` (despite the name) writes `safeStorage.encryptString(json)` to `<userData>/<account>.enc`. If encryption is unavailable it falls back to plaintext `<account>.plain` (mode 0600). **[O]** `services/KeychainStorage.js:56-95`. An E2E plain-read hook exists for unpackaged builds only. **[O]** `:101-104`.
- Account names: `LoginSession`, `LoginSession_dev`, `LoginSession_localhost`, each with a `_<endpointId>` suffix for non-default endpoints. **[O]** `services/AuthService.js:72-82`.
- Stored JSON: `{sessionId, cogenId, email, userName}`. **[O]** `services/AuthService.js:1315-1329`.
- `KeychainNative` (koffi → `native/libKeychain.dylib`, functions `keychain_save/load/delete`) is optional and unused by AuthService. **[I]** `services/KeychainNative.js:49-67`.
- Logout only deletes the local file; no server logout call is made. **[O]** `services/AuthService.js:1268-1280`.
- **Log hygiene gaps [O]**:
  - Full session ids are logged at `services/DeepLinkAuthService.js:310`, `:563`, `:739`, `:823`, and `services/AuthService.js:941`.
  - The first and last 200 chars of the raw stored session JSON are logged at `services/AuthService.js:1357-1360`.
  - Elsewhere only a 40-char prefix is logged (`config/constants.js:122`), which is also most of the id.
  - Logs can be uploaded (§5.3).

### 1.9 Calendar OAuth (incremental)
An in-app BrowserWindow with the `session_id` cookie injected loads `/api/oauth/google|microsoft/incremental?scopes=calendar&redirect_url=/oauth-done`. Success is detected via navigation to `/oauth-done` or `oauth_callback=1` (with `success!=='false'`). **[O]** `services/CalendarAuthService.js:11-14`, `:42-101`.

---

## 2. HTTP API inventory

### 2.1 Transport & common headers (`utils/NXHttpClient.js`)
- Uses Electron `net.fetch`, `credentials:'omit'` (no cookie jar; cookies are always set manually). **[O]** `:335-340`, `:370`.
- Defaults: timeout 10 s, `maxRetries` 0, retryDelay 500 ms in the constructor (but `_requestWithRetry` falls back to 1000 when unset). **[O]** `:116-134`, `:295-297`.
- Retries on network error and on 5xx. On retry, the `GS-Request-Id` gets the suffix `_<attempt>`. **[O]** `:302-310`, `:380-383`, `:407-409`.
- Offline check → `NXHttpError` code 113. Timeout → 101 (`ETIMEDOUT`). Other failures → 104 (`ENETWORK`). Non-2xx is not thrown; the caller checks `.ok` (106 is used by callers). **[O]** `:43-52`, `:311-319`, `:449-469`.
- Optional gzip/deflate/br body compression for string bodies over 5 KB (sets `Content-Encoding`). **[O]** `:109`, `:344-352`, `:473-485`.
- JSON bodies are parsed only when `content-type` contains `application/json`. **[O]** `:430-442`.
- Header merge order (later wins): standard headers → auth → instance headers → request headers. **[O]** `:516-531`.
- **Standard headers** (`withStandardHeaders`, default true) **[O]** `:536-560`, `utils/HttpHeaders.js:26-57`:

| Header | Value |
|---|---|
| `User-Agent` | `GensparkVoice/<appVersion> Electron/<v> Chrome/<v> <os.type()>/<os.release()>` (`utils/HttpHeaders.js:61-66`) |
| `GS-AppId` | platform GUID (`config/EnvProvider.js:378-395`; mac-arm64 `{F00DE021-0309-4188-9661-8FD809111080}`) |
| `GS-Client-Id` | CUID = 16 random bytes hex, persisted (`services/DeviceConfigService.js:633-635`) |
| `GS-Version` | appVersion |
| `GS-Channel` | `'macos'` if darwin else `'windows'` (note: Linux sends `windows` here, `:548`; flow WS uses `channelName` which yields `linux`) |
| `GS-Request-Id` | per-instance random id |
| `GS-Timestamp` | unix seconds |
| `GS-Distribution` | only if a valid `sp\d{6}` id exists |
| `GS-Update-Channel` | `stable`/`beta`, update requests only (`services/UpdateService.js:120`) |
| `GS-Genspark-Auth` | request signature (report + flow WS only) |

- **Auth (`withAuth:true`)**: adds only `Cookie: session_id=<id>`. **[O]** `:564-579`. `AuthService.applyAuthentication` (adding `X-Session-Id`/`X-User-Email`) has no callers. **[I]** `services/AuthService.js:1285-1302`.

### 2.2 Request signing (`utils/ApiAuth.js`) **[O]**
- AK = `"a101"`, SK = `<REDACTED>` (32-char constant hard-coded in `config/EnvProvider.js:398-399`, exposed via `:1149-1159`). `hasCredentials` is always true.
- `generateSignature(method, path, ak, clientId, payload, timestamp, sk, version=1)` (`:321-350`):
  - `base = "v{version}\n" + METHOD.toUpperCase() + "\n" + path + "\n" + ak + "\n" + clientId + "\n" + timestamp + "\n" + sk + "\n"`.
  - `MD5(utf8(base) ‖ utf8(payload))` if payload is non-empty; lowercase hex.
- `generateHeader(method, path, clientId, payload, ts=0, version=1)` (`:108-144`):
  - `ts===0` → `floor(now/1000)`.
  - Effective payload = `''` if the method is GET or `version>=2`; else the payload.
  - Returns `gs-v{version}-{ak}-{sig}-{ts}`.
- `generateHeaderFromURL` uses `url.pathname + url.search` (search includes `?`; empty when there's no query). Returns `null` on URL parse error. `:158-168`.
- `verify` is v2-only: splits on `-` into exactly 5 parts, checks prefix `gs`, `parseInt(v.replace('v',''))`, AK equality, and a 300 s skew window, then recomputes. `:181-288`.
- Header name used on the wire is `GS-Genspark-Auth` (the doc comment says `X-Genspark-Auth`). `utils/HttpHeaders.js:56`, `utils/ApiAuth.js:8`.
- Call sites:
  - Report POST, v1, signs the JSON body; the URL includes `?t=<ms>`. `services/ReportService.js:341`, `:438-460`.
  - Flow WS, v2, GET, no payload; fallback literal `'GS-2-abc'` if null. `services/flow/flowWsAuth.js:48-49`.

### 2.3 Endpoint table (Prod host `https://www.genspark.ai` unless noted)
Auth column: C = session cookie, S = GS-Genspark-Auth signature, – = none (standard GS-* headers only).

| Method | Path | Purpose | Auth | Cite |
|---|---|---|---|---|
| GET | `/api/is_login?t=` | session validation / user info | C | `services/AuthService.js:1124-1143` |
| GET | `/api/login?_from=speakly&json_response=1` | Azure B2C start | – | `services/AuthService.js:921` |
| GET | `/api/app_login?provider=&from=speakly` | Google/Apple start | – | `services/AuthService.js:1425` |
| GET | `/api/auth?json_response=1&code|token[&code_verifier]` | code / SSO-token exchange | temp C | `services/DeepLinkAuthService.js:528-536`, `:579-595` |
| GET | `/api/app_auth?json_response=1&from=speakly&provider&code` | Google/Apple exchange | temp C | `services/DeepLinkAuthService.js:517` |
| GET | `/api/saml/check-sso?email=` | SSO discovery | – | `services/AuthService.js:492` |
| (browser) | `/login_sso?...code_challenge` | SSO page | – | `services/AuthService.js:503-510` |
| POST | `/api/qr_auth/device_code?app_type=speakly` | QR code issue | – | `services/QRAuthService.js:74-75` |
| GET | `/api/qr_auth/token?code&poll_secret&consumer_app_type` | QR poll | – | `services/QRAuthService.js:105-110` |
| POST | `/api/office_addin_auth/device_code?app_type=speakly` | consent start | – | `services/BrowserConsentAuth.js:64` |
| GET | `/api/office_addin_auth/token?code=` | consent poll | – | `services/BrowserConsentAuth.js:100` |
| POST | `/api/office_addin_auth/session` | bearer→session | Bearer | `services/BrowserConsentAuth.js:119-124` |
| (window) | `/api/oauth/{google|microsoft}/incremental?scopes=calendar…` | calendar consent | C | `services/CalendarAuthService.js:11-14` |
| POST | `/api/v2/report?t=<ms>` (always www.genspark.ai, even Dev) | batched telemetry | S (no cookie) | `config/EnvProvider.js:174`, `:253`; `services/ReportService.js:326-375` |
| GET | `/api/voice-realtime/feedback/get-upload-url?file_type=` | SAS upload URL | C | `services/FeedbackService.js:158-176` |
| PUT | `<Azure SAS upload_url>` | blob upload (`x-ms-blob-type: BlockBlob`) | none | `services/FeedbackService.js:203-213`, `services/LogUploadService.js:279-289` |
| POST | `/api/voice-realtime/feedback/submit` | feedback metadata | C | `services/FeedbackService.js:245-254` |
| POST | `/api/voice-realtime/feedback/telemetry` | post-insert edit telemetry | C | `services/NativeService.js:522`, `:571-572` |
| GET | `/api/voice-realtime/benefits` | plan/quota | C | `services/UserInfoService.js:698-703` |
| GET | `/api/voice-realtime/usage` | lifetime stats, challenge | C | `services/UserInfoService.js:730-735`, `:1281-1284` |
| GET | `/api/voice-realtime/invite/list` | invitations | C | `services/UserInfoService.js:765-770` |
| GET | `/api/voice-realtime/invite/code?lang=` | invite code | C | `services/UserInfoService.js:804-809` |
| POST | `/api/user/action_rewards/complete` `{action_type:'speakly_install'|'speakly_3day_challenge'}` | rewards | C | `services/UserInfoService.js:1435-1441`, `:1481-1487` |
| POST | `/api/voice-realtime/custom_command` `{selected_text,style_description,command_name}` | custom instruction | C | `services/VoiceModeService.js:4735-4746` |
| POST | `/api/voice-realtime/user-dict` `{actions}` | dictionary sync | C | `services/DictionaryService/DictionaryService.js:1418-1425` |
| POST | `/api/voice-realtime/sync` `{actions}` | settings sync | C | `services/sync/SyncService.js:300-307` |
| POST | `/api/voice-realtime/translate` | selection translate | (see caller) | `main/TranslationManager.js:841` |
| POST (stream) | `/api/voice-realtime/tts/minimax` `{text,language}` | cloud TTS | C | `services/TTSService.js:163` |
| GET | `/api/speakly/config` | remote config | (see caller) | `services/TextOperationStrategy.js:160` |
| POST | `/api/agent/create_shared_prompt` `{prompt,agent_type}` | long Ask-Genspark prompts | C | `services/GensparkService.js:81-107` |
| POST (SSE) | `{webDomain}/api/voice/screen-assistant` (default) or `/api/agent/ask_proxy` | screen assistant w/ screenshot | C | `services/AgentSSEClient.js:174-184` |
| POST | `/api/transcription/create`, GET `/api/transcription/{id}/export_text?format=`, POST `/api/transcription/{task_id}/update_speaker_alias` | meeting notes | (see callers) | `services/AudioImportService.js:231`, `services/MeetingNoteExporter.js:229`, `services/Meeting/NotesService.js:843` |
| GET | `/api/voice-realtime/checkupdate/{os}-{arch}/latest-mac.yml` | auto-update feed | C + GS-* | `config/EnvProvider.js:178`, `:1332-1336` |
| GET | `/api/v2/ping`, checkupdate root, DNS `www.genspark.ai`, TCP/TLS 443 | network probes | – | `config/EnvProvider.js:191-195`, `services/NetworkProbeService.js:196-240` |
| GET | `https://cdn1.genspark.ai/user-upload-image/speakly/{prod|dev|local}/floatbar_tips[_dogfood].json?t=` | tips | – | `config/EnvProvider.js:1429-1445` |
| GET | `https://cdn1.genspark.ai/.../client/speakly/components/...tar.gz` | local STT models (SHA-256 verified) | – | `services/BuiltinComponents.js:19-35`, `services/ComponentManager.js:549-554` |
| GET (Range 1KB) | `cdn1.genspark.ai/.../GensparkSpeakly-mac-arm64-1.4.4779.dmg` | CDN probe | – | `config/EnvProvider.js:123-126` |
| WSS | `/api/voice-realtime/ws?t&gs-request-id`, `/ws/flow?...`, `/api/meeting-transcription/ws[/opus]?t` | ASR / flow / meetings | C + S(v2 flow) | `config/EnvProvider.js:212-215`, `services/flow/flowWsAuth.js:27-60` |

Proxy support for WS: Electron `resolveProxy` result → `HttpsProxyAgent` / `SocksProxyAgent` (socks5h/socks4a for remote DNS). Only the first entry of a fallback chain is used. **[O]** `utils/ProxyAgent.js:42-115`. The trust store is extended with OS roots (`tls.getCACertificates('system')`) to support corporate MITM roots. **[O]** `utils/SystemTrustStore.js:40-70`.

---

## 3. Error codes (`utils/ErrorCode.js`)

Enum + i18n key + English default **[O]** `:27-140`, `:144-244`, `:248-348`.

| Code | Name | i18n key | Default message |
|---|---|---|---|
| 0 | Success | error.success | Success |
| 1 | AuthInvalidHeader | error.auth.invalid_header | Invalid authentication header |
| 2 | AuthInvalidCredentials | error.auth.invalid_credentials | Invalid credentials |
| 3 | AuthExpired | error.auth.expired | Authentication expired |
| 4 | AuthFailed403 | error.auth.failed_403 | Authentication failed. Please log in again. |
| 100 | ConnectionFailed | error.connection.failed | Connection failed |
| 101 | ConnectionTimeout | error.connection.timeout | Network error, please try again |
| 102 | ConnectionClosed | error.connection.closed | Connection closed |
| 103 | WebSocketError | error.connection.websocket | Connection error |
| 104 | NetworkError | error.connection.network | Network error |
| 105 | Cancelled | error.cancelled | Operation cancelled |
| 106 | HttpStatusError | error.connection.http_status | Server returned HTTP error |
| 107 | DnsError | error.connection.dns | DNS resolution failed |
| 108 | NetworkUnreachable | error.connection.unreachable | Network unreachable |
| 109 | ConnectionRefused | error.connection.refused | Connection refused |
| 110 | ConnectionReset | error.connection.reset | Connection reset |
| 111 | NetSendError | error.connection.send | Failed to send data |
| 112 | NotConnected | error.connection.not_connected | Not connected |
| 113 | NetworkOffline | error.connection.offline | Network offline |
| 114 | TlsError | error.connection.tls | Secure connection rejected |
| 200 | VoiceRecognitionFailed | error.voice.recognition_failed | Voice recognition failed |
| 201 | VoiceNoAudioDetected | error.voice.no_audio | Voice too quiet. Please speak louder and try again. |
| 202 | VoiceAudioTooShort | error.voice.audio_too_short | Audio too short, please speak longer |
| 203 | VoiceAudioTooLong | error.voice.audio_too_long | Audio too long |
| 204 | VoiceInvalidFormat | error.voice.invalid_format | Invalid audio format |
| 205 | VoiceBufferEmpty | error.voice.buffer_empty | No audio detected, please try again |
| 206 | VoiceMicrophoneError | error.voice.microphone_error | Microphone error |
| 207 | VoicePermissionDenied | error.voice.permission_denied | Microphone permission denied |
| 208 | VoiceCancelledBySystem | error.voice.cancelled_by_system | Cancelled by system |
| 209 | VoiceCancelledByUser | error.voice.cancelled_by_user | Cancelled by user |
| 210 | VoiceRetryInProgress | error.voice.retry_in_progress | Retry already in progress for this recording. |
| 211 | SttSendRunMaxIterations | error.voice.send_run_max_iterations | Connection failed after multiple retries. Please try again. |
| 300 | SessionNotFound | error.session.not_found | Session not found |
| 301 | SessionExpired | error.session.expired | Session expired |
| 302 | SessionTerminated | error.session.terminated | Session terminated |
| 303 | SessionInvalidState | error.session.invalid_state | Invalid session state |
| 400 | NoInputText | error.input.no_text | No input text provided |
| 401 | InvalidInput | error.input.invalid | Invalid input |
| 402 | InputTooLong | error.input.too_long | Input too long |
| 403 | InputTooShort | error.input.too_short | Input too short |
| 500 | SystemError | error.system.error | System error |
| 501 | NativeModuleError | error.system.native_module | Native module error |
| 502 | FileSystemError | error.system.file_system | File system error |
| 503 | PermissionError | error.system.permission | Permission denied |
| 600 | FeedbackSessionIdRequired | error.feedback.session_id_required | Session ID is required |
| 601 | FeedbackTypeRequired | error.feedback.type_required | Feedback type is required |
| 602 | FeedbackIssueReportMissingInfo | error.feedback.issue_report_missing_info | Issue report must provide description or issue type |
| 603 | FeedbackQualityMissingRating | error.feedback.quality_missing_rating | Quality feedback must provide rating |
| 604 | FeedbackDescriptionTooLong | error.feedback.description_too_long | Description cannot exceed 2000 characters |
| 605 | FeedbackFileNotFound | error.feedback.file_not_found | File not found |
| 606 | FeedbackUploadFailed | error.feedback.upload_failed | Failed to upload file |
| 607 | FeedbackSubmitFailed | error.feedback.submit_failed | Failed to submit feedback |
| 608 | FeedbackSessionNotFound | error.feedback.session_not_found | Session not found |
| 900 | InternalError | error.internal | Internal error, please try again |
| 999 | UnknownError | error.unknown | Unknown error occurred |
| 1001/1002/1003 | ServerAuth{InvalidHeader,InvalidCredentials,Expired} | same keys as 1/2/3 | same msgs as 1/2/3 |
| 2001-2005 | OpenAI{ConnectionFailed,RateLimit,InvalidRequest,ServerError,Timeout} | error.openai.{connection_failed,rate_limit,invalid_request,server_error,timeout} | "Internal server error: …" variants |
| 3001-3004 | Gemini{ServiceUnavailable,RateLimit,InvalidRequest,Timeout} | error.gemini.* | "Internal server error: AI processing …" |
| 4001-4003 | Tool{ParseError,ExecutionError,InvalidArguments} | error.tool.* | "Internal server error: …tool…" |
| 5001-5003 | ServerSession{NotFound,Expired,Terminated} | error.session.{not_found,expired,terminated} | Session not found/expired/terminated |
| 6001 | ServerNoInputText | error.input.no_text | No input text provided |
| 6002 | ServerInvalidAudioFormat | error.input.invalid_audio_format | Invalid audio format |
| 6003 | ServerAudioTooLong | error.input.audio_too_long | Audio too long |
| 6004 | ServerAudioTooShort | error.input.audio_too_short | Audio too short, please speak longer |
| 6005 | ServerAudioBufferEmpty | error.input.audio_buffer_empty | No audio detected, please try again |
| 6006 | ServerInvalidRequestParams | error.input.invalid_request_params | Invalid request parameters |
| 7001 | QuotaExceeded | error.quota_exceeded | Usage quota exceeded. Please upgrade your plan or wait for quota reset. |
| 7002 | QuotaNotReady | error.quota_not_ready | Quota check not ready |
| 8001-8004 | Asr{ConnectionFailed,ConnectionLost,Timeout,ServerError} | error.asr.* | "Internal server error: Speech service …" |
| 8101 | LocalSttNotReady | error.local_stt.not_ready | Local recognition model is not ready, please check the model in Settings |
| 8102 | LocalSttFailed | error.local_stt.failed | Local recognition failed, please try again |
| 9000 / 9999 | InternalServerError / ServerUnknownError | error.internal_server_error | Internal server error, please try again |

Exact strings for the 2xxx–8xxx defaults are at `utils/ErrorCode.js:317-347`. The TS enum compiles to a two-way map (`ErrorCode[0]==='Success'`).

**Pure helpers [O]:**
- `mapErrorToCode(msg, fallbackToInternal=true)` `:356-464`: lowercases the message, then checks substrings in this order:
  1. 403 patterns (`unexpected server response: 403`, `authentication failed (403)`, `auth_failed_403`) → 4.
  2. `error committing input audio buffer: buffer too small` | `audio too short, please speak longer` → 202.
  3. `audio buffer empty` | `no audio detected, please try again` → 205.
  4. If the message contains `authentication` or `credential`: `expired` → 3; `invalid header` | `invalid authentication` → 1; `invalid credential` → 2. Otherwise it falls through.
  5. `websocket connection` + (`timeout` | `timed out`) → 101; + `closed` → 102; else → 103.
  6. `connection failed` | `failed to connect` → 100; `connection timeout` → 101; `connection closed` → 102.
  7. `microphone permission denied` → 207; `microphone error` | `microphone failed` → 206; `audio too long` → 203; `invalid audio format` → 204; `voice recognition failed` | `recognition error` → 200.
  8. `session not found` → 300; `session expired` → 301; `session terminated` | `session closed` → 302; `session` && `invalid` → 303.
  9. `native module` | `native error` → 501; `file system error` | `filesystem error` → 502; `permission denied` without `microphone` → 503.
  10. `network error` | `network failed` → 104.
  11. Otherwise 900, or `null` when `fallbackToInternal` is false.
- `createErrorResponse(msg='', details, fb=true)` `:473-496`:
  - Empty or whitespace-only msg → Success object with `rawMsg:''`.
  - An unmapped msg with `fb=false` yields **errorCode 0 (Success)** with `errorMsg='Success'`.
  - Shape: `{errorCode, errorMsg, errorMsgKey, rawMsg, details}`.
- `createErrorFromException(err, details)` `:504-513`: merges `originalCode: err.code` when it's truthy.
- Range predicates `isAuthError` 1–99, `isConnectionError` 100–199, `isVoiceError` 200–299, `isSessionError` 300–399, `isFeedbackError` 600–699. Each accepts a number or `{errorCode}`. Server codes like 1001 are not "auth" by these predicates. `:517-548`.
- `isCancelledError` → code ∈ {105, 208, 209}; falsy input → false. `:552-557`.
- `createErrorFromCode(code, customMsg?, details?)` `:567-582`:
  - Unknown code falls back to the 999 message and key.
  - `rawMsg = customMsg || errorMsg`.
  - `details` gets `code: String(code)`, `msgKey`, and `msg`.
- Factories: `createQuotaExceededError` (7001), `createNoAudioDetectedError` (201), `createCancelledBySystemError` (208). `:588-608`.

---

## 4. Pure helpers for Dart reimplementation (exact)

Notes for all of them: JS `.length` and `.slice` operate on UTF-16 code units (same as Dart `String`). JS `\s` and `trim()` do **not** treat U+0085 as whitespace, but Dart `String.trim()` **does**. Use explicit regexes in Dart and add a U+0085 test vector.

### 4.1 `utils/maskForLog.js` — `maskForLog(text, opts?) -> string` **[O]** `:23-37`
- `if (!text) return ''` (also covers `0`, `null`, `undefined`).
- `flat = String(text).replace(/\s+/g,' ').trim()`.
- `head = opts?.head ?? 24` and `tail = opts?.tail ?? 0` (`??` means a value of 0 is kept).
- If `flat.length <= head+tail`, return `flat`.
- If `tail > 0`, return `flat.slice(0,head) + '***' + flat.slice(-tail)`.
- Otherwise return `flat.slice(0,head) + '***'`.
- Edge cases:
  - `head:0` gives `'***'` (no tail) or `'***'+tail`.
  - A negative head follows JS slice semantics (counts from the end).
  - Whitespace is collapsed even when no truncation happens.

### 4.2 `utils/pkce.js` — `createPkcePair() -> {verifier, challenge}` **[O]** `:5-10`
- `verifier = base64url(randomBytes(32))`: 43 chars, no padding, alphabet `A-Za-z0-9-_`.
- `challenge = base64url(SHA256(ascii(verifier)))`: 43 chars, no padding.
- Dart: `base64Url.encode(bytes).replaceAll('=','')`.
- Test vector approach: inject a fixed verifier and compare the challenge only.

### 4.3 `utils/launchArgs.js` — `hasPromoBlockingLaunchArgs(argv: string[], isPackaged: bool) -> bool` **[O]** `:11-35`
- `TOOLING_ARG_PREFIXES = ['--remote-debugging','--remote-allow-origins','--inspect','--proxy-server','--no-sandbox','--enable-logging','--user-data-dir','--allow-pre-commit-input','--updated']`.
- `extras = argv.slice(isPackaged ? 1 : 2)`.
- Returns true iff some arg is neither `'.'` nor `''` and doesn't `startsWith` any prefix.
- Prefix matching is loose, e.g. `--inspector` and `--updatedX` are ignored. A short argv yields an empty slice, so the result is false.

### 4.4 `utils/updateFeedInfo.js` **[O]** `:23-52`
- `parseUpdateFeedManifest(text) -> {version, fileUrls[]} | null`:
  - Falsy text → null.
  - Version regex `/^version:\s*['"]?([^'"\s]+)/m`; no match → null.
  - URLs: global multiline `/^\s*-?\s*url:\s*['"]?([^'"\s]+)/gm`, collected in document order.
  - Caveats: with `m`, `^` matches after `\n`, `\r`, U+2028, U+2029. Leading `\s*` can span blank lines. `version:` must start the line (no indentation allowed). Indented `url:` lines are matched. The captured value stops at a quote or whitespace.
- `pickInstallerUrl(fileUrls, platform) -> string|null`:
  - Empty list → null.
  - Extension is `.dmg` if `platform==='darwin'`, else `.exe` (Linux also gets `.exe`).
  - Picks the first URL whose `url.toLowerCase().endsWith(ext)`, else `fileUrls[0]`.
  - A query string defeats the extension match.

### 4.5 `utils/updateReleaseNotes.js` **[O]** `:11-44`
- `RELEASE_NOTES_MAX_LENGTH = 200`.
- `normalizeReleaseNotes(notes)`:
  - Array: map each entry to `typeof e?.note==='string' ? e.note : ''`, filter `note.trim().length>0`, join with `' '`. Untrimmed notes are joined as-is.
  - String: used as-is.
  - Anything else → null.
  - Then `.replace(/<[^>]*>/g,' ')` (strip tags), `.replace(/\s+/g,' ')`, `.trim()`. Empty → null.
  - If the text is ≤200 chars, return it.
  - Else `cut = text.slice(0,200)`, `lastSpace = cut.lastIndexOf(' ')`. If `lastSpace > 100` (strictly), `cut = cut.slice(0,lastSpace)`. Return `cut.trimEnd() + '…'` (U+2026).
  - An unclosed `<` is not stripped.

### 4.6 `utils/distributionResolver.js` **[O]** `:33-103`
- `DIST_ID_REGEX = /^sp\d{6}$/`. JS `\d` is ASCII-only, as in Dart.
- `normalizeDistributionId(c)`: non-string → `''`; trimmed empty → `''`; regex fail → `''`; else the trimmed value (surrounding spaces are accepted, then stripped).
- `resolveFromBinary(pkgConfig, envValue)`: `normalize(pkgConfig?.distributionId)` if non-empty, else `normalize(envValue)`, else `''`.
- `decideWrite(fromBinary, persisted)`: empty `fromBinary` → `{shouldWrite:false}`; `persisted===fromBinary` → `{shouldWrite:false}`; else `{shouldWrite:true,newValue:fromBinary}`. The persisted value is **not** normalized here.
- `resolveEffective(persisted, fromBinary)`: `persisted` if truthy and non-empty, else `fromBinary`.

### 4.7 `utils/benefitTransformer.js` **[O]** `:26-145` (needs injected `t()` and `now`)
- `isPaidPlan(label)`: `label != null && label !== '' && label !== 'Free'` (case-sensitive; `'free'` counts as paid).
- `localizePlanLabel(brand)` (private): `key='benefit.planLabels.'+brand`; `tr=t(key)`; return `brand` if `!tr || tr===key`, else `tr`.
- `getMembershipDisplayLabel(serverLabel, membershipType, trialEnd)`:
  - Brand is `serverLabel` if truthy; else `'pro'`→`'Pro'`, `'plus'`→`'Plus'`, `'free'`→`'Free'`; anything else → `''`.
  - If brand is `'Free'` and `trialEnd` is truthy and `floor(now/1000) < trialEnd`, return `t('benefit.freeTrial')`.
  - Else return `localizePlanLabel(brand)`.
- `transformBenefitData(d)`:
  - Throws `Error('[transformBenefitData] active_benefit_type is missing. Data must go through ensureActiveBenefitType first.')` if `!d.active_benefit_type`.
  - `entitlementDays = (total_benefit_days>0 && active_benefit_end_time) ? {total, remaining:left_benefit_days, expiryDate:Date(end*1000)} : null`.
  - `characterQuota` is set only when `active_benefit_type==='quota'`: `{total:quota.max_words, remaining:quota.remaining_words, resetDate:new Date(quota.reset_time), daysUntilReset:quota.days_until_reset}`.
  - Output keys: `membershipType, membership, planDisplayLabel, isUnlimited, activeBenefitType, entitlementDays, trialBenefitEndTime, characterQuota, invitationInfo(=invitation), credit`.
- Upstream (same domain, also pure given `now`):
  - `ensureActiveBenefitType` (`services/UserInfoService.js:149-187`):
    - Paid (`isPaidPlan(label)` or membership_type ∈ {plus, pro, team_plus, enterprise_40, gold, diamond}) → `'membership'` (`:132-145`).
    - Else if total_benefit_days>0 and trial_end>now → `'trial'`.
    - Else if total_benefit_days>0 → `'invitation'`.
    - Else → `'quota'`.
  - `transformApiResponse` computes days (`services/UserInfoService.js:243-265`): `ceil((end-start)/86400)` total and `floor((end-now)/86400)` left, only when end>now. `start` defaults to now.

### 4.8 Deep link parsing (`services/DeepLinkAuthService.js`; `DeepLinkManager` only queues/registers) **[O]**
- Protocol check: `new URL(url).protocol === 'gensparkspeakly:'`; mismatch → ignored. `:137-143`.
- `normalizePath(u)` `:226-251`:
  - `host && pathname` → `'/'+host+pathname`; else `pathname` → `pathname`; else `'/'+host`.
  - Then replace a leading `//` with `/`, and ensure a leading `/`.
  - WHATWG non-special scheme examples:
    - `gensparkspeakly://auth/callback?x` → host `auth`, path `/callback` → `/auth/callback`.
    - `gensparkspeakly:///auth/callback` → `/auth/callback`.
    - `gensparkspeakly://auth` → `/auth`.
- `parseParams` `:255-262`: for each searchParam, `decodeURIComponent(value)`. This is a **double decode** after URLSearchParams has already decoded once (`+`→space, `%xx`). A value containing a literal `%` after the first decode (e.g. `%2525` → `%25` → `%`, or `a%` → throws) can throw `URIError`. The throw is caught and resolves the auth promise with null (`:151-154`). Duplicate keys: the last one wins.
- Route exact-match table: §1.6. Custom handler paths are normalized to start with `/`. `:268-280`.
- Log redaction regex `/([?&])token=[^&]+/` → `$1token=REDACTED` is non-global (first occurrence only) and covers only `token`, not `session_id` or `code`. `utils/DeepLinkManager.js:106`, `:507`; `services/DeepLinkAuthService.js:99`.
- Test deep link format: `gensparkspeakly://test?timestamp=<ms>`. `utils/DeepLinkManager.js:618`.
- QR payload builder `buildQRContent(deviceCode, expireAtSec, endpointId='default')` is pure (§1.1). `services/QRAuthService.js:28-31`.

### 4.9 `utils/HttpHeaders.js` **[O]** `:26-66`
- Constants:

| Constant | Header name |
|---|---|
| `CLIENT_ID` | `GS-Client-Id` |
| `APP_ID` | `GS-AppId` |
| `VERSION` | `GS-Version` |
| `CHANNEL` | `GS-Channel` |
| `DISTRIBUTION` | `GS-Distribution` |
| `UPDATE_CHANNEL` | `GS-Update-Channel` |
| `REQUEST_ID` | `GS-Request-Id` |
| `TIMESTAMP` | `GS-Timestamp` |
| `AUTH` | `GS-Genspark-Auth` |

- `getCustomUserAgent()` = `` `GensparkVoice/${appVersion} Electron/${electron} Chrome/${chrome} ${osType}/${osVersion}` ``, where osType is `os.type()` (e.g. `Darwin`) and osVersion is `os.release()` (kernel version, e.g. `25.0.0`). `EnvProvider.getUserAgent()` is identical except it falls back to `'unknown'` for missing versions. `config/EnvProvider.js:1139-1144`.

### 4.10 Other small pure functions worth porting
- `extractJsonBody(data, text)`: returns the object if `data` is an object; else `JSON.parse(text)` if the result is an object; else null. `services/BrowserConsentAuth.js:16-27`.
- `extractSessionId(headers)`: first `/session_id=([^;]+)/` match across `getSetCookie()`, or the single `set-cookie` header. `services/BrowserConsentAuth.js:28-42`.
- `interpretIsLoginResponse`: §1.7.
- `parseProxyResult(raw, ms)`: first `;` entry; regex `/^(PROXY|HTTPS|SOCKS|SOCKS4|SOCKS5)\s+(.+):(\d+)$/i`. Mapping: PROXY→http, HTTPS→https, SOCKS/SOCKS4→socks4, SOCKS5→socks5. A non-match → direct. `utils/ProxyAgent.js:42-80`.
- `getLoginMethodAvailability(id)`: `config/loginMethods.js:7-11`.
- `getLoginSessionStorageAccountForEnv(env, endpointId)`: `services/AuthService.js:72-82`.
- `parseSSEFrames(buffer)`: frames split on `\n\n`; `data:` lines joined with `\n` (one leading space stripped); `[DONE]` and non-JSON payloads skipped; `{type: parsed.type ?? 'unknown', data: parsed.data (if object) ?? parsed}`. `services/AgentSSEClient.js:115-145`.
- `EnvProvider.replacePlaceholders`: §0.

---

## 5. Updates, telemetry, privacy

### 5.1 Auto-update **[O]**
- `electron-updater` with the generic provider. The feed URL is overridden at runtime via `setFeedURL` to `https://www.genspark.ai/api/voice-realtime/checkupdate/mac-arm64/`; the updater appends `latest-mac.yml`. `services/UpdateService.js:248-263`, `config/EnvProvider.js:1332-1336`.
- The bundled `Resources/app-update.yml` points elsewhere (`provider: generic`, Azure blob `gensparkpublicblob.blob.core.windows.net/releases/genspark-voice/`, `channel: latest-mac-arm64`, `updaterCacheDirName: speakly-updater`). It is effectively superseded by `setFeedURL` **[I]**.
- `autoDownload=false` (the app downloads manually but silently), `autoInstallOnAppQuit=true`, `allowDowngrade=false`, `forceDevUpdateConfig=true`. `services/UpdateService.js:250-259`.
- Request headers: all GS-* headers plus `GS-Update-Channel: stable|beta` (from user-config `preferences.updateChannel`; beta is honored server-side for dogfood users only), the UA, **and the session cookie**. The server can therefore tie update checks to the account. `services/UpdateService.js:107-164`.
- The server returns 204 when no update is available. `services/UpdateService.js:288-294`, `utils/updateFeedInfo.js:6-13`.
- Schedule: first check 3 s after init, then every 30 min (`checkAndDownloadSilently`). `main/index.js:4587-4608`, `services/UpdateService.js:1020-1029`, `:1314`.
- Beta→Stable: fetches `latest-mac.yml?channel=stable` **without** standard headers so the server returns the full manifest. Uses `parseUpdateFeedManifest` + `pickInstallerUrl` and semver compares to detect a "stranded" install. `services/UpdateService.js:501-531`.
- A pending-upgrade breadcrumb `pending_upgrade.json` in userData is used for upgrade-result telemetry. `services/UpdateService.js:1328`.
- Code integrity relies on electron-updater (Squirrel.Mac signature check on macOS) **[I]**. Local STT model archives are verified by SHA-256 from built-in definitions **[O]** `services/ComponentManager.js:549-554`, `services/BuiltinComponents.js:31-35`.

### 5.2 Telemetry
- **Sentry** (`@sentry/electron`) is initialized first in main. Release `speakly@<ver>`, environment `Prod`. Minidumps upload immediately via Crashpad (`electronMinidumpIntegration`). **[O]** `main/index.js:54-59`.
  - DSN exists: Prod `https://<REDACTED>@sentry.westus2.prod.sspark.ai/2`; Dev/Localhost use `sentry.westus2.dev.sspark.ai/2`. **[O]** `config/EnvProvider.js:170`, `:249`, `:327`.
  - `Sentry.setUser({id, email})` is set after login. **[O]** `main/index.js:366`, `:3315`. The renderer also calls `Sentry.init()` **[O]** `renderer/main.js:52`.
  - No opt-out gate is visible at the init site **[I]**.
- **Report service** (`POST /api/v2/report`, signed v1, no cookie) **[O]** `services/ReportService.js`:
  - Schedule: first report after 10 s, ticks every 60 s, sends at most every 15 min, plus immediately on login/endpoint change. `:45-56`, `:85-88`, `:151-155`.
  - Base fields: `cuid`, `appid`, `version`, `login_endpoint`. System fields: OS name/version/arch, platform, locale, CPU count, total memory. `:81-95`.
  - Session block: **user_id, user_email, user_name**, membership_type. `:397-412`.
  - Event arrays (capped at 100):
    - login sessions (provider, states with timings, error)
    - WS sessions, voice sessions, dict timing
    - netdiag runs: an allowlist that excludes proxy host/port (`services/diag/diagTelemetry.js:11-13`)
    - app_open, upgrade click/result, native load failure, hotkey presses
    - counters per input mode / translation / clipboard / screen query / IM style
    - `:151-257`, `utils/ReportUtils.js:33-393`
  - The full report JSON is also written to the local log. `:347`.
  - Can be toggled via `setReportingEnabled`; no UI wiring was checked **[I]** `:118-128`.
- **Post-insert input telemetry** (`POST /api/voice-realtime/feedback/telemetry`, cookie-authenticated) **[O]** `services/NativeService.js:454-572`:
  - Fired after every successful text insertion (macOS AX) unless the after-capture is empty or the field was reset.
  - Sends: app bundle id/name, **web_url**, OS, locale, **before_cursor / selected_text / after_cursor** text before insertion, **inserted_text**, and post-edit text around the cursor plus editing metrics.
  - The server may respond with `corrections` that get auto-added to the local dictionary (`:578-585`).
  - The full payload is logged (`:569`).
  - No user-consent check is visible in this function **[O]**.

### 5.3 Log upload & feedback (user-initiated) **[O]**
- Log upload sequence:
  1. Zip `~/Library/Logs/Speakly/*.log|*.txt|app.log.*|native.log.*` plus a generated `system-info.txt` (includes **hostname**, OS, memory, CPU) and optional extra files such as the netdiag report.
  2. `GET feedback/get-upload-url?file_type=log` returns `{upload_url, private_storage_url}`.
  3. `PUT` the zip to the Azure SAS URL (`x-ms-blob-type: BlockBlob`, no GS headers).
  4. `POST feedback/submit` with `feedback_type=DEBUG_LOG`.
  - Cites: `services/LogUploadService.js:95-152`, `:157-244`, `:267-303`, `services/FeedbackService.js:104-152`.
- Because logs contain full session ids (§1.8), user emails, report JSON, telemetry payloads, and HTTP error bodies, a log upload can disclose credentials and typed text to support **[I]**.
- Feedback submit can upload the **recorded audio** of a history session (opus/wav) plus `transcript`, `response` (polished), `selected_text`, `app_bundle_id`, `created_at`, `client_id`. The description is limited to 2000 chars. `services/FeedbackService.js:28-98`, `:311-327`.
- Netdiag upload goes through the same log upload path. `main/netdiagIpc.js:123-131`.

### 5.4 What leaves the device (summary)

| Data | Destination | Evidence |
|---|---|---|
| Live microphone audio | voice WS `/api/voice-realtime/ws[/flow]`, meeting WS | `config/EnvProvider.js:212-215` [O]; payload details belong to another report |
| App context (bundle id, name, selected/before/after text, URL, element info) | captured per dictation session; used by voice pipeline | `services/VoiceRecognitionService.js:805-845` [O]; exact wire serialization not traced here [I] |
| Screenshot during dictation | disabled by default (`enableScreenshotInContext=false`) | `config/EnvProvider.js:1168-1170`, `services/VoiceRecognitionService.js:807` [O] |
| Screenshot of display under cursor (Screen Query/assistant) | `/api/voice/screen-assistant` as base64; the code comment says it is "never persisted server-side" (an unverifiable server claim) | `services/VoiceModeService.js:3558`, `:3815`, `services/AgentSSEClient.js:51-72`, `:174-176` [O] |
| Selected text for custom commands | `/api/voice-realtime/custom_command` | `services/VoiceModeService.js:4743-4746` [O] |
| Post-insert surrounding text + inserted text + URL | `/feedback/telemetry` | §5.2 [O] |
| Long prompts (Ask Genspark) | `/api/agent/create_shared_prompt` or URL query string | `services/GensparkService.js:39-107` [O] |
| User dictionary words, synced settings | `/user-dict`, `/sync` | §2.3 [O] |
| Hostname (QR requester device, log zip) | QR device_code; log upload | `services/QRAuthService.js:34-43`, `services/LogUploadService.js:233` [O] |
| Identity (user id/email/name) + CUID + hardware | report service, Sentry | §5.2 [O] |
| Clipboard history | stored locally only (no upload found in scope) | `services/ClipboardManager/ClipboardStore.js:725-747` [I] |

---

## 6. Local storage

### 6.1 electron-store (projectName `genspark-flow`) **[O]**
- `device-config` is encrypted with a hard-coded key (`<REDACTED>`; obfuscation, not real protection) **[O]** `services/DeviceConfigService.js:88-93`. Sections and keys:
  - `device.{cuid, appId, appVersion, firstInstallTime, lastUpdateTime, installCount, distributionId}`
  - `debug.showDebugTip`
  - `audio.interactionSounds`
  - `hotkeys.triggerKey` (`fn` on mac / `left_ctrl`)
  - `login.endpoint`
  - Cites: `:552-566`, `:589-601`, `:375`, `:78-79`.
- `device-config-public` is plaintext and dual-writes `device.cuid` only. `services/DeviceConfigService.js:76`, `:94-98`, `:515-531`.
- `user-config` is encrypted with a hard-coded key (`<REDACTED>`). `services/UserConfigService.js:59-64`. Defaults: `preferences{theme:'system', language:'', autoStart_v2:'true', hardwareAcceleration:'true'}` and `window{x:'100', y:'100', width:'1200', height:'800'}` (values are stored as strings). `:1267-1283`. Keys accessed (`services/UserConfigService.js`, grep of get/set calls):
  - `preferences.{audioCodec, autoHideDockIcon, autoStart_v2, closeToTray, floatBarEnabled, hasSeenTrayHint, language, meetingAutoEndEnabled, meetingAutoEndSnoozeUntilSec, meetingFloatingWindowEnabled, muteAudioWhenDictating, promptNewMicrophone, selectedMicrophone, selectedMicrophoneLabel, showDictationMiddleResult, showMicDeviceTip, theme, updateChannel, useRemoteBanner}`
  - `shortcuts.{clipboardPanelShortcut, dictationShortcut, dictationTrigger, handsFree, handsFreeMouseButtons, handsFreeNoWake, screenQueryShortcut, screenRecordingShortcut, screenshotShortcut, scrollCaptureShortcut, selectionTranslatePopupShortcut, selectionTranslateReplaceShortcut, translation}`
  - `voiceModes.{agentModeEnabled, dictationEnabled, noWakeModeEnabled, screenQueryEnabled, voiceInputMode}`
  - `dictation.{autoDetectLanguages, languageVariantMode, outputLanguageMap, spokenLanguages}`
  - `clipboardManager.{enabled, ignoredApps, keystrokeOverlay, maxClips, saveDir, screenshotEnabled, scrollshotTipShown, showOnCopy}`
  - `promos.{audioSourceGuideShownCount, handsFreePromoShown, screenAssistantPromoShown}`
  - `reminders.lastVoiceUsedDate`
  - `debug.mockQuotaError`
  - `window.{x, y, width, height}`
- Renderer localStorage: `genspark_selected_microphone`. `utils/StorageKeys.js:14-17`.
- Other files in userData: `<LoginSession*>.enc|.plain` (§1.8), `test_config.json`, `pending_upgrade.json`, and `components/` (STT models). `config/EnvProvider.js:1074-1080`.

### 6.2 SQLite `<userData>/genspark-flow.db` (better-sqlite3; drizzle-orm used by HistoryService) **[O]**
- `history`: id, original_text, polished_text, focused_app, focused_app_name, focused_app_bundle_id, focused_app_window_title, window_web_title, window_web_domain, window_web_url, mode, status, audio_local_path, audio_metadata, duration, detected_language, mic_device, mic_device_info, word_count, created_at, updated_at, user_id, app_version. Migrations add selected_text, before_text, and more. Indexes cover (user_id, created_at), status, language, and app name/bundle. `services/HistoryService/HistoryService.js:123`, `:236-275`, `:289-300`.
- `stats` (single row id=1): total_duration, total_words, session_count, last_updated. `services/HistoryService/HistoryService.js:277-289`.
- `dictionary`: id, word, pronunciation, dict_type, user_id, created_at, updated_at, usage_count, last_used_at. Unique index on (word, user_id, dict_type). `services/DictionaryService/DictionaryService.js:72`, `:318-360`.
- `dict_sync_meta`: (user_id, dict_type) PK, cloud_mtime. `services/DictionaryService/DictionaryService.js:341-348`.
- `clipboard_clips`: content_type ∈ {text, html, image, file_path}, text_content, image_data BLOB, content_hash, source_app, created_at, last_used_at, use_count, is_pinned. `clipboard_clip_representations`: clip_id FK with cascade, format, data BLOB. `services/ClipboardManager/ClipboardStore.js:65`, `:725-747`.
- `recording_sessions` (meetings): id, title, content, timestamps, duration, status, sample_rate (24000), channels, bits_per_sample, mode, file_path, total_bytes, chunk_count, error_message, audio_format, audio_codec, task_id, category, metadata, local_id. `services/Meeting/RecordingStorage.js:89`, `:136-158`.
- Typed text, window titles, URLs, and clipboard contents (including images) are stored **unencrypted** in this DB **[O]** (no SQLCipher or encryption key is passed to `new Database(path)`, per `services/HistoryService/HistoryService.js:205`).
