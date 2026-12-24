# Layout of the DMG window, read by dmgbuild from scripts/make-dmg.sh.
files = ["build/Glup.app"]
symlinks = {"Applications": "/Applications"}
icon = "build/Glup.app/Contents/Resources/AppIcon.icns"
background = defines["background"]
format = "ULMO"

window_rect = ((200, 200), (660, 440))
icon_size = 160
text_size = 16
# Centers of the icons, on both sides of the arrow in Resources/dmg-background.svg.
icon_locations = {"Glup.app": (165, 190), "Applications": (495, 190)}
