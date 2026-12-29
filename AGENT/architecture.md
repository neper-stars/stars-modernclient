# Architecture

```
 browser                           astrum (desktop, Wails)
 ┌──────────────────┐              ┌───────────────────────┐
 │ host/neper.js    │              │ host/neper.js         │   states in, orders out
 │ HTTP API + JWT   │              │ same API              │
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

The files of the original game are temporary (see [direction.md](direction.md)), so they stay at the edge:

| Go package | Has | May use |
|------------|-----|---------|
| `engine/game` | Turn and orders, and their JSON | nothing |
| `engine/rules` | Forecasts, preview of orders | `game` |
| `engine/legacy` | Files ↔ `game` | `game`, houston |

neper imports `legacy` to talk to `stars-host`. In the browser only `file.js`, for development, uses it:
it gives files to `engine.legacy` and returns a state. `legacy` can be deleted without touching the rest.
`game` and `rules` move to tycho when it exists.

## Why not only Elm

Elm can read bytes (`elm/bytes`), but this would mean writing houston again: encryption, dozens of
block types, and order encoding that was checked with the real game. Every fix would have to be made
twice. "Fully in Elm" therefore means: **all the interface, state and interaction**. The rest is Go we
already have, and as little JavaScript as possible.

The engine runs in the page in both hosts, instead of behind neper's API or Wails calls. There is one
implementation to test, previews need no network, and neper needs no new endpoints for the game logic.

## Engine

A Go module in this repository, in the packages above. The functions are plain Go, tested
without a browser; one file with the build tag `js && wasm` exposes them. Two parts are written here:

- `view` copies what a human can see from houston's store into the types sent to Elm. Everything else is
  left out by default.
- `forecast` computes what the original client shows: completion of the production queue, population,
  fuel. houston's store already has habitability, maximum population, resources and scanner ranges.

| Function | Gives |
|----------|-------|
| `legacy.load(xy, m, history)` | The turn as JSON: planets, fleets, designs, players, messages, battles, objects |
| `catalog(race, tech)` | Hulls, parts, costs, and what the player can build |
| `open(turn)` | Nothing: keeps the turn for `preview` |
| `preview(orders)` | What the orders change in this turn (`Changes`): plans of planets with their forecasts, research |
| `designStats(design)` | Mass, cost, armor, fuel curve... |
| `legacy.compile(xy, m, orders)` | The `.x` file, after `orders.Check` |

Rules:

- Calls carry an id and answer in order. Elm ignores the answers of old requests.
- Every answer is `{ok: ...}` or `{error: {code, message}}`. The parser panics on some damaged files:
  recover at the boundary, a panic must not stop the module.
- JSON has a `schema` version. Go produces example files that the Elm decoder tests read, so that a
  change on one side breaks the tests.

## Orders

Elm keeps an ordered `List Order`, a custom type with one variant for each kind of order. This list is
the only state that the player changes:

- the kinds of orders are in `engine/game/orders.go`. Most say the result (the whole queue, the whole route), so
  the last one for the same planet or fleet is enough. Cargo, ships and merges are done in their order;
- `legacy.Compile` checks them against the turn, because the host trusts what it reads: it would let a player take
  the cargo of others, and it crashes with a route to a planet that does not exist;
- the displayed game is always the turn of the server with `preview orders` (`Turn.apply`), never modified in place.
  `rules.Forecast` makes the same forecasts when the turn is made, so both agree. It only needs the JSON of the turn:
  the engine of neper has neither houston nor `legacy` (build tag `neper`);
- undo gives back the list as it was before the last change (`Draft`). Orders that replace each other (research,
  production of the same planet) are merged. What a dialog changes is undone at once;
- a dialog shows the effects of what it would order (`tentative` in `Main`), and orders nothing before OK;
- the list is saved as a JSON draft after each change, by the bridge (`host/drafts.js`);
- orders are sent when the player submits. neper lets them be replaced until the turn is generated, when the client asks
  for it (`?replace=true`, otherwise the answer is 409: another device submitted already). Ask for confirmation,
  with the list of orders and the warnings;
- if the turn changes (new year, or orders discarded by a manager), the draft of the old year is
  kept but not applied.

## Host contract

The adapter is an object given at start. It is the only code that knows where it runs. It gives and takes
states and orders, never bytes.

| Function | `neper.js`, in the browser and in astrum |
|----------|-------|
| `choosesTurn` | `false`: the turn opens at start |
| `loadTurn()` | turn as JSON (request N5) |
| `loadHistory(year)` | turn of another year as JSON (request N5) |
| `loadSettings()` / `saveSettings(json)` | `localStorage`, with `host/settings.js`. Read at start, so not a promise |
| `submit(year, submission)` | orders as JSON (request N5). Without it, the player cannot submit |
| `onChange(callback)` | WebSocket (request N2), polling before |

`id` in the turn tells the games apart: what is remembered for a game (`Settings.Storage`) depends on it. The number
that the original gives to a game is not enough: it is the clock of the computer, and two games created together
have the same. `legacy` adds the places of the planets. When neper gives turns, the id of its session can replace it.

A second adapter, `file.js`, opens files of the original game with a file picker. It serves for development
until neper gives turns as JSON, and will be deleted with `engine/legacy`. It cannot submit.

neper serves the client at `/play/?session=ID` (`mise r build:neper`, page `play.html`), and astrum shows this page in
a frame. So the client always reads the format of its server, and nothing is released twice.

In neper, the token lasts 5 minutes. The page has no way to sign in yet (see [lobby.md](lobby.md)): for each call it
asks the window around it for a token, with `postMessage` (`host/frame.js`). astrum is signed in and answers with the
token that it refreshes, only to the origin of the server. The page never gets the API key and stores nothing secret.

This contract is only about playing a turn. In neper, the pages around it (account, sessions, races...)
are astrum's Elm code with a web version of its ports: see [lobby.md](lobby.md).

## Map

`Map` (state and input), `Map.Viewport` (light-years ↔ pixels), `Map.Object` (what can be selected, and what
is under the pointer), `Map.Draw` (the image). Pure functions except `Map`, with tests. **Y grows towards the
top**, as in the original: only `Map.Viewport` turns it around. Pointer events serve the mouse and the fingers. `Keyboard`
turns keys into actions: digits by their place (`code`), because French keyboards write them with Shift. Names are not drawn when there are more than 150
planets on the image.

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
engine/           Go: game, rules, legacy, cmd/wasm
web/src/          Elm
web/js/           bridge.js, engine.js, host/{neper,file}.js
web/styles/       Tailwind + daisyUI, themes
web/icons/        icons from game-icons.net
web/lobby/        page of the lobby, in Elm: answers the interface of astrum (in dependencies/)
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
