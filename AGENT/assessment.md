# Assessment (2026-12-27)

**Conclusion: feasible.** The uncertain part, reading and writing the game files in a browser, was
tried and works. The interface is the bulk of the work. Submitting orders from neper needs small
server changes.

## Measured

A throwaway program compiled houston (local checkout, after v0.11.0) with the standard Go compiler for
`js/wasm`, and ran in Node 26. To save time it borrowed `view` and `forecast` of stars-bot to produce the
JSON; the client will have its own code for this. It was not kept.

| | |
|---|---|
| Size of the module | 5.4 MB, 1.5 MB with gzip, 1.1 MB with brotli |
| Start | 45 to 66 ms |
| Read a turn and return JSON, small games (32 planets, up to 55 fleets) | 5 to 9 ms, 14 to 40 kB |
| Same, year 2498 (128 planets, 354 fleets) | 34 ms, 174 kB |
| Write a research order | accepted by `orders.Check` |

- houston needed no change to compile. TinyGo is not needed (craig-stars uses it for its releases).
- `joakin/elm-canvas` 5.0.0 compiles with Elm 0.19.3, with arcs, dashes, transparency and text.

**Not checked**: huge maps with 16 players.

### Phase 0: browsers and the original game

- The page opens a turn in Chromium, Firefox and WebKit (`mise r test:e2e`) and in WebKitGTK 2.52.6
  (`mise r test:webkitgtk`).
- The original game generates turns from orders written by our WebAssembly engine, 3 years in a row, and
  the research orders are executed. Only research was tried. The test now uses `stars-host` (`mise r test:host`).
- **Registration**: with an *empty* one, the orders are executed, but the player is marked as a cheater
  from the first turn. Two players with the *same* valid registration are not punished. So an `.x` with an
  empty registration must never reach the original game.

### Phase 0: drawing speed

`mise r bench:webkitgtk` and `bench:browsers`: 1,000 planets and 2,000 fleets, 1440 × 900, everything drawn
again at each frame. Frames per second, measured in WebKitGTK in a real window on the development machine
(`ON_DESKTOP=1`), one run:

| | drawn at each frame | last image moved, drawn again every 30 frames |
|---|---|---|
| Whole map, everything | 7 | not measured |
| Whole map, labels only when close | 13 | 56 |
| Zooming, labels only when close | 28 | 59 |
| Close | 60 | not needed |

- Labels cost the most, then fleets with their routes. The large areas (scanners, minefields) are cheap.
- Drawing everything at each frame misses the goal of 30. Moving the last image with a CSS transform
  meets it, with one slow frame (60 to 80 ms) each time the map is really drawn.
- Chromium and Firefox without a window give the same picture: 9 to 11 for everything, 54 to 58 with the
  moved image.

### Phase 1: speed of the client

`mise r bench:client` with `MAP` and `TURN`: the client itself, moved by simulated events. Measured with a game
made by `stars-host`: huge and packed, 16 players, year 2550, turn of the player who sees the most (952 planets,
1,433 fleets). To make another one, start from `huge.def` in the fixtures of `stars`, with `4 3 1 <seed>`, and
15 computer players. Virtual display, no graphics card, image of 1720 × 1420 pixels:

| | WebKitGTK | Chromium | Firefox | Chromium, processor 6 times slower |
|---|---|---|---|---|
| Open the turn | 0.4 s | 0.2 s | 0.2 s | 0.6 s |
| Move or zoom, frames per second | 60 | 60 | 60 | 53 to 59 |
| Longest frame, when the map is drawn again (four runs) | 32 to 49 ms | 33 ms | 33 ms | 100 ms |

No need for WebGL or for layers. Not measured: a real phone.

## Neighbour projects

### houston: files (Go)

- `store` reads all entities of a turn. `orders` writes complete `.x` files: research, planet
  settings, production, waypoints, cargo, merge/split/rename fleets, designs, battle plans, relations.
  Its changelog says each type of order was checked with the real game.
