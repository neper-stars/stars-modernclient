# Changes needed in other projects

The user accepted (2026-12-27) that neper and astrum are changed for the requests below: on a local branch, never
pushed nor released. For houston see [content.md](content.md). For the other projects, ask the user.

## houston

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| H3 | Orders: message to players, race password | Complete the orders | Phase 4 |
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
| N2 | Accept the WebSocket of a browser, for example with a one-time ticket from an authenticated call | A browser cannot send `Authorization` there | Phase 5, polling possible before |
| N3 | Serve the client at `/play/` from a `go:embed` directory. **Done** on the branch `turn-state` of neper, with a copy of `build/neper`. To do when the client has releases: fetch it with vendir | Embedding | Phase 2 |
| N6 | Generate turns with `stars-host`, natively, instead of `stars.exe` in Wine | Decision 14: faster, no Wine, no registration | With N5 |
| N4 | Optional: replace orders until the turn is generated | A mistake cannot be corrected today | Optional |
| **N5** | **Give turns and accept orders as JSON** (`engine/game`). Until tycho, neper converts them itself with `engine/legacy` | No file nor registration outside neper. MCP can start | **Phase 2 (turns): done** on the branch `turn-state` of neper, `GET /v1/sessions/{id}/turn/{year}/state` and `/turn/latest/state`. Phase 3 (orders) |

N5 goes with **replacing `stars.exe` and Wine by `stars-host`** (decision 14): it accepts orders without
registration, so neper no longer has to keep serials. `stars.exe` marks such players as cheaters.
**The status of `stars-host` is 1 when a turn is generated, and 0 for a missing file** (see `docs/TOTALHOST.md` in
`stars`): the usual test would take a failure for a success. Also check that the year advanced.
To check in neper: starting a game (`stars-host -a game.def`) and its bots, that are changed in the host file.

N1 (registration added to a submitted `.x`) and H2 (read an `.x` back) are dropped: players no longer send files.

To release these branches, in this order: houston, this client (its module has never been published), then remove the
two `replace` of `go.mod` in neper, whose Docker image cannot be built with them. `mise run fetch-client` of neper must
run before its build, or `/play/` answers 404. astrum does not depend on the others.

## astrum

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| A1 | Open the client, connected to neper. **Done** on the branch `play` of astrum: button "Play" of a session | Desktop application for neper (decision 12) | Phase 2 |
| A2 | Remove what only serves the original game: game directories, file monitor, Wine and ntvdm | Decision 13. In a new major version | When the client can play |
| A4 | A flag at start for the browser host, that hides the list of servers, and until A2 what serves the original game | Use the same Elm code in neper (lobby.md) | Phase 5a |
