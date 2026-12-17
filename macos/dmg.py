# dmgbuild settings, from the repository's root: dmgbuild -s macos/dmg.py -D app=<path to Cladonia.app> Cladonia <output.dmg>
import os.path

app = defines["app"]
app_name = os.path.basename(app)

files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [app_name]
badge_icon = os.path.join(app, "Contents", "Resources", "AppIcon.icns")

# dmgbuild adds background@2x.png. The arrow in background.svg is drawn between
# these icon positions: move them together.
background = "macos/dmg/background.png"
window_rect = ((200, 200), (640, 340))
icon_size = 128
icon_locations = {app_name: (140, 134), "Applications": (500, 134)}
