#!/bin/sh
# Installs Sight for the current user: the program, a menu entry and the icon.
# Run it from the folder that holds the `sight` program (or pass that folder).
set -e
src="${1:-$(dirname "$0")}"
[ -x "$src/sight" ] || { echo "No sight program in $src. Build it first (see README)."; exit 1; }

bin="$HOME/.local/bin"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps"
mkdir -p "$bin" "$apps" "$icons"

install -m 755 "$src/sight" "$bin/sight"
here="$(cd "$(dirname "$0")" && pwd)"
install -m 644 "$here/Sight/Assets/sight.png" "$icons/sight.png" 2>/dev/null || install -m 644 "$src/sight.png" "$icons/sight.png"
cat > "$apps/sight.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Sight
Comment=20-20-20 eye break reminder
Exec=$bin/sight
Icon=sight
Terminal=false
Categories=Utility;
DESKTOP
command -v update-desktop-database >/dev/null && update-desktop-database "$apps" 2>/dev/null || true

echo "Installed. Start it from your app menu, or run: $bin/sight"
echo "It starts by itself at login from then on (Settings → Start Sight when I log in)."
