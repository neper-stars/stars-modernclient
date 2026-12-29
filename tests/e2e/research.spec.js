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
  await expect(page.getByRole("row", { name: /^Energy/ }).locator("td")).toHaveText(["3"]);
  await expect(page.getByRole("row", { name: /^Biotechnology/ }).locator("td")).toHaveText(["3"]);
  const value = (title) => page.getByText(title).locator("+ dd");
  await expect(value("Resources needed to complete:")).toHaveText("188");
  await expect(value("Estimated time to completion:")).toHaveText("3 years");
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/research.png` });
  await expect(page.getByLabel("Next field to research:")).toHaveValue("same");

  // The benefits are those of the chosen field
  const benefits = page.getByRole("group", { name: "Expected Research Benefits" });
  const benefit = (name) => benefits.getByRole("button", { name, exact: true });
  await expect(benefit("Missile Battery")).toBeVisible();
  await page.getByRole("radio", { name: "Construction" }).check();
  await expect(benefit("Robo-Miner")).toBeVisible();
  await expect(benefit("Missile Battery")).toHaveCount(0);
  await expect(page.getByText("Construction, Tech Level 4")).toBeVisible();
  await page.getByRole("radio", { name: "Biotechnology" }).check();
  await expect(value("Resources needed to complete:")).toHaveText("683");
  await expect(value("Estimated time to completion:")).toHaveText("9 years");
});
