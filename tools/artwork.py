"""Cuts the pictures of the original game into one file each, to draw new ones.

usage: python3 tools/artwork.py [FOLDER OF THE SOURCES OF STARS]

It writes artwork/original (never committed: these pictures are not ours), the list of what must be drawn
(artwork/list.csv) and a page that shows the old and the new ones side by side (artwork/index.html). It never changes
artwork/new, and tells what is missing there.
"""

import csv
import html
import re
import shutil
import sys
from collections import Counter
from pathlib import Path

import yaml
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "artwork"
SIDE = 64
NEW_KINDS = [".svg", ".png", ".webp"]

# The table of the original, and the folder here
TECHNOLOGIES = {
    "engines": "engines",
    "scanners": "scanners",
    "shields": "shields",
    "armor": "armor",
    "beams": "beam-weapons",
    "torpedoes": "torpedoes",
    "bombs": "bombs",
    "mining-robots": "mining-robots",
    "mine-layers": "mine-layers",
    "electrical": "electrical",
    "mechanical": "mechanical",
    "starbase-specials": "orbital",
    "planetary": "planetary",
    "terraformers": "terraforming",
}
HULLS = {"hulls": "ships", "starbase-hulls": "starbases"}
PICTURES_OF_HULL = 4
PLANETS = 28

# rgmapBuildBmps in globalsui.c
SLOTS = [
    "any", "engine", "scanner", "shield", "weapon", "general-purpose", "electrical-mechanical",
    "scanner-electrical-mechanical", "bomb", "shield-armor", "armor", "mining-robot",
    "armor-scanner-electrical-mechanical", "weapon-shield", "mine-layer", "orbital", "orbital-electrical",
    "mine-layer-electrical-mechanical", "electrical", "mechanical", "shield-electrical-mechanical",
]  # fmt: skip


# iddib_thing_icons, in the order of mineui.c
OBJECTS = {
    "minefield-standard": "Standard Mine Field",
    "minefield-heavy": "Heavy Mine Field",
    "minefield-speed-bump": "Speed Bump Mine Field",
    "salvage": "Salvage",
    "mineral-packet": "Mineral Packet",
    "wormhole": "Wormhole",
    "mystery-trader": "Mystery Trader",
}


def slug(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower().replace("'", "")).strip("-")


