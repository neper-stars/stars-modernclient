# Interface: what is missing, and the plan

Written on 2026-12-28, after the user found the command pane messy, and the right-click menu and the window layouts
missing. The original was read again: its menus, keys, dialogs and tiles (`stars/res/stars.rc`, the `*ui.c` files, `scan.c`)
and its help. This file lists every difference found, and is the plan to remove them.

Until now the plan listed screens, not how they are used. That is how these were forgotten: for each screen,
**compare also the clicks, the right button, dragging, the keys and what is remembered**.

## Goals

1. **Readable at a glance**: each subject is a tile with a frame and a title, and a button looks like a button.
2. **The player arranges the screen**: layouts, borders that move, tiles that move and collapse, all remembered.
3. **As fast as the original** with a mouse and a keyboard.
4. **Every number explains itself** with a click, or a tap on a phone.
5. **Every order of the original can be given.**

What must stay: phones and touch, use without a mouse, the texts of the original (or of craig-stars), Elm for everything.

## Order of the work

Each step can be used alone, and is several small commits.

| Step | What | Items | Size |
|------|------|-------|------|
| 1 | Tiles | T1 to T8 | L |
| 2 | Layouts | L1 to L6 | L |
| | **Release of the client** | | |
| 3 | Orders that cannot be given | O1 to O3 | M |
| 4 | Finding and moving around | N1 to N6 | M |
| 5 | Explanations | E1 to E8 | M |
| 6 | Reports | R1 to R4 | M |
| 7 | Map and the rest | M1 to M6 | S to M |

Steps 1 and 2 come before a release because they change the whole screen. The others do not depend on each other.

## Step 1: tiles

**Problem.** The command pane is one column of text: no frames, titles in nearly the color of the labels, buttons that look
like bold text. With a fleet that has nothing to do it is already 812 pixels high, and a window of 1280×720 leaves 636.

**Original** (`planetui.c`, `rgtilePlanet` and `rgtileShip` in `globalsui.c`): tiles of the same width with a title bar, in
two columns.

| | Left column | Right column |
|---|---|---|
| Planet | Picture and name; Minerals On Hand; Status | Fleets in Orbit; Production; Starbase |
| Fleet | Picture and name; location; Fleet Waypoints; Waypoint Task | Fuel & Cargo; Fleet Composition; Other Fleets Here |

| # | Goal | Notes |
|---|------|-------|
| T1 | A tile: frame, title bar, content. Used by the command pane | `Pane.section` becomes it. craig-stars has `CommandTile.svelte` |
| T2 | Two columns when the pane is wide enough, one otherwise | In the order of the table above |
| T3 | Collapse a tile with the button of its title bar | Remembered, apart for planets and fleets |
| T4 | Move a tile by its title bar, also to the other column | Remembered. With a finger and with the keyboard too |
| T5 | Buttons look like buttons everywhere in the pane, with the same size and place in all tiles | |
| T6 | Fleets in Orbit and Other Fleets Here as in the original: a list to choose from, then Goto, Merge and Cargo, with the gauges of the chosen fleet | Ours has one line and two buttons for each fleet: long with many fleets |
| T7 | A picture for planets | The original has 28, chosen by the number of the planet (`DrawPlanShipBitmap`). The user draws them: `artwork/README.md` |
| T8 | A plus sign on the picture of a fleet for each other design in it | Command pane and summary |

**Done when** the two examples of the user's complaint (a planet with a starbase, a fleet with waypoints) fit without scrolling in
1920×1080, and the user finds them clear.

## Step 2: layouts

**Problem.** One arrangement with fixed widths. Under 1280 pixels everything goes into one narrow column.

**Original**: View > Window Layout (`RefitFrameChildren` in `mdi.c`), and the borders between the panes can be dragged.

| Layout | Left, from top to bottom | Right |
|--------|--------------------------|-------|
| Large Screen | Command, messages, summary | Toolbar and map, at full height |
| Medium Screen | Command, messages | Map, then the summary under it. The toolbar is over everything |
| Small Screen | As Medium, with shorter tiles (`EnsureTileSize` in `planetui.c`) | As Medium |

Added on 2026-12-29, not in the original: **Large Screen 2** (the messages in a panel at the right of the map). A right click on the title
of a tile, or the handle of the messages and of the summary, sends it to the left, right or bottom panel; a panel without anything
is not there. "Save..." keeps the layout with a name (`Layout.Saved`: places, sizes, tiles). While a saved layout is used, changes
go to a copy (`custom`), not to the saved one nor to the standard ones. Choosing a standard layout puts everything back.

| # | Goal | Notes |
|---|------|-------|
| L1 | The three layouts, in a "Window Layout" menu | Names of the original. The first choice follows the size of the window |
| L2 | Drag the borders between the panes | With least sizes, as in the original. Also with the keyboard |
| L3 | Sizes and layout remembered | The original keeps the sizes of Large apart from those of the two others |
| L4 | Small Screen: shorter tiles | Fuel & Cargo without the amounts, shorter lists |
| L5 | Hide the toolbar ("Toolbar") | |
| L6 | The summary uses its width | In Medium it is wide and low: environment and minerals side by side |

Phones keep the present arrangement, with the tiles of step 1: collapsing them helps there too.

**To watch**: the map only measures itself when the window changes (`Browser.Events.onResize`): it must also do it when a border
moves, without drawing at each frame. The place shown must stay the same.

**Done when** each layout works at 1280×720, 1920×1080 and on a phone, and comes back after the page is reloaded.

## Step 3: orders that cannot be given

