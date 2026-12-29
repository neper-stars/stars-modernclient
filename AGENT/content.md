# Project index

## Goal

One client to play Stars! turns, built once and used in two places:

- **in neper**: served by the server, played in a browser;
- **in astrum**: in the desktop application, that also plays on neper.

Only this client plays on the new neper: players who want the original `stars.exe` stay on the current
versions of neper and astrum. `stars-host`, the rebuilt original engine, generates the turns from files that only
neper sees. **This is temporary**: files, houston and `stars-host` will go away, see [direction.md](direction.md).

## Documents

| File | Read it for |
|------|-------------|
| [direction.md](direction.md) | Where the whole project goes: our own engine (tycho), no more files, MCP |
| [assessment.md](assessment.md) | What was checked in the neighbour projects, measurements, risks |
| [architecture.md](architecture.md) | Components, host contract, data flow, repository layout, tools |
| [porting.md](porting.md) | What to take from craig-stars, screen by screen, and what to leave |
| [lobby.md](lobby.md) | Everything around the turns in neper: astrum's interface in the browser |
| [roadmap.md](roadmap.md) | Phases, each with its exit criteria |
| [plan.md](plan.md) | **Current plan**: releases, neper ready for real games, stars-bot, tycho. Follow it in order and tick what is done |
| [interface.md](interface.md) | What the interface of the original had and ours not, step by step. Done |
| [requests.md](requests.md) | Changes needed in houston, neper and astrum |

## Status

- 2026-12-27: assessment and plan written. Phase 0 done, on the branch `phase-0`: engine in WebAssembly,
  first page, tests in browsers, in WebKitGTK and with the original game, benchmark of the map (results in
  assessment.md). Files
  separated from the rest (`engine/game`, `engine/legacy`). Phase 1 started on the
  branch `map`: the map shows everything, moves, zooms and selects, with the views of
  the original and summaries.
- 2026-12-27: phase 1 done, except the try on a real phone. Phase 2 started: reports of planets, fleets and
  battles, messages, forecast of the production, command pane (read-only),
  scores, research, technologies, race.
- 2026-12-27: phase 2 done, except the notifications of new turns and the tries in requests.md. Phase 3 started: the
  engine has the orders and neper takes them as JSON. The interface gives all of them, with production templates and
  warnings before the submission.
- 2026-12-27: phase 3 done: a robot played 50 years with the interface (`mise r test:game`). Next: phase 4.
- 2026-12-28: phase 4: the ship and starbase designer, the battle plans, the relations, the messages to players and
  the battle viewer are there.
- 2026-12-28: phase 5: the lobby runs in a browser with a simulated neper. Then neper serves it, with notifications. The race builder is there too. Compared with astrum, and security review of the client done. What the review found in neper is fixed (N8).
- 2026-12-28: phase 5 done: a newcomer with only a browser played with a player of astrum (roadmap.md). neper v0.14.0
  serves the client v0.2.0, but its tests failed on GitHub and it was not published. N9, N10 and its CI are fixed in its
  local `master`, without Wine any more: the next release needs them, and a new release of this client.
- 2026-12-28: the interface of the original was read again: tiles, layouts and more are missing. The plan is in
  [interface.md](interface.md), and its steps 1 and 2 come before the next release of the client.
- 2026-12-28: step 1 done: the command pane is made of tiles in two columns, that the player moves and collapses (`Tiles.elm`, `Drag.elm`).
- 2026-12-28: step 2 done: the three window layouts, with borders that move (`Layout.elm`, `ViewMenu.elm`, and the places of the panes in
  `styles/main.css`). The user has not looked at steps 1 and 2 yet.
- 2026-12-29: step 3 done: jettison, minerals of salvages and packets, and transfers of any size. It needs
  houston v0.15.0, released the same day: `go.mod` has no `replace` any more.
- 2026-12-29: step 4 done: Find (`Find.elm`), the status bar under the map (`StatusBar.elm`), and the other keys of the original
  (`Keyboard.elm`). Elm gives the page the list of its keys, and the browser does nothing with them (port `ownKeys`): F5 opens the research.
