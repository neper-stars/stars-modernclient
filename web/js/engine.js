// Starts the engine (Go, in WebAssembly). Needs the global Go of wasm_exec.js.
import { BridgeError } from "./error.js";

async function run(url) {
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
 * Turns and orders are objects, described in engine/game.
 */
export function startEngine(url) {
  const engine = run(url);
  engine.catch(() => {}); // reported by the first call

  return {
    /** The turn that preview works with. */
    async open(turn) {
      unwrap((await engine).open(JSON.stringify(turn)));
    },
    /** What the orders change in this turn: Changes in engine/game. */
    async preview(orders) {
      return JSON.parse(unwrap((await engine).preview(JSON.stringify(orders))));
    },
    /** The route with the best warp for one of its legs, after the other orders. */
    async plot(orders, route, leg, hurry) {
      return JSON.parse(unwrap((await engine).plot(JSON.stringify(orders), JSON.stringify(route), leg, hurry)));
    },
    /** What a ship or a starbase would be able to do: Design in engine/game. */
    async design(blueprint) {
      return JSON.parse(unwrap((await engine).design(JSON.stringify(blueprint))));
    },
    /** The files of the original game. For the hosts that still have some, and nothing else: missing in neper. */
    legacy: {
      /** The history is null when there is none. */
      async load(map, turn, history) {
        return JSON.parse(unwrap((await engine).legacy.load(map, turn, history)));
      },
    },
  };
}
