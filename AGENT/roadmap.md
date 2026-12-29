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

The files of the original game were then separated from the rest, before writing more (direction.md).

## Phase 1: the map (L)

- [x] JSON of all that is on the map, with an example shared by the Go and Elm tests.
- [x] Map with all objects, moving, zooming, selection. Compared with a screen of the original game.
- [x] First summaries of the selected object.
- [x] Toolbar: views (minerals, concentrations, value, population) drawn by the rules of `scan.c`, names, numbers of
      ships, routes, scanners, minefields, idle fleets, mineral scale.
- [x] Summaries like the original: environment with its units, what the race tolerates and how far it can terraform,
      bars of minerals. Checked with Sparta and LGM 3 on screens of the original game.
- [x] Friends in their own color. Not seen yet in a game where the player has friends.
- [x] Filters as in the original (`tb.c`, and `CShipsScanVis` in `scan.c`): our ships by design, those of others by
      class, minefields by relation, idle fleets. Ship counts only count what passes them.
- [x] Percentage of the scanner ranges.
- [x] Icons in the toolbar: drawings of what the map shows, two from game-icons.net. With names on large screens.
- [x] Keep the settings between two sessions. For each game and player: the chosen designs, whose numbers mean other
      ships elsewhere, and the place and zoom of the map. The original keeps one choice and one zoom for all games.
- [x] Summaries: age of the report, minerals mined until next year.
- [x] Mineral packets, ours and those of others: speed, destination and content. Where the selected packet, trader or
      fleet of others was and will be, for five years.
- [x] Keys of the original for what exists: views (1 to 6), switches (7, 8, 9, 0, Shift+0), zoom (+ and -), V, F.
      Shift with the arrows moves the map (ours).
- [x] The other keys: step 4 of interface.md. Those of the messages, Delete, F4, F6 and F7 are done.
- [x] One finger moves, two fingers zoom, a tap selects. On phones, the summary is under the map.
- [x] Right-click on the map (2026-12-28): the menu of the original, with the planet, the fleets and the rest of the place.
      Press, go to an object and release; or click, then click the object. A finger that stays opens it too, as in craig-stars. It was forgotten in this plan.
- [x] Measuring distances on the map (2026-12-28): the middle button, or Shift and the right button, as in the original.
      Firefox always opens its own menu with Shift and the right button: only the middle one measures there.
- [x] A compass (2026-12-29), asked by the user, neither in the original nor in craig-stars: the button "Measure Distance" of
      the map. A click puts the center, the next one the radius. The circles (`Map.Circle`) stay on the map, and are saved for
      each game with its settings. With the tool, a click on the line of a circle chooses it: name, color, delete.
- [x] The menu of the original on the titles of reports: step 6 of interface.md. Its other menus have an equivalent.
- [ ] Try on a real phone: only tested with simulated touches.
- [x] Our own packets scan around them, for the race of the packets (`scan.c`, radius (warp + 4)²).
- [x] Speed with a huge game, in WebKitGTK: 60 frames per second (assessment.md).

Exit: on several turns of `houston/testdata`, the map shows the same objects as the original game. **Checked**
(2026-12-27) with `mise r test:compare`: no difference with the reports of the original engine on 324 turns, for places,
planets, fleets and scanners. Minefields, packets, salvage, wormholes and traders are not in those reports.

## Phase 2: see everything (L)

- [x] Economy of our planets (resources, capacity, installations, defenses, mass driver, route, production), compared with
      the reports of the original engine. In the summary, and in a report of planets that sorts and selects on the map.
- [x] Orders of our fleets (route, tasks, flight times, battle plan, mass, cloak, mines laid and swept), compared with the
      reports of the original engine.
- [x] Reports of our fleets and of the fleets of others.
- [x] Which lines of production can be built, and when (`engine/rules`): the same as the original engine for all the queues
      of 324 turns.
- [x] Messages of the game and of the other players, compared with the original engine (2026-12-27): the same texts for
      11,978 messages of 324 turns. The player filters them by type.
      Goto for the ship designs and the relations, and View for battles, came with phase 4.
- [x] Report of battles, with the numbers of the original engine for the 23 battles of the test turns.
- [x] Command pane, read-only (2026-12-27): the planet or the fleet of the player that receives the orders, apart from
      what is selected. A second click on a place gives it the orders, as in the original. Fuel, range, scanners,
      defenses and starbases are those of the original engine for 340 turns. No test turn has a damaged
      starbase, two mass drivers, or a dock with a limit.
