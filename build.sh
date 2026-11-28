#!/bin/bash
# Builds Luma.app. Usage: ./build.sh          (build only)
#                         ./build.sh install  (build and copy to /Applications)
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Swift compiler not found. Install Apple's command line tools first:"
    echo "    xcode-select --install"
    exit 1
fi

APP=build/Luma.app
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
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x Luma 2>/dev/null || true
    rm -rf /Applications/Luma.app
    cp -R "$APP" /Applications/
    open /Applications/Luma.app
    echo "Installed to /Applications and launched. Look for the sun icon in the menu bar."
fi