- 2026-12-29: step 5 done: a click explains a value (`Explain.elm`), in the command pane and in the summary; in the reports with step 6.
  The turn also has the damage of the ships and the type of minefields. Found missing: the order "Detonate Mine Field Next Year".
- 2026-12-29: step 6 done: the menu of the columns of the reports, sorts by one mineral and on two levels, columns to hide, and clicks
  on the cells (`Table.elm`, `Report.elm`). The settings remember the sorts and the columns.
- 2026-12-29: the order that was missing: a Space Demolition race detonates its standard minefields, and the summary has the mines and
  the decay of a field, as `stars-host` does it (test game `testdata/demolition`). It needs houston v0.15.0 too.
- 2026-12-29: step 7 done, and with it the plan of `interface.md`: the menu "View" (player colors, zooms, game parameters, print,
  dumps, keys) and parts dragged in the designer. The dumps (`Dump.elm`) are identical to those of `stars-host` for the 21 test
  turns that it opens. Printing and downloads are not tested in the window of astrum. What a player has is named with the singular
  of the race (`Turn.ownerName`), as in the original.
- 2026-12-29: houston v0.15.0 is released and the client uses it. The user agreed on what comes next: [plan.md](plan.md).

## Decisions

Proposed in the plan, change them here if the user decides otherwise:

1. The whole interface is in Elm. Files are read and written by houston, compiled to WebAssembly.
   Rewriting houston in Elm is rejected (see architecture.md).
2. The same bundle and the same JavaScript adapter serve the browser and astrum: both play on neper.
3. The map is drawn on a canvas from Elm (`joakin/elm-canvas`). While the player moves or zooms, the last
   image is moved instead of drawing again: the benchmark of phase 0 showed it is needed.

Decided by the user:

4. **No dependency on stars-bot** (2026-12-27). The client is for humans, who send their orders to neper;
   the bot is a server component. What the client shows and forecasts is written in its own engine, on
   top of houston. A game played entirely on the local machine, with bots, is a possible later project.
5. **Full web version in neper** (2026-12-27). A browser is enough for everything astrum does around the
   turns, by running astrum's own Elm code (see lobby.md).
6. **The shared Elm code stays in astrum** (2026-12-27). It is fetched here with vendir, at a pinned
   version, and never edited here.
7. **Tailwind + daisyUI** for the client (2026-12-27), like craig-stars, so that its class names can be
   ported as they are. The lobby keeps astrum's SCSS. Both must look like one application: the daisyUI
   theme takes its colors from astrum's `_variables.scss`.
8. **The user draws the pictures of ships and technologies** (2026-12-27): see `artwork/README.md`. The ones of the
   original are only a reference, never committed nor shown by the client. The empty slots of the designer are
   drawn by `tools/slots.py` (2026-12-28). `web/src/Picture.elm` shows
   them all, and a text or a shape instead of a missing one. **The other pictures come from
   game-icons.net** (2026-12-27), recolored if needed, with the attribution its license
   asks for. Nothing from the original game nor from the image archive of craig-stars. Simple shapes
   (planets, fleets on the map) are drawn by the client.

9. **Our own engine will replace the original one** (2026-12-27), and neper and the client will exchange
   states and orders instead of files. From now on, files are kept apart from everything else.
10. **Faithful first** (2026-12-27): the new engine must first play like `main` of the `stars` repository, that
    has the rules of the original with its bugs fixed. New rules, technologies,
    hulls, race traits and larger universes come later, in an expansion phase, when the user decides.
11. **The new engine has its own repository, `tycho`** (2026-12-27), next to neper. Not created yet.

12. **astrum becomes a desktop application for neper** (2026-12-27). It no longer handles game files.
13. **No support for the original client** (2026-12-27). This is a full rewrite: who wants `stars.exe` stays on the
    current versions. Never add something only to stay compatible with it.
14. **neper uses `stars-host` until tycho is ready** (2026-12-27). Wine is totally removed (2026-12-28).

