import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const open = async (page, report) => {
  const game = await openTurn(page, "map/game.xy", "map/game.m1");
  await page.getByRole("button", { name: report, exact: true }).click();
  const title = (name) => page.getByRole("columnheader", { name: new RegExp(`^${name}`) });
  return { ...game, menu: page.getByRole("menu"), title, dialog: page.getByRole("dialog"), cell: (row, index) => page.getByRole("row", { name: row }).locator("th, td").nth(index) };
};

test("the menu of a column sorts by a mineral, hides and shows", async ({ page }) => {
  const { menu, title } = await open(page, "Planets");
  await title("Minerals").click({ button: "right" });
  await expect(menu.getByRole("menuitem")).toHaveText(["Ironium", "Boranium", "Germanium", "Weighted Average", "Ironium", "Boranium", "Germanium", "Weighted Average", "Hide the Minerals column"]);
  await menu.getByRole("menuitem", { name: "Germanium" }).nth(1).click();
  await expect(menu).toHaveCount(0);
  await expect(title("Minerals")).toHaveAttribute("aria-sort", "descending");
  const germanium = (await page.locator("tbody [title=Germanium]").allTextContents()).filter((_, index) => index % 3 === 0).map((text) => Number(text.replaceAll(",", "")));
  expect(germanium).toHaveLength(13);
  expect(germanium).toEqual([...germanium].sort((a, b) => b - a));

  // With the keyboard
  await title("Cap").click({ button: "right" });
  await expect(menu).toBeFocused();
  await page.keyboard.press("ArrowDown");
  await expect(menu.getByRole("menuitem", { name: "Sort by Cap", exact: true })).toBeFocused();
  await page.keyboard.press("ArrowUp");
  await expect(menu.getByRole("menuitem", { name: "Hide the Cap column" })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(title("Cap")).toHaveCount(0);

  // The first one stays, and the others come back. All of it is remembered
  await page.reload();
  const again = await open(page, "Planets");
  await expect(again.title("Cap")).toHaveCount(0);
  await expect(again.title("Minerals")).toHaveAttribute("aria-sort", "descending");
  await again.title("Planet Name").click({ button: "right" });
  await expect(menu.getByRole("menuitem")).toHaveText(["Sort by Planet Name", "Reverse Sort by Planet Name", "Show the Cap column"]);
  await menu.getByRole("menuitem", { name: "Show the Cap column" }).click();
  await expect(again.title("Cap")).toBeVisible();
});

test("the right button held, then released on an item", async ({ page }) => {
  const { menu, title } = await open(page, "Fleets");
  await title("Mass").hover();
  await page.mouse.down({ button: "right" });
  await menu.getByRole("menuitem", { name: "Reverse Sort by Mass" }).hover();
  await page.mouse.up({ button: "right" });
  await expect(title("Mass")).toHaveAttribute("aria-sort", "descending");
  await expect(menu).toHaveCount(0);
});

test("a click on a cell explains it, or opens what changes it", async ({ page }) => {
  const { cell, dialog, menu, pane, title } = await open(page, "Planets");
  await cell("Gates", 1).getByRole("button").click();
  await expect(dialog).toContainText("Cost of one Starbase");
  await page.keyboard.press("Escape");
  await cell("Gates", 9).getByRole("button").nth(1).click();
  await expect(dialog).toHaveAttribute("aria-label", "Boranium");
  await page.keyboard.press("Escape");
  await cell("Gates", 5).getByRole("button").click();
  await expect(dialog).toHaveAttribute("aria-label", /Production/);
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
  await expect(menu).toHaveCount(0);
  await expect(title("Planet Name")).toBeVisible();

  await page.getByRole("button", { name: "Fleets", exact: true }).click();
  await cell("Medium Freighter #2", 8).getByRole("button").click();
  await expect(dialog.getByRole("table")).toContainText("Medium Freighter");
  await page.keyboard.press("Escape");
  await cell("Medium Freighter #2", 7).getByRole("button").click();
  await expect(dialog).toContainText("Deep Space");
  await page.keyboard.press("Escape");
  // Where it goes
  await cell("Medium Freighter #2", 3).getByRole("button").click();
  await expect(page.getByRole("table")).toHaveCount(0);
  await expect(pane.getByRole("group", { name: "Fleet Waypoints", exact: true }).getByRole("listitem").nth(1).getByRole("button")).toHaveAttribute("aria-pressed", "true");
});
