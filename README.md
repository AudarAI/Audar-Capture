<p align="center">
  <img src="assets/branding/audarcapture_b2_macos_squircle_light_1024.png" alt="Audar Capture logo" width="128" height="128">
</p>

<h1 align="center">Audar Capture</h1>

<p align="center"><strong>Voice Beyond Words.</strong></p>

<p align="center">
  The voice interface for the AI era. Express yourself, capture ideas and get things done
  with your voice.
</p>

<p align="center">
  <a href="https://audarai.com">Website</a> ·
  <a href="https://github.com/AudarAI/Audar-Capture">GitHub</a> ·
  <a href="https://huggingface.co/audarai">Hugging Face</a>
</p>

<p align="center">
  <img alt="Platform: macOS" src="https://img.shields.io/badge/platform-macOS-111215">
  <img alt="Built with Flutter" src="https://img.shields.io/badge/built%20with-Flutter-111215">
</p>

<p align="center">Built by <a href="https://audarai.com">AudarAI</a>.</p>

---

## Why Audar Capture

**Express. Remember. Act.**

| | |
|---|---|
| **Express** | Turn thoughts into communication. |
| **Remember** | Turn conversations into knowledge. |
| **Act** | Turn intentions into actions. |

And five principles:

- **Open Source**: built in the open.
- **Privacy First**: your voice and your data are yours.
- **Model Independent**: not tied to any single AI model or provider.
- **Arabic First, Globally Multilingual**: designed for Arabic and the world's languages.
- **Local and Cloud Flexibility**: run where it makes sense for you.

Some of these principles describe where the project is heading rather than what ships today. The
[Roadmap](#roadmap) shows the difference.

## Key Features

Available today (macOS):

- **Dictation anywhere.** Hold a global shortcut (Fn by default) in any app, speak, and release.
  The text is inserted at your cursor. Hands-free mode is also available.
- **Meeting Notes.** Record a meeting with a live transcript, then get speaker-labelled
  transcripts and AI-written notes. On macOS 14.4+ the recording includes what your Mac plays
  (the other people on a call), not just your microphone. Edit, rename speakers and export as
  TXT, Markdown or SRT. Import existing audio or video files. On macOS 14.2+, Audar Capture can
  detect when a meeting app starts using the microphone and offer to record.
- **On-device speech (optional).** On Apple silicon, dictation and meeting transcripts can run on
  your Mac with Audar-ASR-V2-Edge, downloaded from Settings › Speech engine. An optional
  speaker-labels add-on (Audar-Diarization-V1) shows who is speaking, live, in meetings
  transcribed on your Mac. Audio does not leave the Mac.
- **Live Translation.** Live transcription with sentence-by-sentence translation, in the window or
  as floating subtitles over any app. Sessions are saved to a local history.
- **Clipboard history.** An opt-in, searchable history of copied text, images and files, with a
  floating panel (⇧⌘V), screenshots, scrolling capture and screen recording.
- **Menu bar app.** Microphone selection, usage stats and quick access from the menu bar.
- **Interface languages.** English, Simplified Chinese and Traditional Chinese.

Speech recognition, translation and meeting notes run on the AudarAI cloud service and require an
Audar account, except where the on-device engine is chosen: then dictation and meeting transcripts
are made on your Mac (AI notes and Live Translation still use the cloud). Local recordings,
on-device meetings and history are stored under `~/.audar` on your Mac.

## Getting Started

1. Build and run the app (see below).
2. Sign in with your Audar account when prompted.
3. Grant **Microphone** and **Accessibility** access when asked. Accessibility is needed to insert
   text into other apps.
4. Hold **Fn** in any text field, speak, and let go.

## Installation and Development

Prerequisites: [Flutter](https://docs.flutter.dev/get-started/install) (stable channel, Dart
3.13.5 or newer) and, for macOS builds, Xcode.

```bash
git clone https://github.com/AudarAI/Audar-Capture.git
cd Audar-Capture
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

Project layout:

```
lib/core/       pure logic: protocol, audio, hotkeys, languages, settings, helpers
lib/services/   sign-in, speech sessions, dictation, meetings, live translation, clipboard
lib/platform/   platform interfaces (microphone, text insertion, hotkeys, permissions)
lib/ui/         Flutter UI
lib/l10n/       localisation catalogues (ARB) and generated code
macos/Runner/   native macOS integrations (Swift)
test/           unit, widget and service tests
```

**macOS permissions while debugging.** `flutter run` launches the app as a child of your terminal
or IDE, so macOS applies permission prompts to the terminal, not to Audar Capture. Either grant
Microphone and Accessibility to your terminal or IDE, or build with `flutter build macos --debug`
and open the `.app` from Finder. Debug builds are ad-hoc signed, so permissions may need to be
re-granted after a rebuild; setting a development team in Xcode avoids this.

**Using a different API endpoint.** Development builds can point at another Audar API origin with
`--dart-define=AUDAR_API_BASE=https://…`.

**Building a macOS release.** `tool/release_macos.sh` builds `build/dist/Audar Capture-<version>.dmg`.
Set `AUDAR_SIGN_IDENTITY` to a Developer ID Application identity and `AUDAR_NOTARY_PROFILE` to a
`notarytool` keychain profile to sign, notarize and staple it; without them the DMG is ad-hoc signed
and only opens without a warning on the Mac that built it.

## Supported Platforms

| Platform | Status |
|---|---|
| macOS 12+ | Supported. Meeting detection needs macOS 14.2+. |
| Windows | Experimental. Global shortcuts, text insertion into other apps and the floating panels are macOS-only for now. |
| Linux | Experimental. Same limitations as Windows. |
| iOS, Android | Planned. |

## Roadmap

Planned, not yet available:

- [ ] Arabic-first multilingual support
- [ ] Local and offline AI inference
- [ ] Built-in AI model manager
- [ ] AudarAI Cloud integration
- [ ] Third-party AI providers and custom endpoints
- [ ] Intelligent dictation and rewriting
- [ ] Meeting intelligence and personal memory
- [ ] Voice-driven AI agents and actions
- [ ] Audar Capture hardware integration
- [ ] Cross-platform support

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue
or pull request.

## License

Audar Capture is intended to be released under the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0). The licence will be added before
the first public release. Until a `LICENSE` file is present, no licence is granted.

- Dart packages are used under their own licences; see `pubspec.yaml` and `pubspec.lock`.
- The platform runner files in `macos/`, `windows/` and `linux/` come from the Flutter project
  template (© The Flutter Authors, BSD 3-Clause licence).
- The Audar Capture logo and icons are AudarAI assets.

## About AudarAI

**Speak with Everyone. Interact with Everything.**

Audar Capture is developed by AudarAI.

[audarai.com](https://audarai.com) · [GitHub](https://github.com/AudarAI) ·
[Hugging Face](https://huggingface.co/audarai)
