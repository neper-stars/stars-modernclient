// Page of neper: play/?session=ID, and of the server of `mise run solo`: play/?session=game&generates
import { start } from "./bridge.js";
import { startEngine } from "./engine.js";
import { tokenFromParent } from "./host/frame.js";
import { neperHost } from "./host/neper.js";

const parameters = new URLSearchParams(location.search);
const session = parameters.get("session") || "";
start({
  node: document.getElementById("app"),
  engine: startEngine("engine.wasm"),
  host: neperHost({ api: new URL("../api", document.baseURI).href, session, token: tokenFromParent, generates: parameters.has("generates") }),
});
