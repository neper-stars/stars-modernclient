// Plays a complete game in a browser: a robot that only uses what a player has on the screen gives all the orders, and
// tests/host/game/main.go compares them with their effect. It reads the turns as JSON to decide, not to play.
//
// usage: STARS_HOST=... node tests/host/game/play.js FOLDER YEARS
// It continues the game of the folder, or creates one against two computer players.
import { execFile, spawn } from "node:child_process";
import { access, copyFile, mkdir, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { chromium } from "@playwright/test";

const [folder, years] = process.argv.slice(2);
const host = process.env.STARS_HOST;
if (!host || !Number(years)) {
  console.error("usage: STARS_HOST=... node tests/host/game/play.js FOLDER YEARS");
  process.exit(1);
}
const port = 4176;
const root = new URL("../../..", import.meta.url).pathname;

// A small and normal universe, distant players, a robotoid and a rototill that play easily
const definition = `Fifty Years
1 1 2
0 0 0 0 0 0 0
3
game.r1
# 1 1
# 4 1
0
1 26 4
0
0
0
0
0
1 200
game.xy`;

async function create() {
  await mkdir(folder, { recursive: true });
  const exists = await access(join(folder, "game.hst")).then(
    () => true,
    () => false,
  );
  if (exists) return;
  await copyFile(join(root, "testdata/engine/humans.r1"), join(folder, "game.r1"));
  await writeFile(join(folder, "game.def"), definition);
  await new Promise((done) => execFile(host, ["-s7", "-a", "game.def"], { cwd: folder }, done));
  await access(join(folder, "game.hst"));
}

const away = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const nearest = (list, to) => list.toSorted((a, b) => away(a, to) - away(b, to));
const kind = (fleet) => fleet.composition[0].name;
const problems = [];

class Player {
  constructor(page) {
    this.page = page;
    this.client = page.frameLocator("iframe");
    this.pane = this.client.getByRole("region", { name: "Command pane" });
    this.dialog = this.client.getByRole("dialog");
    this.map = this.client.locator("#map[data-scale]");
  }

  button(name, where = this.client) {
    return where.getByRole("button", { name, exact: true });
  }

  value(name) {
    return this.pane.locator("dt", { hasText: name }).locator("xpath=following-sibling::dd[1]");
  }

  async open() {
    const answer = this.page.waitForResponse("**/turn/latest/state");
    await this.page.goto(`http://127.0.0.1:${port}/`);
    this.turn = await (await answer).json();
    await this.map.waitFor();
    this.mine = this.turn.planets.filter((p) => p.economy);
    this.home = this.mine.find((p) => p.homeworld) || this.mine[0];
    this.fleets = this.turn.fleets.filter((f) => f.owner === this.turn.player);
  }

  // One thing to do. What fails is a fault of the interface or of the robot, and the game goes on.
  async try(what, action) {
    try {
      await action();
    } catch (error) {
      problems.push(`${this.turn.year} ${what}: ${error.message.split("\n").slice(0, 4).join(" ")}`);
      console.log(problems.at(-1));
      await this.page.screenshot({ path: join(folder, `problem-${problems.length}.png`) });
      for (let i = 0; i < 2; i++) await this.page.keyboard.press("Escape"); // the names of templates have their own window
    }
  }

  // Opens it from its report, that covers the map until Escape
  async command(report, name) {
    await this.button(report).click();
    await this.button(name, this.client.getByRole("table")).click();
    await this.page.keyboard.press("Escape");
    await this.is(this.pane.getByRole("heading", { level: 2 }), name);
  }

  // The page shows what the last click changed in its next frame
  shown() {
    return this.map.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  }

  async is(locator, text) {
    await locator.filter({ hasText: text }).first().waitFor({ timeout: 4000 });
  }

  async click({ x, y }, modifiers = []) {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await this.map.getAttribute(`data-${name}`))));
    await this.map.click({ position: { x: left + x * scale, y: top - y * scale }, modifiers });
  }

  async go(...places) {
    for (const place of places) {
      await this.click(place, ["Shift"]);
      await this.is(this.pane.getByRole("button", { pressed: true }), place.name);
    }
  }

  async task(name) {
    await this.pane.getByRole("combobox", { name: "Waypoint Task" }).selectOption(name);
  }

  async research() {
    const { current } = this.turn.research;
    await this.button("Research").click();
    if (this.turn.year % 10 === 0) {
      const percent = this.client.getByLabel("Resources budgeted for research:");
      await percent.fill(String(10 + (this.turn.year % 30)));
      await percent.press("Enter");
    }
    const field = current === "propulsion" ? "Construction" : "Propulsion";
    await this.client.getByRole("radio", { name: field }).check();
    await this.client.getByLabel("Next field to research:").selectOption("<Lowest field>");
    await this.page.keyboard.press("Escape");
  }

  async add(name, tens = 0) {
    await this.dialog.getByRole("list", { name: "Products" }).getByRole("button", { name, exact: true }).click();
    if (tens) await this.button("x10", this.dialog).click();
    for (let i = 0; i < (tens || 1); i++) await this.button("Add ->", this.dialog).click();
    if (tens) await this.button("x1", this.dialog).click();
  }

  // What all the planets build each year, also the next ones
  async template() {
    await this.command("Planets", this.home.name);
    await this.button("Change", this.pane).click();
    await this.add("Factories (Auto Build)", 2);
    await this.add("Mines (Auto Build)", 1);
    await this.add("Max Terraform (Auto Build)");
    await this.button("Production templates", this.dialog).click();
    await this.client.getByRole("menuitem", { name: "<Customize>" }).click();
    await this.button("Import", this.dialog).click();
    await this.button("OK", this.dialog).click();
    await this.button("OK", this.dialog).click();
  }

  async build(planet, products, leftovers = false) {
    await this.command("Planets", planet.name);
    await this.button("Change", this.pane).click();
    await this.dialog.getByRole("list", { name: "Production Queue" }).getByRole("button", { name: "Top of the Queue" }).click();
    for (const name of products) await this.add(name);
    if (leftovers) await this.dialog.getByLabel("Contribute only leftover resources to research").check();
    await this.button("OK", this.dialog).click();
  }

  count(design) {
    return this.fleets.flatMap((f) => f.composition).reduce((sum, s) => sum + (s.name === design ? s.ships : 0), 0);
  }

  // Free planets that no fleet goes to
  targets(better) {
    const taken = new Set(this.fleets.flatMap((f) => f.route.filter((w) => w.to.kind === "planet").map((w) => w.to.number)));
    return nearest(
      this.turn.planets.filter((p) => p.owner === null && p.value !== null && !taken.has(p.id) && better(p)),
      this.home,
    );
  }

  async production() {
    if (this.home.economy.queue.some((line) => !line.auto) || !this.home.starbase) return;
    const products = [];
    if (this.count("Long Range Scout") < 3 && this.turn.year < 2415) products.push("Long Range Scout");
    if (this.targets((p) => p.value > 5).length > this.count("Santa Maria")) products.push("Santa Maria");
    if (this.count("Teamster") < 1 + this.mine.length / 4) products.push("Teamster");
    if (this.count("Cotton Picker") < 3) products.push("Cotton Picker");
    if (!products.length && this.count("Stalwart Defender") < 12) products.push("Stalwart Defender");
    // One of each new design, and the new starbase, that has another name when it replaces something better
    const newest = this.classes().at(-1);
    if (newest && !newest.built) products.push(newest.name);
    const station = this.turn.starbaseDesigns.find((d) => d.name.startsWith("Station ") && !d.built);
    const offer = station && this.home.economy.products.find((p) => p.name.includes(station.name));
    if (offer) products.push(offer.name);
    if (!products.length) products.push("Defenses");
    await this.build(this.home, products);
  }

  // Something in each slot of the hull that is on the screen, never the same things
  async fill(name) {
    const slots = this.client.getByRole("button", { name: /, (needs|up to) \d+$|, \d+ of \d+$/ });
    const parts = this.client.locator("ul.menu button");
    await slots.first().waitFor();
    const count = await slots.count();
    for (let i = 0; i < count; i++) {
      const engine = (await slots.nth(i).getAttribute("aria-label")).startsWith("Engine");
      await slots.nth(i).click();
      await this.shown();
      const choices = await parts.count();
      if (choices) await parts.nth(engine ? choices - 1 : (this.turn.year + i) % choices).click();
      await this.shown();
    }
    if (name) await this.client.getByRole("textbox", { name: "Design", exact: true }).fill(name);
    await this.button("OK").click();
    await this.button("Copy Selected Design").waitFor();
  }

  // From the oldest: a new one can have a lower number
  classes() {
    return this.turn.designs.filter((d) => d.name.startsWith("Class ")).sort((a, b) => a.name.localeCompare(b.name));
  }

  choose(design) {
    return this.client.getByRole("combobox", { name: "Design", exact: true }).selectOption(design);
  }

  // A new class of ships every 6 years. It changes the next year when none was built, and the old ones disappear.
  async design() {
    const { year, technologies } = this.turn;
    const classes = this.classes();
    const fresh = classes.find((d) => d.name === `Class ${year - 1}` && !d.existing);
    const station = year === 2412 || year === 2436;
    if (!fresh && year % 6 !== 3 && classes.length < 3 && !station) return;
    await this.button("Ship Design").click();
    if (fresh) {
      await this.try(`change of ${fresh.name}`, async () => {
        await this.choose(fresh.name);
        await this.button("Edit Selected Design").click();
        if (await this.dialog.count()) await this.button("Yes", this.dialog).click();
        await this.fill();
      });
    }
    if (year % 6 === 3) {
      const hulls = technologies.filter((t) => t.hull && !t.hull.starbase && t.research === 0);
      const { name } = hulls[year % hulls.length];
      await this.try(`design of a ${name}`, async () => {
        await this.client.getByLabel("Available Hull Types").check();
        await this.choose(name);
        await this.button("Copy Selected Design").click();
        await this.fill(`Class ${year}`);
      });
    }
    if (classes.length > 2) {
      await this.try(`end of ${classes[0].name}`, async () => {
        await this.choose(classes[0].name);
        await this.button("Delete Selected Design").click();
        if (classes[0].existing) await this.button("Yes", this.dialog).click();
      });
    }
    if (station) {
      await this.try("design of a starbase", async () => {
        await this.client.getByLabel("Starbases").check();
        await this.button("Copy Selected Design").click();
        await this.fill(`Station ${year}`);
        await this.client.getByLabel("Ships", { exact: true }).check();
      });
    }
    await this.button("Scanner").click();
  }

  planOf(fleet) {
    return this.turn.battlePlans.find((p) => p.id === fleet.orders.battlePlan)?.name;
  }

  // A new battle plan every 5 years, for a fleet. It changes 2 years later, and the oldest disappears, sometimes with fleets.
  async strategy() {
    const { year, battlePlans } = this.turn;
    if (![0, 2].includes(year % 5)) return;
    const field = (name) => this.dialog.getByRole("combobox", { name, exact: true });
    const plans = battlePlans.filter((p) => p.name.startsWith("Plan "));
    await this.try("battle plans", async () => {
      await this.button("Battle Plans").click();
      if (await field("Attack Who").isEnabled()) throw new Error("everyone is an enemy in a game without other humans");
      if (year % 5 === 2) {
        const last = plans.at(-1);
        if (last) {
          await field("Plan").selectOption(last.name);
          await field("Primary Target").selectOption({ index: year % 8 });
          await field("Secondary Target").selectOption({ index: (year + 3) % 8 });
          await field("Tactic").selectOption({ index: year % 6 });
          await this.dialog.getByLabel("Dump Cargo").setChecked(!last.dumpCargo);
        }
      } else {
        if (plans.length > 2) {
          await field("Plan").selectOption(plans[0].name);
          await this.button("Delete", this.dialog).click();
          if (this.fleets.some((f) => f.orders.battlePlan === plans[0].id)) await this.button("OK", this.dialog).click();
          await field("Plan").getByRole("option", { name: plans[0].name }).waitFor({ state: "detached" });
        }
        await field("Plan").selectOption({ index: (year / 5) % 5 });
        await this.button("Copy", this.dialog).click();
        await this.dialog.getByLabel("New Name:").fill(`Plan ${year}`);
        await this.button("OK", this.dialog).click();
        // The options of a closed list are never visible
        await field("Plan").locator("option:checked", { hasText: `Plan ${year}` }).waitFor({ state: "attached" });
      }
      await this.button("Close", this.dialog).click();
    });
    const fleet = this.fleets.filter((f) => this.planOf(f) === "Default").at(-1);
    if (year % 5 || !fleet) return;
    await this.try(`battle plan of ${fleet.name}`, async () => {
      await this.command("Fleets", fleet.name);
      await this.pane.getByRole("combobox", { name: "Battle Plan", exact: true }).selectOption(`Plan ${year}`);
    });
  }

  // The colonies get defenses, do no research, and would send their fleets home
  async colonies() {
    const young = this.mine.filter((p) => p !== this.home && !p.economy.researchGetsLeftovers && p.population > 20000);
    for (const colony of young.slice(0, 1)) {
      await this.try(`settings of ${colony.name}`, async () => {
        await this.build(colony, ["Defenses", "Defenses"], true);
        await this.button("Route", this.pane).click();
        await this.click(this.home);
        await this.is(this.value("Route to"), this.home.name);
      });
    }
  }

  // Some old ships end as minerals
  async retire() {
    if (this.turn.year < 2420 || this.turn.year % 5) return;
    for (const fleet of [...this.idle("Armed Probe"), ...this.idle("Stalwart Defender")].slice(0, 1)) {
      await this.try(`end of ${fleet.name}`, async () => {
        await this.command("Fleets", fleet.name);
        if (!this.at(fleet, this.home)) await this.go(this.home);
        await this.task("Scrap Fleet");
      });
    }
  }

  idle(design) {
    return this.fleets.filter((f) => kind(f) === design && !f.route.length && !f.orders.here);
  }

  at(fleet, planet) {
    return fleet.x === planet.x && fleet.y === planet.y;
  }

  // As much as the hold takes
  async load(cargo) {
    await this.button("Transfer", this.pane).click();
    const more = this.button(`<- ${cargo}`, this.dialog);
    while (await more.isEnabled()) {
      await more.click({ modifiers: ["Control"] });
      await this.shown();
    }
    await this.button("OK", this.dialog).click();
  }

  async explore() {
    const going = new Set(this.fleets.flatMap((f) => f.route.map((w) => w.to.number)));
    const seen = (p) => p.reported ?? 0;
    for (const design of ["Long Range Scout", "Armed Probe"]) {
      for (const fleet of this.idle(design)) {
        const unknown = this.turn.planets.filter((p) => !p.economy && !going.has(p.id) && !this.at(fleet, p) && seen(p) < this.turn.year - 15);
        const route = [];
        let from = fleet;
        while (route.length < 3 && unknown.length > route.length) {
          from = nearest(
            unknown.filter((p) => !route.includes(p)),
            from,
          )[0];
          route.push(from);
          going.add(from.id);
        }
        if (!route.length) continue;
        await this.try(`explore with ${fleet.name}`, async () => {
          await this.command("Fleets", fleet.name);
          await this.go(...route);
        });
      }
    }
  }

  async settle() {
    const targets = this.targets((p) => p.value > 5 || p.terraformed?.value > 15);
    for (const fleet of this.idle("Santa Maria")) {
      const target = targets.shift();
      if (!target || !this.at(fleet, this.home) || this.home.population < 60000) continue;
      await this.try(`settle ${target.name}`, async () => {
        await this.command("Fleets", fleet.name);
        await this.load("Colonists");
        await this.go(target);
        await this.task("Colonize");
      });
    }
  }

  // Colonists for the smallest colony, then its minerals come back
  async supply() {
    const colonies = this.mine.filter((p) => p !== this.home && p.value > 0).sort((a, b) => a.population - b.population);
    for (const fleet of this.idle("Teamster")) {
      if (!this.at(fleet, this.home)) {
        await this.try(`return of ${fleet.name}`, async () => {
          await this.command("Fleets", fleet.name);
          await this.go(this.home);
          await this.task("Transport");
          await this.quikDrop();
        });
        continue;
      }
      const colony = colonies.shift();
      if (!colony || this.home.population < this.home.maxPopulation / 5) continue;
      await this.try(`supply ${colony.name}`, async () => {
        await this.command("Fleets", fleet.name);
        await this.load("Colonists");
        await this.go(colony);
        await this.task("Transport");
        await this.pane.getByRole("combobox", { name: "Colonists" }).selectOption("Unload All");
        await this.pane.getByRole("combobox", { name: "Germanium" }).selectOption("Load All Available");
        await this.go(this.home);
        await this.task("Transport");
        await this.quikDrop();
        // Some continue alone, without colonists after the first time
        if (this.turn.year > 2425 && fleet.number % 2) await this.pane.getByRole("checkbox", { name: "Repeat Orders" }).check();
      });
    }
  }

  async quikDrop() {
    await this.button("Zip Orders", this.pane).click();
    await this.client.getByRole("menuitem", { name: "QuikDrop" }).click();
  }

  async mineAway() {
    const rich = (p) => p.concentration.ironium + p.concentration.germanium > 80 && p.value < 0;
    const targets = this.targets(rich);
    for (const fleet of this.idle("Cotton Picker")) {
      const target = targets.shift();
      if (!target) continue;
      await this.try(`mine on ${target.name}`, async () => {
        await this.command("Fleets", fleet.name);
        await this.go(target);
        await this.task("Remote Mining");
        const warp = this.pane.getByRole("slider", { name: "Warp Factor" });
        if (Number(await warp.inputValue()) > 5) await warp.fill("5");
      });
    }
  }

  // The warships become one fleet, that visits the colonies. One of them leaves it sometimes.
  async guard() {
    const [first, ...others] = this.idle("Stalwart Defender").filter((f) => this.at(f, this.home));
    if (!first) return;
    await this.try(`guard with ${first.name}`, async () => {
      await this.command("Fleets", first.name);
      if (others.length) {
        await this.button("Merge", this.pane.getByRole("group", { name: "Fleet Composition", exact: true })).click();
        for (const other of others) await this.dialog.getByRole("checkbox", { name: other.name, exact: true }).check();
        await this.button("OK", this.dialog).click();
      }
      if (!first.named) {
        await this.button("Rename", this.pane).click();
        await this.dialog.getByLabel("New Name:").fill(`Guard ${this.turn.year}`);
        await this.page.keyboard.press("Enter");
        await this.dialog.waitFor({ state: "detached" });
      }
      if (first.ships + others.length > 3) {
        await this.button("Split", this.pane).click();
        await this.button("<- Stalwart Defender", this.dialog).waitFor();
        await this.button("-> Stalwart Defender", this.dialog).click();
        await this.button("OK", this.dialog).click();
      }
      const colonies = nearest(
        this.mine.filter((p) => p !== this.home),
        this.home,
      ).slice(0, 2);
      if (colonies.length) await this.go(...colonies, this.home);
    });
  }

  async patrol() {
    const fleet = this.idle("Stalwart Defender").find((f) => !this.at(f, this.home));
    if (!fleet || this.turn.year % 5) return;
    await this.try(`patrol with ${fleet.name}`, async () => {
      await this.command("Fleets", fleet.name);
      await this.go(this.home);
      await this.task("Patrol");
    });
  }

  async submit() {
    const { year } = this.turn;
    await this.client.getByRole("button", { name: /^Submit Turn/ }).click();
    await this.button("Submit Turn", this.dialog).click();
    await this.dialog.getByText("Your turn has been submitted.").waitFor({ timeout: 60000 });
    await this.open();
    if (this.turn.year !== year + 1) throw new Error(`the year is ${this.turn.year} after ${year}`);
  }

  async play() {
    const { year } = this.turn;
    const { score, resources, planets } = this.turn.scores.findLast((s) => s.player === this.turn.player) || {};
    console.log(`${year}: ${planets} planets, ${this.fleets.length} fleets, ${resources} resources, score ${score}`);
    if (year % 4 === 0) await this.try("research", () => this.research());
    if (year === 2400) await this.try("template", () => this.template());
    await this.try("designs", () => this.design());
    await this.strategy();
    if (this.home) await this.try("production", () => this.production());
    if (this.home) await this.retire();
    await this.explore();
    if (this.home) {
      await this.colonies();
      await this.settle();
      await this.supply();
      await this.mineAway();
      await this.guard();
      await this.patrol();
    }
    await this.submit();
  }
}

await create();
const server = spawn(join(root, "build/game"), ["serve", folder, String(port)], { cwd: root, stdio: ["ignore", "pipe", "inherit"] });
server.stdout.pipe(process.stdout);
await new Promise((ready) => server.stdout.once("data", ready));
const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
  page.setDefaultTimeout(8000);
  page.on("pageerror", (error) => problems.push(`error of the page: ${error.message}`));
  const player = new Player(page);
  await player.open();
  for (let i = 0; i < Number(years); i++) await player.play();
} finally {
  await browser.close();
  server.kill();
}
console.log(`${problems.length} problems with the interface`);
process.exitCode = problems.length ? 1 : 0;
