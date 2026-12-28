"""Makes the picture of a terraforming technology: a planet, a ring and a number, from the layers of artwork/terraforming.

usage: python3 tools/terraforming.py gravity|temp|radiation|total NUMBER [--planet 1|2|3] [--out FILE] [--font FONT]

It writes in artwork/new/technologies/terraforming, and never replaces a picture that is there. It needs Pillow. FONT is
Noto Sans Bold by default, made heavier.
"""

import argparse
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ART = Path(__file__).resolve().parent.parent / "artwork"
LAYERS = ART / "terraforming"
FONT = "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"
KINDS = ["gravity", "temp", "radiation", "total"]

SIDE = 256
FINE = 4  # drawn larger, then reduced
MIDDLE = 125.5  # of the planet
MOST = 146  # the widest that a number can be
TOP, BOTTOM = 96, 156  # of the digits
HEAVIER = 1.6
LINE = 1.9  # the white one around everything
SPACE = 7  # between the sign and the digits
# In a square whose left is 0: the bar and the stem of the plus, then the minus
SIGN = [(0, 113, 46, 125), (17, 98, 29, 141.5), (0, 145, 46, 156)]
SIGN_WIDTH = 46


def grow(mask, radius):
    """Every place at most this far from the mask."""
    result, steps = mask.copy(), max(16, int(radius * 6))
    for i in range(steps):
        angle = 2 * math.pi * i / steps
        moved = ImageChops.offset(mask, round(radius * math.cos(angle)), round(radius * math.sin(angle)))
        result = ImageChops.lighter(result, moved)
    return result


def digits(number, font):
    """The number alone, as high as it must be."""
    height = (BOTTOM - TOP - 2 * HEAVIER) * FINE
    size = 100
    left, top, right, bottom = ImageFont.truetype(font, size).getbbox("7")
    drawn = ImageFont.truetype(font, round(size * height / (bottom - top)))
    left, top, right, bottom = drawn.getbbox(number)
    border = round(4 * FINE)
    mask = Image.new("L", (right - left + 2 * border, bottom - top + 2 * border), 0)
    ImageDraw.Draw(mask).text((border - left, border - top), number, font=drawn, fill=255)
    mask = grow(mask, HEAVIER * FINE)
    return mask.crop(mask.getbbox())


def text(number, font):
    """The signs and the number, on a transparent layer."""
    size = (SIDE * FINE, SIDE * FINE)
    mask = digits(number, font)
    width = SIGN_WIDTH + SPACE + mask.width / FINE
    if width > MOST:  # only the digits become narrower
        mask = mask.resize((round((MOST - SIGN_WIDTH - SPACE) * FINE), mask.height), Image.LANCZOS)
        width = MOST
    x = MIDDLE - width / 2
    black = Image.new("L", size, 0)
    draw = ImageDraw.Draw(black)
    for left, top, right, bottom in SIGN:
        draw.rectangle([round(v * FINE) for v in (x + left, top, x + right, bottom)], fill=255)
    middle = (TOP + BOTTOM) / 2 * FINE
    black.paste(mask, (round((x + SIGN_WIDTH + SPACE) * FINE), round(middle - mask.height / 2)))
    layer = Image.new("RGBA", size, (250, 250, 250, 0))
    layer.paste((250, 250, 250, 255), (0, 0), grow(black, LINE * FINE))
    layer.paste((0, 0, 0, 255), (0, 0), black)
    return layer.convert("RGBa").resize((SIDE, SIDE), Image.BOX).convert("RGBA")


def main():
    parser = argparse.ArgumentParser(description="Makes the picture of a terraforming technology.")
    parser.add_argument("kind", choices=KINDS)
    parser.add_argument("number", type=int)
    parser.add_argument("--planet", type=int, choices=[1, 2, 3], default=1)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--font", default=FONT)
    asked = parser.parse_args()
    out = asked.out or ART / f"new/technologies/terraforming/{asked.kind}-terraform-{asked.number}.png"
    if out.exists():
        parser.error(f"{out} is already there")
    image = Image.open(LAYERS / f"planet-{asked.planet}.png").convert("RGBA")
    image.alpha_composite(Image.open(LAYERS / f"ring-{asked.kind}.png").convert("RGBA"))
    image.alpha_composite(text(str(asked.number), asked.font))
    image.save(out, optimize=True)
    print(out)


main()
