# The lobby in neper

Decided by the user (2026-12-27): in neper, a player must be able to do **everything with only a
browser**, without ever installing astrum. The interface and its behaviour are those of astrum.

"Lobby" is everything around playing a turn: account, sessions, invitations, races, rules, managing.
In astrum, astrum is the lobby. In neper, there is none today.

## Approach: run astrum's Elm code, do not copy it

The Elm code of astrum never calls Go itself. It goes through `Ports.elm` (85 ports out, 93 in), and one
JavaScript file, `static/js/ports.js`, calls Go. So the web version is:

```
astrum/frontend/src (Elm) + styles (SCSS)      the same in both
        │ same ports, same JSON
        ├── ports.js      → Wails → Go         desktop (exists)
        └── ports-web.js  → neper's HTTP API   browser (to write)
                          → engine.wasm        race builder
```

A copy would drift from astrum with each release. With shared code, a new screen of astrum reaches the
web too, and a missing port shows up in a test.

Needed in astrum (request A4): a flag at start telling that the host is a browser, to hide what has no
meaning there. The shared Elm code and its SCSS stay in astrum (decision 6): vendir fetches a pinned
version here, and only `ports-web.js` and its page are written in this repository.

`ports-web.js` must give the same JSON as the Go functions of astrum (`app_*.go`), which transform the
answers of neper. Write it from these functions, not from the API description alone.

## What becomes of each group of ports

| Group | In the browser |
|-------|----------------|
| Sign in, refresh, register, change API key | API. The token stays in memory. The form lets the password manager of the browser keep the API key |
| Sessions: list, filters, create, join, quit, archive, delete, promote | API, same interface |
| Invitations, sent and received | API |
| Races: list, upload, download, delete, choose for a session, ready | API, with file picker and download |
| Race builder: validation, templates, build, view | `engine.wasm`: astrum uses houston's `race` package for this |
| Rules, start the game, order of players, bots, switch to AI or human | API |
| Turn files, orders status, blocked turns, file accesses, backups | API, downloads by the browser |
| Users and pending registrations (administrators) | API |
| Notifications | WebSocket (request N2), browser notifications if the player agrees |
| Settings | Zoom and display only, in `localStorage` |
| **Play the turn** | **Opens the client of this project** |

Hidden in the browser: list of servers (there is one, the page's), game directories, Wine and ntvdm,
starting the original game.

What serves the original game will also leave astrum (request A2), so little will differ in the end.

To check: the map dialog (SVG and animated GIF). Our own map replaces its display. The export would bring
houston's `maprenderer`, that will disappear: draw it again with our own map if it is wanted. The browser
version of the original Stars! is not kept (decision 13).

## Not forgetting anything

- [ ] A table of all ports of `Ports.elm`: done, hidden, or replaced. Generated from the file; a test
      fails when astrum adds a port that the table does not know.
- [ ] Each dialog of `Model.elm` (`type Dialog`) opened once in the end to end tests, against a test neper.
- [ ] Side by side comparison with astrum, for a player, a session manager and an administrator.
