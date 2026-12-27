import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

// The numbers are those of the original engine.
test("the race of the player", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("scores/game.xy"), file("scores/game.m2"), file("scores/game.h2")]);
  await page.getByRole("button", { name: "Race", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Hobbit" })).toBeVisible();
  await expect(page.getByText("Advantage Points Left 12")).toBeVisible();
  await expect(page.getByRole("heading", { name: "Jack of All Trades" })).toBeVisible();
  await expect(page.getByRole("heading", { name: "Bleeding Edge Technology" })).toBeVisible();
  await expect(page.getByText("You can expect that 1 in 5 planets will be habitable to your race.")).toBeVisible();
  await expect(page.getByText("Maximum colonist growth rate per year: 20%")).toBeVisible();
  await expect(page.getByText("Every 10 factories produce 12 resources each year.")).toBeVisible();
  await expect(page.getByRole("row", { name: /^Biotechnology/ })).toContainText("Costs 75% extra");
});
