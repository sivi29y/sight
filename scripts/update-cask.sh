#!/bin/sh
# Points the Homebrew cask at a release's Mac DMG and pushes it to the tap.
#   scripts/update-cask.sh 0.2.0
# Run it after Sight-<version>-mac.dmg is attached to release v<version>.
# Users install with: brew install sivi29y/sight/sight
set -eu
version="${1:?usage: update-cask.sh <version>}"
repo=sivi29y/sight
tap=sivi29y/homebrew-sight
root="$(cd "$(dirname "$0")/.." && pwd)"
cask="$root/packaging/homebrew/sight.rb"

sha=$(gh release download "v$version" -R "$repo" -p "Sight-$version-mac.dmg" -O - | shasum -a 256 | cut -c1-64)
[ ${#sha} -eq 64 ] || { echo "Couldn't download Sight-$version-mac.dmg from release v$version"; exit 1; }
sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sha\"/" "$cask"
echo "Cask: version $version, sha256 $sha"

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
gh repo clone "$tap" "$work/tap" -- -q
mkdir -p "$work/tap/Casks"
cp "$cask" "$work/tap/Casks/sight.rb"
cd "$work/tap"
git add Casks/sight.rb
if git diff --cached --quiet; then echo "Tap already up to date."; exit 0; fi
git -c user.name=sivi29y -c user.email=535881+sivi29y@users.noreply.github.com commit -q -m "sight $version"
git push -q origin HEAD
echo "Pushed sight $version to $tap. Commit packaging/homebrew/sight.rb in this repo too."
