// Connects the interface (Elm) and the host. No logic of the game here, and no files: turns and
// orders are the objects described in engine/game.

/**
 * Starts the application in a node of the page.
 *
 * The functions of the host are described in AGENT/architecture.md. Those used now:
 *   loadTurn(): Promise<Turn>
 *   choosesTurn: whether loadTurn asks the player for a turn. Otherwise it is called at start
 *   loadSettings(): what saveSettings(settings) got last time, or null
 */
export function start({ node, host }) {
  const calls = {
    loadTurn: () => host.loadTurn(),
  };

  const app = globalThis.Elm.Main.init({ node, flags: { settings: host.loadSettings(), choosesTurn: host.choosesTurn } });
  app.ports.saveSettings.subscribe((settings) => host.saveSettings(settings));
  app.ports.request.subscribe(async ({ id, call }) => {
    try {
      app.ports.response.send({ id, ok: true, value: await calls[call]() });
    } catch (error) {
      app.ports.response.send({
        id,
        ok: false,
        error: { code: error.code || "internal", message: error.message || String(error) },
      });
    }
  });
}
