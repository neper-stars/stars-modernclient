// Host for the page that neper serves: the turns of a session come from its API, as JSON.
import { BridgeError } from "../error.js";
import { loadSettings, saveSettings } from "./settings.js";

async function problem(response) {
  const body = await response.json().catch(() => null);
  const codes = { 401: "signed-out", 403: "forbidden", 404: "not-found" };
  return new BridgeError(codes[response.status] || "server", body?.message || `The server answered ${response.status}`);
}

/**
 * api: address of the API, without a / at the end.
 * session: identifier of the session that the player opens.
 * token(): Promise of a token that is still valid. It is asked for each call, and never stored.
 */
export function neperHost({ api, session, token }) {
  async function get(path) {
    const headers = { Accept: "application/json", Authorization: `Bearer ${await token()}` };
    let response;
    try {
      response = await fetch(`${api}/v1/sessions/${encodeURIComponent(session)}${path}`, { headers });
    } catch {
      throw new BridgeError("network", "The server cannot be reached");
    }
    if (!response.ok) {
      throw await problem(response);
    }
    return response.json();
  }

  return {
    choosesTurn: false,
    loadSettings,
    saveSettings,
    loadTurn: () => get("/turn/latest/state"),
  };
}
