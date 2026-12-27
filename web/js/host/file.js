// Host for development and demonstrations: the player chooses files of the original game.
import { BridgeError } from "../error.js";
import { loadSettings, saveSettings } from "./settings.js";

function chooseFiles() {
  return new Promise((resolve, reject) => {
    const input = document.createElement("input");
    input.type = "file";
    input.multiple = true;
    input.hidden = true;
    input.addEventListener("change", () => {
      input.remove();
      resolve([...input.files]);
    });
    input.addEventListener("cancel", () => {
      input.remove();
      reject(new BridgeError("cancelled", "No file was chosen"));
    });
    document.body.append(input);
    input.click();
  });
}

async function readOptional(files, pattern, description) {
  const found = files.filter((file) => pattern.test(file.name));
  if (found.length > 1) {
    throw new BridgeError("files", `Choose only one file for ${description}`);
  }
  return found.length ? new Uint8Array(await found[0].arrayBuffer()) : null;
}

async function read(files, pattern, description) {
  const found = files.filter((file) => pattern.test(file.name));
  if (found.length !== 1) {
    throw new BridgeError("files", `Choose two files together: ${description} is missing, or there are several`);
  }
  return new Uint8Array(await found[0].arrayBuffer());
}

export function fileHost(engine) {
  return {
    choosesTurn: true,
    loadSettings,
    saveSettings,
    async loadTurn() {
      const files = await chooseFiles();
      const map = await read(files, /\.xy$/i, "the map (.xy)");
      const turn = await read(files, /\.m([1-9]|1[0-6])$/i, "the turn (.m1 to .m16)");
      const history = await readOptional(files, /\.h([1-9]|1[0-6])$/i, "the history (.h1 to .h16)");
      return engine.legacy.load(map, turn, history);
    },
  };
}
