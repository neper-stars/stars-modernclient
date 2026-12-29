import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page) {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
  const map = page.locator("#map[data-scale]");
  await map.waitFor();
  const place = async (x, y) => {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    return { x: left + x * scale, y: top - y * scale };
  };
  return {
    map,
    place,
    click: async (x, y, button) => map.click({ position: await place(x, y), button }),
    menu: page.getByRole("menu"),
    pane: page.getByRole("region", { name: "Command pane" }).getByRole("heading", { level: 2 }),
    summary: page.getByRole("complementary").getByRole("heading", { level: 2 }),
  };
}

test("a right click lists what is there", async ({ page }) => {
  await page.addInitScript(() => {
    window.addEventListener("contextmenu", (event) => (window.browserMenu = !event.defaultPrevented));
  });
  const { click, menu, pane, summary } = await open(page);
  await click(1289, 1239, "right");
  await expect(menu).toBeVisible();
  expect(await page.evaluate(() => window.browserMenu)).toBe(false);
  const items = menu.getByRole("menuitemradio");
  await expect(items.first()).toHaveText("Gates");
  // Nothing is selected before the choice
  await expect(pane).toHaveText("Status");
  await expect(menu.getByRole("menuitemradio", { checked: true })).toHaveCount(0);
  await items.filter({ hasText: "Santa Maria #12" }).click();
  await expect(menu).toBeHidden();
  await expect(pane).toHaveText("Santa Maria #12");
  await expect(summary).toHaveText(/Santa Maria #12/);

  // A mark on what receives the orders, and the keys
  await click(1289, 1239, "right");
  await expect(menu.getByRole("menuitemradio", { checked: true })).toHaveText(/Santa Maria #12/);
  await page.keyboard.press("ArrowDown");
  await expect(items.first()).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(pane).toHaveText("Gates");
  await click(1289, 1239, "right");
  await expect(menu).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(menu).toBeHidden();
});

test("the right button held chooses when it is released", async ({ page }) => {
  const { map, place, menu, pane } = await open(page);
  const [box, gates] = [await map.boundingBox(), await place(1289, 1239)];
  const press = async () => {
    await page.mouse.move(box.x + gates.x, box.y + gates.y);
    await page.mouse.down({ button: "right" });
    await expect(menu).toBeVisible();
  };
  const fleet = menu.getByRole("menuitemradio", { name: "Santa Maria #12" });
  await press();
  const item = await fleet.boundingBox();
  await page.mouse.move(item.x + item.width / 2, item.y + item.height / 2, { steps: 3 });
  await expect(fleet).toBeFocused();
  await page.mouse.up({ button: "right" });
  await expect(menu).toBeHidden();
  await expect(pane).toHaveText("Santa Maria #12");

  // Released elsewhere: nothing is chosen
  await press();
  await page.mouse.move(box.x + gates.x + 60, box.y + gates.y + (item.y > box.y + gates.y ? -60 : 60), { steps: 3 });
  await page.mouse.up({ button: "right" });
  await expect(menu).toBeHidden();
  await expect(pane).toHaveText("Santa Maria #12");
});

test("a click elsewhere only closes the menu", async ({ page }) => {
  const { click, menu, summary } = await open(page);
  await click(1289, 1239);
  await click(1289, 1239, "right");
  await expect(menu).toBeVisible();
  await click(1201, 1307);
  await expect(menu).toBeHidden();
  await expect(summary).toHaveText(/Gates/);
  await click(1201, 1307);
  await expect(summary).toHaveText(/Sparta/);
});

for (const [name, button, key] of [
  ["the middle button", "middle"],
  ["Shift and the right button", "right", "Shift"],
])
  test(`${name} measures a distance`, async ({ page, browserName }) => {
    test.skip(key && browserName === "firefox", "Firefox always opens its own menu");
    const { map, place, menu, summary } = await open(page);
    const box = await map.boundingBox();
    const [gates, sparta] = [await place(1289, 1239), await place(1201, 1307)];
    const status = page.getByRole("status");
    const before = await map.getAttribute("data-x");
    await page.mouse.move(box.x + gates.x, box.y + gates.y);
    if (key) await page.keyboard.down(key);
    await page.mouse.down({ button });
    if (key) await page.keyboard.up(key);
    await expect(status).toHaveText("");
    // It goes to the planet that is near
    await page.mouse.move(box.x + sparta.x + 5, box.y + sparta.y - 5, { steps: 3 });
    await expect(status).toHaveText("X: 1201Y: 1307Sparta111.21 light years");
    await page.mouse.up({ button });
    await expect(status).toHaveText("");
    // Nothing else happened
    await expect(menu).toBeHidden();
    await expect(summary).toBeHidden();
    expect(await map.getAttribute("data-x")).toBe(before);
  });

test("the compass draws a circle, with its radius", async ({ page }) => {
  const { map, place, click, summary } = await open(page);
  const tool = page.getByRole("button", { name: "Measure Distance" });
  const compass = page.getByTestId("compass");
  const status = page.getByRole("status");
  const hover = async (x, y) => map.hover({ position: await place(x, y) });
  await tool.click();
  await expect(tool).toHaveAttribute("aria-pressed", "true");
  await expect.poll(() => map.evaluate((node) => getComputedStyle(node).cursor)).toMatch(/^url\(.*svg.*\) 7 24, crosshair$/);
  await expect(compass).toHaveCount(0);
  if (process.env.SHOTS) {
    const url = await map.evaluate((node) => getComputedStyle(node).cursor.match(/^url\("(.*)"\)/)[1]);
    const picture = await page.context().newPage();
    await picture.setContent(`<body style="margin: 0; background: #533"><img src="${url}" style="width: 320px; image-rendering: pixelated"><img src="${url}">`);
    await picture.screenshot({ path: `${process.env.SHOTS}/cursor-${test.info().project.name}.png`, clip: { x: 0, y: 0, width: 370, height: 330 } });
    await picture.close();
  }

  // From Gates, the circle goes to the pointer, and to the planet that is near
  await click(1289, 1239);
  await expect(compass.locator("circle")).toHaveCount(1);
  await hover(1201, 1300);
  await expect(compass).toHaveText("111.21 l.y.");
  await expect(status).toHaveText("X: 1201Y: 1307Sparta111.21 light years");
  const scale = Number(await map.getAttribute("data-scale"));
  expect(Number(await compass.locator("circle").last().getAttribute("r"))).toBeCloseTo(111.21 * scale, 0);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/compass-${test.info().project.name}.png` });

  // The second click fixes it: it stays when the pointer and the map move
  await click(1201, 1307);
  await hover(1260, 1255);
  await expect(compass).toHaveText("111.21 l.y.");
  await page.getByRole("button", { name: "Zoom in" }).click();
  await expect.poll(async () => Number(await compass.locator("circle").last().getAttribute("r"))).toBeCloseTo(111.21 * scale * 1.5, 0);

  // Escape puts the compass away, but not the circle, and the map is as before
  await expect(summary).toBeHidden();
  await click(1289, 1239);
  await expect(compass.locator("circle")).toHaveCount(3);
  await page.keyboard.press("Escape");
  await expect(compass.locator("circle")).toHaveCount(2);
  await expect(tool).toHaveAttribute("aria-pressed", "false");
  await click(1289, 1239);
  await expect(summary).toHaveText(/Gates/);
});

test("circles have a name and a color, stay for the next time, and can be deleted", async ({ page }) => {
  let { map, place, click } = await open(page);
  const tool = page.getByRole("button", { name: "Measure Distance" });
  const circles = page.getByTestId("compass").locator("g");
  const panel = page.getByRole("form", { name: "Circle" });
  await tool.click();
  await click(1289, 1239);
  await expect(panel).toHaveCount(0);
  await click(1201, 1307);
  await panel.getByLabel("Name").fill("Scanner of Gates");
  await panel.getByRole("radio", { name: "Blue" }).check();
  await expect(circles.first()).toHaveText("111.21 l.y.Scanner of Gates");
  await expect(circles.first().locator("line")).toHaveAttribute("stroke", "#55b4ff");

  // Another one
  await click(1201, 1307);
  await expect(panel).toHaveCount(0);
  await click(1260, 1307);
  await expect(circles).toHaveCount(2);
  await panel.getByLabel("Name").fill("Second");
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/circles-${test.info().project.name}.png` });
  await panel.getByLabel("Name").press("Enter");
  await expect(panel).toHaveCount(0);

  // Without the tool there is nothing to change. After opening the game again, they are there
  await tool.click();
  await expect(circles).toHaveCount(2);
  ({ map, place, click } = await open(page));
  await expect(circles).toHaveText(["111.21 l.y.Scanner of Gates", "59.00 l.y.Second"]);

  // A click on the line chooses the circle: under Gates, where nothing else is
  await tool.click();
  const under = { x: 1289, y: Math.round(1239 - 111.21) };
  await map.hover({ position: await place(under.x, under.y) });
  await expect.poll(() => map.evaluate((node) => getComputedStyle(node).cursor)).toBe("pointer");
  await click(under.x, under.y);
  await expect(panel.getByLabel("Name")).toHaveValue("Scanner of Gates");
  await expect(panel.getByRole("radio", { name: "Blue" })).toBeChecked();
  await panel.getByRole("button", { name: "Delete" }).click();
  await expect(panel).toHaveCount(0);
  await expect(circles).toHaveText(["59.00 l.y.Second"]);

  // The key too
  await click(1201 - 59, 1307);
  await expect(panel.getByLabel("Name")).toHaveValue("Second");
  await page.keyboard.press("Delete");
  await expect(circles).toHaveCount(0);
  await open(page);
  await expect(circles).toHaveCount(0);
});

