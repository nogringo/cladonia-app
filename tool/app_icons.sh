#!/usr/bin/env bash
# Regenerates every platform's launcher icon from the SVGs in assets/icon/.
# Needs rsvg-convert (brew install librsvg).
set -euo pipefail
cd "$(dirname "$0")/.."

for f in icon-rounded icon-macos foreground monochrome; do
  rsvg-convert -w 1024 -h 1024 "assets/icon/$f.svg" -o "assets/icon/$f.png"
done

# flutter_launcher_icons 0.14.4 reformats the asset catalog, so keep the original and put it back.
macos_set=macos/Runner/Assets.xcassets/AppIcon.appiconset
backup=$(mktemp -d)
trap 'rm -rf "$backup"' EXIT
cp "$macos_set/Contents.json" "$backup/macos.json"

dart run flutter_launcher_icons

cp "$backup/macos.json" "$macos_set/Contents.json"
