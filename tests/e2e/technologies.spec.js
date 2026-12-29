import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

// The numbers are those of the original engine.
test("the technology browser", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("scores/game.xy"), file("scores/game.m2"), file("scores/game.h2")]);
  await page.getByRole("button", { name: "Technology Browser" }).click();
  const shown = page.getByRole("article");
  await expect(shown.getByRole("heading", { level: 2 })).toHaveText("Tritanium");
  await expect(shown).toContainText("Available");

  await page.getByLabel("Technology category").selectOption("Engines");
  await expect(shown.getByRole("heading", { level: 2 })).toHaveText("Settler's Delight");
  await expect(shown).toContainText("UnAvail");
  await page.getByLabel("Show Only Available Technology").check();
  await expect(shown.getByRole("heading", { level: 2 })).toHaveText("Quick Jump 5");
  await expect(shown.getByRole("row", { name: /^7/ })).toContainText("500%");
  await page.getByRole("button", { name: "Next ->" }).click();
  await expect(shown.getByRole("heading", { level: 2 })).toHaveText("Long Hump 6");
  await expect(shown).toContainText("Bleeding Edge");

  // What research brings explains itself, without leaving the page
  await page.getByRole("button", { name: "Research", exact: true }).click();
  await page.getByRole("button", { name: "Missile Battery" }).click();
  const popup = page.getByRole("dialog", { name: "Missile Battery" });
  await expect(popup).toContainText("Cost: 718");
  await expect(popup.getByRole("row", { name: /^100/ }).locator("td")).toHaveText(["86.73%", "63.39%"]);
  await page.keyboard.press("Escape");
  await expect(popup).toHaveCount(0);
  await expect(page.getByText("Expected Research Benefits")).toBeVisible();
});
