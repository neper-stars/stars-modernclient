// Host for the page that neper serves: the turns of a session come from its API, as JSON.
import { BridgeError } from "../error.js";
import { loadSettings, saveSettings } from "./settings.js";

async function problem(response) {
  const body = await response.json().catch(() => null);
  const codes = { 401: "signed-out", 403: "forbidden", 404: "not-found", 409: "submitted" };
  return new BridgeError(codes[response.status] || "server", body?.message || `The server answered ${response.status}`);
}

/**
 * api: address of the API, without a / at the end.
 * session: identifier of the session that the player opens.
 * generates: whether the server generates the next turn when it gets the orders, for a player alone.
 * token(): Promise of a token that is still valid. It is asked for each call, and never stored.
 */
export function neperHost({ api, session, token, generates = false }) {
  async function call(path, options = {}) {
    const headers = { Accept: "application/json", Authorization: `Bearer ${await token()}`, ...options.headers };
    let response;
    try {
      response = await fetch(`${api}/v1/sessions/${encodeURIComponent(session)}${path}`, { ...options, headers });
    } catch {
      throw new BridgeError("network", "The server cannot be reached");
    }
    if (!response.ok) {
      throw await problem(response);
    }
    return response;
  }

  return {
    choosesTurn: false,
    generates,
    loadSettings,
    saveSettings,
    loadTurn: async () => (await call("/turn/latest/state")).json(),
    /** The orders of a year can be replaced until its turn is generated. */
    submit: (year, submission, replace) =>
      call(`/turn/${year}/orders${replace ? "?replace=true" : ""}`, {
        method: "PUT",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(submission),
      }),
  };
}
