#!/bin/bash
# Installs or updates LatteMate in /Applications.
# Usage: curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/lattemate/main/install.sh | bash
set -euo pipefail

RELEASE="https://github.com/XOtmanetakhif/lattemate/releases/latest/download"

fail() {
    echo "LatteMate was not installed: $1"
    exit 1
}

# HTTPS only, also when GitHub redirects to its download servers.
fetch() {
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL "$1" -o "$2"
}

# Everything runs from this function, called on the last line, so a download of this
# script that was cut short can never run half of it.
main() {
    if [ "$(uname)" != "Darwin" ] || [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
        fail "it needs macOS 14 or newer."
    fi

    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT

    echo "Downloading LatteMate..."
    fetch "$RELEASE/LatteMate.zip" "$TMP/LatteMate.zip"
    fetch "$RELEASE/LatteMate.zip.sha256" "$TMP/LatteMate.zip.sha256"

    # The download must match the checksum published with the release...
    expected=$(cut -d' ' -f1 "$TMP/LatteMate.zip.sha256")
    actual=$(shasum -a 256 "$TMP/LatteMate.zip" | cut -d' ' -f1)
    [ -n "$expected" ] && [ "$expected" = "$actual" ] || fail "the download does not match its checksum."

    # ...and unpack to the app we expect, unaltered since it was built.
    ditto -x -k "$TMP/LatteMate.zip" "$TMP"
    codesign --verify --deep --strict "$TMP/LatteMate.app" 2>/dev/null || fail "the app's signature is broken."
    [ "$(defaults read "$TMP/LatteMate.app/Contents/Info" CFBundleIdentifier 2>/dev/null)" = "local.lattemate" ] \
        || fail "the download is not LatteMate."

    # Quit a running copy first so sound, Bluetooth and lid sleep are restored.
    # "Latte" is the app's old name. -a: also match when it is our own parent (update started from the app).
    if pgrep -a -x Latte >/dev/null; then
        open "latte://off" 2>/dev/null || true   # the old app only restores things this way
        sleep 2
    fi
    for name in LatteMate Latte; do
        if pgrep -a -x "$name" >/dev/null; then
            pkill -a -x "$name" || true
            for _ in $(seq 1 50); do
                pgrep -a -x "$name" >/dev/null || break
                sleep 0.2
            done
            pkill -9 -a -x "$name" 2>/dev/null || true
            sleep 1
        fi
    done

    rm -rf /Applications/LatteMate.app /Applications/Latte.app
    cp -R "$TMP/LatteMate.app" /Applications/
    open /Applications/LatteMate.app

    echo "LatteMate is installed. Look for 🧋 in the menu bar."
}

main
