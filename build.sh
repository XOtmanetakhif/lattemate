#!/bin/bash
# Builds "Latte.app" (menu-bar app + widget) with the Command Line Tools — no Xcode needed.
# Usage: ./build.sh [install|package]
#   install  copies it to /Applications and launches it
#   package  makes dist/Latte.zip, the file install.sh downloads from the GitHub release
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Latte.app"
APPEX="$APP/Contents/PlugIns/LatteWidget.appex"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS"

# Universal build: Apple Silicon + Intel.
for ARCH in arm64 x86_64; do
    swiftc -O -target "$ARCH-apple-macos14.0" -parse-as-library -import-objc-header Sources/bridge.h \
        -framework IOBluetooth Sources/App.swift -o "build/Latte-$ARCH"
    swiftc -O -target "$ARCH-apple-macos14.0" -parse-as-library -application-extension \
        -Xlinker -e -Xlinker _NSExtensionMain Sources/Widget.swift -o "build/LatteWidget-$ARCH"
done
lipo -create build/Latte-arm64 build/Latte-x86_64 -output "$APP/Contents/MacOS/Latte"
lipo -create build/LatteWidget-arm64 build/LatteWidget-x86_64 -output "$APPEX/Contents/MacOS/LatteWidget"
rm build/Latte-* build/LatteWidget-*

cp Sources/App-Info.plist "$APP/Contents/Info.plist"
cp Sources/Latte.icns "$APP/Contents/Resources/Latte.icns"
cp Sources/Widget-Info.plist "$APPEX/Contents/Info.plist"

codesign --force --sign - --entitlements Sources/Widget.entitlements "$APPEX"
codesign --force --sign - "$APP"

if [ "${1:-}" = "install" ]; then
    if pgrep -x Latte >/dev/null; then
        open "latte://off"   # restores sound and Bluetooth before the old copy is replaced
        sleep 2
        pkill -x Latte || true
        while pgrep -x Latte >/dev/null; do sleep 0.2; done   # let it exit before the new copy opens
        sleep 1
    fi
    rm -rf "/Applications/Latte.app"
    cp -R "$APP" /Applications/
    open "/Applications/Latte.app"
fi
if [ "${1:-}" = "package" ]; then
    rm -rf dist
    mkdir -p dist
    ditto -c -k --keepParent "$APP" dist/Latte.zip
    echo "Packaged dist/Latte.zip"
fi
echo "Built $APP"
