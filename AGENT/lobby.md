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
        ├── ports.js              → Wails → Go         desktop (exists)
        └── web/lobby, in Elm too → neper's HTTP API   browser
                                  → engine.wasm        race builder
```

`web/lobby/src/Lobby.elm` is a second Elm program of the page, without a view (`Platform.worker`). It answers the ports
of the interface: HTTP calls, tokens, conversion of the JSON, files, archives. **No logic is written in JavaScript**
(decision 16): `web/lobby/main.js` carries the questions and the answers from one program to the other, and links what
Elm cannot reach (clipboard, `localStorage`, messages of the frame that plays the turns).

| Module | Does |
|--------|------|
| `Lobby` | The program: who is signed in, tokens, answers |
| `Lobby.Table` | All the ports of astrum, and what each one does or why it does nothing |
| `Lobby.Api` | HTTP calls and their problems |
| `Lobby.Account`, `Sessions`, `Races`, `Turns` | What `app_*.go` of astrum do |

Two Elm programs compiled together share the list of ports: each one has them all, also those of the other.

A copy would drift from astrum with each release. With shared code, a new screen of astrum reaches the
web too, and a missing port shows up in a test.

Needed in astrum (request A4): a flag at start telling that the host is a browser, to hide what has no
meaning there. The shared Elm code and its SCSS stay in astrum (decision 6): vendir fetches a pinned
version here, and only `web/lobby` is written in this repository. The race icons of astrum (38 x 38 pixels) look
like the pictures of the original game, so they are not fetched (decision 8): `web/lobby/images/race_icons` has numbers
until the user draws them. Any size works, the names stay `01.png` to `32.png`.

`web/lobby` must give the same JSON as the Go functions of astrum (`app_*.go`), which transform the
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
| Notifications | WebSocket, browser notifications if the player agrees: the browser asks when they sign in |
| Settings | Zoom and display only, in `localStorage` |
| **Play the turn** | **Opens the client of this project** |

Hidden in the browser: list of servers (there is one, the page's), game directories, Wine and ntvdm,
starting the original game.

What serves the original game will also leave astrum (request A2), so little will differ in the end.

To check: the map dialog (SVG and animated GIF). Our own map replaces its display. The export would bring
houston's `maprenderer`, that will disappear: draw it again with our own map if it is wanted. The browser
version of the original Stars! is not kept (decision 13).

## Not forgetting anything

- [x] A table of all ports of `Ports.elm`: done, hidden, or replaced (`Lobby.Table`). The page
      compares it with the ports that Elm gives to JavaScript, and `tests/e2e/lobby.spec.js` fails when they differ.
- [x] Each dialog of `Model.elm` (`type Dialog`) opened once in the end to end tests (`tests/e2e/lobby.spec.js`), with
      a simulated neper.
- [x] Side by side comparison with astrum (2026-12-28), each with its own real neper and the same data:
  - 242 questions of the interface: 214 answers are identical. The others are settings of the desktop, texts of some
    errors, and what is below.
  - The screens and most dialogs opened as a player, a session manager, an administrator, an invited player and one whose
    registration is pending: the same texts and the same look, except what the browser hides on purpose.
- [ ] Not opened on both sides: the dialogs that ask to confirm (delete, quit), the order of the players, creating a user.
      Only their answers were compared.

Different on purpose, or because astrum is wrong:

| What | astrum | Lobby |
|------|--------|-------|
| Race file with an immunity, opened in the builder | center 127, width -128 | 50 and 50 |
| Leftover points of Nucleotid and Silicanoid | Wrong until it has the next houston | Right |
| Registering | Keeps the key in the keyring | Gives the key to the player, who must keep it |
