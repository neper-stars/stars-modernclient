// Gives orders written by our engine (in WebAssembly) to the original game, lets it generate the
// turn, and checks that they were executed. Also tells which registration it accepts.
//
// Needs:
// - STARS_ENGINE_DIR, a directory with your own stars.exe (2.6 JRC4), Stars.ini, and registration.x1,
//   any order file saved by your copy of the game;
// - the docker image houston-engine, see tools/engine/README.md in houston.
//
// Nothing of the registration is printed: keep it so.
import { execFile } from "node:child_process";
import { copyFile, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

const engineDir = process.env.STARS_ENGINE_DIR;
if (!engineDir) {
  console.error("STARS_ENGINE_DIR is not set, see the start of tests/original/run.js");
  process.exit(1);
}
const root = new URL("../..", import.meta.url).pathname;
await import(join(root, "dist/wasm_exec.js")); // sets the global Go

const go = new globalThis.Go();
const { instance } = await WebAssembly.instantiate(await readFile(join(root, "dist/engine.wasm")), go.importObject);
go.run(instance);

function unwrap(result) {
  if (result.error) {
    throw new Error(`${result.error.code}: ${result.error.message}`);
  }
  return result.ok;
}

const registration = new Uint8Array(await readFile(join(engineDir, "registration.x1")));

// Both players of the game give orders, with these registrations (null: empty). The game executes the
// orders without registration, but punishes the player from the first turn.
const cases = [
  { name: "both players with the same registration", registrations: [registration, registration] },
  { name: "both players without registration", registrations: [null, null] },
  { name: "only the second player without registration", registrations: [registration, null] },
];
const years = 3;

async function play({ name, registrations }) {
  const dir = await mkdtemp(join(tmpdir(), "stars-original-"));
  const problems = [];
  try {
    for (const file of ["game.hst", "game.xy", "game.m1", "game.m2"]) {
      await copyFile(join(root, "testdata/engine", file), join(dir, file));
    }
    for (let year = 0; year < years; year++) {
      const percent = 20 + 10 * year;
      const before = [];
      for (const [player, own] of registrations.entries()) {
        const turn = new Uint8Array(await readFile(join(dir, `game.m${player + 1}`)));
        before.push(JSON.parse(unwrap(globalThis.starsEngine.load(await map(dir), turn))));
        const orders = [{ research: { percent: percent + player, current: 1 + player, next: 7 } }];
        const file = unwrap(globalThis.starsEngine.compile(turn, JSON.stringify(orders), own));
        await writeFile(join(dir, `game.x${player + 1}`), file);
      }
      await generate(dir);
      for (const player of registrations.keys()) {
        const turn = new Uint8Array(await readFile(join(dir, `game.m${player + 1}`)));
        const after = JSON.parse(unwrap(globalThis.starsEngine.load(await map(dir), turn)));
        const who = `year ${before[player].year}, player ${player + 1}`;
        if (after.year !== before[player].year + 1) {
          problems.push(`${who}: the turn was not generated`);
        }
        const state = await inspect(join(dir, `game.m${player + 1}`));
        if (state.percent !== percent + player || state.field !== 1 + player) {
          problems.push(`${who}: the orders were not executed (${JSON.stringify(state)})`);
        }
        const expected = registrations[player] === null;
        if (state.cheater !== expected || state.crippled) {
          problems.push(`${who}: ${expected ? "should be" : "should not be"} punished (${JSON.stringify(state)})`);
        }
      }
    }
  } finally {
    await rm(dir, { recursive: true });
  }
  return { name, problems };
}

async function map(dir) {
  return new Uint8Array(await readFile(join(dir, "game.xy")));
}

const run = promisify(execFile);

async function generate(dir) {
  const user = [String(process.getuid()), String(process.getgid())];
  await run("docker", ["run", "--rm", "--network", "none", "--memory", "700m",
    "-v", `${engineDir}:/engine:ro`, "-v", `${dir}:/game`, "houston-engine", ...user]);
}

// What the interface does not need, read with a program of this directory.
async function inspect(file) {
  const { stdout } = await run("go", ["run", "./tests/original/inspect", file], { cwd: root });
  return JSON.parse(stdout);
}

const results = await Promise.all(cases.map(play));
for (const { name, problems } of results) {
  console.log(`${problems.length ? "FAILED" : "ok    "} ${name}, ${years} years`);
  problems.forEach((problem) => console.log(`       ${problem}`));
}
process.exit(results.some(({ problems }) => problems.length) ? 1 : 0);
