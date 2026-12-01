#!/bin/bash
# Installs Latte into /Applications.
# Usage: curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/latte/main/install.sh | bash
set -euo pipefail

if [ "$(uname)" != "Darwin" ] || [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
    echo "Latte needs macOS 14 or newer."
    exit 1
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Downloading Latte..."
curl -fsSL "https://github.com/XOtmanetakhif/latte/releases/latest/download/Latte.zip" -o "$TMP/Latte.zip"
ditto -x -k "$TMP/Latte.zip" "$TMP"

# Updating: switch a running Latte off first so sound and Bluetooth are restored.
# -a: also match Latte when it is our own parent (update started from the app).
if pgrep -a -x Latte >/dev/null; then
    open "latte://off"
    sleep 2
    pkill -a -x Latte || true
    while pgrep -a -x Latte >/dev/null; do sleep 0.2; done   # let it exit before the new copy opens
    sleep 1
fi

rm -rf /Applications/Latte.app
cp -R "$TMP/Latte.app" /Applications/
xattr -dr com.apple.quarantine /Applications/Latte.app 2>/dev/null || true
open /Applications/Latte.app

echo "Latte is installed. Look for 🧋 in the menu bar."
