import { readFile } from "node:fs/promises";
import { createServer } from "node:http";

import { expect, test } from "@playwright/test";

import { colorsOf } from "./image.js";

const answer = "**/api/v1/sessions/my%20game/turn/latest/state";
const example = await readFile(new URL("../../web/tests/Example.elm", import.meta.url), "utf8");
const turn = example.slice(example.indexOf('"""') + 3, example.lastIndexOf('"""')).trim().replaceAll("\\\\", "\\");

// Astrum: another origin, with the page of neper in a frame. A real server, because Chromium does not
// let a page made by page.route show one of this computer.
let outer;
let body = "";
test.beforeAll(async () => {
  outer = createServer((request, response) => response.writeHead(200, { "Content-Type": "text/html" }).end(body));
  await new Promise((resolve) => outer.listen(0, "127.0.0.1", resolve));
});
test.afterAll(() => outer.close());

async function astrum(page, baseURL, reply, parameters = "") {
  body = `<iframe src="${baseURL}/play.html?session=my%20game${parameters}" style="width: 1200px; height: 650px"></iframe>
    <script>
      let asked = 0;
      addEventListener("message", ({ source, origin, data }) => {
        if (data.type !== "stars-modernclient:token" || origin !== "${baseURL}") return;
        asked += 1;
        source.postMessage({ ...data, id: data.id + 1, token: "answer to another question" }, origin);
        source.postMessage({ ...data, ...(${reply})(asked) }, origin);
      });
    </script>`;
  await page.goto(`http://127.0.0.1:${outer.address().port}/`);
  return page.frameLocator("iframe");
}

test("opens the latest turn of the session, with a token of astrum", async ({ page, baseURL }) => {
  const tokens = [];
  await page.route(answer, (route) => {
    tokens.push(route.request().headers().authorization);
    return route.fulfill({ contentType: "application/json", body: turn });
  });
  const client = await astrum(page, baseURL, `() => ({ token: "short" })`);
  await expect(client.locator("#map[data-scale]")).toBeVisible();
  await expect(client.getByText(`Year: ${JSON.parse(turn).year}`)).toBeVisible();
  await expect(client.getByRole("button", { name: "Open..." })).toHaveCount(0);
  expect(tokens).toEqual(["Bearer short"]);
});

test("explains a problem of the server, and asks another token to try again", async ({ page, baseURL }) => {
  await page.route(answer, (route) =>
    route.request().headers().authorization === "Bearer token2"
      ? route.fulfill({ contentType: "application/json", body: turn })
      : route.fulfill({ status: 404, contentType: "application/json", body: `{"code": 404, "message": "turn not found"}` }),
  );
  const client = await astrum(page, baseURL, `(asked) => ({ token: "token" + asked })`);
  await expect(client.getByRole("alert")).toContainText("turn not found");
  await client.getByRole("button", { name: "Retry" }).click();
  await expect(client.locator("#map[data-scale]")).toBeVisible();
  await expect(client.getByRole("alert")).toHaveCount(0);
});

test("tells that astrum is not connected", async ({ page, baseURL }) => {
  const client = await astrum(page, baseURL, `() => ({ error: "not connected to server" })`);
  await expect(client.getByRole("alert")).toContainText("not connected to server");
});

test("needs astrum", async ({ page }) => {
  await page.goto("/play.html?session=my%20game");
  await expect(page.getByRole("alert")).toContainText("Astrum");
});

