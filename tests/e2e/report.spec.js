import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

test("the report of planets sorts, and selects on the map", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
  await page.getByRole("button", { name: "Planets", exact: true }).click();

  const names = page.getByRole("rowheader");
  await expect(names).toHaveCount(13);
  const byName = await names.allTextContents();
  expect(byName).toEqual([...byName].sort((a, b) => (a.toLowerCase() < b.toLowerCase() ? -1 : 1)));

  const population = page.getByRole("columnheader", { name: "Population" });
  await population.getByRole("button").click();
  await expect(population).toHaveAttribute("aria-sort", "ascending");
  await population.getByRole("button").click();
  await expect(population).toHaveAttribute("aria-sort", "descending");
  const column = (await page.locator("tbody tr td:nth-child(3)").allTextContents()).map((text) => Number(text.replaceAll(",", "")));
  expect(column).toEqual([...column].sort((a, b) => b - a));

  await page.getByRole("table").getByRole("button", { name: "Sparta" }).click();
  await expect(page.getByRole("table")).toBeHidden();
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
  await expect(page.getByText("Def Coverage")).toBeVisible();
});

test("the reports of fleets, ours and those of others", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);

  const cells = (name) => page.getByRole("row", { name }).locator("th, td").allInnerTexts();
  await page.getByRole("button", { name: "Others' Fleets", exact: true }).click();
  await expect(page.getByRole("rowheader")).toHaveCount(7);
  expect(await cells("Halfling Mini-Miner #6")).toEqual(["Halfling Mini-Miner #6", "6", "Woody", "--", "574", "Mini-Miner 1", "1", "1", "0", "0", "0", "0"]);

  await page.getByRole("button", { name: "Fleets", exact: true }).click();
  await expect(page.getByRole("columnheader", { name: "Battle Plan" })).toBeVisible();
  await expect(page.getByRole("rowheader")).toHaveCount(7);
  const freighter = await cells("Medium Freighter #2");
  expect(freighter.slice(0, 7)).toEqual(["Medium Freighter #2", "2", "Space (1051, 1323)", "Status", "1y", "Unload All", "79mg"]);
  expect(freighter.slice(8)).toEqual(["Medium Freighter 1", "--", "Default", "279"]);

  await page.getByRole("button", { name: "Medium Freighter #2" }).click();
  await expect(page.getByRole("table")).toBeHidden();
  const summary = page.getByRole("complementary");
  await expect(summary.getByRole("heading", { name: "Medium Freighter #2" })).toBeVisible();
  await expect(summary.getByText("Unload All")).toBeVisible();
  // It receives the orders too
  const pane = page.getByRole("region", { name: "Command pane" });
  await expect(pane.getByRole("heading", { name: "Medium Freighter #2" })).toBeVisible();
});

test("the titles of the report stay above their columns on a phone", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
  await page.getByRole("button", { name: "Planets", exact: true }).click();
  await page.getByRole("table").waitFor();

  const lefts = (selector) => page.locator(selector).evaluateAll((cells) => cells.map((cell) => Math.round(cell.getBoundingClientRect().left)));
  expect(await lefts("thead th")).toEqual(await lefts("tbody tr:first-child > *"));
  await page.locator("table").evaluate((table) => { table.parentElement.scrollLeft = 300; });
  const scrolled = await lefts("thead th");
  expect(scrolled).toEqual(await lefts("tbody tr:first-child > *"));
  expect(scrolled[0]).toBe(0);
});

test("the report of battles, from the message that announces it", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("battle/game.xy"), file("battle/game.m1"), file("battle/game.h1")]);
  const pane = page.getByRole("region", { name: "Messages" });
  await expect(pane.getByText("You have received one battle recording this year.")).toBeVisible();
  await pane.getByRole("button", { name: "Goto" }).click();

  await expect(page.getByRole("row", { name: "Redmond" })).toBeVisible();
  const cells = await page.getByRole("row", { name: "Redmond" }).locator("th, td").allInnerTexts();
  expect(cells.slice(0, 7)).toEqual(["Redmond", "View", "", "2", "6", "4", "2"]);
  expect(cells.slice(12)).toEqual(["1", "1", "3", "1"]);
  await page.getByRole("button", { name: "Redmond" }).click();
  await expect(page.getByRole("table")).toBeHidden();
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Redmond" })).toBeVisible();
});
