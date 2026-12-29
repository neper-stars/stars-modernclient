import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function openMap(page) {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
  const map = page.locator("#map[data-scale]");
  await map.waitFor();
  const number = async (name) => Number(await map.getAttribute(`data-${name}`));
  return {
    map,
    scale: () => number("scale"),
    // Where a point of the map is, from the corner of the map
    place: async (x, y) => {
      const [scale, left, top] = await Promise.all([number("scale"), number("x"), number("y")]);
      return { x: left + x * scale, y: top - y * scale };
    },
  };
}

test("the keys of the original", async ({ page }) => {
  const { map, scale, place } = await openMap(page);
  const pressed = (name) => expect(page.getByRole("button", { name, exact: true }));
  await page.keyboard.press("Digit4");
  await pressed("Planet Value View").toHaveAttribute("aria-pressed", "true");
  await page.keyboard.press("Digit0");
  await pressed("Planet Names Overlay").toHaveAttribute("aria-pressed", "false");
  await page.keyboard.press("Shift+Digit0");
  await pressed("Ship Counts Overlay").toHaveAttribute("aria-pressed", "true");
  // Not when the player uses a list
  await page.getByLabel("Mineral scale").focus();
  await page.keyboard.press("Digit1");
  await pressed("Planet Value View").toHaveAttribute("aria-pressed", "true");
  await page.getByLabel("Mineral scale").blur();

  const before = await scale();
  await page.keyboard.press("+");
  await expect.poll(scale).toBeCloseTo(before * 1.5, 3);

  await page.keyboard.press("f");
  const title = page.getByRole("complementary").getByRole("heading", { level: 2 });
  await expect(title).toBeVisible();
  const [, x, y] = (await page.getByRole("status").filter({ hasText: "ID #" }).textContent()).match(/X:\s*(\d+)\s*Y:\s*(\d+)/).map(Number);

  // Far away, then back to the selected planet
  for (let i = 0; i < 12; i++) await page.keyboard.press("Shift+ArrowRight");
  await expect.poll(async () => (await place(x, y)).x).toBeLessThan(0);
  await page.keyboard.press("v");
  const { width, height } = await map.boundingBox();
  await expect.poll(async () => (await place(x, y)).x).toBeCloseTo(width / 2, 0);
  expect((await place(x, y)).y).toBeCloseTo(height / 2, 0);
});

test.describe("on a phone", () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true });

  // Real touches with Chromium. The others have no way to make two: events only.
  async function touches(page, browserName, map) {
    if (browserName === "chromium") {
      const client = await page.context().newCDPSession(page);
      return (type, points) =>
        client.send("Input.dispatchTouchEvent", {
          type: { down: "touchStart", move: "touchMove", up: "touchEnd" }[type],
          touchPoints: type === "up" ? [] : points.map(([x, y], id) => ({ x, y, id })),
        });
    }
    return (type, points) =>
      map.evaluate(
        (node, [name, list]) =>
          list.forEach(([clientX, clientY], pointerId) =>
            node.dispatchEvent(new PointerEvent(name, { clientX, clientY, pointerId: pointerId + 10, pointerType: "touch", button: name === "pointermove" ? -1 : 0, bubbles: true, cancelable: true })),
          ),
        [`pointer${type}`, points],
      );
  }

  test("two fingers zoom, one moves, a tap selects", async ({ page, browserName }) => {
    const { map, scale, place } = await openMap(page);
    const box = await map.boundingBox();
    expect(box.width).toBe(390);
    expect(box.height).toBeGreaterThan(300);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);

    const touch = await touches(page, browserName, map);
    const [x, y] = [box.x + 195, box.y + 200];
    const before = await scale();
    await touch("down", [[x - 40, y], [x + 40, y]]);
    for (const d of [60, 80, 100, 120]) await touch("move", [[x - d, y], [x + d, y]]);
    await touch("up", [[x - 120, y], [x + 120, y]]);
    await expect.poll(scale).toBeCloseTo(before * 3, 2);
    // Zooming is not a tap
    await expect(page.getByRole("complementary").getByText("MineMongers", { exact: true })).toBeVisible();

    const start = await place(1201, 1307);
    await touch("down", [[x, y]]);
    for (const d of [30, 60]) await touch("move", [[x + d, y + d]]);
    await touch("up", [[x + 60, y + 60]]);
    await expect.poll(async () => (await place(1201, 1307)).x).toBeCloseTo(start.x + 60, 1);

    // Chromium makes no click from a tap that stops a swipe, some milliseconds after it
    await page.waitForTimeout(700);
    await page.getByRole("button", { name: "Show the whole map" }).tap();
    const sparta = await expect.poll(scale).toBeCloseTo(before, 3).then(() => place(1201, 1307));
    await page.touchscreen.tap(box.x + sparta.x + 5, box.y + sparta.y - 5);
    await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
  });
});
