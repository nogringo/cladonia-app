#!/usr/bin/env bash
# Regenerates every platform's launcher icon from the SVGs in assets/icon/.
# Needs rsvg-convert and magick (brew install librsvg imagemagick).
set -euo pipefail
cd "$(dirname "$0")/.."

for f in icon-rounded icon-square icon-macos foreground monochrome; do
  rsvg-convert -w 1024 -h 1024 "assets/icon/$f.svg" -o "assets/icon/$f.png"
done

# Windows and Linux: the window, notification and tray icon, bundled as an
# asset, and the tray icon while notifications wait (Linux).
rsvg-convert -w 256 -h 256 assets/icon/icon-rounded.svg -o assets/icon/app.png
rsvg-convert -w 256 -h 256 assets/icon/icon-unread.svg -o assets/icon/app-unread.png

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

# Windows: one image per size, so that the small ones stay sharp, the tray's
# included (16 to 40 pixels, with the display's scale).
windows_icon() {
  local images=()
  for size in 16 20 24 32 40 48 64 128 256; do
    rsvg-convert -w "$size" -h "$size" "assets/icon/$1.svg" -o "$backup/$1-$size.png"
    images+=("$backup/$1-$size.png")
  done
  magick "${images[@]}" "windows/runner/resources/$2.ico"
}
windows_icon icon-rounded app_icon
windows_icon icon-unread unread_icon
