# Contributing to Audar Capture

Thanks for helping build Audar Capture. This guide keeps contributions simple and reviewable.

## Choose work

Start in the [work queue](docs/BACKLOG.md). Check the linked issue and recent merges before implementing. For a new task, use the delivery issue template and reference its backlog ID. Document the intended user outcome, dependencies and [test cases](docs/ACCEPTANCE.md). Keep one reviewable outcome per pull request.

Use the [architecture map](docs/ARCHITECTURE.md), [layout proposals](docs/design/README.md) and [release brief](docs/RELEASE.md). Keep proposed behaviour separate from the current [functional spec](docs/SPEC.md).

## Before you start

- For anything larger than a small fix, open an issue first so we can agree on the approach.
- Keep pull requests focused: one change per PR, with tests where it makes sense.

## Cloud checks

Open [Quality checks](https://github.com/AudarAI/Audar-Capture/actions/workflows/checks.yml) or [Desktop builds](https://github.com/AudarAI/Audar-Capture/actions/workflows/desktop.yml) for the commit under review. Both run on pull requests and pushes to main. Maintainers can also use **Run workflow** to retest a selected revision. No local SDK is required to review the results.

- Quality checks run formatting, static analysis and separate Linux and Windows test jobs.
- Desktop builds compile release bundles on native Linux, macOS and Windows hosts. The macOS job also runs the macOS tests, because GitHub has few Macs and each job waits for one. It builds even when those tests fail.
- **Cancelled is not failed.** GitHub cancels a macOS job that has waited about 15 minutes for a machine. No code ran. [Retry jobs that never got a machine](https://github.com/AudarAI/Audar-Capture/actions/workflows/retry-unassigned.yml) queues it again, up to five times. Do not push or rebase to restart it: that starts every job over.
- Download the seven-day diagnostic artifacts from the build summary. They include the revision, target, architecture, build status and diagnostic counts. Open the linked run for full step logs. Never put private data in fixtures or logs.
- The check and build workflows use read-only repository access and no signing secrets. The retry workflow can only restart jobs, and runs no repository code. A green build does not certify microphone integration, signing or installer compatibility. Use the [manual checks](docs/ACCEPTANCE.md) for those.

### Formatting baseline

The [initial full-tree check](https://github.com/AudarAI/Audar-Capture/actions/runs/52718609872/job/163158437593) found existing formatting differences at the pre-CI source revision `bf9d13f`. CI reports all differences and fails on unformatted Dart files added or modified under lib or test. It compares against the PR base or previous main revision. Manual runs compare against the pre-CI revision. A temporary runner-only sample verifies rejection and recovery without editing the checkout.

### Tests

All suites pass on Linux, macOS and Windows, so a red test job is a problem in the change or in the test. No tests are excluded.

CI machines are slower than a laptop and run several test files at once. To keep a test from failing at random there:

- **Wait for the result, not for a time.** Use `eventually(() => ...)` from [test/support/eventually.dart](test/support/eventually.dart) before asserting that background work has finished. Use a fixed delay only to show that something does *not* happen.
- **Never use the real machine.** Pass fakes for plugins, and `TestHome` or a temporary folder for files. [flutter_test_config.dart](test/flutter_test_config.dart) replaces the sign-in link plugin for every test.
- **Delete temporary folders with `deleteTempDir`.** Windows refuses to delete a file that is still being closed.
- **Finish what you start.** Wait for a recorder or session to stop before the test ends.

## Development setup

To reproduce CI locally, use Flutter 3.47.7 (Dart 3.13.5), matching the project revision. Use the native host for each target. The Linux dependency list is in [desktop.yml](.github/workflows/desktop.yml).

```bash
flutter pub get --enforce-lockfile
dart format --output=none lib test
# Run on Linux with the PR base available locally
git diff --name-only -z --diff-filter=ACMRT origin/main HEAD -- 'lib/*.dart' 'test/*.dart' | xargs -0 -r dart format --output=none --set-exit-if-changed
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
# Replace macos with linux or windows on those hosts.
flutter build macos --release --no-pub
git diff --exit-code --stat HEAD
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
