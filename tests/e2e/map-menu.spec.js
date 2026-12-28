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
});