test("sends the orders once, after a problem of the server", async ({ page, baseURL }) => {
  const year = JSON.parse(turn).year;
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: turn }));
  const sent = [];
  await page.route(`**/api/v1/sessions/my%20game/turn/${year}/orders`, (route) => {
    sent.push(route.request().postDataJSON());
    expect(route.request().method()).toBe("PUT");
    expect(route.request().headers().authorization).toBe("Bearer short");
    return sent.length === 1
      ? route.fulfill({ status: 412, contentType: "application/json", body: `{"code": 412, "message": "the session is archived"}` })
      : route.fulfill({ status: 200 });
  });
  const client = await astrum(page, baseURL, `() => ({ token: "short" })`);
  const button = (name) => client.getByRole("button", { name, exact: true });
  await button("Research").click();
  await client.getByRole("radio", { name: "Biotechnology" }).check();
  await expect(client.getByText(/^Biotechnology, Tech Level/)).toBeVisible(); // the preview of the engine
  await button("Submit Turn (1)").click();
  const dialog = client.getByRole("dialog");
  await dialog.getByRole("button", { name: "Submit Turn" }).click();
  await expect(dialog.getByRole("alert")).toContainText("the session is archived");
  await dialog.getByRole("button", { name: "Submit Turn" }).click();
  await expect(dialog).toContainText("Your turn has been submitted.");
  await expect(dialog.getByRole("button", { name: "Submit Turn" })).toHaveCount(0);
  await dialog.getByRole("button", { name: "Done" }).click();
  await expect(button("Turn Submitted")).toBeVisible();
  await expect(client.getByRole("radio", { name: "Weapons" })).toBeDisabled();

  const { percent, next } = JSON.parse(turn).research;
  const wanted = { schema: JSON.parse(turn).schema, orders: [{ research: { percent, current: "biotechnology", next } }] };
  expect(sent).toEqual([wanted, wanted]);

  // Still known after the page is opened again
  const again = await astrum(page, baseURL, `() => ({ token: "short" })`);
  await expect(again.getByRole("button", { name: "Turn Submitted" })).toBeVisible();
});

test("submitted orders are changed, and replace the first ones", async ({ page, baseURL }) => {
  const year = JSON.parse(turn).year;
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: turn }));
  const sent = [];
  await page.route(`**/api/v1/sessions/my%20game/turn/${year}/orders*`, (route) => {
    const replaces = new URL(route.request().url()).searchParams.get("replace") === "true";
    sent.push([replaces, route.request().postDataJSON().orders.length]);
    // As if another device had already submitted orders
    return replaces
      ? route.fulfill({ status: 200 })
      : route.fulfill({ status: 409, contentType: "application/json", body: `{"code": 409, "message": "you already submitted your orders for this turn"}` });
  });
  const client = await astrum(page, baseURL, `() => ({ token: "short" })`);
  const button = (name) => client.getByRole("button", { name, exact: true });
  const dialog = client.getByRole("dialog");
  await button("Submit Turn").click();
  await dialog.getByRole("button", { name: "Submit Turn" }).click();
  await expect(dialog.getByRole("alert")).toContainText("you already submitted your orders for this turn");
  await expect(dialog).toContainText("These orders will replace those that you already submitted.");
  await dialog.getByRole("button", { name: "Submit Turn" }).click();
  await expect(dialog).toContainText("Your turn has been submitted.");

  // It can still be changed, also after the page is opened again
  const again = await astrum(page, baseURL, `() => ({ token: "short" })`);
  await again.getByRole("button", { name: "Turn Submitted" }).click();
  await again.getByRole("dialog").getByRole("button", { name: "Change Orders" }).click();
  await again.getByRole("dialog").getByRole("button", { name: "Done" }).click();
  await again.getByRole("button", { name: "Research", exact: true }).click();
  await again.getByRole("radio", { name: "Biotechnology" }).check();
  await expect(again.getByText(/^Biotechnology, Tech Level/)).toBeVisible();
  await again.getByRole("button", { name: "Submit Turn (1)" }).click();
  await expect(again.getByRole("dialog")).toContainText("These orders will replace those that you already submitted.");
  await again.getByRole("dialog").getByRole("button", { name: "Submit Turn" }).click();
  await expect(again.getByRole("dialog")).toContainText("Your turn has been submitted.");
  expect(sent).toEqual([[false, 0], [true, 0], [true, 1]]);
});

for (const [server, parameters] of [["neper", ""], ["a player alone", "&generates"]]) {
  test(`F9 generates the next year, only for a player alone: with ${server}`, async ({ page, baseURL }) => {
    const { year } = JSON.parse(turn);
    let now = year;
    await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: JSON.stringify({ ...JSON.parse(turn), year: now }) }));
    await page.route("**/api/v1/sessions/my%20game/turn/*/orders", (route) => {
      expect(route.request().url()).toContain(`/turn/${now}/orders`);
      now += 1;
      return route.fulfill({ status: 200 });
    });
    const client = await astrum(page, baseURL, `() => ({ token: "short" })`, parameters);
    const generate = client.getByRole("button", { name: "Generate" });
    await expect(client.getByText(`Year: ${year}`)).toBeVisible();
    await client.getByRole("button", { name: "Research" }).click();
    await client.getByRole("radio", { name: "Weapons" }).press("F9");
    if (!parameters) {
      await expect(generate).toHaveCount(0);
      await client.getByRole("button", { name: "Submit Turn" }).click();
      await expect(client.getByRole("dialog")).toContainText("Orders can be changed until the turn is generated.");
      expect(now).toBe(year);
      return;
    }
    await expect(client.getByText(`Year: ${year + 1}`)).toBeVisible();
    await generate.click();
    await expect(client.getByText(`Year: ${year + 2}`)).toBeVisible();
    await expect(generate).toBeEnabled();
  });
}

