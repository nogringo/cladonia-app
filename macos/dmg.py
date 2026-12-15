# dmgbuild settings: dmgbuild -s macos/dmg.py -D app=<path to Cladonia.app> Cladonia <output.dmg>
import os.path

app = defines["app"]
app_name = os.path.basename(app)

files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [app_name]
badge_icon = os.path.join(app, "Contents", "Resources", "AppIcon.icns")

# Fits the built-in arrow, a 640 by 240 image with the arrow in its middle.
background = "builtin-arrow"
window_rect = ((200, 200), (640, 280))
icon_size = 128
icon_locations = {app_name: (140, 120), "Applications": (500, 120)}
