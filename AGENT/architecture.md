# Architecture

```
 neper page (browser)              astrum (Wails, iframe)
 ┌──────────────────┐              ┌───────────────────────┐
 │ host/neper.js    │              │ host/astrum.js        │   bytes in, bytes out
 │ HTTP API + JWT   │              │ messages to the parent│
 └────────┬─────────┘              └──────────┬────────────┘
          └───────────────┬───────────────────┘
                 ┌────────▼────────┐
                 │ bridge.js       │  ports, no logic
                 └───┬─────────┬───┘
          ports/JSON │         │ calls
      ┌──────────────▼──┐   ┌──▼───────────────────────┐
      │ Elm             │   │ engine.wasm (Go)         │
      │ all interface,  │   │ houston: files, orders   │
      │ list of orders  │   │ view: what a human sees  │
      └─────────────────┘   │ forecast: rules          │
                            └──────────────────────────┘
```

## Why not only Elm

Elm can read bytes (`elm/bytes`), but this would mean writing houston again: encryption, dozens of
block types, and order encoding that was checked with the real game. Every fix would have to be made
twice. "Fully in Elm" therefore means: **all the interface, state and interaction**. The rest is Go we
already have, and as little JavaScript as possible.

The engine runs in the page in both hosts, instead of behind neper's API or Wails calls. There is one
implementation to test, previews need no network, and neper needs no new endpoints for the game logic.

## Engine

A Go module in this repository. Its only game dependency is houston. The functions are plain Go, tested
without a browser; one file with the build tag `js && wasm` exposes them. Two parts are written here:

- `view` copies what a human can see from houston's store into the types sent to Elm. Everything else is
  left out by default.
- `forecast` computes what the original client shows: completion of the production queue, population,
  fuel. houston's store already has habitability, maximum population, resources and scanner ranges.

| Function | Gives |
|----------|-------|
| `load(xy, m, history)` | The turn as JSON: planets, fleets, designs, players, messages, battles, objects |
| `catalog(race, tech)` | Hulls, parts, costs, and what the player can build |
| `preview(orders)` | The turn as it will look with these orders, with problems for each order |
| `forecast(planet, queue)` | Completion year of the queue items, population, minerals |
| `designStats(design)` | Mass, cost, armor, fuel curve... |
| `compile(orders, registration)` | The `.x` file, after `orders.Check` |

Rules:

- Calls carry an id and answer in order. Elm ignores the answers of old requests.
- Every answer is `{ok: ...}` or `{error: {code, message}}`. The parser panics on some damaged files:
  recover at the boundary, a panic must not stop the module.
- JSON has a `schema` version. Go produces example files that the Elm decoder tests read, so that a
  change on one side breaks the tests.

## Orders

Elm keeps an ordered `List Order`, a custom type with one variant for each kind of order. This list is
the only state that the player changes:

- the displayed game is always `preview (turn, orders)`, never modified in place;
- undo removes the last order. Orders that replace each other (research, production of the same planet)
  are merged;
- the list is saved as a JSON draft after each change, by the host adapter. **A draft is never an `.x`
  file**: astrum uploads those;
- `compile` runs once, when the player submits. Submission is final in neper: ask for confirmation,
  with the list of orders and the warnings;
- if the turn changes (new year, or orders discarded by a manager), the draft of the old year is
  kept but not applied.

## Host contract

The adapter is an object given at start. It is the only code that knows where it runs.

| Function | neper | astrum |
|----------|-------|--------|
| `loadTurn()` | `GET turn/latest` | files of the game directory |
| `loadHistory(year)` | `GET turn/{year}` | earlier files, or neper through astrum |
| `loadDraft()` / `saveDraft(json)` | `localStorage` | a separate file of the session |
| `submit(orders)` | `PUT turn/{year}` | write `game.xN`, the monitor uploads it |
| `registration()` | none, neper adds it (request N1) | from an earlier `.x` |
| `onChange(callback)` | WebSocket (request N2), polling before | events of astrum |

A third adapter, `file.js`, opens files from the disk with a file picker. It serves for development and
for demonstrations, and needs neither neper nor astrum.

In astrum, the iframe exchanges messages with its parent. Check the origin and the source of each
message, and never pass it a token: astrum makes the network calls.

In neper, the token lasts 5 minutes: keep it in memory and refresh it. Do not store the API key.

This contract is only about playing a turn. In neper, the pages around it (account, sessions, races...)
are astrum's Elm code with a web version of its ports: see [lobby.md](lobby.md).

## Map

As in craig-stars, three modules: `Scanner.Scene` (turn + settings → things to draw), `Scanner.View`
(zoom, light-years ↔ pixels), `Scanner.Draw` (scene + view → `Canvas.Renderable`). Selection and
waypoint dragging use the scene with a spatial grid, not DOM elements. The scene is only rebuilt when
the turn or the settings change. Redraw at most once per frame.

elm-canvas needs its JavaScript custom element, which we bundle: no CDN.

**Moving and zooming do not draw the map again** (measured in phase 0, see assessment.md). The canvas is
larger than the window; while the player moves, its last image is moved and scaled with a CSS transform.
It is drawn again when the movement stops, or when the border of the image gets close. Labels are only
drawn when close enough to be read. `web/bench/Bench.elm` has a working example, with `Html.Lazy`.

## Elm

- One `Browser.element`, routes given by the bridge. Hash routes: they work in an iframe and need
  nothing from the server.
- One module per screen with `Model`, `Msg`, `update`, `view`. No single global `Msg` growing for ever.
- Distinct types for ids (`PlanetId`, `FleetId`...). houston counts from 0 and the game shows from 1:
  convert only when displaying.
- Strings of the interface in one module, so that translations stay possible.

## Repository

```
AGENT/            plan and decisions
engine/           Go: api, view, forecast, wasm entry point
web/src/          Elm
web/js/           bridge.js, host/{neper,astrum,file}.js
web/styles/       Tailwind + daisyUI, themes
web/icons/        icons from game-icons.net
lobby/            ports-web.js and its page (the Elm code comes from astrum, in dependencies/)
web/tests/        elm-test, with the JSON examples made by the engine
tests/e2e/        Playwright, with the file adapter
tools/release/    same release tool as neper and astrum
dist/             result of the build, not in git
```

## Tools

Versions are pinned in `mise.toml`, like in neper. Tasks to add with the code, with the same names as in
astrum and neper: `build`, `build:elm`, `build:styles`, `build:engine`, `dev`, `test`, `test:go`,
`test:elm`, `test:e2e`, `lint`, `format`, `check`, `clean`, `release`. CI calls these tasks and nothing
else.

## Distribution

A release publishes `stars-modernclient-vX.Y.Z.tar.gz` with `dist/` (page, Elm, engine, styles,
`wasm_exec.js` of the same Go version). neper and astrum already use vendir: they pin a version, get
the archive, and include it with `go:embed`. No Elm or npm is needed to build neper.

`engine.wasm` must be served as `application/wasm`; the bridge falls back to loading the bytes when a
host does not. Serve it compressed.
