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
  await page.getByRole("radio", { name: layout, exact: true }).click();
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
  await drag("Border of the left panel", -100, 0);
  await drag("Border of the messages", 0, -40);
  await drag("Border of the bottom panel", 0, 50);
  // The last move is only seen in the next frame
  await expect.poll(async () => (await panes(page)).summary.top).toBeCloseTo(before.summary.top + 50, 0);
  const after = await panes(page);
  expect(after.command.right).toBeCloseTo(before.command.right - 100, 0);
  expect(after.messages.top).toBeCloseTo(before.messages.top - 40, 0);
  await isMeasured(page);

  // The arrows alone are for the messages, but not here
  await page.getByRole("separator", { name: "Border of the left panel" }).focus();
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

test.describe("the panels", () => {
  test.use({ viewport: { width: 1920, height: 1080 } });
  const box = (locator) => locator.evaluate((node) => (({ left, right, top, bottom }) => ({ left, right, top, bottom }))(node.getBoundingClientRect()));
  const item = (page, panel) => page.getByRole("menuitemradio", { name: `Send to ${panel} Panel` });
  const send = async (page, title, panel) => {
    await title.click({ button: "right", position: { x: 40, y: 8 } });
    await item(page, panel).click();
    await expect(page.getByRole("menu")).toHaveCount(0);
  };

  test("the messages are at the right in Large Screen 2", async ({ page }) => {
    await openTurn(page, "map/game.xy", "map/game.m1");
    await choose(page, "Large Screen 2");
    await expect.poll(async () => (await panes(page)).messages.right).toBe(1920);
    const { map, messages, summary, command, toolbar } = await panes(page);
    expect(map.right).toBe(messages.left - 6);
    expect(toolbar.right).toBe(map.right);
    expect([messages.top, messages.bottom, summary.left, summary.bottom, map.bottom]).toEqual([command.top, 1080, 0, 1080, 1080]);
    await isMeasured(page);
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/large2.png` });

    await page.getByRole("separator", { name: "Border of the right panel" }).focus();
    await page.keyboard.press("ArrowLeft");
    await expect.poll(async () => (await panes(page)).messages.left).toBe(messages.left - 20);
  });

  test("tiles, messages and summary go to a panel, and the layout is saved", async ({ page }) => {
    const { command } = await openTurn(page, "map/game.xy", "map/game.m1");
    await command("Planets", "Gates");
    const tile = (name) => page.getByRole("group", { name, exact: true });
    const title = (name) => tile(name).getByRole("heading", { name, exact: true }).locator("..");
    await choose(page, "Large Screen");
    await expect(page.getByRole("separator", { name: "Border of the right panel" })).toHaveCount(0);

    await send(page, title("Production"), "Right");
    const right = page.getByRole("region", { name: "Right panel" });
    await expect(right.getByRole("group", { name: "Production", exact: true })).toBeVisible();
    await send(page, title("Status"), "Bottom");
    await expect(page.getByRole("region", { name: "Bottom panel" }).getByRole("group", { name: "Status", exact: true })).toBeVisible();
    await page.getByRole("button", { name: "Move Messages" }).click({ button: "right" });
    await expect(item(page, "Left")).toHaveAttribute("aria-checked", "true");
    await item(page, "Right").click();
    await page.getByRole("button", { name: "Move Summary" }).click();
    await item(page, "Bottom").click();
    await expect.poll(async () => (await panes(page)).messages.right).toBe(1920);
    await isMeasured(page);
    await expect.poll(async () => (await panes(page)).summary.top).toBeGreaterThan((await panes(page)).map.bottom);
    const { messages, summary } = await panes(page);
    expect((await box(tile("Production"))).bottom).toBeLessThanOrEqual(messages.top);
    expect((await box(tile("Status"))).right).toBeLessThanOrEqual(summary.left);
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/panels.png` });

    // Dragged to a panel that is there
    const [from, to] = [await box(title("Minerals On Hand")), await box(right)];
    await page.mouse.move(from.left + 40, from.top + 8);
    await page.mouse.down();
    await expect(tile("Minerals On Hand")).toHaveClass(/opacity-50/);
    await page.mouse.move(to.left + 60, to.top + 3, { steps: 5 });
    await page.mouse.up();
    await expect(right.getByRole("group").first()).toHaveAccessibleName("Minerals On Hand");

    await page.getByRole("button", { name: "View ▾" }).click();
    await page.getByRole("button", { name: "Save...", exact: true }).click();
    const dialog = page.getByRole("dialog", { name: "Save Window Layout" });
    await dialog.getByRole("textbox").fill("Mine");
    await dialog.getByRole("button", { name: "OK" }).click();
    await expect(dialog).toHaveCount(0);

    await choose(page, "Medium Screen");
    await expect(right).toBeHidden();
    await expect(page.getByRole("region", { name: "Command pane" }).getByRole("group", { name: "Production", exact: true })).toBeVisible();
    await page.reload();
    await (await openTurn(page, "map/game.xy", "map/game.m1")).command("Planets", "Gates");
    await choose(page, "Mine");
    await expect(right.getByRole("group").first()).toHaveAccessibleName("Minerals On Hand");
    await expect.poll(async () => (await panes(page)).messages.right).toBe(1920);

    await page.getByRole("button", { name: "View ▾" }).click();
    await expect(page.getByRole("radio", { name: "Mine" })).toBeChecked();
    await page.getByRole("button", { name: "Delete Mine" }).hover();
    if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/saved.png`, clip: { x: 1000, y: 0, width: 700, height: 640 } });
    await page.getByRole("button", { name: "Delete Mine" }).click();
    await expect(page.getByRole("radio", { name: "Mine" })).toHaveCount(0);
  });

  test("the menu of a tile: right button held, then released, and the keyboard", async ({ page }) => {
    await openTurn(page, "map/game.xy", "map/game.m1");
    const title = page.getByRole("heading", { name: "Production", exact: true });
    await title.hover();
    await page.mouse.down({ button: "right" });
    await item(page, "Right").hover();
    await page.mouse.up({ button: "right" });
    await expect(page.getByRole("region", { name: "Right panel" }).getByRole("group", { name: "Production", exact: true })).toBeVisible();

    await page.getByRole("button", { name: "Move Production" }).dispatchEvent("contextmenu", { button: 0 });
    await expect(page.getByRole("menu", { name: "Panel" })).toBeFocused();
    await page.keyboard.press("ArrowDown");
    await expect(item(page, "Left")).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(page.getByRole("region", { name: "Command pane" }).getByRole("group", { name: "Production", exact: true })).toBeVisible();
    await title.click({ button: "right" });
    await expect(page.getByRole("menu", { name: "Panel" })).toBeFocused();
    await page.keyboard.press("Escape");
    await expect(page.getByRole("menu")).toHaveCount(0);
  });
});