test("each planet and fleet named in a message leads to itself", async ({ page, baseURL }) => {
  const [first] = JSON.parse(turn).messages;
  const message = { ...first, filtered: false, text: "Little Hen #3 has unloaded 11kT of Germanium to Sparta.", goto: { ...first.goto, kind: "fleet", owner: 0, number: 2 } };
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: JSON.stringify({ ...JSON.parse(turn), messages: [message] }) }));
  const client = await astrum(page, baseURL, `() => ({ token: "short" })`);
  const pane = client.getByRole("region", { name: "Messages" });
  await expect(pane.locator("[aria-live]")).toHaveText(message.text);
  for (const name of ["Sparta", "Little Hen #3", "Sparta"]) {
    await pane.getByRole("button", { name, exact: true }).click();
    await expect(client.getByTestId("flash")).toHaveCount(1);
    await expect(client.getByRole("complementary").getByRole("heading", { name })).toBeVisible();
  }
});

test("a minefield is made of dots, that show what is under it", async ({ page, baseURL }) => {
  const game = JSON.parse(turn);
  const other = game.players.map(({ id }) => id).find((id) => id !== game.player);
  const field = (x, y, number, type, changes = {}) => ({ x, y, number, type, owner: game.player, radius: 60, technology: "Mine Dispenser 50", mines: 3600, decay: 10, canDetonate: false, detonating: false, ...changes });
  const minefields = [
    field(1200, 1200, 1, "Standard"),
    field(1260, 1200, 2, "Standard"),
    field(1200, 1260, 3, "Heavy", { technology: "Heavy Dispenser 50" }),
    field(1260, 1260, 4, "Speed Bump", { owner: other }),
    field(1330, 1200, 5, "Standard", { detonating: true }),
  ];
  const scanners = [{ x: 1200, y: 1200, range: 150, penetrating: 75 }];
  const fleets = [{ ...game.fleets.find(({ owner }) => owner === game.player), x: 1260, y: 1200 }];
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: JSON.stringify({ ...game, planets: [], fleets, packets: [], salvages: [], wormholes: [], traders: [], scanners, minefields }) }));
  const client = await astrum(page, baseURL, `() => ({ token: "any" })`);
  const map = client.locator("#map[data-scale]");
  await map.waitFor();
  const ground = client.getByTestId("ground");
  // The two scanners' areas, then the fields
  await expect(ground.locator("circle")).toHaveCount(2 + 5);
  // A mark in the center of each field, but where the fleet is
  await expect(ground.locator("> rect")).toHaveCount(5 - 1);
  // The fields of the same kind and color share a pattern
  await expect(ground.locator("pattern")).toHaveCount(4);
  const fills = () => ground.locator("pattern").evaluateAll((all) => all.map((one) => one.getAttribute("fill")));
  expect(await fills()).toEqual(["#6464ff", "#6464ff", "#ff0000", "#ff00ff"]);

  // The selected one is cyan
  const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/mines-${test.info().project.name}.png` });
  await map.click({ position: { x: left + 1200 * scale, y: top - 1260 * scale } });
  await expect.poll(fills).toContain("#00ffff");
  // With the picture of what lays such mines, that explains itself
  const layer = client.getByRole("button", { name: "Heavy Dispenser 50" });
  await expect(layer.locator("img")).toHaveJSProperty("complete", true);
  expect(await layer.locator("img").evaluate((image) => image.naturalWidth)).toBeGreaterThan(0);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/mines-selected-${test.info().project.name}.png` });
  await layer.click();
  await expect(client.getByRole("dialog", { name: "Heavy Dispenser 50" })).toBeVisible();
});

