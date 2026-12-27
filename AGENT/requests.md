# Changes needed in other projects

Not to be made from this repository: ask the user. None has been asked or accepted yet.

## houston

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| H2 | Read an `.x` into a list of orders (`xfilereader` has a part of it) | Continue orders started in the original game | Phase 4, optional |
| H3 | Orders: message to players, race password | Complete the orders | Phase 4 |
| H4 | Decode the remaining events of the `.m`, starting with the most frequent ones | Messages | Phase 2, step by step |
| H5 | Optional: `orders` without the "submitted" flag | "Save" without submitting | Optional, drafts do not need it |

## neper

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| N1 | Write the registration of the player in the submitted `.x` when it is empty | Browser players have no fingerprint, and the serial stays on the server | Phase 5 |
| N2 | Accept the WebSocket of a browser, for example with a one-time ticket from an authenticated call | A browser cannot send `Authorization` there | Phase 5, polling possible before |
| N3 | Serve the client from a `go:embed` directory, fetched with vendir. Check the public paths, `application/wasm` and compression | Embedding | Phase 5 |
| N4 | Optional: replace orders until the turn is generated | A mistake cannot be corrected today | Optional |

N1 is required, not a comfort: the original game marks a player as a cheater when the registration is
empty (tested in phase 0). Until then, neper must refuse such a file.

About N1: neper has a serial key for each user (`userinfo`). houston's notes (`file-structure.md`)
describe a 28-character registration that contains both the serial and the fingerprint, but it was not
checked whether the keys of neper are complete ones. The fingerprint must stay the same for a player
during the whole game, including when switching between this client and the original.

## astrum

| # | Request | Why | Needed for |
|---|---------|-----|-----------|
| A1 | A button next to the one of the browser version of Stars!, that opens the client in an iframe | Embedding | Phase 2 |
| A2 | Messages for the host contract: read the turn, read and write the draft, write the `.x` | The file system calls (`FSReadFile`...) exist already | Phase 2 (reading), 3 |
| A3 | Vendir entry for the archive of the client | Distribution | Phase 2 |
| A4 | A flag at start for the browser host, that hides servers, directories, Wine and starting the original game | Use the same Elm code in neper (lobby.md) | Phase 5a |
