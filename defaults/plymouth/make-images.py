#!/usr/bin/env python3
# Draws the Plymouth theme's images (entry.png, bullet.png) in the
# Plateau palette; run it again after changing a size:
#   python3 defaults/plymouth/make-images.py
# fabric-plymouth-theme runs the installed copy with other colours, so the
# splash follows the colour theme:
#   make-images.py OUTDIR FIELD ACCENT LIGHT [LOGO_TEMPLATE]
# (hex without #); with LOGO_TEMPLATE it also writes logo.png, the template's
# shape in ACCENT. Needs python-pillow. Drawn at 4x, scaled down for smooth
# edges.
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
S = 4  # supersampling factor

BG = (0x0F, 0x0D, 0x0D, 255)      # splash background, as helios's splash
FIELD = (0x1B, 0x18, 0x18, 255)   # base00
TEAL = (0x4B, 0x8B, 0x8B, 255)    # base0B
LIGHT = (0xE7, 0xDF, 0xDF, 255)   # base06


OUT = HERE


def save(img, w, h, name):
    img.resize((w, h), Image.LANCZOS).save(OUT / name)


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


def rgba(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def logo(template):
    # Every pixel of the template in ACCENT, its alpha kept.
    src = Image.open(template).convert("RGBA")
    alpha = src.getchannel("A")
    out = Image.new("RGBA", src.size, TEAL)
    out.putalpha(alpha)
    out.save(OUT / "logo.png")


if __name__ == "__main__":
    if len(sys.argv) >= 5:
        OUT = Path(sys.argv[1])
        FIELD, TEAL, LIGHT = (rgba(h) for h in sys.argv[2:5])
    entry()
    bullet()
    if len(sys.argv) >= 6:
        logo(sys.argv[5])
    print("images written to", OUT)
