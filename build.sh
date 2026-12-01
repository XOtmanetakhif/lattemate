#!/bin/bash
# Builds "LatteMate.app" (menu-bar app + widget) with the Command Line Tools — no Xcode needed.
# Usage: ./build.sh [install|package]
#   install  copies it to /Applications and launches it
#   package  makes dist/LatteMate.zip + .sha256, the two files install.sh downloads from the GitHub release
set -euo pipefail
cd "$(dirname "$0")"

APP="build/LatteMate.app"
APPEX="$APP/Contents/PlugIns/LatteMateWidget.appex"

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS"

# Universal build: Apple Silicon + Intel.
for ARCH in arm64 x86_64; do
    swiftc -O -target "$ARCH-apple-macos14.0" -parse-as-library Sources/App.swift Sources/ClaudeHooks.swift \
        -o "build/LatteMate-$ARCH"
    swiftc -O -target "$ARCH-apple-macos14.0" -parse-as-library -application-extension \
        -Xlinker -e -Xlinker _NSExtensionMain Sources/Widget.swift -o "build/LatteMateWidget-$ARCH"
done
lipo -create build/LatteMate-arm64 build/LatteMate-x86_64 -output "$APP/Contents/MacOS/LatteMate"
lipo -create build/LatteMateWidget-arm64 build/LatteMateWidget-x86_64 -output "$APPEX/Contents/MacOS/LatteMateWidget"
rm build/LatteMate-* build/LatteMateWidget-*

cp Sources/App-Info.plist "$APP/Contents/Info.plist"
cp Sources/LatteMate.icns "$APP/Contents/Resources/LatteMate.icns"
cp Sources/claude-hook.sh "$APP/Contents/Resources/claude-hook.sh"
cp Sources/Widget-Info.plist "$APPEX/Contents/Info.plist"

codesign --force --sign - --entitlements Sources/Widget.entitlements "$APPEX"
codesign --force --sign - "$APP"

if [ "${1:-}" = "install" ]; then
    if pgrep -x LatteMate >/dev/null; then
        open "lattemate://off"   # restores sound and lid sleep before the old copy is replaced
        sleep 2
        pkill -x LatteMate || true
        while pgrep -x LatteMate >/dev/null; do sleep 0.2; done   # let it exit before the new copy opens
        sleep 1
    fi
    rm -rf "/Applications/LatteMate.app"
    cp -R "$APP" /Applications/
    open "/Applications/LatteMate.app"
fi
if [ "${1:-}" = "package" ]; then
    rm -rf dist
    mkdir -p dist
    ditto -c -k --keepParent "$APP" dist/LatteMate.zip
    (cd dist && shasum -a 256 LatteMate.zip > LatteMate.zip.sha256)   # install.sh checks the download against this
    echo "Packaged dist/LatteMate.zip"
fi
echo "Built $APP"
