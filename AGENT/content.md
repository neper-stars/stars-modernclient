# Project index

## Goal

One client to play Stars! turns, built once and used in two places:

- **in neper**: served by the server, played in a browser;
- **in astrum**: opened in the desktop application, on the local game directory.

The original engine keeps generating the turns. This client reads `.xy` and `.m` files and writes
`.x` files: players using it and players using the original game share the same games.

## Documents

| File | Read it for |
|------|-------------|
| [assessment.md](assessment.md) | What was checked in the neighbour projects, measurements, risks |
| [architecture.md](architecture.md) | Components, host contract, data flow, repository layout, tools |
| [porting.md](porting.md) | What to take from craig-stars, screen by screen, and what to leave |
| [lobby.md](lobby.md) | Everything around the turns in neper: astrum's interface in the browser |
| [roadmap.md](roadmap.md) | Phases, each with its exit criteria |
| [requests.md](requests.md) | Changes needed in houston, neper and astrum |

## Status

- 2026-12-27: assessment and plan written. Phase 0 done, on the branch `phase-0`: engine in WebAssembly,
  first page, tests in browsers, in WebKitGTK and with the original game, benchmark of the map (results in
  assessment.md). Next: phase 1, the map.

## Decisions

Proposed in the plan, change them here if the user decides otherwise:

1. The whole interface is in Elm. Files are read and written by houston, compiled to WebAssembly.
   Rewriting houston in Elm is rejected (see architecture.md).
2. The same bundle goes in both hosts, in its own page (an iframe in astrum). Only a small
   JavaScript adapter differs.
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
8. **Pictures from game-icons.net** (2026-12-27), recolored if needed, with the attribution its license
   asks for. Nothing from the original game nor from the image archive of craig-stars. Simple shapes
   (planets, fleets on the map) are drawn by the client.

## Rules

- **Do not modify neper, astrum, houston, stars-bot or craig-stars from here.** Add what is needed to
  requests.md and ask the user.
- **Never guess the rules or the interface of the original game.** Look in houston's
  `reversing_notes/`, craig-stars, or ask for a screenshot. When craig-stars and the original
  differ (`craig-stars/docs/changes.md`), the original wins: its engine generates the turns.
- **Fair play**: the `.m` file holds things the game does not show. The engine only gives Elm what a
  human sees. Before adding a field, find where the game shows it (`stars-bot/FAIRPLAY.md` already
  documents many of them: use it as notes, not as code).
- **Registrations are secret**: order files contain the serial number and the hardware fingerprint of
  a player. Never log, commit or print them. Do not commit `.x` files of real players.
- Code ported from craig-stars (MIT) keeps its copyright notice, in `THIRD_PARTY.md`.
- **Tests never open a window on the user's desktop**: use `xvfb-run`, as `test:webkitgtk` does.
- Everything runs through mise tasks. After each feature or fix, propose a changelog entry with
  `mise r changelog:add <Kind> '<text>'`, for the user to validate.
- Go: compare errors with `errors.Is`, never `==`.
