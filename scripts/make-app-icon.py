#!/usr/bin/env python3
"""Draws the NextSet app icon: a barbell with four plates in the plate colours of the spec (red, blue,
yellow, green) on a dark background.

    scripts/make-app-icon.py App/NextSet/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png

Needs Pillow (`pip install pillow`). Flat shapes only, no text, no transparency (the App Store rejects an
icon with an alpha channel). Drawn at 4x and reduced, for smooth edges. The optional second argument
chooses an earlier draft ("ascending", "sleeve"); the shipped icon is "barbell".
"""
import sys
from PIL import Image, ImageDraw

SIZE = 1024
SCALE = 4
# The light plates of the four main colours on the dark page (docs/DESIGN.md 2.1 and 2.2), the bar in the colour of a machine.
RED, BLUE, YELLOW, GREEN = "#FF2E4C", "#2456FF", "#FFD91F", "#14C27C"
BACKGROUND = "#0B0D11"
BAR = "#7E8997"
STEEL = "#C9CCD3"
STEEL_DARK = "#8C9099"


def rounded(draw, box, radius, fill):
    draw.rounded_rectangle([v * SCALE for v in box], radius=radius * SCALE, fill=fill)


def draw_icon(variant: str) -> Image.Image:
    image = Image.new("RGB", (SIZE * SCALE, SIZE * SCALE), BACKGROUND)
    draw = ImageDraw.Draw(image)
    cy = SIZE / 2
    if variant == "ascending":
        # bar through the whole icon, plates grow from left to right
        plates = [(GREEN, 300), (YELLOW, 420), (BLUE, 540), (RED, 660)]
        width, gap = 112, 28
        total = len(plates) * width + (len(plates) - 1) * gap
        x = (SIZE - total) / 2
        rounded(draw, (120, cy - 26, SIZE - 120, cy + 26), 26, STEEL)
        for colour, height in plates:
            rounded(draw, (x, cy - height / 2, x + width, cy + height / 2), 34, colour)
            x += width + gap
    elif variant == "sleeve":
        # one end of a barbell: bar, collar, four plates from big to small, sleeve end
        plates = [(RED, 680), (BLUE, 560), (YELLOW, 440), (GREEN, 320)]
        width, gap = 118, 26
        total = len(plates) * width + (len(plates) - 1) * gap
        x = (SIZE - total) / 2 - 10
        rounded(draw, (60, cy - 22, x + 10, cy + 22), 22, STEEL_DARK)          # bar
        rounded(draw, (x - 70, cy - 62, x - 14, cy + 62), 18, STEEL)           # collar
        rounded(draw, (x, cy - 40, SIZE - 110, cy + 40), 30, STEEL)            # sleeve
        for colour, height in plates:
            rounded(draw, (x, cy - height / 2, x + width, cy + height / 2), 36, colour)
            x += width + gap
    elif variant == "barbell":
        # a whole barbell: two plates on each side, the big ones inside
        width, gap, inset = 122, 22, 138
        big, small = 640, 450
        rounded(draw, (56, cy - 30, SIZE - 56, cy + 30), 30, BAR)               # bar and sleeves
        x = inset
        for colour, height in [(BLUE, small), (RED, big)]:
            rounded(draw, (x, cy - height / 2, x + width, cy + height / 2), 42, colour)
            x += width + gap
        x = SIZE - inset - 2 * width - gap
        for colour, height in [(YELLOW, big), (GREEN, small)]:
            rounded(draw, (x, cy - height / 2, x + width, cy + height / 2), 42, colour)
            x += width + gap
    else:
        raise SystemExit(f"unknown variant {variant}")
    return image.resize((SIZE, SIZE), Image.LANCZOS)


if __name__ == "__main__":
    output = sys.argv[1]
    variant = sys.argv[2] if len(sys.argv) > 2 else "barbell"
    draw_icon(variant).save(output, "PNG")
