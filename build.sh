#!/bin/bash
# Builds Dayline.app with plain swiftc (works with the Command Line Tools, no Xcode needed).
#   ./build.sh           build build/Dayline.app
#   ./build.sh test      run the self-tests
#   ./build.sh install   build and copy to ~/Applications
#   ./build.sh release   build a universal (Apple Silicon + Intel) app and zip it with the install guide
#                        to build/Dayline-<version>.zip (one folder "Dayline": Dayline.app + "How to open Dayline.txt")
#   ./build.sh icon      regenerate Resources/AppIcon.icns from Resources/AppIcon.svg
set -euo pipefail
cd "$(dirname "$0")"
# Keep compiler caches inside the project so nothing is written elsewhere, and drop them afterwards (~250 MB).
CACHE="-module-cache-path build/ModuleCache"
trap 'rm -rf build/ModuleCache' EXIT

if [[ "${1:-}" == "test" ]]; then
  mkdir -p build
  swiftc $CACHE -swift-version 5 -parse-as-library Sources/DayModel.swift Tests/SelfTest.swift -o build/selftest
  build/selftest
  exit
fi

if [[ "${1:-}" == "icon" ]]; then
  mkdir -p build
  swiftc $CACHE -swift-version 5 -parse-as-library Tools/MakeIcon.swift -o build/makeicon
  rm -rf build/AppIcon.iconset
  build/makeicon Resources/AppIcon.svg build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
  rm -rf build/AppIcon.iconset build/makeicon
  echo "Wrote Resources/AppIcon.icns"
  exit
fi

APP=build/Dayline.app
ARCHS=$(uname -m)
[[ "${1:-}" == "release" ]] && ARCHS="arm64 x86_64" # universal, so it also runs on Intel Macs
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
BINS=()
for arch in $ARCHS; do
  swiftc $CACHE -O -swift-version 5 -parse-as-library -target "$arch-apple-macos14.0" \
    Sources/*.swift -o "build/Dayline-$arch"
  BINS+=("build/Dayline-$arch")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Dayline"
rm -f "${BINS[@]}"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
xattr -cr "$APP" # extended attributes (e.g. com.apple.provenance) would end up as ._ files in the zip
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"

if [[ "${1:-}" == "release" ]]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
  ZIP="build/Dayline-$VERSION.zip"
  DIR="build/release/Dayline" # unpacks to a plain "Dayline" folder; the version is in the zip name
  rm -rf "$ZIP" build/release
  mkdir -p "$DIR"
  ditto "$APP" "$DIR/Dayline.app"
  sed "s/{{VERSION}}/$VERSION/" Resources/INSTALL.txt > "$DIR/How to open Dayline.txt"
  # ditto keeps the bundle and its signature intact; no resource forks or xattrs, so no stray ._ files
  ditto -c -k --norsrc --noextattr --keepParent "$DIR" "$ZIP"
  rm -rf build/release
  echo "Packed $ZIP"
fi

if [[ "${1:-}" == "install" ]]; then
  pkill -x Dayline 2>/dev/null || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/Dayline.app
  cp -R "$APP" ~/Applications/
  echo "Installed ~/Applications/Dayline.app"
fi
