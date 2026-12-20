#!/bin/bash
# Builds build/Sight.app from the Swift package and signs it with your Apple Development
# certificate for team TEAM_ID if one is in the keychain, otherwise ad hoc (fine for this Mac).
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
IDENTITY="$(security find-identity -v -p codesigning | grep "Apple Development" | grep "($TEAM_ID)" | head -1 | sed -E 's/^ *[0-9]+\) ([0-9A-F]{40}).*/\1/' || true)"
if [[ -n "$IDENTITY" ]]; then
    codesign --force --options runtime --entitlements Resources/Sight.entitlements --sign "$IDENTITY" "$APP"
    echo "Built $APP (signed for team $TEAM_ID)"
else
    codesign --force --sign - "$APP"
    echo "Built $APP (signed ad hoc: no Apple Development certificate for team $TEAM_ID in the keychain)"
fi

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x Sight 2>/dev/null || true
    rm -rf "$HOME/Applications/Sight.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Sight.app"
    echo "Installed and opened ~/Applications/Sight.app"
fi