- `data` has hulls, items and what each race can use; `race` computes the points of a race.
- Missing for a complete client:
  - open an existing `.x` file to continue it (`orders.New` always starts empty);
  - orders for the race password (messages to other players: done on 2026-12-28);
  - unsubmitted files: `orders.New` always sets the "submitted" flag;
  - some events of the `.m` file. `messagetypes.go` names 120 message types, the store decodes 16
    kinds of events. The original client also makes messages itself from other blocks.

### stars-bot: not used

A server component, not a dependency of the client (decision 4 of content.md). Two of its documents
are useful to read: `FAIRPLAY.md` (what the original game shows to a human) and the part of its README
on forecasts (rules found by comparing turns, and what is still unknown).

### neper: server (Go)

- `GET /v1/sessions/{id}/turn/latest` and `/turn/{year}` give the `.xy` and `.m` files in base64,
  `PUT /turn/{year}` takes the `.x`. This is enough to play.
- Orders are accepted **once** per player and year ("cannot submit twice your orders").
- It serves no web page today, but the public paths (`/`, `/main.js`, `/dist/`, `/sessions`,
  `/assets`) are still in `restapi/auth_middleware.go`.
- `/v1/notifications` only reads the `Authorization` header, which a browser cannot set on a
  WebSocket.
- `userinfo` gives the serial key of the user, not a complete registration (see risk 1).
- No CORS: the page must come from the same origin, which is the plan.

### astrum: desktop (Go + Wails + Elm 0.19.1 + SCSS)

- Already embeds another client the same way: `stars-browser` in an iframe, with a file system bridge
  (`FSReadFile`, `FSWriteFile`..., one directory per session).
- Its monitor uploads the `.x` file of the game directory as soon as it is marked as submitted. So
  **writing the `.x` is submitting it**: drafts must be stored elsewhere.

### craig-stars: interface (Svelte 5, MIT)

- About 30,000 lines of Svelte and 41,000 of TypeScript, of which a large part is generated protobuf
  code, administration and account pages. Good layout, for desktop and phones.
- The map is already separated in *scene* (what to draw, pure), *view* (coordinates) and *draw*
  (canvas). This maps well to Elm.
- Tests exist for the scene, the message details, the gauges and the battle animation: port them too.
- Its engine is a clone with other limits and rules. **Its Go code (`cs/`) cannot be used** for
  forecasts of games generated by the original.

## Risks

| # | Risk | Answer |
|---|------|--------|
| 1 | **Registration.** An `.x` needs a serial and an 11-byte hardware fingerprint. The engine punishes players who share a serial with different fingerprints. A player who never opened the original has no `.x` to copy it from. With an empty registration, the player is marked as a cheater (tested in phase 0). | Solved: `stars-host` ignores it (decision 14). |
| 2 | Drawing speed in WebKitGTK | Benchmark in phase 0, before writing the map. Fallbacks: cache still layers, then WebGL. |
| 3 | Our idea of an order differs from the engine's. It ignores refused orders silently. | Tests with the real engine (houston has `tools/engine`). Compare the next turn with what was ordered. |
| 4 | Pictures. craig-stars does not have them in git: it downloads a zip from its site, and says that some come from the original game. The MIT license of the code does not cover those. | Decided: icons from game-icons.net, with attribution (author and license of each one in `THIRD_PARTY.md` and on an "About" page). Check the license of each icon when adding it. |
| 5 | Forecasts shown to the player are wrong for some races | Say so in the interface for the known gaps, instead of a wrong number. |
| 6 | Old reports. The `.m` only has what is seen this year; the original keeps the rest in a `.h` file. | Rebuild the memory from the earlier turns, which neper keeps, and cache it. |
| 7 | Size of the scope | The client is useful read-only from phase 2, and the original remains usable for the rest. |
