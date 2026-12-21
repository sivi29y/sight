#!/bin/bash
# Builds build/Sight.app from the Swift package. Set TEAM_ID to sign with your Apple
# Development certificate for that team; otherwise it signs ad hoc (fine on your own Mac).
# Usage: scripts/build-app.sh [--install]   (--install copies it to ~/Applications and opens it)
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM_ID="${TEAM_ID:-}"

swift build -c release --product SightMac
BIN="$(swift build -c release --show-bin-path)/SightMac"

APP=build/Sight.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Sight"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Sight.icns "$APP/Contents/Resources/Sight.icns"
IDENTITY=""
if [[ -n "$TEAM_ID" ]]; then
    IDENTITY="$(security find-identity -v -p codesigning | grep "Apple Development" | grep "($TEAM_ID)" | head -1 | sed -E 's/^ *[0-9]+\) ([0-9A-F]{40}).*/\1/' || true)"
fi
if [[ -n "$IDENTITY" ]]; then
    codesign --force --options runtime --entitlements Resources/Sight.entitlements --sign "$IDENTITY" "$APP"
    echo "Built $APP (signed for team $TEAM_ID)"
else
    codesign --force --sign - "$APP"
    echo "Built $APP (signed ad hoc). Set TEAM_ID=XXXXXXXXXX to sign with your Apple Development certificate."
fi

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x Sight 2>/dev/null || true
    rm -rf "$HOME/Applications/Sight.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Sight.app"
    echo "Installed and opened ~/Applications/Sight.app"
fi