test.describe("on a phone", () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true });

  test("a finger that stays opens the menu", async ({ page, browserName }) => {
    test.skip(browserName !== "chromium", "only Chromium makes real touches");
    const { map, place, menu, pane } = await open(page);
    const [box, gates] = [await map.boundingBox(), await place(1289, 1239)];
    const client = await page.context().newCDPSession(page);
    const touch = (type, points) => client.send("Input.dispatchTouchEvent", { type, touchPoints: points });
    await touch("touchStart", [{ x: box.x + gates.x, y: box.y + gates.y }]);
    await expect(menu).toBeVisible();
    // After the right click that the browser makes of it
    await page.waitForTimeout(500);
    await touch("touchEnd", []);
    await page.waitForTimeout(500);
    await expect(menu).toBeVisible();
    await menu.getByRole("menuitemradio", { name: "Santa Maria #12" }).tap();
    await expect(pane).toHaveText("Santa Maria #12");
  });

  test("two taps draw a circle", async ({ page }) => {
    const { map, place } = await open(page);
    await page.getByRole("button", { name: "Measure Distance" }).tap();
    const compass = page.getByTestId("compass");
    await map.tap({ position: await place(1289, 1239) });
    await expect(compass.locator("circle")).toHaveCount(1);
    await map.tap({ position: await place(1201, 1307) });
    await expect(compass).toHaveText("111.21 l.y.");
  });
});
