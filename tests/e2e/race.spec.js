import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

// The numbers are those of the original engine.
test("the race of the player, with the choices that it did not make", async ({ page }) => {
  await openTurn(page, "scores/game.xy", "scores/game.m2");
  await page.getByRole("button", { name: "Race", exact: true }).click();
  await expect(page.getByRole("heading", { name: "View Race" })).toBeVisible();
  await expect(page.getByText("Hobbit", { exact: true })).toBeVisible();
  await expect(page.getByText(/^Advantage Points\sLeft$/).locator("..")).toContainText("12");

  const primary = page.getByRole("group", { name: "Primary Racial Trait" });
  await expect(primary.getByRole("radio")).toHaveCount(10);
  await expect(primary.getByRole("radio", { checked: true })).toHaveCount(1);
  await expect(primary.getByRole("radio", { name: "Jack of All Trades" })).toBeChecked();
  const lesser = page.getByRole("group", { name: "Lesser Racial Traits" });
  await expect(lesser.getByRole("checkbox")).toHaveCount(14);
  await expect(lesser.getByRole("checkbox", { name: "Bleeding Edge Technology" })).toBeChecked();
  await expect(lesser.getByRole("group", { name: "Bleeding Edge Technology" })).toContainText("New techs initially cost twice as much");

  await expect(page.getByText("You can expect that 1 in 5 planets will be habitable to your race.")).toBeVisible();
  await expect(page.getByText("Maximum colonist growth rate per year: 20%")).toBeVisible();
  await expect(page.getByText("Every 10 factories produce 12 resources each year.")).toBeVisible();
  const biotechnology = page.getByRole("group", { name: "Biotechnology Research" });
  await expect(biotechnology.getByRole("radio", { name: "Costs 75% extra" })).toBeChecked();
  await expect(biotechnology.getByRole("radio", { name: "Costs 50% less" })).not.toBeChecked();
  if (process.env.SHOTS) {
    for (const [name, width] of Object.entries({ wide: 2000, normal: 1280, phone: 400 })) {
      await page.setViewportSize({ width, height: 1000 });
      await page.screenshot({ path: `${process.env.SHOTS}/race-${name}.png` });
    }
  }
});
