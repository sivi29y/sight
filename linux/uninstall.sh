#!/bin/sh
# Removes Sight and its menu, login and settings entries for the current user.
pkill -x sight 2>/dev/null || true
rm -f "$HOME/.local/bin/sight" \
      "${XDG_DATA_HOME:-$HOME/.local/share}/applications/sight.desktop" \
      "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/256x256/apps/sight.png" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/sight.desktop"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/sight"
echo "Sight removed."
