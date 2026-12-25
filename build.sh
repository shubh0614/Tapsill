#!/bin/bash
# Builds "build/Tapsill.app". Needs Xcode: the Command Line Tools lack SwiftUI's macros.
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$(dirname "$0")"
swift build --scratch-path .build/release-build -c release --product Tapsill
APP="build/Tapsill.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build --scratch-path .build/release-build -c release --show-bin-path)/Tapsill" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Set SIGN_IDENTITY to a real certificate to keep permissions across rebuilds; ad-hoc signatures change every time.
# The hardened runtime stops other software from loading code into Tapsill and borrowing its permissions.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"
if [[ "${1:-}" == install ]]; then
    ditto "$APP" "/Applications/Tapsill.app"
    echo "Installed in Applications"
fi
