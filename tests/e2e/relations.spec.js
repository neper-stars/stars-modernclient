import { expect, test } from "@playwright/test";
import { mapImage } from "./image.js";
import { openTurn } from "./turn.js";

test("the player chooses how to treat somebody that they never met", async ({ page }) => {
  const { orders, undo } = await openTurn(page, "engine/game.xy", "engine/game.m1");
  await page.keyboard.press("F7");
  const dialog = page.getByRole("dialog", { name: "Player Relations" });
  const other = dialog.getByRole("group", { name: "Player 2" });
  await expect(dialog.getByRole("group")).toHaveCount(1);
  await expect(other.getByLabel("Neutral")).toBeChecked();
  await other.getByLabel("Enemy").check();
  await orders(1);
  await other.getByLabel("Friend").check();
  await expect(other.getByLabel("Friend")).toBeChecked();
  await dialog.getByRole("button", { name: "Close" }).click();

  // Only the last choice counts
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(page.getByRole("dialog").getByText("Player 2: Friend")).toBeVisible();
  await page.keyboard.press("Escape");
  await undo();
  await page.getByRole("button", { name: "Player Relations" }).click();
  await expect(other.getByLabel("Enemy")).toBeChecked();
});

test("the colors of the map follow the relations", async ({ page }) => {
  await page.setViewportSize({ width: 800, height: 500 }); // a small map: its image is slow in WebKit
  const { orders, undo } = await openTurn(page, "map/game.xy", "map/game.m1");
  const before = await mapImage(page);
  await page.getByRole("button", { name: "Player Relations" }).click();
  const dialog = page.getByRole("dialog");
  await expect(dialog.getByRole("group")).toHaveCount(1);
  await dialog.getByLabel("Friend").check();
  await dialog.getByRole("button", { name: "Close" }).click();
  await orders(1);
  await expect.poll(() => mapImage(page)).not.toBe(before);
  await undo();
  await orders(0);
  await expect.poll(() => mapImage(page)).toBe(before);
});
