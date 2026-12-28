# What to take from craig-stars

Source: `craig-stars/frontend/src`, commit 943ffaea. `G` is `routes/(user)/games/(game)/[id]`.

"Port" means translating a component to Elm: same structure, texts and class names, other data. The
Svelte stores and the protobuf types are not ported: the data comes from our engine.

## Port

| Part | Source | Notes | Phase |
|------|--------|-------|-------|
| Colors, themes, page layout | `css/app.css`, `G/GameLayout`, `G/GameMenu` | Desktop, portrait and landscape phone layouts | 1 |
| Map | `G/(main)/scanner/canvas/{scene,view,draw,colors}.ts` | Port the pure functions with their tests | 1 |
| Map input | `scanner/Scanner.svelte` (899 lines), `MapObjectQuadTreeFinder` | d3-zoom and the quadtree become Elm | 1 |
| Map toolbar | `scanner/ScannerToolbar`, `scanner/toolbar/*` | Views: normal, minerals, concentration, value, population | 1 |
| Summaries | `G/(main)/*Summary.svelte`, `PlanetMineralsGraph` | Planet, fleet, minefield, packet, salvage, wormhole, trader | 1 |
| Command pane | `G/(main)/command/*Tile.svelte` | Read-only first, then with orders | 2, 3 |
| Gauges | `lib/components/game/{FuelBar,CargoBar,MineralBar,WarpSpeedGauge,PlanetHabBar}` | | 2 |
| Messages | `G/messages/*`, `G/(main)/MessagesPane` | Texts from the original, our own event types | 2 |
| Reports | `G/{planets,fleets,designs,battles,players}`, `lib/components/table` | One generic sortable table | 2 |
| Race, technologies | `G/race`, `lib/components/tech/*` | Data from houston, not from `techs.json` | 2 |
| Waypoints and tasks | `FleetWaypointsTile`, `FleetWaypointTaskTile`, `G/dialogs/transport` | | 3 |
| Production | `G/dialogs/production/ProductionQueue.svelte` (798 lines) | Needs `forecast` | 3 |
| Cargo, merge, split | `lib/components/game/cargotransfer/*`, `G/dialogs/{cargo,merge,split}` | | 3 |
| Research | `G/research/*` | | 3 |
| Ship designer | `lib/components/game/design/*`, `lib/components/tech/hull/*`, `css/hulls.css` | Slots must match `data/hulls.go` | 4 |
| Battle plans, relations | `G/(plans)/battle-plans`, `G/relations` | | 4 |
| Battle viewer | `lib/components/game/battle/*`, `animation/original.ts` | Done: `Battle.elm` (replay), `BattleVcr.elm` (dialog), `Volley.elm` (from `original.ts`) | 4 |
| Search, tooltips, shortcuts | `G/search`, `tooltips/*`, `lib/navigationHotkeys.ts` | F2 to F10 like the original | 5 |

## Adapt

- **Limits of the original**: 16 ship and 10 starbase designs, 512 fleets. craig-stars has none.
- **Production and transport plans**: saved on the server in craig-stars. Here they are templates of
  the client, that write normal orders. Where the original keeps its own is to be checked.
- **Notes on the map**: stored by the client with the draft.
- **Player messages**: done as in the original, with a new order in houston (request H3).
- **Shared maps between friends**: not in the original. Leave out the ally scanner filters.

## Leave

Accounts, administration, game creation, joining, invitations, race editor (these come from astrum, see
lobby.md), guests, hot seat, protobuf code and services, `cs/`, `ai/`, the MCP pages, the server.

## Method for each screen

1. Look at the component in craig-stars, and at the same screen of the original game.
2. List the data it needs. Is it in the engine's JSON, and may a human see it?
3. Port the types and pure functions, with their tests.
4. Port the view. Compare side by side in the browser.
5. Add the source file to `THIRD_PARTY.md`.
