// Connects the interface (Elm), the engine (Go, in WebAssembly) and the host.
// No logic of the game here.

/**
 * An error the interface can tell from others by its code.
 */
export class BridgeError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/**
 * Starts the engine. Needs the global Go of wasm_exec.js.
 */
async function startEngine(url) {
  const go = new globalThis.Go();
  const response = await fetch(url);
  if (!response.ok) {
    throw new BridgeError("engine", `The engine cannot be loaded (${response.status})`);
  }
  // Not instantiateStreaming: it fails when the host does not serve application/wasm.
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(), go.importObject);
  go.run(instance);
  return globalThis.starsEngine;
}

function unwrap(result) {
  if (result.error) {
    throw new BridgeError(result.error.code, result.error.message);
  }
  return result.ok;
}

/**
 * Starts the application in a node of the page.
 *
 * The host gives the files. Its functions are described in AGENT/architecture.md;
 * those used now:
 *   loadTurn(): Promise<{map: Uint8Array, turn: Uint8Array}>
 */
export function start({ node, host, engineUrl }) {
  const engine = startEngine(engineUrl);
  engine.catch(() => {}); // reported by the first call

  const calls = {
    async loadTurn() {
      const { map, turn } = await host.loadTurn();
      return JSON.parse(unwrap((await engine).load(map, turn)));
    },
  };

  const app = globalThis.Elm.Main.init({ node });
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
