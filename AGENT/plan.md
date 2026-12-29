# Plan after the interface

Agreed with the user on 2026-12-29. The steps are done in this order; tick them here. The phases before are in
[roadmap.md](roadmap.md), and where all this goes in [direction.md](direction.md).

## Where we are

- neper serves the client and the lobby, and makes games and turns with `stars-host`: neither `stars.exe` nor Wine. This is
  true for its next release: v0.14.0 was never published.
- Several people can play: checked with two browsers and a player with the code of astrum, for 3 years only. A robot
  played 50 years alone against the computer. **Nobody played a long game with several people yet.**
- A manager of a session, or a global one, can give the place of a human to an AI of the original during a game, and back
  (`switch_to_ai`, `switch_to_human`). Not the last human.
- stars-bot is not in neper, tycho does not exist.

## 1. Releases

The user releases, in this order. Never push nor release for them.

- [x] houston v0.15.0 (2026-12-29)
- [x] client v0.3.0 (2026-12-29)
- [ ] neper v0.15.0, ready since 2026-12-29: the version of the client in `go.mod` and its checksum in `webclient/client.sha256`, together
- astrum has nothing to release: v0.15.0 is current

## 2. neper ready for real games

On local branches of neper, with tests and changelog entries.

- [x] Security (2026-12-29). First check again what is true in the code:
  - [x] the limit on registrations trusts `X-Forwarded-For`, that anybody can write
  - [x] no limit on sign-in attempts
  - [x] `/metrics` is public
  - [x] some handlers do not check that an account still waits for its approval (`IsPending`)
- [x] Optional deadline for turns, chosen by the manager, in the API of neper (2026-12-29). Before, one absent player blocked the others.
      Decided by the user (2026-12-29):
  - the lobby announces the deadline of each game
  - a yes/no option of the session says what happens to a player who missed it: the manager replaces them by hand, or a
    bot is assigned to them automatically once the deadline has passed
  - by hand, the turn waits for the manager, who is told who is missing
- [x] Orders can be replaced until the turn is generated (request N4), and the client says so (2026-12-29)
- [ ] The lobby shows and sets the deadline: in astrum's Elm code, that both share, so astrum needs a release too
      Written (2026-12-29), and tried with a real neper. It waits for a release of astrum:
  - astrum: branch `deadline`
  - client: branch `lobby-deadline`. Once astrum is released, change its version in `vendir.yml` there, then land it

## 3. A real game

- [ ] The user and others play with released versions. Fix what comes up, before anything new
- [ ] Tries that no test covers: a real phone, Windows (its web view can refuse a server of the local network), printing and
      downloads in the window of astrum
- [ ] `mise r bench:client` uses buttons that changed: repair or remove it

## 4. stars-bot as an option in neper

Beside the AIs of the original, that stay: when a bot is added to a session, and when it replaces a human. Its README: 57 games won and
none lost of 64, each against three AIs of the original. **stars-bot is only modified with the agreement of the user.**

- [ ] stars-bot: a remote repository and a release, and a recent houston (it uses v0.11.0)
- [ ] No registration any more: it wants an order file for it, `stars-host` does not need one
- [ ] neper keeps its memory from one turn to the next, for each player
- [ ] neper runs it when a turn is ready, as a program apart or as a library: it takes a few seconds and about 100 MB for
      each turn. It only gets the files of its player (`FAIRPLAY.md`)
- [ ] When it fails, the turn is not blocked: decide what plays instead
- [ ] It joins a game already started, without memory: to try
- [ ] Races: nearly all its games were played with Humanoids, and its forecasts do not know Alternate Reality. Measure the others, and only
      offer it where it plays well
- [ ] Choice of the kind of bot in the API, in the lobby and in astrum

## 5. Remove what only served the original game

- [ ] neper: serial keys (request N7)
- [ ] astrum: game directories, file monitor, Wine, ntvdm (request A2), in a new major version

## 6. tycho

Our engine, in Go, in its own repository (decision 11). See [direction.md](direction.md).

- [ ] Look at the risks first: rounding of the x87 numbers, and the same random numbers
- [ ] One part after the other, compared with `stars-host`: same state, orders and seed
- [ ] neper uses it, then files, houston, `engine/legacy` and `stars-host` go away

## 7. MCP in neper

LLM as opponents, and as counsellors that propose orders without submitting them. Possible any time after step 3: turns and orders
are JSON already.

## 8. Expansion

New rules, technologies, hulls, race traits, larger universes. Only when the user decides, after tycho.

## Any time

- Accessibility and translations of the client
- A game without a server, against bots
