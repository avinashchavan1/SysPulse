#!/bin/bash
# Builds SysPulse.app into ./build.
#
#   ./build-app.sh            universal app (Apple silicon + Intel), ad-hoc signed
#   ./build-app.sh --dmg      also makes build/SysPulse.dmg to copy to other Macs
#   ./build-app.sh --native   this Mac's architecture only (faster while developing)
#
# Optional, for sharing without Gatekeeper warnings (needs an Apple Developer account):
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)"   sign with your certificate
#   NOTARY_PROFILE="profile-name"   notarize the DMG (create it once with
#                                   `xcrun notarytool store-credentials profile-name`)
set -euo pipefail
cd "$(dirname "$0")"

MAKE_DMG=0
ARCH_FLAGS=(--arch arm64 --arch x86_64)
for arg in "$@"; do
    case "$arg" in
        --dmg) MAKE_DMG=1 ;;
        --native) ARCH_FLAGS=() ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

[ -f Resources/AppIcon.icns ] || swift scripts/make-icon.swift

swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR=$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)

APP=build/SysPulse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/SysPulse" "$APP/Contents/MacOS/SysPulse"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

if [ -n "${DEVELOPER_ID:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$APP"
else
    # Ad-hoc signature: runs on this Mac; other Macs need the first-launch steps in README.
    codesign --force --sign - "$APP"
fi

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/SysPulse"))"

if [ "$MAKE_DMG" = 1 ]; then
    DMG=build/SysPulse.dmg
    STAGE=$(mktemp -d)
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    rm -f "$DMG"
    hdiutil create -quiet -volname SysPulse -srcfolder "$STAGE" -ov -format UDZO "$DMG"
    rm -rf "$STAGE"
    if [ -n "${DEVELOPER_ID:-}" ]; then
        codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG"
        if [ -n "${NOTARY_PROFILE:-}" ]; then
            xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
            xcrun stapler staple "$DMG"
        fi
    fi
    echo "Built $DMG"
fi
