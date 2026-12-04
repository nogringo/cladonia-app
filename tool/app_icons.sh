#!/usr/bin/env bash
# Regenerates every platform's launcher icon from the SVGs in assets/icon/.
# Needs rsvg-convert and magick (brew install librsvg imagemagick).
set -euo pipefail
cd "$(dirname "$0")/.."

for f in icon-rounded icon-macos foreground monochrome; do
  rsvg-convert -w 1024 -h 1024 "assets/icon/$f.svg" -o "assets/icon/$f.png"
done

# Windows and Linux: the window and notification icon, bundled as an asset.
rsvg-convert -w 256 -h 256 assets/icon/icon-rounded.svg -o assets/icon/app.png

# The macOS menu bar icon: a template image, 18 points high.
status_set=macos/Runner/Assets.xcassets/StatusIcon.imageset
rsvg-convert -h 18 assets/icon/status.svg -o "$status_set/status.png"
rsvg-convert -h 36 assets/icon/status.svg -o "$status_set/status@2x.png"

# flutter_launcher_icons 0.14.4 reformats the asset catalog, so keep the original and put it back.
macos_set=macos/Runner/Assets.xcassets/AppIcon.appiconset
backup=$(mktemp -d)
trap 'rm -rf "$backup"' EXIT
cp "$macos_set/Contents.json" "$backup/macos.json"

dart run flutter_launcher_icons

cp "$backup/macos.json" "$macos_set/Contents.json"

# Windows: one image per size, so that the small ones stay sharp.
windows_sizes=()
for size in 16 24 32 48 64 128 256; do
  rsvg-convert -w "$size" -h "$size" assets/icon/icon-rounded.svg -o "$backup/windows-$size.png"
  windows_sizes+=("$backup/windows-$size.png")
done
magick "${windows_sizes[@]}" windows/runner/resources/app_icon.ico
