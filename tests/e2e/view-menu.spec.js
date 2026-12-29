import { expect, test } from "@playwright/test";
import { colorsOf } from "./image.js";
import { openTurn } from "./turn.js";

const open = async (page) => {
  const game = await openTurn(page, "map/game.xy", "map/game.m1");
  return { ...game, view: async () => page.getByRole("button", { name: "View ▾" }).click(), map: page.locator("#map canvas") };
};

test("the zooms of the original", async ({ page }) => {
  const { view, map } = await open(page);
  await view();
  const seen = [];
  for (const percent of ["400%", "25%", "100%"]) {
    await page.getByRole("button", { name: percent, exact: true }).click();
    seen.push((await map.screenshot()).toString("base64"));
  }
  expect(new Set(seen).size).toBe(3);
  // One light-year is a pixel: a planet on the right is where the coordinates say
  await page.keyboard.press("Escape");
  await expect(page.getByRole("group", { name: "View" })).toBeHidden();
});

test("the names have the colors of the players", async ({ page }) => {
  const { view, map } = await open(page);
  const blue = [51, 140, 237];
  expect(await colorsOf(map, blue)).toBe(0);
  await view();
  await page.getByRole("checkbox", { name: "Player Colors" }).check();
  await expect.poll(() => colorsOf(map, blue)).toBeGreaterThan(0);
});

test("the parameters of the game", async ({ page }) => {
  const { view } = await open(page);
  await view();
  await page.getByRole("button", { name: "Game Parameters..." }).click();
  const dialog = page.getByRole("dialog", { name: "View Game Parameters" });
  await expect(dialog).toContainText("Minefield01");
  await expect(dialog.getByRole("combobox", { name: "Universe Size" })).toHaveValue("Tiny (400 ly)");
  const tech = dialog.getByRole("checkbox", { name: "Attains Tech" });
  await expect(tech).toBeChecked();
  await expect(tech).toBeDisabled();
  await expect(dialog).toContainText("Victory is declared when a player:");
  await expect(dialog.getByRole("checkbox")).toHaveCount(14);
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
});
