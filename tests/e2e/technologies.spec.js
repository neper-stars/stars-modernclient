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
  // The numbers are there on demand
  await expect(popup.getByRole("table")).toHaveCount(0);
  if (process.env.SHOTS) await popup.screenshot({ path: `${process.env.SHOTS}/defense-${test.info().project.name}.png` });
  const numbers = popup.getByText("Numbers", { exact: true });
  await numbers.click();
  await expect(popup.getByRole("table")).toBeVisible();
  await numbers.press("Enter");
  await expect(popup.getByRole("table")).toHaveCount(0);
  await numbers.press("Enter");
  await expect(popup.getByRole("row", { name: /^100/ }).locator("td")).toHaveText(["86.73%", "63.39%"]);
  // The curves of the original, from no defense to 100 of them, go through the numbers of the table
  const curves = popup.getByRole("img", { name: "Shield Coverage vs. Defense Quan" }).locator("polyline");
  await expect(curves).toHaveCount(2);
  const heights = await curves.evaluateAll((all) => all.map(({ points }) => [points.length, points[0].y, points[20].y, points[100].y]));
  const shares = async (name) => (await popup.getByRole("row", { name }).locator("td").allTextContents()).map((share) => parseFloat(share) / 100);
  const [at20, at100] = [await shares(/^20/), await shares(/^100/)];
  for (const [index, [count, none, some, most]] of heights.entries()) {
    expect([count, none]).toEqual([101, 150]);
    expect(some).toBeCloseTo(150 - 140 * at20[index], 1);
    expect(most).toBeCloseTo(150 - 140 * at100[index], 1);
  }
  if (process.env.SHOTS) await popup.screenshot({ path: `${process.env.SHOTS}/defense-open-${test.info().project.name}.png` });
  await page.keyboard.press("Escape");
  await expect(popup).toHaveCount(0);
  await expect(page.getByText("Expected Research Benefits")).toBeVisible();
});
