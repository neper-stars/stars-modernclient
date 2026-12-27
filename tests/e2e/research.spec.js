import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

// The numbers are those of the original engine.
test("the research: levels, budget and benefits of each field", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("scores/game.xy"), file("scores/game.m2"), file("scores/game.h2")]);
  await page.getByRole("button", { name: "Research", exact: true }).click();
  await expect(page.getByText("Energy, Tech Level 4")).toBeVisible();
  await expect(page.getByRole("row", { name: /^Energy/ }).locator("td")).toHaveText(["3", "188", "3 years"]);
  await expect(page.getByRole("row", { name: /^Biotechnology/ }).locator("td")).toHaveText(["3", "683", "9 years"]);
  await expect(page.getByLabel("Next field to research:")).toHaveValue("same");

  const benefit = (name) => page.getByRole("row", { name, exact: false });
  await expect(benefit("Missile Battery").locator("td")).toHaveText(["5"]);
  await page.getByLabel("Field Of Study").selectOption("Construction");
  await expect(benefit("Robo-Miner").locator("td")).toHaveText(["4"]);
  await expect(benefit("Missile Battery")).toHaveCount(0);
  await expect(page.getByText("Energy, Tech Level 4")).toBeVisible();
});
