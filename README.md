<p align="center"><strong>English</strong> &nbsp; · &nbsp; <a href="README.ar.md">العربية</a> &nbsp; · &nbsp; <a href="README.zh-CN.md">简体中文</a></p>

<img src="docs/assets/voice.svg" width="100%" alt="Audar Capture — Voice Beyond Words.">

<p align="center">
  <strong>Dictate into any app, capture a meeting and follow live translations on your Mac.</strong><br>
  Arabic-first, globally multilingual.
</p>

<p align="center">
  <a href="https://www.audarai.com/capture">Watch the film</a> &nbsp; · &nbsp;
  <a href="#getting-started">Get started</a> &nbsp; · &nbsp;
  <a href="PRIVACY.md">Privacy</a> &nbsp; · &nbsp;
  <a href="ROADMAP.md">Roadmap</a> &nbsp; · &nbsp;
  <a href="https://github.com/orgs/AudarAI/projects/2/views/1">Project board</a>
</p>

## [v0.2.0 · Developer Preview](https://github.com/AudarAI/Audar-Capture/releases/tag/v0.2.0)

[macOS · Apple silicon (.dmg)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg) · [Mac SHA-256](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg.sha256) · [Windows x64 (.exe)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-windows-x64-unsigned-preview.exe) · [Linux x86_64 (.AppImage)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.AppImage) · [Ubuntu 24.04 (.deb)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.deb) · [Windows & Linux SHA-256](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/SHA256SUMS)

For testing only. The Windows installer is unsigned. Both Linux packages target Ubuntu 24.04 x86_64. Some automated tests fail. The Mac download is signed with Developer ID and notarized by Apple.

## Key features

### Speak where you write

Place your cursor in a message, hold <kbd>Fn</kbd> and speak. Release to insert your words. Use hands-free mode for longer drafts.

> **Try a voice note**<br>
> <span dir="rtl">موعدنا يوم الخميس الساعة الثالثة.</span><br>
> Our meeting is on Thursday at three.

### Keep the conversation

Record a meeting or import audio or video. Follow the transcript, rename speakers and review AI notes. Export the result as TXT, Markdown or SRT. No dedicated recorder is required.

On macOS 14.2 and later, Capture can offer to record when a meeting app starts using the microphone. On 14.4 and later, include the other side of the call with system audio.

### Follow along across languages

See live translations sentence by sentence, in a window or as floating subtitles over another app. Revisit sessions in local history.

<details>
<summary><strong>More desktop tools</strong> · Clipboard, screenshots and menu bar</summary>

Enable searchable clipboard history for text, images and files. Press <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>V</kbd> to open the panel. Capture also supports scrolling screenshots and screen recording. Use the menu bar to change microphones or check usage.

</details>

## Where your voice is processed

| Feature | On your Mac¹ | AudarAI Cloud |
|---|:---:|:---:|
| Dictation | Yes | Yes |
| Meeting transcription | Yes | Yes |
| AI meeting notes | — | Yes |
| Live translation | — | Yes |

¹ On Apple silicon, open **Settings → Speech engine** and download [Audar-ASR-V2-Edge](https://huggingface.co/audarai). Add Audar-Diarization-V1 for local speaker labels. Local transcription keeps audio on your Mac. Generating AI notes still uses the cloud.

Cloud features require an Audar account. Local recordings, on-device meetings and history are stored under `~/.audar`. [Read the processing guide →](PRIVACY.md)

## Getting started

1. On Apple silicon, open the [DMG](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg) and drag Audar Capture to Applications. Open the app and sign in when prompted. To build from source, see the [developer guide](#installation-and-development).
2. Allow Microphone access for recording and Accessibility for inserting text into other apps.
3. Choose your speech engine, then try <kbd>Fn</kbd> in any text field.

## Supported Platforms

| Platform | Status |
|---|---|
| macOS 12+ | Supported. Meeting detection needs macOS 14.2+. |
| Windows | Experimental. Global shortcuts, text insertion into other apps and the floating panels are macOS-only for now. |
| Linux | Experimental. Same limitations as Windows. |
| iOS, Android | Planned. |

## Why Audar Capture

**Express** what you want to say. **Remember** the conversations you want to keep.

We plan to help you **Act** on spoken instructions with a chance to review each action. **Protect** is an early research direction exploring voice authenticity.

[Product principles](MANIFESTO.md) · [Roadmap](ROADMAP.md) · [Design proposals](docs/design/README.md)

## Contributing

[Find a task on the board](https://github.com/orgs/AudarAI/projects/2/views/1) or [browse the contributor tracker](https://github.com/AudarAI/Audar-Capture/issues/44). Comment on the issue to claim it and link your pull request.

[Contribution guide](CONTRIBUTING.md) · [Architecture](docs/ARCHITECTURE.md) · [Work queue](docs/BACKLOG.md) · [Acceptance tests](docs/ACCEPTANCE.md) · [Release checklist](docs/RELEASE.md)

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

<details>
<summary>Project layout, macOS permissions and release builds</summary>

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

**Building a macOS release.** `tool/release_macos.sh` builds a DMG in `build/dist/`.
Set `AUDAR_SIGN_IDENTITY` to a Developer ID Application identity and `AUDAR_NOTARY_PROFILE` to a
`notarytool` keychain profile to sign, notarize and staple it as `Audar Capture-<version>.dmg`.
Without them the file is named `…-unsigned-local.dmg` (ad-hoc signed, opens only on the Mac that
built it) or `…-not-notarized.dmg`. Add `AUDAR_DISTRIBUTION=1` for a public release: the script then
stops before building if either setting is missing. It prints the architectures and SHA-256 at the end.

</details>

## Roadmap

Follow [release milestones](https://github.com/AudarAI/Audar-Capture/milestones) and the [product roadmap](ROADMAP.md).

## License

Audar Capture’s original code is licensed under the [Apache License 2.0](LICENSE).
Third-party components retain their own licences. The licence does not grant trademark rights.

- Dart packages are used under their own licences; see `pubspec.yaml` and `pubspec.lock`.
- The platform runner files in `macos/`, `windows/` and `linux/` come from the Flutter project
  template (© The Flutter Authors, BSD 3-Clause licence).
- The Audar Capture logo and icons are AudarAI assets.

## About AudarAI

**Speak with Everyone. Interact with Everything.**

Audar Capture is developed by AudarAI.

[audarai.com](https://audarai.com) · [GitHub](https://github.com/AudarAI) ·
[Hugging Face](https://huggingface.co/audarai)
