import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

test("the report of planets sorts, and selects on the map", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a turn" }).click();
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

  await page.getByRole("button", { name: "Sparta" }).click();
  await expect(page.getByRole("table")).toBeHidden();
  await expect(page.getByRole("heading", { name: "Sparta" })).toBeVisible();
  await expect(page.getByText("Defense coverage")).toBeVisible();
});

test("the titles of the report stay above their columns on a phone", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a turn" }).click();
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