- [x] Scores, victory conditions and progress timeline (2026-12-27). Checked with a screenshot of the original for one
      player, and looked at with games of 3 and 7 players, with winners and dead players.
- [x] Research (2026-12-27): levels, costs, budget and "Expected Research Benefits" are those of the original engine for
      all the test turns that it opens.
- [x] Technology browser (2026-12-27): levels, costs and research are those of the original engine for all the test turns,
      and the texts are its own. The parts of the Mystery Trader are hidden until the player has them.
      With the pictures (2026-12-28).
- [x] Race (2026-12-27): all the pages of the original's "View Race" on one. The advantage points and the odds of
      habitable planets are those of the original engine.
- [x] Memory of old reports, from the history (`.h`) of the original: optional file, `engine/legacy/history.go`.
- [x] The same with neper, that has no `.h`: `legacy.LoadAfter`, from the earlier turns. Compared with the `.h` that the
      original engine writes: the same for 82 years of two players (2026-12-27). The message filters are not in it: ours
      are kept with the settings.
- [x] `neper.js` adapter, read-only (request N5, turns).
- [x] astrum opens it (request A1). Tried with its page, a simulated Go side and a real neper, in WebKitGTK with the
      address of Wails (`wails://wails/`), Chromium and WebKit (2026-12-27).
- [ ] The same with the application itself, by a player. On Windows, its web view is made with Chromium, that can refuse
      to show a server of the local network in a frame (`ERR_BLOCKED_BY_LOCAL_NETWORK_ACCESS_CHECKS`).

Exit: a player can follow a complete game without opening the original, except to give orders.

## Phase 3: play a turn (XL)

- [x] Orders in the engine (`engine/game/orders.go`) and `compile`: research, settings and queues of planets, routes and
      tasks, cargo, ships, merges, names. All are executed by `stars-host` in `tests/host`.
- [x] neper takes them as JSON (request N5).
- [x] List of orders, undo, drafts, `preview`.
- [x] Forecast of the queues that the player changes.
- [x] Forecast of the population, in the summary of a planet: the sentences of the original, and what dies next year.
- [x] Fuel and time of the routes that the player changes.
      Stargates: the same forecast as the original for each fleet and planet of 324 turns.
- [x] Production and research.
- [x] Templates of production (the blue diamond of the original), kept in the browser for each game. The default
      one is an order, because the host gives it to new colonies.
- [x] Route of new fleets and destination of packets.
- [x] Waypoints and tasks, cargo, merge/split/rename.
      Zip orders ("Customize Zip Orders") are kept in the browser for all games.
      Cargo can be given to the fleets and planets of others, also straight from a planet, and what the scanners of a thief
      show can be taken. As in the original, nobody knows the size of the holds of others: what is too much comes back.
      Missing: after a transfer of colonists, the scanner range of an Alternate Reality planet is still that of the start
      of the year. Theft and jumps were done by the host in the game
      of `testdata/thief`, made by `tests/host/newgame`.
- [x] Submission, with the list of orders.
- [x] Warnings before the submission (`Warnings.elm`): tasks that cannot be done, not enough fuel for the next flight,
      dangerous stargates, and packets that our planets cannot catch.

Cargo thrown away in space or taken from packets and salvage, and transfers of more than 32 767 kT at once came with
step 3 of interface.md.

Exit: a complete game of 50 years against computer players, played only with this client. After each
turn, a tool compares the orders with their effect. **Checked** (2026-12-27) with `mise r test:game`: about 9 000
comparisons, and no order was ignored or misunderstood. What differs from the forecasts is what the original does not
forecast either: a planet that is terraformed before the births, the kT that mines sometimes give more (drawn at random),
artifacts, and planets that others colonized. The robot does not use: packets, stargates, minefields, repeated patrols,
nor gifts to other players.

## Phase 4: complete (L)

- [x] Ship and starbase designer: `engine/rules` calculates what a design can do (compared with the functions of the
      original for 668,000 random designs), and the orders were tried with the real host. The player
      chooses one of the four pictures of the hull (2026-12-28). Missing: dragging the parts (two clicks do it, on phones too).
      The robot of `mise r test:game` draws ships and starbases, changes, builds and deletes them.
