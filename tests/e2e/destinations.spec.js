import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

test("a planet sends its packets and its new fleets to other planets", async ({ page }) => {
  const { click, command, orders, pane, undo, value } = await openTurn(page, "driver/game.xy", "driver/game.m1");
  await command("Planets", "Hurl");
  await expect(value("Mass Driver")).toHaveText("Warp: 7");
  await expect(value("Destination")).toHaveText("none");
  await expect(pane.getByRole("slider")).toHaveCount(0);

  // Without a keyboard: a mode, that ends with the choice
  const destination = pane.getByRole("button", { name: "Set Dest" });
  await destination.click();
  await expect(destination).toHaveAttribute("aria-pressed", "true");
  await click(1122, 1294);
  await expect(value("Destination")).toHaveText("Vacant Warp 7");
  await expect(destination).toHaveAttribute("aria-pressed", "false");
  const warp = pane.getByRole("slider", { name: "Warp of the packets" });
  await expect(warp).toHaveAttribute("max", "10");
  await warp.fill("9");
  await expect(value("Destination")).toHaveText("Vacant Warp 9");

  // The warp stays, and the same order has the route
  await click(1178, 1304, ["Shift"]);
  await expect(value("Destination")).toHaveText("Cygnus Warp 9");
  await pane.getByRole("button", { name: "Route" }).click();
  await click(1122, 1294);
  await expect(value("Route to")).toHaveText("Vacant");
  await expect(value("Destination")).toHaveText("Cygnus Warp 9");
  await orders(1);
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(page.getByRole("dialog")).toContainText("Hurl");
  await expect(page.getByRole("dialog")).toContainText("Cygnus");
  await page.keyboard.press("Escape");

  // The planet itself is for none
  await pane.getByRole("button", { name: "Route" }).click();
  await click(1273, 1341);
  await expect(value("Route to")).toHaveText("none");
  await click(1273, 1341, ["Shift"]);
  await expect(value("Destination")).toHaveText("none");
  await undo();
  await expect(value("Destination")).toHaveText("Cygnus Warp 9");
  await expect(pane.getByRole("heading", { level: 2 })).toHaveText("Hurl");
});
