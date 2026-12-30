#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ ${VERSION:?} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
flutter build linux --release --no-pub
work=$(mktemp -d)
app="$work/Audar.AppDir"
deb="$work/deb"
mkdir -p "$app/usr/lib/audar-capture" "$app/usr/share/applications" "$app/usr/share/icons/hicolor/256x256/apps" "$deb/DEBIAN" out
cp -a build/linux/x64/release/bundle/. "$app/usr/lib/audar-capture/"
test -x "$app/usr/lib/audar-capture/audar"
convert assets/branding/audarcapture_b2_macos_squircle_light_1024.png -resize 256x256 "$app/audar-capture.png"
cp "$app/audar-capture.png" "$app/usr/share/icons/hicolor/256x256/apps/"
cat > "$app/audar-capture.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Audar Capture Preview
Exec=audar-capture
Icon=audar-capture
Categories=AudioVideo;Audio;
Terminal=false
DESKTOP
cp "$app/audar-capture.desktop" "$app/usr/share/applications/"
mkdir -p "$app/usr/bin"
ln -s ../lib/audar-capture/audar "$app/usr/bin/audar-capture"
cat > "$app/AppRun" <<'LAUNCH'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/usr/lib/audar-capture/audar" "$@"
LAUNCH
chmod 755 "$app/AppRun"
cp -a "$app/usr" "$deb/"
cat > "$deb/DEBIAN/control" <<CONTROL
Package: audar-capture-preview
Version: $VERSION
Section: sound
Priority: optional
Architecture: amd64
Maintainer: AudarAI <AudarAI@users.noreply.github.com>
Depends: libc6 (>= 2.39), libstdc++6, libgtk-3-0t64, libglib2.0-0t64, libpulse0, libasound2t64, libgl1, libayatana-appindicator3-1
Recommends: pulseaudio-utils, ffmpeg
Description: Audar Capture experimental desktop voice tools
CONTROL
base="$PWD/out/Audar-Capture-$VERSION-linux-x86_64-preview"
dpkg-deb --root-owner-group --build "$deb" "$base.deb"
dpkg-deb -x "$base.deb" "$work/test-deb"
test -x "$work/test-deb/usr/bin/audar-capture"
if [[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted ]]; then
  sudo apt-get install -y --no-install-recommends "$base.deb"
  test -x /usr/bin/audar-capture
  sudo apt-get remove -y audar-capture-preview
  test ! -e /usr/bin/audar-capture
fi
cd "$work"
curl --fail --location --retry 3 https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage -o pack
echo 'e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03  pack' | sha256sum -c -
chmod +x pack
ARCH=x86_64 ./pack --appimage-extract-and-run "$app" "$base.AppImage"
chmod +x "$base.AppImage"
"$base.AppImage" --appimage-extract >/dev/null
test -x squashfs-root/AppRun
for path in test-deb/usr/bin/audar-capture squashfs-root/AppRun; do
  set +e
  timeout 10s xvfb-run -a dbus-run-session -- "./$path"
  result=$?
  set -e
  [[ $result == 124 ]] || { echo "Unexpected launch result $result"; exit 1; }
done
