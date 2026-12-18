#!/bin/bash
# Builds SysPulse.app into ./build (run on a Mac with Xcode 15+ or the Swift 5.9+ toolchain).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN_DIR=$(swift build -c release --show-bin-path)

APP=build/SysPulse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/SysPulse" "$APP/Contents/MacOS/SysPulse"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature so macOS will launch it locally and allow notifications.
codesign --force --deep --sign - "$APP"

echo "Built $APP"
echo "Run it with:  open $APP"
echo "Install it with:  cp -R $APP /Applications/"
