# Roadmap

Each phase ends with something usable. Do not start one before the exit criteria of the previous one
are met, except where noted. Sizes are relative (S < M < L < XL).

## Phase 0: foundations and doubts (M)

- [x] Settle the open decisions of content.md.
- [x] `git init`, CI, release tool copied from neper, tasks for build, test and lint. CI and the release
      have not run yet: there is no GitHub repository.
- [x] Engine with `load`, Elm page that shows the year and the number of planets, `file.js` adapter.
- [x] **Benchmark of the map**: 1,000 planets and 2,000 fleets, moving and zooming, in Firefox, Chrome
      and the web view of astrum on Linux. Result: move the last image, do not draw at each frame.
- [x] **Test with the real engine**: a turn generated with a `.x` written by the engine in WebAssembly;
      then the same with an empty registration, and with two players sharing one. Result: a registration
      is required.

Exit: the page opens a real turn in a browser and in WebKitGTK; the map stays fluid (goal: 30 frames
per second or more in WebKitGTK) or a fallback is chosen; we know which registration is needed.

## Phase 1: the map (L)

- [ ] Complete JSON of the turn, with example files shared by the Go and Elm tests.
- [ ] Page layout, themes, map with all objects, toolbar, zoom, selection, keyboard.
- [ ] Summaries of the selected object.

Exit: on several turns of `houston/testdata`, the map shows the same objects as the original game.

## Phase 2: see everything (L)

- [ ] Command pane (read-only), messages, reports, technologies, race, scores.
- [ ] Memory of old reports, from the earlier turns.
- [ ] First integration in astrum, read-only (request A1).

Exit: a player can follow a complete game without opening the original, except to give orders.

## Phase 3: play a turn (XL)

- [ ] List of orders, undo, drafts, `preview`, `compile`.
- [ ] `forecast` in the engine: production queue, population, fuel.
- [ ] Waypoints and tasks, cargo, merge/split/rename, production, research, planet settings.
- [ ] Submission, with the summary and the warnings. In astrum first: it needs no server change if the
      player has an earlier `.x`.

Exit: a complete game of 50 years against computer players, played only with this client. After each
turn, a tool compares the orders with their effect.

## Phase 4: complete (L)

- [ ] Ship designer, battle plans, relations, messages to players, passwords.
- [ ] Battle viewer.

Exit: every order of the original game can be given, or is listed as missing.

## Phase 5: in neper (L)

Can start after phase 2, and 5a at any time: it does not depend on the client. Needs the requests N1 to
N3 and A4. Details in lobby.md.

**5a, lobby**

- [ ] Table of all ports of astrum, and the test that checks it.
- [ ] `ports-web.js`: sign in and sessions first, then races and rules, managers, administrators.
- [ ] Race builder in the engine.

**5b, playing**

- [ ] `neper.js` adapter, opened from the page of a session.
- [ ] Notifications of new turns, compression and cache of the engine.
- [ ] Security review: token storage, content security policy, messages between frames.

Exit: a new player with only a browser registers, makes a race, joins a game and plays it with players of
the original client and of astrum. A manager creates and runs this game from a browser too.

## Phase 6: comfort (M)

- [ ] Search, tooltips, phones, saved plans, accessibility, translations.

## Later, maybe

- A game without a server: everything on the local machine, against bots. This would need a turn
  generator (the original engine) and stars-bot next to the client, not inside it.
- **MCP in neper**, so that an LLM can play (wanted by the user, 2026-12-27). craig-stars has one at
  `/api/mcp` (`server/mcp.go`), with tools generated from its API and the access token of the player.
  neper only exchanges files, so its tools would read turns and write orders with the engine of this
  repository, which must then be importable by neper. A server feature: to be added to requests.md when
  its time comes, after phase 3. Each game should say whether LLM players are allowed.

## Tests

| Level | What |
|-------|------|
| Go | Engine on the files of `houston/testdata`; fair play: fields that must not appear in the JSON |
| Elm | Decoders on the shared examples, scene and view of the map, list of orders (undo, merging) |
| Both | An order encoded in Elm, compiled in Go, read again by houston, is the same order |
| End to end | Playwright with the `file.js` adapter |
| Original engine | Turns generated with our orders. Slow, needs Wine and the game: not in the normal CI |
