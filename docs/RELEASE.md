# Release engineering brief

PR checks and desktop build verification run on GitHub-hosted runners. Installer packaging and release automation below are proposals. The existing [macOS script](../tool/release_macos.sh) is the starting point. No automated publishing is enabled by this document.

## Implementation contracts

| File | Trigger and inputs | Required output |
|---|---|---|
| .github/workflows/checks.yml | Pull request and main, read-only permissions, pinned compatible Flutter SDK | Dependency resolution from lockfile, formatting report, flutter analyze and flutter test. Report existing baseline failures explicitly |
| .github/workflows/desktop.yml | Checked revision on native macOS, Windows and Linux runners | Release-mode builds with platform, architecture, commit and diagnostic reports. Keep diagnostics available if another job fails |
| tool/package_windows.ps1 | Windows bundle, version and architecture | Versioned installer with bundled dependencies and uninstall support. Verify publisher before stable distribution |
| tool/package_linux.sh | Linux bundle, version and architecture | AppImage and DEB, declared dependencies and clean-host smoke results |
| .github/workflows/release.yml | Maintainer-approved version tag matching pubspec.yaml on a reviewed commit | Draft release with tested packages, SHA-256 manifest, notes and known limitations |

## Mac preview runbook

1. Reconcile the tag, app version and build number. Review unresolved [P0 issues](BACKLOG.md), licence and redistribution clearance, and verified OS support. Stop for data loss, undisclosed uploads, broken core capture or missing distribution approval.
2. Run [development checks](../README.md#installation-and-development). Build from a clean checkout. On a trusted Mac configure the Developer ID identity and notary profile described in the [script](../tool/release_macos.sh). Run `tool/release_macos.sh`. Missing signing inputs disqualify the output from public release.
3. Verify the app signature and Gatekeeper assessment, validate stapling and run A6 on the final downloaded artifact. Test each claimed architecture. Record names and checksums after signing.
4. Draft notes with changes, supported systems, permission changes, limitations, download links and previous working version. Have a maintainer compare the downloaded hash and approve publication. Use a prerelease for preview builds.
5. If a regression appears, suspend update delivery, flag the affected version, point users to the previous verified release where data compatibility allows and issue a new version. Never replace a published binary under the same version.

## Trust boundaries

Keep PR builds separate from publishing. Never sign untrusted fork artifacts. Use restricted environments, short-lived credentials where possible and an isolated signing keychain. Limit write access to the release job. Avoid secrets in output. A checksum alone is insufficient for automatic updates. Verify signed metadata and payload identity before installation.
