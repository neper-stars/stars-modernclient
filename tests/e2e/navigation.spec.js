import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

test("finds a planet or a fleet, and says when there is none", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  const dialog = page.getByRole("dialog", { name: "Find Planet or Fleet" });
  const summary = page.getByRole("complementary").getByRole("heading", { level: 2 });
  await page.keyboard.press("Control+f");
  const field = dialog.getByRole("textbox", { name: "Find:" });
  await expect(field).toBeFocused();
  await field.fill("nowhere at all");
  await page.keyboard.press("Enter");
  await expect(dialog.getByRole("alert")).toHaveText("Sorry, can't find a planet or fleet by that name.");
  await field.fill("#2");
  await expect(dialog.getByRole("alert")).toHaveCount(0);
  await page.keyboard.press("Enter");
  await expect(dialog).toHaveCount(0);
  await expect(summary).toHaveText("Medium Freighter #2");

  // From the toolbar
  await page.getByRole("toolbar").getByRole("button", { name: "Find Planet or Fleet" }).click();
  await field.fill("sparta");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(summary).toHaveText("Sparta");

  // While something else covers the map
  await page.getByRole("button", { name: "Planets", exact: true }).click();
  await page.keyboard.press("Control+f");
  await field.fill("little hen #3");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(summary).toHaveText("Little Hen #3");
  await expect(page.getByRole("table")).toHaveCount(0);
});

test("the status bar tells what is selected, where, and how far", async ({ page }) => {
  const { command, click, tile } = await openTurn(page, "map/game.xy", "map/game.m1");
  const bar = page.getByRole("status");
  await command("Fleets", "Medium Freighter #2");
  await expect(bar).toHaveText("X: 1051Y: 1323Medium Freighter #2");
  await click(1260, 1255);
  await expect(bar).toContainText("Little Hen #3");
  await command("Fleets", "Medium Freighter #2");
  await tile("Fleet Waypoints").getByRole("listitem").nth(1).getByRole("button").click();
  await expect(bar).toContainText("WP #1");
  await expect(bar).toContainText(/\d+\.\d\d light years from Medium Freighter #2/);
});

test("the function keys of the original", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  const isOpen = (name) => expect(page.getByRole("button", { name, exact: true })).toHaveAttribute("aria-current", "page");
  // The page would open again with F5
  await page.evaluate(() => { window.isTheSame = true; });
  for (const [key, name] of [["F2", "Technology Browser"], ["F3", "Planets"], ["F3", "Fleets"], ["F3", "Others' Fleets"], ["F3", "Battles"], ["F3", "Battles"], ["F5", "Research"], ["F8", "Race"], ["F10", "Score"], ["F4", "Ship Design"]]) {
    await page.keyboard.press(key);
    await isOpen(name);
  }
  expect(await page.evaluate(() => window.isTheSame)).toBe(true);
});

test("the keys of the command pane", async ({ page }) => {
  const { command, orders, pane, tile } = await openTurn(page, "map/game.xy", "map/game.m1");
  const dialog = page.getByRole("dialog");
  const title = pane.getByRole("heading", { level: 2 });
  await command("Fleets", "Medium Freighter #2");
  await page.getByRole("button", { name: "Scanner", exact: true }).focus();
  await page.keyboard.press("n");
  await expect(title).not.toHaveText("Medium Freighter #2");
  await page.keyboard.press("p");
  await expect(title).toHaveText("Medium Freighter #2");

  const warp = tile("Fleet Waypoints").locator("dt", { hasText: "Warp Factor" }).locator("xpath=following-sibling::dd[1]");
  const before = Number((await warp.textContent()).replace("Warp ", ""));
  await page.keyboard.press(",");
  await expect(warp).toHaveText(`Warp ${before - 1}`);
  await page.keyboard.press(".");
  await expect(warp).toHaveText(`Warp ${before}`);
  await orders(1);

  await page.keyboard.press("r");
  await expect(dialog).toHaveAttribute("aria-label", "Rename Fleet");
  await page.keyboard.press("Escape");

  await command("Planets", "Gates");
  await page.keyboard.press("q");
  await expect(dialog).toHaveAttribute("aria-label", /Production/);
});
