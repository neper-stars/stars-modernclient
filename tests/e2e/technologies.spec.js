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
  await expect(shown).toContainText("Unavailable");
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
  // The curves of the original, and the numbers of the points nearest to the mouse
  const plot = popup.getByRole("group", { name: "Shield Coverage vs. Defense Quan" });
  await expect(plot.locator("polyline")).toHaveCount(2);
  const columns = plot.locator(".plot-column");
  const visible = () => columns.evaluateAll((all) => all.filter((one) => getComputedStyle(one.lastElementChild).opacity === "1").map((one) => one.getAttribute("aria-label")));
  if (process.env.SHOTS) await popup.screenshot({ path: `${process.env.SHOTS}/defense-${test.info().project.name}.png` });
  expect(await visible()).toEqual([]);
  // In the units of the drawing
  const { x, y, width } = await plot.boundingBox();
  const over = (defenses, height) => [x + ((36 + 2.7 * defenses) * width) / 324, y + ((14 + height) * width) / 324];
  for (const [defenses, height, numbers] of [[63, 40, "60: Standard 70.24%, Smart 45.28%"], [22, 120, "20: Standard 33.23%, Smart 18.20%"], [99, 100, "100: Standard 86.73%, Smart 63.39%"]]) {
    await page.mouse.move(...over(defenses, height));
    await expect.poll(visible).toEqual([numbers]);
    if (process.env.SHOTS) await popup.screenshot({ path: `${process.env.SHOTS}/defense-${defenses}-${test.info().project.name}.png` });
  }
  // A click there, as a tap on a touch screen, does not close the popup
  await page.mouse.click(...over(40, 80));
  await expect.poll(visible).toEqual(["40: Standard 55.42%, Smart 33.10%"]);
  await page.keyboard.press("Escape");
  await expect(popup).toHaveCount(0);
  await expect(page.getByText("Expected Research Benefits")).toBeVisible();
});
