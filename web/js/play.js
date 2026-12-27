// Page of neper: play/?session=ID
import { start } from "./bridge.js";
import { startEngine } from "./engine.js";
import { tokenFromParent } from "./host/frame.js";
import { neperHost } from "./host/neper.js";

const session = new URLSearchParams(location.search).get("session") || "";
start({
  node: document.getElementById("app"),
  engine: startEngine("engine.wasm"),
  host: neperHost({ api: new URL("../api", document.baseURI).href, session, token: tokenFromParent }),
});
