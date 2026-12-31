#!/usr/bin/env bash
# Builds the macOS DMG in build/dist/. The file name says how far it can be
# trusted, so a local build is never mistaken for a release:
#   Audar Capture-<version>.dmg                 signed and notarized
#   Audar Capture-<version>-not-notarized.dmg   signed, Gatekeeper still warns
#   Audar Capture-<version>-unsigned-local.dmg  ad-hoc signed, this Mac only
#
# Distribution build (opens on other Macs without a Gatekeeper warning):
#   AUDAR_DISTRIBUTION=1 \
#   AUDAR_SIGN_IDENTITY="Developer ID Application: <Team> (<TEAMID>)" \
#   AUDAR_NOTARY_PROFILE=<profile> tool/release_macos.sh
# where <profile> was stored once with
#   xcrun notarytool store-credentials <profile> --apple-id … --team-id … --password <app-specific password>
#
# AUDAR_DISTRIBUTION=1 stops before building when the identity or the notary
# profile is missing. Without it the script still builds, and names the DMG
# as above.
set -euo pipefail

cd "$(dirname "$0")/.."
log() { echo "[release] $*"; }
die() { echo "[release] error: $*" >&2; exit 1; }

IDENTITY="${AUDAR_SIGN_IDENTITY:-}"
PROFILE="${AUDAR_NOTARY_PROFILE:-}"
DISTRIBUTION="${AUDAR_DISTRIBUTION:-}"
[ -n "$PROFILE" ] && [ -z "$IDENTITY" ] && die "notarization needs AUDAR_SIGN_IDENTITY too"
if [ -n "$DISTRIBUTION" ]; then
  [ -n "$IDENTITY" ] || die "AUDAR_DISTRIBUTION=1 needs AUDAR_SIGN_IDENTITY (a Developer ID Application identity)"
  [ -n "$PROFILE" ] || die "AUDAR_DISTRIBUTION=1 needs AUDAR_NOTARY_PROFILE (see the top of this script)"
fi
command -v flutter >/dev/null || die "flutter is not on PATH"

VERSION="$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)"
[ -n "$VERSION" ] || die "no version in pubspec.yaml"
APP="build/macos/Build/Products/Release/Audar Capture.app"
DIST="build/dist"
if [ -n "$PROFILE" ]; then
  SUFFIX=""
elif [ -n "$IDENTITY" ]; then
  SUFFIX="-not-notarized"
else
  SUFFIX="-unsigned-local"
fi
DMG="$DIST/Audar Capture-$VERSION$SUFFIX.dmg"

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
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature -v "$DMG"
fi

log "done: $DMG ($(du -h "$DMG" | cut -f1))"
log "architectures: $(lipo -archs "$APP/Contents/MacOS/Audar Capture")"
log "sha256: $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
case "$SUFFIX" in
  -unsigned-local) log "not for distribution: ad-hoc signed, Gatekeeper blocks it on other Macs" ;;
  -not-notarized) log "not for distribution: not notarized, Gatekeeper warns on other Macs" ;;
esac
