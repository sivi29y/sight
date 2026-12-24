#!/bin/sh
# Packs a published Linux build into a .deb, an AppImage and a .tar.gz.
#   linux/packaging/package.sh <version> <publish dir with `sight`> <output dir> [x64|arm64]
# Needs dpkg-deb. The AppImage step downloads appimagetool if it isn't on PATH.
set -eu
version="$1"; src="$(cd "$2" && pwd)"; mkdir -p "$3"; out="$(cd "$3" && pwd)"; arch="${4:-x64}"
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
case "$arch" in
  x64)   deb_arch=amd64; ai_arch=x86_64 ;;
  arm64) deb_arch=arm64; ai_arch=aarch64 ;;
  *) echo "unknown arch $arch"; exit 1 ;;
esac
icon="$root/Sight/Assets/sight.png"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
desktop() {  # $1 = Exec line
  cat <<DESKTOP
[Desktop Entry]
Type=Application
Name=Sight
Comment=20-20-20 eye break reminder
Exec=$1
Icon=sight
Terminal=false
Categories=Utility;
DESKTOP
}

# .deb: /usr/bin/sight, menu entry, icon.
d="$work/deb"
mkdir -p "$d/DEBIAN" "$d/usr/bin" "$d/usr/share/applications" "$d/usr/share/icons/hicolor/256x256/apps" "$d/usr/share/doc/sight"
install -m 755 "$src/sight" "$d/usr/bin/sight"
desktop /usr/bin/sight > "$d/usr/share/applications/sight.desktop"
install -m 644 "$icon" "$d/usr/share/icons/hicolor/256x256/apps/sight.png"
install -m 644 "$root/../LICENSE" "$d/usr/share/doc/sight/copyright"
cat > "$d/DEBIAN/control" <<CONTROL
Package: sight
Version: $version
Architecture: $deb_arch
Maintainer: sivi29y <535881+sivi29y@users.noreply.github.com>
Installed-Size: $(du -ks "$d/usr" | cut -f1)
Depends: libc6, libx11-6, libice6, libsm6, libfontconfig1
Recommends: libxss1, pulseaudio-utils | pipewire-bin, libnotify-bin
Section: utils
Priority: optional
Description: 20-20-20 eye break reminder
 Every 20 minutes of screen time, Sight asks you to look about 6 metres
 away for 20 seconds. It waits during calls and videos.
CONTROL
dpkg-deb --root-owner-group --build "$d" "$out/sight_${version}_${deb_arch}.deb" >/dev/null

# AppImage: one file that runs on most distributions.
a="$work/Sight.AppDir"
mkdir -p "$a/usr/bin"
install -m 755 "$src/sight" "$a/usr/bin/sight"
desktop sight > "$a/sight.desktop"
install -m 644 "$icon" "$a/sight.png"
printf '#!/bin/sh\nexec "$(dirname "$(readlink -f "$0")")/usr/bin/sight" "$@"\n' > "$a/AppRun"; chmod 755 "$a/AppRun"
tool="$(command -v appimagetool || true)"
if [ -z "$tool" ]; then
  host=$(uname -m)
  tool="$work/appimagetool"
  curl -fsSL -o "$tool" "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$host.AppImage"
  chmod 755 "$tool"
fi
runtime="$work/runtime"
curl -fsSL -o "$runtime" "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-$ai_arch"
APPIMAGE_EXTRACT_AND_RUN=1 ARCH=$ai_arch "$tool" --no-appstream --runtime-file "$runtime" "$a" "$out/Sight-$version-linux-$arch.AppImage" >/dev/null

# Plain archive, for install.sh.
t="$work/sight-$version-linux-$arch"
mkdir -p "$t"
install -m 755 "$src/sight" "$t/sight"; install -m 644 "$icon" "$t/sight.png"
install -m 755 "$root/install.sh" "$root/uninstall.sh" "$t/"
tar -C "$work" -czf "$out/sight-$version-linux-$arch.tar.gz" "sight-$version-linux-$arch"

ls -l "$out"
