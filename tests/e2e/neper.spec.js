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
      await expect(client.getByRole("dialog")).toContainText("Orders cannot be changed after the turn is submitted.");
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

test("a wormhole is a whirl, with a line to its other end, and a trader is an arrow", async ({ page, baseURL }) => {
  const with_ = (changes) => JSON.stringify({ ...JSON.parse(turn), planets: [], fleets: [], minefields: [], packets: [], salvages: [], scanners: [], ...changes });
  const wormhole = (x, y, number, destination) => ({ x, y, owner: 0, number, destination });
  const trader = (x, y, number, course) => ({ x, y, owner: 0, number, warp: 7, course });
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
});
