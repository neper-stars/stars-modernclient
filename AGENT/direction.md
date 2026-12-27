# Direction

Decided by the user on 2026-12-27. This client is the first step of a longer way.

| Step | What | Who generates turns | Files |
|------|------|---------------------|-------|
| 1 | A client we control (this repository, roadmap.md) | `stars.exe` | client (development) and neper |
| 2 | neper gives turns and takes orders as JSON (`engine/game`), and keeps the files to itself | `stars-host` | only inside neper |
| 3 | Our own engine, tycho, that plays like `stars-host` | `stars-host`, then tycho | only inside neper, until tycho is ready |
| 4 | No more files: houston, `engine/legacy` and `stars-host` are removed | tycho | none |
| 5 | Expansion: new rules, technologies, hulls, race traits, larger universes. Not now | tycho | none |

**No original client from step 2 on.** The current versions of neper and astrum remain for those who want
`stars.exe`; the new neper is a new major version that does not accept their files. So there is no mixed game,
no `.x` from players and no registration outside neper.

## tycho

Go, in its own repository (`../../tycho` next to neper), used by neper, by this client in the browser and by
stars-bot. `game` and `rules` start here and move there.

**Source and reference**: branch `main` of `stars` (github.com/sirgwain/stars), the C source rebuilt from the
debug symbols of the original, to which the user contributed. It has the rules of the original with its bugs
fixed: `CHANGELOG.md` marks those that change turns with "host results". Choose a commit when tycho starts, and
only move to a newer one on purpose.

Checked on 2026-12-27 with commit `3d8abf2`, built with gcc on Linux:

- `stars-host` runs natively, about 3 ms for a turn of a tiny game. Its unit tests pass.
- It executes the orders of our engine, without registration, and marks nobody as a cheater.
- With `-s<seed>`, the content of the host and turn files is the same after 1 and after 50 years, and another
  seed gives other content. Compare with `stars-save save compare` (`tests/savecli`), that ignores the salt.
- It writes files of version 2.84. houston reads those of a tiny game, up to year 50. Larger games with battles
  and all kinds of objects remain to be tried.

**Risk**: calculations use x87 80-bit floating point. Go has none: rounding can differ, and must be looked at
early.

**Way of testing**: same state, same orders and same seed in both engines, then compare the states. Start with
what has no random numbers (population, production, research, movement), then random events and battles. To
have the same random numbers, tycho needs the same generator, called in the same order.

## MCP

On neper, from step 2, with the same states and orders as the client.

- **Opponents** (the main goal): an LLM plays as a player, with the access of this player and nothing more.
- **Counsellors**: attached to a human player. They read the turn and propose orders, that the player accepts
  or refuses in the client. They cannot submit.

A game says which of the two it allows. The client then needs a place for proposed orders: the list of
orders of phase 3 must be able to hold orders that are not accepted yet.
