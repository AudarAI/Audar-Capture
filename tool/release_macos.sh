#!/usr/bin/env bash
# Builds the macOS release DMG: build/dist/Audar Capture-<version>.dmg
#
# Distribution build (opens on other Macs without a Gatekeeper warning):
#   AUDAR_SIGN_IDENTITY="Developer ID Application: <Team> (<TEAMID>)" \
#   AUDAR_NOTARY_PROFILE=<profile> tool/release_macos.sh
# where <profile> was stored once with
#   xcrun notarytool store-credentials <profile> --apple-id … --team-id … --password <app-specific password>
#
# Without AUDAR_SIGN_IDENTITY the app stays ad-hoc signed: fine on this Mac,
# blocked by Gatekeeper elsewhere. Without AUDAR_NOTARY_PROFILE a signed
# build is not notarized, and Gatekeeper still warns on other Macs.
set -euo pipefail

cd "$(dirname "$0")/.."
log() { echo "[release] $*"; }
die() { echo "[release] error: $*" >&2; exit 1; }

command -v flutter >/dev/null || die "flutter is not on PATH"
IDENTITY="${AUDAR_SIGN_IDENTITY:-}"
PROFILE="${AUDAR_NOTARY_PROFILE:-}"
[ -n "$PROFILE" ] && [ -z "$IDENTITY" ] && die "notarization needs AUDAR_SIGN_IDENTITY too"

VERSION="$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)"
[ -n "$VERSION" ] || die "no version in pubspec.yaml"
APP="build/macos/Build/Products/Release/Audar Capture.app"
DIST="build/dist"
DMG="$DIST/Audar Capture-$VERSION.dmg"

log "building $VERSION"
flutter build macos --release

if [ -n "$IDENTITY" ]; then
  # Inside out: nested code first, the app last, all with the hardened
  # runtime and a secure timestamp (both required for notarization).
  log "signing with $IDENTITY"
  sign() { codesign --force --timestamp --options runtime --sign "$IDENTITY" "$@"; }
  while IFS= read -r -d '' item; do
    sign "$item"
  done < <(find "$APP/Contents/Frameworks" -depth \( -name '*.dylib' -o -name '*.framework' \) -print0)
  sign --entitlements macos/Runner/Release.entitlements "$APP"
  codesign --verify --deep --strict "$APP"
else
  log "no AUDAR_SIGN_IDENTITY: ad-hoc signed, for this Mac only"
fi

log "making $DMG"
rm -rf "$DIST/stage" "$DMG"
mkdir -p "$DIST/stage"
ditto "$APP" "$DIST/stage/Audar Capture.app"
ln -s /Applications "$DIST/stage/Applications"
hdiutil create -volname "Audar Capture" -srcfolder "$DIST/stage" -format UDZO -ov "$DMG" -quiet
rm -rf "$DIST/stage"

if [ -n "$IDENTITY" ]; then
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
fi

if [ -n "$PROFILE" ]; then
  log "notarizing (this waits for Apple)"
  xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
fi

log "done: $DMG ($(du -h "$DMG" | cut -f1))"
