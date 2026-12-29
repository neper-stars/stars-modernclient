// The page that opens turn files, without a server
import { start } from "./bridge.js";
import { startEngine } from "./engine.js";
import { fileHost } from "./host/file.js";

const engine = startEngine("engine.wasm");
start({ node: document.getElementById("app"), engine, host: fileHost(engine) });
