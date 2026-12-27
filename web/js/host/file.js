// Host for development and demonstrations: the player chooses files of the disk.
import { BridgeError } from "../bridge.js";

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

async function read(files, pattern, description) {
  const found = files.filter((file) => pattern.test(file.name));
  if (found.length !== 1) {
    throw new BridgeError("files", `Choose two files together: ${description} is missing, or there are several`);
  }
  return new Uint8Array(await found[0].arrayBuffer());
}

export const fileHost = {
  async loadTurn() {
    const files = await chooseFiles();
    return {
      map: await read(files, /\.xy$/i, "the map (.xy)"),
      turn: await read(files, /\.m([1-9]|1[0-6])$/i, "the turn (.m1 to .m16)"),
    };
  },
};