class Sheets:
    def __init__(self, stars):
        self.folder = stars / "res/bitmaps"
        self.open = {}

    def cut(self, sheet, column, row):
        if sheet not in self.open:
            self.open[sheet] = Image.open(self.folder / f"{sheet}.bmp").convert("RGB")
        image = self.open[sheet]
        box = (column * SIDE, row * SIDE, (column + 1) * SIDE, (row + 1) * SIDE)
        if box[2] > image.width or box[3] > image.height:
            raise ValueError(f"{sheet} has no picture at {column}, {row}")
        return image.crop(box)

    # Both are the calculations of DibBlt in shipui.c and researchui.c: sheets of 32, in columns then in rows
    def ship(self, number):
        return self.cut(f"iddib_hull_icons_{(number >> 5) + 1}", (number & 31) >> 2, number & 3)

    def technology(self, number):
        return self.cut(f"iddib_tech_icons_{(number >> 5) + 1}", number & 7, number >> 3 & 3)

    # DrawPlanShipBitmap in planetui.c
    def planet(self, number):
        return self.cut("iddib_planet_icons", number % 7, number // 7)

    def object(self, number):
        return self.cut("iddib_thing_icons", number, 0)

    def slot(self, number):
        return self.cut("idb_empty_hull_slot", number & 7, number >> 3)


def table(stars, name):
    return yaml.safe_load((stars / f"data/parts/{name}.yaml").read_text())


def pictures(stars):
    """Gives (file without its extension, what uses it, picture)."""
    sheets = Sheets(stars)
    for name, folder in HULLS.items():
        for entry in table(stars, name):
            hull = entry["hul"]
            for i in range(PICTURES_OF_HULL):
                label = f"{hull['szClass']}, picture {i + 1} of {PICTURES_OF_HULL}"
                yield f"{folder}/{slug(hull['szClass'])}-{i + 1}", label, sheets.ship(hull.get("ibmp", 0) + i)
    for name, folder in TECHNOLOGIES.items():
        users = {}
        for part in table(stars, name):
            users.setdefault(part.get("ibmp", 0), []).append(part["szName"])
        for number, names in users.items():
            yield f"technologies/{folder}/{slug(names[0])}", ", ".join(names), sheets.technology(number)
    for i in range(PLANETS):
        yield f"planets/planet-{i + 1:02}", f"Planet, picture {i + 1} of {PLANETS}", sheets.planet(i)
    for i, (file, name) in enumerate(OBJECTS.items()):
        yield f"objects/{file}", name, sheets.object(i)
    for i, name in enumerate(SLOTS):
        yield f"slots/{name}", f"Empty slot: {name.replace('-', ', ')}", sheets.slot(i)


def replacement(file):
    return next((ART / "new" / f"{file}{kind}" for kind in NEW_KINDS if (ART / "new" / f"{file}{kind}").exists()), None)


def page(rows):
    def picture(source, name):
        return f'<img src="{html.escape(source)}" alt="{html.escape(name)}">' if source else "<i></i>"

    folders = {}
    for file, name, new in rows:
        folders.setdefault(file.rsplit("/", 1)[0], []).append((file, name, new))
    sections = []
    for folder, items in folders.items():
        cells = "\n".join(
            f"<figure>{picture(f'original/{file}.png', name)}{picture(new.relative_to(ART).as_posix() if new else '', name)}"
            f"<figcaption>{html.escape(name)}<br><code>{file.rsplit('/', 1)[1]}</code></figcaption></figure>"
            for file, name, new in items
        )
        sections.append(f"<h2>{folder} ({sum(new is not None for *_, new in items)} of {len(items)})</h2>\n<section>\n{cells}\n</section>")
    return f"""<!DOCTYPE html>
<meta charset="utf-8">
<title>Pictures to replace</title>
<style>
body {{ background: #2b2d33; color: #ddd; font: 13px sans-serif; margin: 1rem }}
section {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 1rem }}
figure {{ margin: 0 }}
img, i {{ width: 64px; height: 64px; display: inline-block; margin-right: 4px; object-fit: contain }}
i {{ outline: 1px dashed #666; outline-offset: -1px }}
code {{ color: #999 }}
</style>
<h1>Pictures to replace</h1>
<p>On the left the original one, on the right the new one.</p>
{chr(10).join(sections)}
"""


def main():
    stars = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "stars"
    # Everything is read before the older files are deleted
    found = list(pictures(stars))
    twice = [file for file, count in Counter(file for file, *_ in found).items() if count > 1]
    if twice:
        raise ValueError(f"the same name for several pictures: {twice}")
    shutil.rmtree(ART / "original", ignore_errors=True)
    rows = []
    for file, name, image in found:
        target = ART / "original" / f"{file}.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        image.save(target)
        (ART / "new" / file).parent.mkdir(parents=True, exist_ok=True)
        rows.append((file, name, replacement(file)))
    with (ART / "list.csv").open("w", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(["file", "used by"])
        writer.writerows((file, name) for file, name, _ in rows)
    (ART / "index.html").write_text(page(rows))

    for folder, total in Counter(file.rsplit("/", 1)[0] for file, *_ in rows).items():
        done = sum(new is not None for file, _, new in rows if file.rsplit("/", 1)[0] == folder)
        print(f"{folder}: {done} of {total} replaced")
    print(f"total: {sum(new is not None for *_, new in rows)} of {len(rows)} replaced")
    known = {file for file, *_ in rows}
    for path in sorted((ART / "new").rglob("*")):
        file = path.relative_to(ART / "new").with_suffix("").as_posix()
        if path.is_file() and (file not in known or path.suffix not in NEW_KINDS):
            print(f"not used by the game: new/{path.relative_to(ART / 'new')}")


main()
