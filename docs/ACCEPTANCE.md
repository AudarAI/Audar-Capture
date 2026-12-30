# Test plan · unexecuted

Record commit, OS and architecture, engine, input device, app version, locale, expected/actual result and redacted evidence. Use invented content. Repeat timing checks five times and report range and median. Separate first launch from subsequent runs. Do not treat an automated build as an installation test.

| ID | Exercise | Expected result |
|---|---|---|
| A1 | Start speaking “Seven blue boats” immediately on shortcut press with built-in and multichannel inputs | First word present, no silent capture or duplicate insertion. Record time to first audio |
| A2 | Dictate numbered phrases across two segment boundaries and release on the last word | No missing or repeated numbers. Measure release to insertion, explain any remaining delay |
| A3 | Generate cloud notes for a short meeting with one decision. Repeat with empty and failed responses | Decision visible on success. Empty/error offers retry and preserves transcript |
| A4 | Speak “موعدنا يوم الخميس الساعة الثالثة. هل يناسبك؟” with a pause inside the first sentence | Readable punctuation and sentence boundaries. Measure start to ready and first text separately |
| A5 | Start translation, feed silence, speak one sentence, stop and immediately restart | Silence yields no invented text. Last sentence appears once. Next start accepted or clearly queued |
| A6 | Install the downloaded DMG on a clean compatible Mac. Verify signature, notarisation and version. Dictate and reopen | Normal launch without bypasses, matching version, working insertion and persisted settings |
| A7 | Deny microphone, grant later, change input and shortcut, try practice twice | Meter and key respond, no text leaks to another app, setup can be skipped and replayed |
| A8 | Search العربية and English, select supported variants, reopen and test mixed input at 200% text size | Selection persists. Logical reading order and keyboard navigation, no clipped actions |
| A9 | Install, launch, record, export, upgrade and uninstall on a fresh OS | No developer tools needed. Unsupported controls explained. Upgrade preserves test history |
| A10 | Try valid, interrupted, wrong-architecture and tampered updates | Only verified compatible updates install with consent. Existing version survives failure |
| A11 | Import twice through a simulated retry, go offline, then delete at source | One item per transfer, local items usable, deleted record absent after refresh |

## Platform evidence matrix

Replace each dash with pass, fail, unsupported or blocked and a link to evidence. Split rows by OS version or architecture when results differ.

| Target | Install | Mic | Shortcut / insert | Overlay | System audio | Local ASR | Import / export |
|---|---|---|---|---|---|---|---|
| macOS Apple silicon | — | — | — | — | — | — | — |
| macOS Intel | — | — | — | — | — | — | — |
| Windows x64 | — | — | — | — | — | — | — |
| Linux X11 | — | — | — | — | — | — | — |
| Linux Wayland | — | — | — | — | — | — | — |

Automate session boundaries, empty responses and cancellation using fake services in test/services. Use widget tests for focus, language selection and error states. Keep OS prompts, physical audio and installer checks manual until reliable fixtures exist.
