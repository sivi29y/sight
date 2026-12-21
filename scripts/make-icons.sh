#!/bin/bash
# Regenerates the app icons for both apps from scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
swift scripts/make-icon.swift "$TMP"

# iPhone: one 1024 image; Xcode makes the other sizes.
SET=iOS/Sight/Assets.xcassets/AppIcon.appiconset
mkdir -p "$SET"
cp "$TMP/icon-ios.png" "$SET/icon-1024.png"
cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "icon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
cat > iOS/Sight/Assets.xcassets/Contents.json <<'JSON'
{
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON

# Mac: an .icns with every size.
ICONSET="$TMP/Sight.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon-mac.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon-mac.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/Sight.icns
rm -rf "$TMP"
echo "Icons written: $SET and Resources/Sight.icns"
