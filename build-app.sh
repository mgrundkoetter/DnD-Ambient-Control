#!/bin/bash
# Builds DnD-Ambient-Control.app from macos/ and web/index.html.

set -euo pipefail
cd "$(dirname "$0")"

APP=DnD-Ambient-Control.app
BUILD=macos/.build

SWIFT=(swift build -c release --package-path macos --arch arm64 --arch x86_64)
"${SWIFT[@]}"

if [ ! -f "$BUILD/AppIcon.icns" ]; then
    swift macos/make-icon.swift "$BUILD/AppIcon.iconset"
    iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$("${SWIFT[@]}" --show-bin-path)/DnDAmbientControl" "$APP/Contents/MacOS/"
cp macos/Info.plist "$APP/Contents/"
cp web/index.html web/i18n.js web/sound.js web/help.js "$BUILD/AppIcon.icns" "$APP/Contents/Resources/"
cp -R macos/Resources/ "$APP/Contents/Resources/"
codesign --force --sign - "$APP"

echo "Built: $(pwd)/$APP"
