# Desktop installers and release review

## Download a test package

Open [Preview installers](https://github.com/AudarAI/Audar-Capture/actions/workflows/installers.yml), choose a **main** run, sign in to GitHub and scroll to **Artifacts**. Each successful platform creates a ZIP retained for 14 days. Extract it and compare the installer SHA-256 with the run summary. On macOS use `shasum -a 256`, on Linux `sha256sum` and on Windows `Get-FileHash`. AppImage execute permissions may need restoring after extraction.

The read-only workflow runs on main pushes and manual dispatch. A successful packaging job confirms the checks below, independently of app test status. Preview artifacts are for evaluation. No update service or automatic publication is enabled.

| Target | Output and checks | Remaining limits |
|---|---|---|
| Apple silicon Mac | Ad-hoc DMG. Verify the disk image, mount read-only and inspect executable architectures. | Packaging inspection only. Gatekeeper can block downloaded copies. Use the signed process below for installation on other Macs. |
| Windows x64 | Unsigned EXE with app-local VC runtime, per-user Start menu entry and uninstaller. CI installs twice, checks files and uninstalls. | Publisher unverified. No stable designation. Test on clean Windows 10/11 x64 before release. |
| Ubuntu 24.04 x86_64 | DEB plus AppImage. Hosted CI checks DEB installation/removal and launches both extracted bundles for ten seconds under Xvfb. | Requires desktop GTK 3, glibc 2.39+, OpenGL, PulseAudio or compatible audio service and microphone permission. Test X11 and Wayland separately. |

**Windows.** Install the verified preview per user. Close the app and run a newer installer in place to update. Remove through Installed Apps. User data outside the installation directory is retained. To reproduce, use Visual Studio 2022 with desktop C++, its redistributable files and Inno Setup 6. Set VERSION from pubspec.yaml without the build suffix, then run `./tool/package_windows.ps1` on a disposable host. The script also exercises the uninstaller.

**Linux.** Install the DEB with `sudo apt install ./<file>.deb` and remove with `sudo apt remove audar-capture-preview`. The DEB supplies a desktop entry. Install the next higher version in place. For AppImage use `chmod +x <file>.AppImage` then launch from the desktop with FUSE 2 compatibility installed. Replace or remove the file manually. Both formats leave user data intact. The AppImage depends on host libraries listed in the DEB control stanza in [the packaging script](../tool/package_linux.sh). Install PulseAudio utilities and FFmpeg for recording where needed. For a reproducible build use the [workflow prerequisites](../.github/workflows/installers.yml), resolve locked Flutter dependencies and run `VERSION=x.y.z tool/package_linux.sh`. The AppImage tool digest is pinned. Review updates if the upstream continuous binary changes.

Before broader distribution run [A6 and A9](ACCEPTANCE.md) against final packages on separate clean hosts. Record launch, actual capture, export, update across versions with synthetic history, removal and unsupported controls. The earlier [test failures](https://github.com/AudarAI/Audar-Capture/issues/45) need independent verification.

## Signed candidate and draft release

1. Set up protected GitHub environments **macos-signing** and **release-review**, restricted to main with required maintainer reviews. Configure the following environment secrets only in macos-signing. Never paste values into issues or workflow inputs.
   - `MAC_P12_BASE64` and `MAC_P12_PASSWORD` for an exported Developer ID Application certificate and private key.
   - `AUDAR_SIGN_IDENTITY` for the exact Developer ID Application identity including team ID.
   - `APPLE_ID`, `APPLE_TEAM_ID` and `APPLE_APP_PASSWORD` for Apple notarisation using an app-specific password.
2. Check licence and redistribution clearance, release risks and platform coverage. Require successful Quality checks, Desktop builds and Preview installers on the same reviewed main commit. Create a protected vX.Y.Z tag matching pubspec.yaml on that commit.
3. Run [Reviewed release draft](../.github/workflows/release.yml) manually from main with that tag and the numeric **Preview installers** push run ID. No PR job signs or writes a release. The Mac job uses a temporary keychain, notarises and staples the DMG, checks Gatekeeper and inspects the mounted app.
4. Test the signed Mac artifact and the matching Windows and Linux previews before approving the draft job. Set the **release-review** environment variable `APPROVED_RELEASE_SHA` to the full reviewed commit only after acceptance. Clear it after use. Windows remains explicitly unsigned and experimental. Reject the run if any package is unsuitable.
5. The last job creates a draft prerelease, downloads its assets again and verifies checksums. Only publish manually after a successful round trip and review of the notes and limitations. No signing credential or write token is needed to download normal previews.

**Failure and recovery.** A missing secret, failed check, mismatched tag or absent approval must block the draft. Cancel before approval to test the stop path. A cancelled upload can leave an incomplete private draft. Inspect it, discard only that unpublished draft after confirming its identity and rerun the entire workflow. Existing releases are never overwritten. If a release regresses, withdraw download links, document the affected version and restore the last compatible verified build where user data permits. Ship corrections under a new version.

## Implementation contracts

| File | Trigger and inputs | Required output |
|---|---|---|
| .github/workflows/checks.yml | Pull request and main, read-only permissions, pinned compatible Flutter SDK | Dependency resolution from lockfile, formatting report, flutter analyze and flutter test on Linux and Windows |
| .github/workflows/desktop.yml | Checked revision on native macOS, Windows and Linux runners | Release-mode builds with platform, architecture, commit and diagnostic reports, and flutter test on macOS. Keep diagnostics available if another job fails |
| tool/package_windows.ps1 | Windows bundle, version and architecture | Versioned installer with bundled dependencies and uninstall support. Verify publisher before stable distribution |
| tool/package_linux.sh | Linux bundle, version and architecture | AppImage and DEB, declared dependencies and clean-host smoke results |
| .github/workflows/release.yml | Maintainer-approved version tag matching pubspec.yaml on a reviewed commit | Draft release with tested packages, SHA-256 manifest, notes and known limitations |
