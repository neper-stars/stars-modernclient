// Gives orders written by our engine (in WebAssembly) to stars-host, the engine that neper uses until
// tycho is ready, lets it generate turns, and checks that the orders were executed.
//
// Needs STARS_HOST, the path of the program: `make host` in the stars repository.
import { execFile } from "node:child_process";
import { copyFile, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

const host = process.env.STARS_HOST;
if (!host) {
  console.error("STARS_HOST is not set, see the start of tests/host/run.js");
  process.exit(1);
}
const root = new URL("../..", import.meta.url).pathname;
await import(join(root, "dist/wasm_exec.js")); // sets the global Go

const go = new globalThis.Go();
const { instance } = await WebAssembly.instantiate(await readFile(join(root, "dist/engine.wasm")), go.importObject);
go.run(instance);
const { load, compile } = globalThis.starsEngine.legacy;

const run = promisify(execFile);
const years = 10;
const seed = 1234; // the same turns each time
const fields = ["energy", "weapons", "propulsion", "construction", "electronics", "biotechnology"];

function unwrap(result) {
  if (result.error) {
    throw new Error(`${result.error.code}: ${result.error.message}`);
  }
  return result.ok;
}

// The status of stars-host is 1 when it succeeds, and 0 for a missing file.
async function generate(args, seedOfTurn) {
  const { code, stderr } = await run(host, [`-s${seedOfTurn}`, ...args], { cwd: dir }).then(
    (output) => ({ code: 0, ...output }),
    (error) => error,
  );
  if (code !== 1) {
    throw new Error(`stars-host: status ${code} ${stderr}`);
  }
}

const dir = await mkdtemp(join(tmpdir(), "stars-host-"));
const read = async (name) => new Uint8Array(await readFile(join(dir, name)));
const problems = [];
let mines = 0;

try {
  for (const file of ["game.hst", "game.xy", "game.m1", "game.m2"]) {
    await copyFile(join(root, "testdata/engine", file), join(dir, file));
  }
  const map = await read("game.xy");
  for (let i = 0; i < years; i++) {
    const wanted = [];
    for (const player of [1, 2]) {
      const file = await read(`game.m${player}`);
      const { year, planets } = JSON.parse(unwrap(load(map, file, null)));
      const research = { percent: 10 * player + i, current: fields[(i + player) % fields.length], next: "lowest" };
      wanted.push({ year: year + 1, research, planets });
      await writeFile(join(dir, `game.x${player}`), unwrap(compile(map, file, JSON.stringify([{ research }]))));
    }
    await generate(["-g1", "game.hst"], seed + i);
    for (const player of [1, 2]) {
      const { year, research, planets } = wanted[player - 1];
      const turn = JSON.parse(unwrap(load(map, await read(`game.m${player}`), null)));
      if (turn.year !== year) {
        problems.push(`player ${player}: year ${turn.year} instead of ${year}`);
      }
      // Nothing is built, so all that is mined stays. The game draws lots for the last kT.
      for (const before of planets.filter(({ installations }) => installations)) {
        const after = turn.planets.find(({ id }) => id === before.id);
        for (const mineral of ["ironium", "boranium", "germanium"]) {
          const mined = after.surface[mineral] - before.surface[mineral];
          mines++;
          if (mined !== before.mined[mineral] && mined !== before.mined[mineral] + 1) {
            problems.push(`year ${year}, ${before.name}: ${mined} kT of ${mineral} instead of ${before.mined[mineral]}`);
          }
        }
      }
      // The program gives the research as the file has it; a field may advance and change during the turn
      const { stdout } = await run("go", ["run", "./tests/host/inspect", join(dir, `game.m${player}`)], { cwd: root });
      const { percent } = JSON.parse(stdout);
      if (percent !== research.percent) {
        problems.push(`year ${year}, player ${player}: ${percent}% for research instead of ${research.percent}%`);
      }
    }
  }
} finally {
  await rm(dir, { recursive: true });
}
problems.forEach((problem) => console.log(problem));
console.log(problems.length ? "FAILED" : `ok: ${years} years, ${mines} mined minerals`);
process.exit(problems.length ? 1 : 0);
