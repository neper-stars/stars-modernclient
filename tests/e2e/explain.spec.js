import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

test("a click explains a value, near it", async ({ page }) => {
  const { command, tile } = await openTurn(page, "map/game.xy", "map/game.m1");
  await command("Planets", "Gates");
  const explanation = page.getByRole("dialog");
  const explains = async (place, name, ...texts) => {
    await place.click();
    await expect(explanation).toHaveAttribute("aria-label", name);
    for (const text of texts) await expect(explanation).toContainText(text);
    const [box, { width, height }] = [await explanation.boundingBox(), page.viewportSize()];
    expect(box.x).toBeGreaterThanOrEqual(0);
    expect(box.y).toBeGreaterThanOrEqual(0);
    expect(box.x + box.width).toBeLessThanOrEqual(width);
    expect(box.y + box.height).toBeLessThanOrEqual(height);
    await page.keyboard.press("Escape");
    await expect(explanation).toHaveCount(0);
  };
  const value = (group, name) => tile(group).locator("dt", { hasText: name }).locator("xpath=following-sibling::dd[1]").getByRole("button");
  await explains(value("Minerals On Hand", "Ironium"), "Ironium", /On Surface:\s*[\d,]+kT/, /Mineral Concentration:\s*\d+ \((HW|30)\)/, /Mining Rate:\s*[\d,]+kT\/yr/);
  await explains(value("Minerals On Hand", "Mines"), "Mine Info", /You have \d+ Mines on Gates\. +You may build up to \d+ Mines; however, your colonists are currently capable of operating only \d+ of them\./);
  await explains(value("Status", "Resources/Year"), "Resource Info", /Gates generates [\d,]+ resources each year\./, /That leaves [\d,]+ resources for use by the planet\./);
  await explains(value("Status", "Population"), "Gates", "Your population on Gates is");
  await explains(value("Status", "Scanner Type"), "Snooper 320X", "Planetary");
  await explains(value("Starbase", "Armor"), "Starbase", "Cost of one Starbase");

  const summary = page.getByRole("complementary");
  await explains(summary.getByRole("button", { name: /^Temperature/ }), "Temperature", "Temperature currently is", "Your colonists prefer planets where the Temperature is between");
  await explains(summary.getByRole("button", { name: "Starbase" }), "Starbase", "Cost of one Starbase");
  await explains(summary.getByRole("button", { name: "Germanium" }), "Germanium", /On Surface:/);

  // The scale of the minerals, where it is shown
  await expect(summary.getByRole("button", { name: "Mineral scale" })).toContainText("5000");
  await summary.getByRole("button", { name: "Mineral scale" }).click();
  await page.getByRole("menuitemradio", { name: "20000kT" }).click();
  await expect(summary.getByRole("button", { name: "Mineral scale" })).toContainText("20000");

  // Its numbers have the room that they need, in a panel of any width
  for (const width of [220, 260, 300, 360, 420, 500, 640, 900]) {
    const gaps = await summary.getByTestId("scale").evaluate((scale, width) => {
      scale.closest("aside").style.cssText = `position: fixed; z-index: 99; left: 0; width: ${width}px`;
      const boxes = [...scale.querySelectorAll("span")].map((one) => one.getBoundingClientRect()).filter((one) => one.width > 0);
      return boxes.slice(1).map((one, index) => one.left - boxes[index].right);
    }, width);
    expect(gaps.length, `${width}`).toBeGreaterThan(0);
    expect(Math.min(...gaps), `${width}`).toBeGreaterThan(3);
    if (process.env.SHOTS) await summary.screenshot({ path: `${process.env.SHOTS}/scale-${width}-${test.info().project.name}.png` });
  }

  // The owner of another planet
  await page.keyboard.press("Control+f");
  await page.getByRole("dialog").getByRole("textbox").fill("Woody");
  await page.keyboard.press("Enter");
  await explains(summary.getByRole("button", { name: "Halflings" }), /Halfling/, "Player #");
});

test("the ships of a fleet, its designs, and a click on its cargo", async ({ page }) => {
  const { command, tile } = await openTurn(page, "map/game.xy", "map/game.m1");
  await command("Fleets", "Santa Maria #12");
  const dialog = page.getByRole("dialog");
  const summary = page.getByRole("complementary");
  // With the keyboard too
  await summary.locator("dt", { hasText: "Ship Count" }).locator("xpath=following-sibling::dd[1]").getByRole("button").press("Enter");
  await expect(dialog.getByRole("table")).toContainText("Santa Maria");
  await page.keyboard.press("Escape");
  await tile("Fleet Composition").getByRole("button", { name: "Santa Maria" }).click();
  await expect(dialog).toContainText("Cost of one Santa Maria");
  // Anywhere closes it
  await page.mouse.click(3, 3);
  await expect(dialog).toHaveCount(0);
  await tile("Fuel & Cargo").getByRole("button", { name: /^Cargo/ }).click();
  await expect(dialog).toHaveAttribute("aria-label", /Transfer/);
});
