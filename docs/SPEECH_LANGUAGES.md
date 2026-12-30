# Spoken languages

Spoken languages are the languages someone speaks. They are a separate setting from the interface language (`preferences.language`). This page lists what each speech engine accepts, based on what the client sends today. Where the client can't tell what a server accepts, the value is marked unknown and the picker doesn't offer it.

## What each engine accepts

| Engine | Request field | Automatic | Languages offered | Regional variants | Secondary language |
|---|---|---|---|---|---|
| Audar Cloud dictation and meeting live text | `language` query on `/v1/speech/audio/transcriptions/ws` | Yes: omit `language` and the server detects it | `ar`, `en`, `zh`, `ja`, `ko`, `es`, `fr`, `de`, `pt`, `ru` | None offered | No: one `language` per connection |
| Live Translation (cloud) | `source_lang` on `/v1/speech/audio/translations/ws`; `language` when translation is Off | Yes: omit it | Same as Audar Cloud | None offered | No |
| On this Mac (Audar-ASR-V2-Edge) | `mode` form field on `POST /v1/audio/transcriptions` | Yes: `mode=auto` detects Arabic or English per recording (it does not mix them within one recording) | `ar`, `en` | Gulf Arabic, conversational: `mode=emirati` | Arabic with English: `mode=auto` (per-recording detection, not code-switching) |

### Audar Cloud

- `buildAudarWsUrl` sends one `language` value or none. Server events report the detected `language`.
- The settings label only ever documented `zh`. The client can't tell which codes the speech socket accepts. The picker offers just the bare codes the app already sends to Audar as meeting `notes_language`.
- Regional tags such as `zh-TW` or `en-GB`, extra spoken languages and any other code are unknown, so they aren't offered.
- The socket also takes `context` for hotwords and `provider`. Neither is set from settings.
- `DictationController` passes a context map to `session.start` (`language`, `language_settings`, `spoken_languages` from `dictation.spokenLanguages`). `AudarSttSession` doesn't send that map: the only `start` frame is `{"type":"start"}`. Those values don't reach the server today, and this work doesn't change that.

### Cloud meetings

- Meeting live text uses the same socket and `language` as dictation (`MeetingLiveTranscriber`).
- Uploading a meeting (`POST /meetings`) sends `notes_language` (`auto`, `en`, `zh`, `ja`, `ko`, `es`, `fr`, `de`, `pt`, `ru`, `ar`). That's the language the AI notes are written in, not the spoken language. The server detects the transcript language and returns it as `transcript_language`.
- Upload doesn't send a spoken-language field, so the notes language stays its own setting (`recordingPreferences.notesLanguage`).

### Live Translation

- Targets are `en-US`, `zh-CN`, `ja-JP`, `ko-KR`, `es-ES`, `fr-FR`, `de-DE`, `ru-RU` and `pt-BR` (`ltTargetLanguages`, `recordingPreferences.targetLanguage`). They're output languages, not spoken ones.
- Live Translation always uses Audar Cloud, so it receives the cloud value as `source_lang`.

### On this Mac

- `edgeTranscribePcm` and `edgeTranscribeFile` send `mode`, `beam`, `fast`, `timestamps` and `itn` to the model's own `edge/server.py`, which is downloaded from Hugging Face and isn't in this repository.
- The app has only ever sent four `mode` values: `auto` (labelled "Arabic and English"), `ar`, `en` and `emirati` (labelled "Gulf Arabic (conversational)"). No other values are claimed.
- The answer includes the detected `lang`.
- On-device meetings, the re-transcription pass and Settings › Try it use the same `mode`.

## How the choice is stored

- `speech.languages` holds a JSON list of ids, main language first. An empty list means Automatic. `ar-gulf` is an internal id for the Gulf variant, not a BCP-47 tag.
- `SettingsRepository.cloudSpeechLanguage` and `edgeSpeechMode` turn the choice into each engine's value (`lib/core/i18n/speech_languages.dart`).
- If the choice doesn't suit an engine, that engine gets its automatic value (`language` omitted, or `mode=auto`). Settings says so, next to the languages and next to the engine choice. The engine is never switched to fit the languages, and the languages are never changed without the user.
- Saving also writes the effective values to the old keys `connection.audarLanguage` and `speech.edgeMode`, so an earlier build reads the same thing.

### Migration

On the first launch with this version, `migrateSpeechLanguages` writes `speech.languages` once:

- On this Mac selected: `speech.edgeMode` maps `auto` to Automatic, `ar` to Arabic, `en` to English and `emirati` to Gulf Arabic.
- Audar Cloud selected: `connection.audarLanguage` maps empty to Automatic. An offered code (any case) becomes that code. Any other single token, such as `zh-TW`, is kept as it was and still sent to the cloud, labelled "Kept from an earlier version". Text with spaces can't be a code and becomes Automatic.
- Only the selected engine's old value carries over. If the two old values disagreed, the other engine now uses the migrated choice, or its automatic value if the choice doesn't suit it.

## Picker

The picker is `SpokenLanguagePickerController` (`lib/app/spoken_language_controller.dart`) plus `SpokenLanguagePicker` / `showSpokenLanguagePicker` (`lib/ui/widgets/spoken_language_picker.dart`). Settings opens it in a dialog, and onboarding can embed `SpokenLanguagePicker` with its own controller.

- It shows native names, with the name in the interface language underneath.
- Search covers native, English and localised names, codes and variant terms. Enter adds the first match, and Escape or Cancel discards the draft.
- It offers only the selected engine's languages, variants and combinations.
