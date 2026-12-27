#!/usr/bin/env python3
"""Build the iPad app icons and launch images from assets/icon.png.

iOS needs PNG files at the .app root for the home screen icons and the launch
images. They are derived from the single master artwork in assets/icon.png so
the repository does not carry 17 resized copies. Needs Pillow (PIL).

Run from the repository root:  python3 scripts/make-assets.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Resources"

# Base names that Resources/Info.plist lists in CFBundleIconFiles, plus the @2x
# and @3x variants iOS asks for on Retina screens.
ICONS = [
    ("Icon-29", 29), ("Icon-29@2x", 58),
    ("Icon-40", 40), ("Icon-40@2x", 80),
    ("Icon-58", 58), ("Icon-58@2x", 116),
    ("Icon-76", 76), ("Icon-76@2x", 152),
    ("Icon-80", 80), ("Icon-80@2x", 160),
    ("Icon-120", 120), ("Icon-152", 152), ("Icon-167", 167),
]

# Launch images for the 4:3 iPad screens: (width, height) in points at 1x, then
# the 1x and @2x file names. Same dark background as the app UI.
LAUNCH = [
    ("Default-Portrait", 768, 1024),
    ("Default-Portrait@2x", 1536, 2048),
    ("Default-Landscape", 1024, 768),
    ("Default-Landscape@2x", 2048, 1536),
]
BG = (17, 18, 23, 255)


def main():
    src = Image.open(ROOT / "assets" / "icon.png").convert("RGBA")
    if src.size[0] != src.size[1]:
        side = min(src.size)
        src = src.crop(((src.width - side) // 2, (src.height - side) // 2,
                        (src.width + side) // 2, (src.height + side) // 2))

    for name, size in ICONS:
        src.resize((size, size), Image.LANCZOS).save(RES / (name + ".png"), optimize=True)

    for name, width, height in LAUNCH:
        im = Image.new("RGBA", (width, height), BG)
        side = min(width, height) // 4
        icon = src.resize((side, side), Image.LANCZOS)
        im.alpha_composite(icon, ((width - side) // 2, (height - side) // 2))
        im.convert("RGB").save(RES / (name + ".png"), optimize=True)

    print("wrote %d icons and %d launch images to %s" % (len(ICONS), len(LAUNCH), RES))


if __name__ == "__main__":
    main()
