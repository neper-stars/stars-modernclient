# Changes needed in other projects

The user accepted (2026-12-27) that neper and astrum are changed for the requests below: on a local branch, never
pushed nor released. For houston see [content.md](content.md). For the other projects, ask the user.

## houston

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| H3 | Orders: message to players. **Done** (2026-12-28, not released yet). The race password is not needed: see decision 15 in content.md | Complete the orders | Phase 4 |
| H4 | All the messages of the `.m`, with their texts. **Done** (2026-12-27, not released yet). Those that the original makes when it opens a turn are in `engine/legacy/messages.go` | Messages | Phase 2 |
| H6 | Value of planets after terraforming. **Done** in v0.12.0 | Value view, summaries | Phase 1 |
| H7 | Destination and speed of packets, and salvage told apart from them. **Done** in v0.13.0 | Packets | Phase 1 |
| H5 | Optional: `orders` without the "submitted" flag | "Save" without submitting | Optional, drafts do not need it |

## stars

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| S1 | A dump of the messages in `stars-host`, next to `-dm`, `-dp` and `-df`: ID, goto, filtered, text | `mise r test:compare` cannot check the messages. They were compared once, on 2026-12-27, with a changed copy of the engine | Optional |

## neper

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| N2 | **Done** on the branch `lobby` of neper. Accept the WebSocket of a browser: it gives its token as a protocol | A browser cannot send `Authorization` there | Phase 5, polling possible before |
| N3 | Serve the client at `/play/` from a `go:embed` directory. **Done** on the branch `turn-state` of neper, with the archive of our release whose version is in its `go.mod` (`mise r fetch-client` there; `fetch-client-local` copies `build/neper`) | Embedding | Phase 2 |
| N6 | Generate turns with `stars-host`, natively, instead of `stars.exe` in Wine. **Done** on the branch `turn-state` of neper, with the option `--stars-host` (`STARS_HOST`). `stars.exe` stays the default | Decision 14: faster, no Wine, no registration | With N5 |
| N7 | Remove the serial keys: the table and the embedded list, `load-serials`, their assignment to users, `serial_key` in `userinfo`, and "Serial Key" in the user menu of astrum | They only serve the original game. Confirmed by the user (2026-12-28) | When neither `stars.exe` nor the original client is used any more, with A2 |
| N8 | Problems found by the security review: races of others, tokens renewed for ever, e-mail addresses, serial keys in the logs, size of the requests, NATS on the network. **Done** (2026-12-28) | They existed before the client | Phase 5 |
| **N10** | **`PUT /sessions/{id}/reorder_players` changes the order of these players in all their sessions**, also those already started, and accepts users who are not in the session. Filter on the session, refuse a started one, unknown players and bots given by their common user | Any user can take the place of another player in a running game and see their turns: proven on 2026-12-28 | **Done** in the local `master` of neper, to be released |
| N9 | Put the human players before the bots when a game starts, or refuse with a clear message | The engine refuses a bot as first player (`create.c`): a game whose bot was added first does not start, with an error 500 | **Done** in the local `master` of neper: the first human takes the first place |
| N4 | Optional: replace orders until the turn is generated | A mistake cannot be corrected today | Optional |
| **N5** | **Give turns and accept orders as JSON** (`engine/game`). Until tycho, neper converts them itself with `engine/legacy` | No file nor registration outside neper. MCP can start | **Done** on the branch `turn-state` of neper: `GET /v1/sessions/{id}/turn/{year}/state` and `/turn/latest/state`, `PUT /v1/sessions/{id}/turn/{year}/orders` |

N5 goes with **replacing `stars.exe` and Wine by `stars-host`** (decision 14): it accepts orders without
registration, so neper no longer has to keep serials. `stars.exe` marks such players as cheaters.
**The status of `stars-host` is 1 when a turn is generated, and 0 for a missing file** (see `docs/TOTALHOST.md` in
`stars`): the usual test would take a failure for a success. Also check that the year advanced.
After starting a game (`-a game.def`) the status is always 0: look for the files.

**Wine is removed from neper** (2026-12-28, in its local `master`): `stars-host` makes everything, found in the `PATH` or
with `--stars-host`. Its CI used Wine, which did not start there, so v0.14.0 was never published. neper still has
`stars.exe`, only because astrum downloads it for players who want the original game.

All the tests of neper pass with `stars-host`, also those that change the bots and that look for the orders blocking a
turn. The image of neper has it, without any setting. It is a C program that also reads the order files uploaded by
players, now without Wine around it, so neper must run with few rights.

N1 (registration added to a submitted `.x`) and H2 (read an `.x` back) are dropped: players no longer send files.

Released on 2026-12-28: houston v0.14.0, astrum v0.14.0 and this client v0.2.0 (v0.1.0 has no archive, its build failed).
neper fetches the client during its release build and in its Docker image, not released yet.

**For each release of the client**, in neper: change its version in `go.mod` and the checksum in
`webclient/client.sha256`, together. `vendir.yml` here has the version of astrum whose interface is the lobby.

## astrum

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| A1 | Open the client, connected to neper. **Done** on the branch `play` of astrum: button "Play" of a session | Desktop application for neper (decision 12) | Phase 2 |
| A2 | Remove what only serves the original game: game directories, file monitor, Wine and ntvdm | Decision 13. In a new major version | When the client can play |
| A4 | **Done** on the branch `browser-host` of astrum. A flag at start for the browser host, that hides the list of servers, and until A2 what serves the original game | Use the same Elm code in neper (lobby.md) | Phase 5a |
| A5 | **Done** on the branch `shared-rules` of astrum. `frontend/shared`: the rules of a game, their JSON and how they are shown, without the rest of astrum | "View Game Parameters" here and "Game Rules" there are the same code (user, 2026-12-29) | Release astrum, then its version in `vendir.yml` |
