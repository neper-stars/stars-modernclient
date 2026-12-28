"""Draws the empty slots of the ship designer: artwork/new/slots.

usage: python3 tools/slots.py [FONT]

The words and the ideas are those of the original game, the drawings are ours. The letters are written as outlines, so
that the pictures look the same on every computer. It needs fontTools; FONT is Noto Sans by default.
"""

import sys
from pathlib import Path

from fontTools.misc.transform import Transform
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

OUT = Path(__file__).resolve().parent.parent / "artwork/new/slots"
FONT = "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf"

SIDE = 64
COLOR = "#dcddde"  # the text of the client
MARGIN = 3
# As in the original, nothing is drawn lower: the designer writes there how many parts the slot takes
BOTTOM = 49
LETTERS = 12
SMALL = 9.5

# On a side of 64, over the name of the slot
DRAWINGS = {
    "engine": """
        <path d="M9 18C18 11.500 31 11 50 13.500C55 14.500 57 16.500 57 18C57 19.500 55 21.500 50 22.500C31 25 18 24.500 9 18Z"/>
        <path d="M33 12.200C33.500 7 35.500 3.500 38 3.500C40.500 3.500 42.500 7 43 12.700M33 23.800C33.500 29 35.500 32.500 38 32.500C40.500 32.500 42.500 29 43 23.300"/>
        <path d="M38 3.500V12.300M38 23.700V32.500"/>""",
    "armor": """
        <path d="M23 7H56L42 25H9Z"/>
        <path d="M9 25V30H42L56 12V7M42 25V30"/>""",
    "scanner": """
        <circle cx="22" cy="18" r="9"/>
        <circle cx="22" cy="18" r="2.500"/>
        <path d="M31 18H37.500M46 4C34.500 11 34.500 25 46 32Z"/>""",
    "shield": """
        <circle cx="32" cy="18" r="4.500"/>
        <path d="M25.600 10.300A10 10 0 0 0 25.600 25.700M22.100 7.200A14.700 14.700 0 0 0 22.100 28.800M18.600 4A19.400 19.400 0 0 0 18.600 32"/>
        <path d="M38.400 10.300A10 10 0 0 1 38.400 25.700M41.900 7.200A14.700 14.700 0 0 1 41.900 28.800M45.400 4A19.400 19.400 0 0 1 45.400 32"/>""",
    "weapon": """
        <rect x="15" y="6" width="15" height="24" rx="7"/>
        <path d="M15 12C10 12 7 14.500 7 18C7 21.500 10 24 15 24"/>
        <path d="M30 16.500H57V19.500H30M42 11V25M46.500 11V25M51 11V25"/>""",
    "bomb": """
        <circle cx="30" cy="22" r="11"/>
        <path d="M27 11.400V7.500H33V11.400M30 7.500C30 3.500 35 2.500 38.500 5.500"/>
        <path d="M42 7.500L44.500 9.500M42.500 5L46 4.500M40.500 9.500L41 12.500"/>""",
    "electrical": """
        <path d="M25 4H42L36 13.500H43L25 33L30 19H21.500Z"/>""",
    "mechanical": """
        <path d="M16 6H48L56 13V23L48 30H16L8 23V13Z"/>
        <path d="M19 12H45V24H19ZM16 6L19 12M48 6L45 12M56 13L45 12M56 23L45 24M48 30L45 24M16 30L19 24M8 23L19 24M8 13L19 12"/>""",
    "mine-layer": """
        <circle cx="32" cy="18" r="9"/>
        <path d="M32 9V3.500M32 27V32.500M23 18H17.500M41 18H46.500M25.640 11.640L21.750 7.750M38.360 11.640L42.250 7.750M25.640 24.360L21.750 28.250M38.360 24.360L42.250 28.250"/>""",
    "mining-robot": """
        <path d="M22 28V13C22 7 26.500 3 32 3C37.500 3 42 7 42 13V28Z"/>
        <path d="M22 13.500H42M27 13.500C27 10 29 8 32 8C35 8 37 10 37 13.500M22 18.500C27 16.500 29 20.500 32 18.500C35 16.500 37 20.500 42 18.500"/>
        <circle cx="26.500" cy="23.500" r="1.500"/>
        <path d="M24 28V32M28 28V32M32 28V32M36 28V32M40 28V32"/>""",
    "orbital": """
        <path d="M3 35C18 21 46 21 61 35"/>
        <circle cx="16" cy="12" r="4.500"/>""",
}

