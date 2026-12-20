#!/bin/bash
# Builds build/Sight.app from the Swift package and signs it ad hoc for local use.
# Usage: scripts/build-app.sh [--install]   (--install copies it to ~/Applications and opens it)
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product SightMac
BIN="$(swift build -c release --show-bin-path)/SightMac"

APP=build/Sight.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Sight"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x Sight 2>/dev/null || true
    rm -rf "$HOME/Applications/Sight.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Sight.app"
    echo "Installed and opened ~/Applications/Sight.app"
fi
