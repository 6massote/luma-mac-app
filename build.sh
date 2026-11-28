#!/bin/bash
# Builds Luma.app.
#   ./build.sh           build only           -> build/Luma.app
#   ./build.sh install   build and copy to /Applications
#   ./build.sh dmg       build and package     -> build/Luma-<version>.dmg
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Swift compiler not found. Install Apple's command line tools first:"
    echo "    xcode-select --install"
    exit 1
fi

APP=build/Luma.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for ARCH in arm64 x86_64; do
    echo "Compiling for $ARCH..."
    xcrun -sdk macosx swiftc -O -swift-version 5 \
        -target "$ARCH-apple-macos13.0" \
        Sources/*.swift \
        -framework AppKit -framework SwiftUI -framework IOKit -framework ServiceManagement \
        -o "build/Luma-$ARCH"
done

lipo -create build/Luma-arm64 build/Luma-x86_64 -output "$APP/Contents/MacOS/Luma"
rm build/Luma-arm64 build/Luma-x86_64
cp Info.plist "$APP/Contents/Info.plist"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "Built $APP (version $VERSION)"

case "${1:-}" in
    install)
        pkill -x Luma 2>/dev/null || true
        rm -rf /Applications/Luma.app
        cp -R "$APP" /Applications/
        open /Applications/Luma.app
        echo "Installed to /Applications and launched. Look for the sun icon in the menu bar."
        ;;
    dmg)
        STAGE=build/dmg
        DMG="build/Luma-$VERSION.dmg"
        mkdir -p "$STAGE"
        cp -R "$APP" "$STAGE/"
        ln -s /Applications "$STAGE/Applications"
        hdiutil create -volname "Luma $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
        rm -rf "$STAGE"
        echo "Packaged $DMG"
        ;;
esac