- [x] Battle plans (2026-12-28): the dialog of the original (F6), and the plan of a fleet in its command pane. The orders
      were tried with the real host, and the robot makes, changes, deletes and uses plans. In the turn a plan keeps its
      ID when another one is deleted; the original gives new numbers.
- [x] Relations (2026-12-28): the dialog of the original (F7), with all the players of the game. The orders were tried
      with the real host. The robot does not use them: it plays without other humans, and then they are fixed.
- [x] Messages to players (2026-12-28): written in the place of the messages that the player reads, as in the original
      (the envelope, and Reply). Tried with the real host: accents, ends of lines, and the longest message. The robot does
      not write any. No passwords: see decision 15 in content.md.
- [x] Battle viewer (2026-12-28): the Battle VCR of the original, opened with View from the message of a battle (after
      Goto) or from the report. `engine/legacy/battlereplay.go` replays the recording as `vcr.c` does: the numbers are
      those of the screenshots of the original for two battles. The armor is the one of the file: the original
      calculates it again, for the wrong race in some cases. Shields that regenerate and guns that hit several tokens:
      a game was played for them with the real host (`testdata/battle-regeneration`, made by `tests/host/newgame`), and
      all its phases are those of the functions of the original (`SetVCRBoard`, `GetVCRStats`, `DrawVCR`). To the other
      player the original shows less shields than there are, because their file does not say that they regenerate: we
      show the same to both. With the pictures of the ships (2026-12-28), and a small square in the color of their owner.

Exit: every order of the original game can be given, or is listed as missing.

## Phase 5: in neper (L)

Can start after phase 2, and 5a at any time: it does not depend on the client. Needs the requests N2,
N3, N5 and A4. Details in lobby.md.

**5a, lobby**

- [x] Table of all ports of astrum, and the test that checks it.
- [x] `web/lobby`, in Elm: account, sessions, races, rules, managers, administrators.
- [x] Served by neper (branch `lobby` there), tried with a real one: a game started from the lobby, then played.
- [x] Notifications (N2), also on the desktop if the player agrees.
- [x] Race builder in the engine, in a file of its own (`races.wasm`), loaded when the builder opens.

**5b, playing**

- [x] The client opens from the page of a session.
- [x] Compression and cache of the engine: neper compresses the files, and the browser only asks if they changed.
- [x] Compared with astrum (lobby.md).
- [x] Security review of the client (2026-12-28): API key and tokens only in memory, no script from elsewhere
      (content security policy), tokens only given to the frame of the client, damaged race files, known problems of the
      Go modules (`govulncheck`). What the review found in neper is fixed (request N8).

Exit: a new player with only a browser registers, makes a race, joins a game and plays it with
players of astrum. A manager creates and runs this game from a browser too.

- [x] Exit test (2026-12-28): the released neper v0.14.0 and astrum v0.14.0 with `stars-host`, and this client with the fix
      below. A manager and a newcomer in browsers, and a player with the code of astrum, went from the registration to 3
      played years, only through the screens. Their orders and messages reached the next turns.
- [x] Found and fixed: a newcomer was disconnected when their registration was approved.
- [x] Found and fixed in neper: requests N9 and N10

## Phase 6: comfort (M)

What comes next is in [plan.md](plan.md).

- [x] What the interface of the original has and ours not: [interface.md](interface.md), 7 steps.
- [ ] Phones, accessibility, translations.

## Later, maybe

- A game without a server: everything on the local machine, against bots. This would need a turn
  generator (the original engine) and stars-bot next to the client, not inside it.
- **MCP in neper**, so that an LLM can play (wanted by the user, 2026-12-27). craig-stars has one at
  `/api/mcp` (`server/mcp.go`), with tools generated from its API and the access token of the player.
  A server feature, possible from step 2 of [direction.md](direction.md).

## Tests

| Level | What |
|-------|------|
| Go | Engine on the files of `houston/testdata`; fair play: fields that must not appear in the JSON |
| Elm | Decoders on the shared examples, scene and view of the map, list of orders (undo, merging) |
| Both | An order encoded in Elm, compiled in Go, read again by houston, is the same order |
| End to end | Playwright with the `file.js` adapter |
| Engine | Turns generated by `stars-host` with our orders. Needs the program: not in the normal CI yet |