Phase 3 left them out ("Not in the orders yet") and nothing brought them back.

| # | Goal | Needs |
|---|------|-------|
| O1 | "Jettison" for a fleet in deep space: throw cargo and fuel away | Dialog, order in `engine/game`, rules, `compile`. To find first: what the original writes in the `.x` (`FEnumCalcJettison`), and if houston can write it |
| O2 | Take cargo from salvage and from mineral packets at the same place | The same. They must also appear in "Other Fleets Here", that only lists fleets today |
| O3 | Transfers of more than 32,767 kT at once | Several orders, or refuse with a clear message |

**Done when** `stars-host` executes them (`tests/host`), and the robot of `test:game` uses them if it can.

## Step 4: finding and moving around

| # | Goal | Original |
|---|------|----------|
| N1 | "Find Planet or Fleet", Ctrl+F | `FSelectSz` in `scan.c`: name of a planet, or its beginning; `fleet #58`, `#58` or `58`; full name of a fleet. Then as V |
| N2 | Status bar under the map: ID, X, Y, name, and the distance from what receives the orders | `DrawScannerSBar`. The distances measured with the mouse then go there |
| N3 | Keys for the panes | N and P (next, previous), Shift with them (planets with a starbase), R (Rename), Q (production) |
| N4 | Keys for the map | Comma and period: warp of the selected waypoint. Brackets: fleets of the others, one after the other |
| N5 | Function keys | F2 technologies, F3 goes through the reports, F5 research, F8 race, F10 score |
| N6 | Shift with Prev and Next in the command pane: planets with a starbase | The messages already do it (first and last) |

**To watch**: browsers use many of these keys (F5 loads the page again, F3 and Ctrl+F search, F6 and F7 have uses in Firefox). The keys are
read with `Browser.Events`, that cannot stop the browser. Check F4, F6 and F7 too, that exist already.

## Step 5: explanations

In the original, the pointer becomes an arrow with a question mark on what explains itself, and a click opens a small window
(`popup.c`). Ours only does it for the population in the summary. The environment and the minerals there use the tooltip of the browser,
that a finger cannot open, and the command pane has nothing.

| # | Click on | Shows | Where |
|---|----------|-------|-------|
| E1 | (all) | One window for all of them, with a mouse, a finger or the keyboard | Used by the others |
| E2 | Minerals | Surface, concentration, mining rate | Command, summary, reports |
| E3 | Mines, factories | How many there are, the most for the planet, how many the population operates | Command, reports |
| E4 | Resources | What the planet makes, and what goes to research | Command, reports |
| E5 | Population, value, environment | The sentences that we have already | Command, summary, reports |
| E6 | Scanner, defenses, mass driver, type of minefield | The technology, as in the browser | Command, summary |
| E7 | Starbase, ship of a fleet | The design with its slots | Command, summary, reports |
| E8 | Picture of a fleet, owner | The ships in it and their damage; the race and its number | Summary |

**Needs from the engine**: the most mines and factories of a planet (we have what can be operated), and the damage of the ships
of a fleet. The damage also gives the red bar of the Fleet Composition tile. Fair play: only what the original shows for the fleets
of others.

Also here: a click on the cargo gauge opens the transfer, as in the original.

## Step 6: reports

| # | Goal | Original |
|---|------|----------|
| R1 | Menu on the title of a column: "Sort by", "Reverse Sort by", "Hide", "Show" | `ReportColumnPopup` in `reportui.c`, exact texts there. The first column cannot be hidden. Remembered |
| R2 | Sort by one mineral, or by the weighted average | Minerals, mining rate, concentration, cargo |
| R3 | Equal rows keep the order of the previous sort | Two levels, as the help says |
| R4 | A click on a cell acts | Production opens its dialog, cargo and fuel the transfer, the others explain (step 5). Task and destination select the waypoint |

A simple click on a title must still sort at once: the menu comes with the right button, or a finger that stays.

## Step 7: map and the rest

| # | Goal | Notes |
|---|------|-------|
| M1 | "Player Colors": names and ship counts in the color of their owner | Colors as in the score timeline |
| M2 | Zoom levels, 25% to 400% | The menu of the original |
| M3 | "Game Parameters..." | Check first which of them the turn contains |
| M4 | Drag the parts in the designer: Shift for 4, Ctrl for all | Two clicks do it today, and must stay |
| M5 | Print the map, or save it as a picture. "Dump to Text File" | |
| M6 | Help: the keys, at least | The help of the original is not ours to publish: the text would have to be written |

## Not planned

- New, Open, Save, host mode: neper and the lobby do it.
- "Change Password": decision 15 in content.md.
- The tutorial: large, and tied to a game of the original.
- Menus on the squares of a battle and on the parts of a design: the list beside the board and the details under the parts already do it.

## Done already

- Right button on the map (2026-12-28): the objects of a place, by a click or by holding it.
- Measuring distances (2026-12-28).

## How each step is checked

- Beside the original: the same planet and the same fleet, on a screenshot.
- Tests in the three browsers, with a finger in Chromium, and with the keyboard only.
- 1920×1080, 1280×720 and 390×844.
- The settings of an older version still open.
- `mise r test:game` when orders change.
- The user looks at steps 1 and 2 before they are called done.

## Decided by the user (2026-12-28)

1. **First layout**: Large Screen on wide windows, Medium Screen on the others.
2. **The present arrangement** (messages and summary at the right) goes away on large screens.
3. **Pictures of planets**: drawn by the user, all 28 are there since 2026-12-29.
4. **F5** opens the research, as in the original. Ctrl+R still loads the page again.
