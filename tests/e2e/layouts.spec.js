import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const panes = (page) =>
  page.evaluate(() =>
    Object.fromEntries(
      ["toolbar", "map", "command", "messages", "summary"].map((name) => {
        const { left, right, top, bottom } = document.querySelector(`.layout-${name}`).getBoundingClientRect();
        return [name, { left, right, top, bottom }];
      }),
    ),
  );

const choose = async (page, layout) => {
  await page.getByRole("button", { name: "View ▾" }).click();
  await page.getByRole("radio", { name: layout }).check();
  await page.keyboard.press("Escape");
};

// The map measures itself again: a click finds what is under it
const isMeasured = async (page) => {
  const { map } = await panes(page);
  await expect.poll(() => page.locator("#map canvas").evaluate((canvas) => canvas.clientWidth)).toBe(Math.round(map.right - map.left) + 600);
};

test.describe("on a wide window", () => {
  test.use({ viewport: { width: 1920, height: 1080 } });

  test("three panes at the left, and the map at full height", async ({ page }) => {
    const { command, pane } = await openTurn(page, "map/game.xy", "map/game.m1");
    const { map, messages, summary, toolbar, ...rest } = await panes(page);
    expect([rest.command.left, messages.left, summary.left]).toEqual([0, 0, 0]);
    expect(rest.command.bottom).toBeLessThan(messages.top);
    expect(messages.bottom).toBeLessThan(summary.top);
    expect([summary.bottom, map.bottom, map.right]).toEqual([1080, 1080, 1920]);
    expect(toolbar.left).toBe(map.left);
    await isMeasured(page);
    // Without scrolling
    for (const [report, name] of [["Planets", "Gates"], ["Fleets", "Medium Freighter #2"]]) {
      await command(report, name);
      expect(await pane.evaluate((node) => node.scrollHeight - node.parentElement.clientHeight)).toBeLessThanOrEqual(0);
    }
  });
});

test("the summary under the map, and the layout stays", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  const { map, summary, toolbar, command, messages } = await panes(page);
  expect([toolbar.left, command.left, messages.left]).toEqual([0, 0, 0]);
  expect(map.bottom).toBeLessThan(summary.top);
  expect(summary.left).toBe(map.left);
  expect([summary.bottom, messages.bottom]).toEqual([720, 720]);
  await isMeasured(page);

  await choose(page, "Large Screen");
  await expect.poll(async () => (await panes(page)).map.bottom).toBe(720);
  await isMeasured(page);
  await page.getByRole("button", { name: "View ▾" }).click();
  await page.getByRole("checkbox", { name: "Toolbar", exact: true }).uncheck();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("toolbar")).toHaveCount(0);
  await page.reload();
  await openTurn(page, "map/game.xy", "map/game.m1");
  expect((await panes(page)).map.bottom).toBe(720);
  await expect(page.getByRole("toolbar")).toHaveCount(0);
});

test("borders are moved, and stay there", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  const before = await panes(page);
  const drag = async (name, dx, dy) => {
    const border = page.getByRole("separator", { name });
    const box = await border.boundingBox();
    const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.locator(".fixed.cursor-col-resize, .fixed.cursor-row-resize").waitFor();
    await page.mouse.move(x, y);
    await page.mouse.move(x + dx, y + dy, { steps: 4 });
    await page.mouse.up();
  };
  await drag("Border of the command pane", -100, 0);
  await drag("Border of the messages", 0, -40);
  await drag("Border of the summary", 0, 50);
  // The last move is only seen in the next frame
  await expect.poll(async () => (await panes(page)).summary.top).toBeCloseTo(before.summary.top + 50, 0);
  const after = await panes(page);
  expect(after.command.right).toBeCloseTo(before.command.right - 100, 0);
  expect(after.messages.top).toBeCloseTo(before.messages.top - 40, 0);
  await isMeasured(page);

  // The arrows alone are for the messages, but not here
  await page.getByRole("separator", { name: "Border of the command pane" }).focus();
  await page.keyboard.press("ArrowRight");
  await expect.poll(async () => (await panes(page)).command.right).toBeCloseTo(before.command.right - 80, 0);
  await isMeasured(page);
  await page.reload();
  await openTurn(page, "map/game.xy", "map/game.m1");
  expect((await panes(page)).summary.top).toBeCloseTo(before.summary.top + 50, 0);
  expect((await panes(page)).command.right).toBeCloseTo(before.command.right - 80, 0);
});

test("the map follows the window", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  await page.setViewportSize({ width: 1700, height: 1000 });
  await expect.poll(async () => (await panes(page)).map.bottom).toBe(1000);
  await isMeasured(page);
  await page.setViewportSize({ width: 390, height: 844 });
  await expect.poll(async () => (await panes(page)).map.left).toBe(0);
  await isMeasured(page);
  await expect(page.getByRole("separator")).toHaveCount(0);
});
