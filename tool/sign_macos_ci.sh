#!/usr/bin/env bash
# Trusted macOS runner only. No ad-hoc fallback for release candidates.
set -euo pipefail
: "${MAC_P12_BASE64:?missing Developer ID certificate}" "${MAC_P12_PASSWORD:?missing certificate password}"
: "${APPLE_ID:?missing Apple account}" "${APPLE_TEAM_ID:?missing team}" "${APPLE_APP_PASSWORD:?missing notary credentials}"
: "${AUDAR_SIGN_IDENTITY:?missing Developer ID identity}" "${VERSION:?missing version}"
[[ "$AUDAR_SIGN_IDENTITY" == "Developer ID Application: "*" ($APPLE_TEAM_ID)" ]]
umask 077
keychain="$RUNNER_TEMP/audar.keychain-db"
keypass=$(openssl rand -hex 32)
cert="$RUNNER_TEMP/audar.p12"
trap 'rm -f "$cert"; security delete-keychain "$keychain" || true' EXIT
printf '%s' "$MAC_P12_BASE64" | base64 -D > "$cert"
security create-keychain -p "$keypass" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$keypass" "$keychain"
security import "$cert" -k "$keychain" -P "$MAC_P12_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keypass" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
security default-keychain -d user -s "$keychain"
security find-identity -v -p codesigning "$keychain" | grep -F "$AUDAR_SIGN_IDENTITY"
export AUDAR_NOTARY_PROFILE=audar-notary AUDAR_DISTRIBUTION=1
xcrun notarytool store-credentials "$AUDAR_NOTARY_PROFILE" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD"
unset MAC_P12_BASE64 MAC_P12_PASSWORD APPLE_ID APPLE_APP_PASSWORD
tool/release_macos.sh
dmg="build/dist/Audar Capture-$VERSION.dmg"
xcrun stapler validate "$dmg"
spctl --assess --type open --context context:primary-signature -v "$dmg"
mnt="$RUNNER_TEMP/verified"
hdiutil attach -readonly -nobrowse -mountpoint "$mnt" "$dmg"
app="$mnt/Audar Capture.app"
codesign --verify --deep --strict --verbose=2 "$app"
codesign -dv --verbose=4 "$app" 2>&1 | grep -Fx "TeamIdentifier=$APPLE_TEAM_ID"
[[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == com.audarai.audar ]]
[[ $(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist") == "$VERSION" ]]
lipo "$app/Contents/MacOS/Audar Capture" -verify_arch arm64
hdiutil detach "$mnt"
mkdir -p signed
mv "$dmg" "signed/Audar-Capture-$VERSION-macos-arm64.dmg"
(cd signed && shasum -a 256 *.dmg > SHA256SUMS)