test("a wormhole is a whirl, with a line to its other end, and a trader is an arrow", async ({ page, baseURL }) => {
  const with_ = (changes) => JSON.stringify({ ...JSON.parse(turn), planets: [], fleets: [], minefields: [], packets: [], salvages: [], scanners: [], ...changes });
  const wormhole = (x, y, number, destination) => ({ x, y, owner: 0, number, destination });
  const trader = (x, y, number, course) => ({ x, y, owner: 0, number, warp: 7, course, met: false });
  let body = "";
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body }));
  const show = async (changes) => {
    body = with_(changes);
    const client = await astrum(page, baseURL, `() => ({ token: "any" })`);
    await client.locator("#map[data-scale]").waitFor();
    const canvas = client.locator("#map canvas");
    return (color) => colorsOf(canvas, color);
  };
  const [pink, violet, cyan] = [[255, 60, 255], [138, 43, 226], [0, 255, 255]];
  // On a screen that may have several dots for each pixel
  const dots = (await page.evaluate(() => devicePixelRatio)) ** 2;
  const ends = [{ x: 1150, y: 1150 }, { x: 1250, y: 1300 }];
  let count = await show({ wormholes: ends.map(({ x, y }, i) => wormhole(x, y, i, null)), traders: [] });
  await expect.poll(() => count(pink)).toBeGreaterThan(0);
  expect(await count(violet)).toBeLessThan(20 * dots);

  const joined = ends.map(({ x, y }, i) => wormhole(x, y, i, ends[1 - i]));
  count = await show({ wormholes: joined, traders: [trader(1300, 1200, 2, { x: 1, y: 0 })] });
  // The line is as many pixels long, or more
  await expect.poll(() => count(violet)).toBeGreaterThan(20 * dots);
  // Less than a square of 8 pixels
  await expect.poll(() => count(cyan)).toBeGreaterThan(8 * dots);
  expect(await count(cyan)).toBeLessThan(60 * dots);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/wormholes-${test.info().project.name}.png` });

  // What it wants, until the player gave it
  for (const met of [false, true]) {
    await show({ wormholes: [], traders: [{ ...trader(1300, 1200, 2, { x: 1, y: 0 }), met }] });
    const map = page.frameLocator("iframe").locator("#map[data-scale]");
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    await map.click({ position: { x: left + 1300 * scale, y: top - 1200 * scale } });
    const pane = page.frameLocator("iframe");
    await expect(pane.getByText("Trader is traveling at Warp 7.")).toBeVisible();
    await expect(pane.getByText("at least 5000kT of minerals")).toHaveCount(met ? 0 : 1);
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/trader-${met}-${test.info().project.name}.png` });
  }
});

test("each object in space has its picture", async ({ page, baseURL }) => {
  const minerals = { ironium: 10, boranium: 20, germanium: 30 };
  const at = (x, number, more) => ({ x, y: 1200, owner: 0, number, ...more });
  const objects = {
    wormholes: [at(1150, 0, { destination: null })],
    traders: [at(1200, 1, { warp: 7, course: { x: 1, y: 0 }, met: false })],
    packets: [{ ...JSON.parse(turn).packets[0], ...at(1250, 2, { warp: 7, destination: 1, minerals, capacity: 100 }) }],
    salvages: [at(1300, 3, { minerals, capacity: 100 })],
  };
  await page.route(answer, (route) => route.fulfill({ contentType: "application/json", body: JSON.stringify({ ...JSON.parse(turn), planets: [], fleets: [], minefields: [], scanners: [], ...objects }) }));
  const client = await astrum(page, baseURL, `() => ({ token: "any" })`);
  const map = client.locator("#map[data-scale]");
  await map.waitFor();
  for (const [x, name] of [[1150, "wormhole"], [1200, "mystery-trader"], [1250, "mineral-packet"], [1300, "salvage"]]) {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (value) => Number(await map.getAttribute(`data-${value}`))));
    await map.click({ position: { x: left + x * scale, y: top - 1200 * scale } });
    const picture = client.locator(`img[src="pictures/objects/${name}.png"]`);
    await expect.poll(() => picture.evaluate((image) => image.naturalWidth)).toBe(256);
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/object-${name}-${test.info().project.name}.png` });
  }
});
