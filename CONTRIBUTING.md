# Contributing to Audar Capture

Thanks for helping build Audar Capture. This guide keeps contributions simple and reviewable.

## Choose work

Start in the [work queue](docs/BACKLOG.md). Check the linked issue and recent merges before implementing. For a new task, use the delivery issue template and reference its backlog ID. Document the intended user outcome, dependencies and [test cases](docs/ACCEPTANCE.md). Keep one reviewable outcome per pull request.

Use the [architecture map](docs/ARCHITECTURE.md), [layout proposals](docs/design/README.md) and [release brief](docs/RELEASE.md). Keep proposed behaviour separate from the current [functional spec](docs/SPEC.md).

## Before you start

- For anything larger than a small fix, open an issue first so we can agree on the approach.
- Keep pull requests focused: one change per PR, with tests where it makes sense.

## Development setup

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d macos
```

See the [README](README.md) for prerequisites and macOS permission tips.

## Pull request checklist

- `flutter analyze` reports no issues and `flutter test` passes.
- New user-facing text goes in **all** ARB catalogues in `lib/l10n/` (`app_en.arb`, `app_zh.arb`,
  `app_zh_Hant.arb`). Then run `flutter gen-l10n`.
- Follow the existing code style (`analysis_options.yaml`); format with `dart format`.
- Write clear commit messages that say what changed and why.

## Original work only

Only contribute code, text and assets that you wrote yourself or that come from a source whose
licence allows inclusion (keep its copyright notice and licence, and say where it came from in the
PR). Do not contribute code, assets or material copied, decompiled or reverse-engineered from
proprietary software.

## Licensing

Audar Capture is intended to be released under the Apache License 2.0 (see the README). By
submitting a contribution, you confirm that you have the right to submit it and agree that it may
be distributed under the Apache License 2.0.

## Security and privacy

Never commit credentials, API keys, signing certificates or personal data. To report a security
issue, contact AudarAI privately via [audarai.com](https://audarai.com) instead of opening a
public issue.
