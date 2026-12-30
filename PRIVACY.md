# Processing guide for contributors and testers

This describes the current desktop paths. It does not establish a retention policy or guarantee offline access. Sign-in and model downloads are separate from speech processing.

| Task | Where processing happens | What to explain in the UI |
|---|---|---|
| Dictation | AudarAI cloud by default, optional local engine on Apple silicon | Identify the selected engine before capture |
| Meeting transcription | Cloud or optional on-device engine, with optional local speaker labels | Distinguish microphone and system audio |
| AI meeting notes | Cloud | Local transcription does not imply local summarisation |
| Live translation | Cloud | Explain remote processing and saved local history |
| Clipboard history | Opt-in local history | Copied items can contain sensitive information |

Local recordings, meetings and history can reside under `~/.audar`. Do not attach this directory, private audio, tokens, full transcripts or raw logs to public issues. Use synthetic examples. Obtain permission from participants before recording.

## Evidence needed before wider release

Trace each path with test data. Record categories of data sent, endpoints by service, local files, deletion behaviour, retention owner and what happens offline. Include imported recordings and model downloads. Verify any fallback behaviour explicitly. Flag unverified retention or deletion claims for review before publishing user-facing assurances.

For private security reporting see [Contributing](CONTRIBUTING.md#security-and-privacy).