# The lines of each slot: the drawing leaves only the place of one
NAMES = {
    "any": ["Combo"],
    "engine": ["Engine"],
    "scanner": ["Scanner"],
    "shield": ["Shield"],
    "weapon": ["Weapon"],
    "general-purpose": ["General", "Purpose"],
    "electrical-mechanical": ["Elect", "or", "Mech"],
    "scanner-electrical-mechanical": ["Scanner", "Elect", "Mech"],
    "bomb": ["Bomb"],
    "shield-armor": ["Shield", "or", "Armor"],
    "armor": ["Armor"],
    "mining-robot": ["Mining"],
    "armor-scanner-electrical-mechanical": ["Armor", "Scanner", "Elect/Mech"],
    "weapon-shield": ["Weapon", "or", "Shield"],
    "mine-layer": ["Mine"],
    "orbital": ["Orbital"],
    "orbital-electrical": ["Orbital", "or", "Elect"],
    "mine-layer-electrical-mechanical": ["Mine", "Elect", "Mech"],
    "electrical": ["Elect"],
    "mechanical": ["Mech"],
    "shield-electrical-mechanical": ["Shield", "Elect", "Mech"],
}

# Of the last line, then of each line above it
BASELINE = 45
STEP = 14.5


class Letters:
    def __init__(self, path):
        font = TTFont(path)
        self.units = font["head"].unitsPerEm
        self.map = font.getBestCmap()
        self.glyphs = font.getGlyphSet()

    def draw(self, text, size, baseline, pen):
        """Draws the text in the middle of the picture, smaller when it is too wide."""
        names = [self.map[ord(letter)] for letter in text]
        width = sum(self.glyphs[name].width for name in names) / self.units
        size = min(size, (SIDE - 2 * MARGIN) / width)
        x = (SIDE - width * size) / 2
        for name in names:
            scale = size / self.units
            self.glyphs[name].draw(TransformPen(pen, Transform(scale, 0, 0, -scale, x, baseline)))
            x += self.glyphs[name].width * scale


def picture(letters, slot, lines):
    outlines = SVGPathPen(letters.glyphs, ntos=lambda number: f"{number:.2f}".rstrip("0").rstrip("."))
    bounds = BoundsPen(letters.glyphs)
    # Alone and without a drawing, a name is in the middle of what the count leaves
    last = BASELINE if slot in DRAWINGS or len(lines) > 2 else 24 + STEP * len(lines) / 2 - 3
    for i, line in enumerate(reversed(lines)):
        for pen in (outlines, bounds):
            letters.draw(line, SMALL if line == "or" else LETTERS, last - i * STEP, pen)
    left, top, right, bottom = bounds.bounds
    if left < 0 or top < 0 or right > SIDE or bottom > BOTTOM:
        raise ValueError(f"{slot}: the letters don't fit: {bounds.bounds}")

    drawing = ""
    if slot in DRAWINGS:
        shapes = "\n".join("    " + line.strip() for line in DRAWINGS[slot].strip().splitlines())
        drawing = (
            f'  <g fill="none" stroke="{COLOR}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">\n'
            f"{shapes}\n  </g>\n"
        )
    title = " ".join(lines)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {SIDE} {SIDE}" width="256" height="256">\n'
        f"  <title>{title}</title>\n{drawing}"
        f'  <path fill="{COLOR}" d="{outlines.getCommands()}"/>\n</svg>\n'
    )


def main():
    letters = Letters(sys.argv[1] if len(sys.argv) > 1 else FONT)
    OUT.mkdir(parents=True, exist_ok=True)
    for slot, lines in NAMES.items():
        (OUT / f"{slot}.svg").write_text(picture(letters, slot, lines))
    print(f"{len(NAMES)} pictures in {OUT}")


main()
