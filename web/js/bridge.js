// Connects the interface (Elm), the engine and the host. No logic of the game here, and no files: turns and
// orders are the objects described in engine/game.
import { BridgeError } from "./error.js";
import { loadDraft, saveDraft } from "./host/drafts.js";

/**
 * Starts the application in a node of the page.
 *
 * The functions of the host are described in AGENT/architecture.md. Those used now:
 *   loadTurn(): Promise<Turn>
 *   choosesTurn: whether loadTurn asks the player for a turn. Otherwise it is called at start
 *   loadSettings(): what saveSettings(settings) got last time, or null
 *   submit(year, submission, replace): Promise. Missing when the host cannot send orders. An error with the code
 *     "submitted" tells that there are orders already, and that replace was false
 *   generates: whether the next turn is there as soon as submit is done
 */
export function start({ node, host, engine }) {
  let open = null; // the turn that the interface shows

  const calls = {
    async loadTurn() {
      const turn = await host.loadTurn();
      open = { id: turn.id, player: turn.player, year: turn.year };
      // Without the engine the turn can still be read: preview tells the problem
      engine.open(turn).catch((error) => console.error("The engine cannot open the turn:", error));
      return { turn, draft: loadDraft(open) };
    },
    preview: ({ orders }) => engine.preview(orders),
    plot: ({ orders, route, leg, hurry }) => engine.plot(orders, route, leg, hurry),
    design: ({ blueprint }) => engine.design(blueprint),
    async saveDraft({ draft }) {
      try {
        saveDraft(open, draft);
      } catch (error) {
        throw new BridgeError("storage", `Your orders cannot be saved in this browser: ${error.message}`);
      }
      return null;
    },
    async submit({ submission, replace }) {
      await host.submit(open.year, submission, replace);
      return null;
    },
  };

  const app = globalThis.Elm.Main.init({
    node,
    flags: { settings: host.loadSettings(), choosesTurn: host.choosesTurn, submits: Boolean(host.submit), generates: Boolean(host.generates) },
  });
  // The keys that the interface keeps for itself: it gives the list, the browser must not use them too
  let own = [];
  app.ports.ownKeys.subscribe((keys) => { own = keys; });
  document.addEventListener("keydown", (event) => {
    const ctrl = event.ctrlKey || event.metaKey;
    if (own.some((one) => one.key === event.key.toLowerCase() && one.ctrl === ctrl)) event.preventDefault();
  });
  app.ports.print.subscribe(() => window.print());
  app.ports.saveSettings.subscribe((settings) => host.saveSettings(settings));
  app.ports.request.subscribe(async ({ id, call, ...args }) => {
    try {
      app.ports.response.send({ id, call, ok: true, value: await calls[call](args) });
    } catch (error) {
      app.ports.response.send({
        id,
        call,
        ok: false,
        error: { code: error.code || "internal", message: error.message || String(error) },
      });
    }
  });
}
