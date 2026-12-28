import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

test("a Space Demolition race detonates its standard fields", async ({ page }) => {
  const { command, undo } = await openTurn(page, "demolition/game.xy", "demolition/game.m1");
  await command("Planets", "Red Storm");
  const summary = page.locator(".layout-summary");
  const fields = summary.getByRole("button", { name: "Sappers Mine Field" });
  await fields.first().click();
  await expect(summary).toContainText("Standard");
  await expect(summary).toContainText("38 l.y. (1,509 mines)");
  const detonate = summary.getByRole("checkbox", { name: "Detonate Mine Field Next Year" });
  await expect(detonate).not.toBeChecked();
  const decay = async () => Number((await summary.textContent()).match(/Decay rate:?([\d,]+) \/ year/)[1].replace(",", ""));
  const before = await decay();
  await detonate.check();
  await expect.poll(decay).toBeGreaterThan(before + 300);

  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(page.getByRole("dialog")).toContainText("Detonate Mine Field Next Year: Yes");
  await page.keyboard.press("Escape");
  await undo();
  await expect(detonate).not.toBeChecked();
  await expect.poll(decay).toBe(before);

  // The other one only stops fleets
  await fields.first().click();
  await expect(summary).toContainText("Speed Bump");
  await expect(detonate).toHaveCount(0);
  await expect(summary).toContainText("2 of 2");
});
