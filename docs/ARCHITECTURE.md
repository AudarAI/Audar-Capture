# Where to make a change

Read the [functional requirements](SPEC.md) for stable IDs and the [design brief](design/README.md) for proposed behaviour. Follow existing controllers before introducing abstractions.

| Concern | Start here | Evidence |
|---|---|---|
| App composition and navigation | [App services](../lib/app/app_services.dart), [Flutter shell](../lib/ui/audar_app.dart), [pages](../lib/ui/pages/) | [Widget tests](../test/ui/) |
| Shortcuts, permissions and integration | [Platform interfaces](../lib/platform/), [macOS adapters](../macos/Runner/), [services](../lib/services/) | [Platform tests](../test/platform/) and physical OS checks |
| Streaming speech | [Dictation](../lib/services/dictation/), [STT](../lib/services/stt/), [protocol](../lib/core/protocol/) | Dictation controller and STT session tests |
| Local models | [Edge services](../lib/services/edge/), [speech settings](../lib/ui/pages/speech_engine_section.dart) | Edge launcher, model manager and session tests |
| Meetings | [Recorder and API](../lib/services/meetings/), [local processing](../lib/services/meetings/on_device/) | Recorder, live transcription, API and on-device tests |
| Translation | [Translation services](../lib/services/live_translate/) | Live translator and session tests |
| Spoken languages | [Engine support and storage](SPEECH_LANGUAGES.md), [tables](../lib/core/i18n/speech_languages.dart), [picker](../lib/ui/widgets/spoken_language_picker.dart) | Speech language, routing and picker tests |

## Boundaries to preserve

- Dictation starts from a shortcut or UI control. Follow permission, audio readiness, intermediate text, finalisation and insertion separately. A late result from an old session must never land in the next one.
- Meeting recording, transcript generation and AI notes have distinct failure modes. Preserve recoverable audio on failure. Surface the operation that failed and retry only that step.
- Keep native differences in platform adapters. Report an unsupported capability explicitly. Keep settings, session state and data routing out of presentation widgets.
- Model downloads and local inference have different network requirements. Never silently switch a local request to cloud processing.

## Proposed extension points

For a unified library, start with a read-only projection of existing sources. Use source plus stable item ID, title, timestamp, processing state and origin. Open the owning feature for edits and deletion. Keep clipboard items separate. Test unavailable cloud records alongside local records.

For a future dual-mode recorder, first reuse file import. Add device discovery, transfer and deduplication behind a separate adapter only after the protocol is known. Use a stable device recording ID across retries. Verify the saved file before acknowledging transfer. Do not auto-delete the device copy.

For voice actions, separate intent recognition from execution. Render a reviewable draft, allow cancellation and require explicit approval before sending or modifying external data.
