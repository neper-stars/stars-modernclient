# Pictures to replace

- `original/`: the pictures of the original game, one file each (64 x 64). They are only a reference: they are not ours, so
  git ignores them, and the client must not use them.
- `new/`: put the new ones here, with the same folder and the same name. The extension can be `.svg`, `.png` or `.webp`.
- `list.csv`: all the files, with what uses each one.
- `index.html`: open it in a browser to see the old and the new ones side by side.

`python3 tools/artwork.py` extracts the originals again (it reads `../stars`), renews the list and the page, and tells
what is still missing. It never changes `new/`: only `tools/slots.py` writes there, in `slots/`.

| Folder | What |
|---|---|
| `ships/`, `starbases/` | 4 pictures for each hull: the player chooses one for each design. `-1` is the one of the technology browser |
| `planets/` | What the command pane shows of a planet, chosen by the number of the planet: not by its climate nor its owner. All 28 are done |
| `technologies/` | The parts, and what planets use |
| `objects/` | What the summary shows of the other objects in space: salvage, packets, wormholes and the Mystery Trader. Minefields use the pictures of `technologies/mine-layers/` |
| `slots/` | The empty slots of the ship designer. Done: `python3 tools/slots.py` draws them (needs fontTools). Nothing in their bottom quarter, where the designer writes the count |

`terraforming/` has the layers of the pictures of terraforming, all 256 x 256: three planets without a number, and the ring of
each kind. `python3 tools/terraforming.py total 40` puts them together with a number, for a new technology (it needs Pillow).
The game only uses the pictures of `list.csv`.

The client shows them after the next `mise run build`: `tools/pictures` copies them and tells the interface which ones there
are. It writes the names of files that the game does not use, and the interface shows a text instead of what is missing.

For the new ones: square, with a transparent background (the client is dark, and the originals are on black for the
ships and on gray for the parts). 256 x 256 or more for `.png` and `.webp`: the client makes them smaller, also for the
32 x 32 ships that the original draws apart.

For the planets: a circle of 240 in the middle of 256 x 256 (480 in 512 x 512), the same for all, or the picture jumps from one
planet to the next. The light comes from the upper left. The dark side stays visible on a dark gray background. Nothing
outside the circle. They are shown at 64 x 64, and twice that on dense screens.