15. **No passwords of the original** (user, 2026-12-28). There, a password only
    makes the original client ask for it before it shows a turn: the file is readable without it. With neper, signing in
    says who the player is, and the server gives them only their own turns. So there is no "Change Password", and
    the client does not ask for the password of a file.

16. **Elm for everything** (user, 2026-12-28), the lobby too. JavaScript only links what Elm cannot reach, and
    decides nothing.

## Rules

- **Only `engine/legacy` knows about files and houston**, and nothing depends on it except
  `cmd/wasm` and `tests/host` (checked by `mise r lint`). Elm, `bridge.js`, drafts and the host contract only see states and
  orders. Before adding a type to `engine/game`, ask: would it be the same without the original game?
- `engine/rules` calculates what will happen (production and fuel, for now). It knows neither files nor houston.
- **No limit of the original in `engine/game` or in Elm**: not the number of players, planets, designs or
  fields of research. What exists is named (`"weapons"`), not numbered, and comes with the game.

- **neper and astrum can be changed for what is in requests.md** (user, 2026-12-27): on a local branch there, with tests
  and a changelog entry. Never push nor release. Do not modify stars, stars-bot or craig-stars: ask the user.
- **Fix the bugs of houston in houston**, not around them (2026-12-27): on a branch there, with a test and a changelog
  entry, merged into its `master`. The user releases it. Until then, `go.mod` has
  `replace github.com/neper-stars/houston => ../houston`. **Remove it before a release of the client**: GitHub cannot
  build with it (v0.1.0 failed so). Since v0.15.0 of houston (2026-12-29) it is not there. **What is missing in houston and blocks the client is added
  there in the same way** (user, 2026-12-27); H3 to H5 still wait for their phase.
- **Small coherent commits, merged with fast-forward** (linear history), without asking during phases 1 and 2. Never push.
- **Never guess the rules or the interface of the original game.** Look in houston's
  `reversing_notes/`, craig-stars, or ask for a screenshot. When craig-stars and the original
  differ (`craig-stars/docs/changes.md`), the original wins: its engine generates the turns.
- **Do not invent a text of the interface that exists elsewhere** (user, 2026-12-27). Labels, tooltips, titles and messages are those of the
  original (`stars/text/strings.txt`, `stars/res/stars.rc`, and its help:
  `python3 tools/readhelp.py "../stars/res/stars!.hlp"`), else those of craig-stars. Write our own only for what is new
  and that neither has: which files to open, the zoom buttons, the errors of `engine/legacy`.
- **Fair play**: the `.m` file holds things the game does not show. The engine only gives Elm what a
  human sees. Before adding a field, find where the game shows it (`stars-bot/FAIRPLAY.md` already
  documents many of them: use it as notes, not as code).
- `mise r solo` lets a person play alone at http://127.0.0.1:4171, to try the client: it creates the game in `games/` with
  `stars-host` (fetched in `tools/bin`), and F9 generates the next year at once (`generates` of the host, never with neper).
- **After a change in the orders, run `mise r test:game`** (needs `STARS_HOST`, about a minute): a robot plays 50 years in
  the page that neper serves, against the computer, and `tests/host/game/referee` compares each promise of the page with the
  next turn. It fails for a difference that nothing explains.
- **After a change in houston or `engine/legacy`, run `mise r test:compare`** (needs `STARS_HOST`): it compares what we
  read with the reports of the original engine, for all the turns of `houston/testdata`.
- **Compare turns by their content** (what houston or `stars-save` reads), never the files: they are encrypted
  with a salt that changes each time.
- **Registrations are secret**: order files contain the serial number and the hardware fingerprint of
  a player. Never log, commit or print them. Do not commit `.x` files of real players.
- Code ported from craig-stars (MIT) keeps its copyright notice, in `THIRD_PARTY.md`.
- **Tests never open a window on the user's desktop**: use `xvfb-run`, as `test:webkitgtk` does.
- Everything runs through mise tasks. After each feature or fix, propose a changelog entry with
  `mise r changelog:add <Kind> '<text>'`, for the user to validate.
- Go: compare errors with `errors.Is`, never `==`.
