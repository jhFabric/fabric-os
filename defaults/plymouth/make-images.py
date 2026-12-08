#!/usr/bin/env python3
# Draws the Plymouth theme's images (entry.png, bullet.png) in the
# Plateau palette. Not installed; run it again after changing a colour or size:
#   python3 defaults/plymouth/make-images.py
# Needs python-pillow. Drawn at 4x and scaled down for smooth edges.
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
S = 4  # supersampling factor

BG = (0x0F, 0x0D, 0x0D, 255)      # splash background, as helios's splash
FIELD = (0x1B, 0x18, 0x18, 255)   # base00
TEAL = (0x4B, 0x8B, 0x8B, 255)    # base0B
LIGHT = (0xE7, 0xDF, 0xDF, 255)   # base06


def save(img, w, h, name):
    img.resize((w, h), Image.LANCZOS).save(HERE / name)


def entry(w=300, h=48, border=2):
    # Square corners, like the windows (rounding 0).
    img = Image.new("RGBA", (w * S, h * S), TEAL)
    d = ImageDraw.Draw(img)
    d.rectangle([border * S, border * S, (w - border) * S - 1, (h - border) * S - 1], fill=FIELD)
    save(img, w, h, "entry.png")


def bullet(size=10):
    img = Image.new("RGBA", (size * S, size * S), (0, 0, 0, 0))
    ImageDraw.Draw(img).ellipse([0, 0, size * S - 1, size * S - 1], fill=LIGHT)
    save(img, size, size, "bullet.png")


if __name__ == "__main__":
    entry()
    bullet()
    print("entry.png bullet.png written to", HERE)
