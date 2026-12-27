# Changes needed in other projects

Not to be made from this repository: ask the user. Only H6 was accepted.

## houston

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| H3 | Orders: message to players, race password | Complete the orders | Phase 4 |
| H4 | Decode the remaining events of the `.m`, starting with the most frequent ones. Those about new planets are not in the file: the original makes them when it opens a turn (`FReadPlanet`), so the client must too | Messages | Phase 2, step by step |
| H6 | Value of planets after terraforming. **Done** in v0.12.0 | Value view, summaries | Phase 1 |
| H7 | `ObjectBlock`: the destination of a packet has 10 bits (`THPACK`), not 8. Packets to the planets from 256 have a wrong one, and those to 255, 511 and 767 are taken for salvage, that is a packet with a speed of 0. `WarpSpeed` is wrong for a packet that did not move yet (bit 14) | Packets in games with more than 255 planets | Not blocking: `engine/legacy` makes the word again from its bytes |
| H5 | Optional: `orders` without the "submitted" flag | "Save" without submitting | Optional, drafts do not need it |

## neper

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| N2 | Accept the WebSocket of a browser, for example with a one-time ticket from an authenticated call | A browser cannot send `Authorization` there | Phase 5, polling possible before |
| N3 | Serve the client from a `go:embed` directory, fetched with vendir. Check the public paths, `application/wasm` and compression | Embedding | Phase 5 |
| N6 | Generate turns with `stars-host`, natively, instead of `stars.exe` in Wine | Decision 14: faster, no Wine, no registration | With N5 |
| N4 | Optional: replace orders until the turn is generated | A mistake cannot be corrected today | Optional |
| **N5** | **Give turns and accept orders as JSON** (`engine/game`). Until tycho, neper converts them itself with `engine/legacy` | No file nor registration outside neper. MCP can start | **Phase 2 (turns), phase 3 (orders)** |

N5 goes with **replacing `stars.exe` and Wine by `stars-host`** (decision 14): it accepts orders without
registration, so neper no longer has to keep serials. `stars.exe` marks such players as cheaters.
**The status of `stars-host` is 1 when a turn is generated, and 0 for a missing file** (see `docs/TOTALHOST.md` in
`stars`): the usual test would take a failure for a success. Also check that the year advanced.
To check in neper: starting a game (`stars-host -a game.def`) and its bots, that are changed in the host file.

N1 (registration added to a submitted `.x`) and H2 (read an `.x` back) are dropped: players no longer send files.

## astrum

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| A1 | Open the client, connected to neper | Desktop application for neper (decision 12) | Phase 2 |
| A2 | Remove what only serves the original game: game directories, file monitor, Wine and ntvdm | Decision 13. In a new major version | When the client can play |
| A4 | A flag at start for the browser host, that hides the list of servers, and until A2 what serves the original game | Use the same Elm code in neper (lobby.md) | Phase 5a |
