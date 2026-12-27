import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

// With Medium Freighter #2: from space, it goes to Status, then to Gates
async function open(page) {
  const turn = await openTurn(page, "map/game.xy", "map/game.m1");
  await turn.command("Fleets", "Medium Freighter #2");
  return turn;
}

test("waypoints are added, moved and deleted on the map", async ({ page }) => {
  const { click, drag, orders, pane, undo, value } = await open(page);
  const waypoints = pane.getByRole("button", { pressed: true });
  const spaces = pane.getByRole("button", { name: /^Space \(/ });
  await expect(spaces).toHaveCount(1);
  await expect(value("Next Way Pt")).toHaveText("Status");
  await orders(0);

  // In space, after the selected waypoint, at a warp that the engine chooses
  await click(1230, 1290, ["Shift"]);
  await orders(1);
  await expect(value("Coming From")).toBeVisible();
  await expect(waypoints).toContainText(/Space \(12[23]\d, 1(28|29)\d\)/);
  await expect(value("Warp Factor")).toHaveText(/^Warp [1-9]/);

  // The same order changes
  await drag([1230, 1290], [1289, 1300]);
  await expect(waypoints).toContainText(/Space \(1(28|29)\d, (129|130)\d\)/);
  await orders(1);
  await page.keyboard.press("Backspace");
  await expect(spaces).toHaveCount(1);
  await orders(1);
  await undo();
  await expect(spaces).toHaveCount(2);
  await undo();
  await undo();
  await orders(0);

  // Without a keyboard
  const adding = pane.getByRole("button", { name: "Add Way Points Mode" });
  await adding.click();
  await click(1150, 1176);
  await click(1230, 1290);
  await orders(1);
  await expect(waypoints.filter({ hasText: "Space (" })).toHaveCount(1);
  await adding.click();
  await click(1150, 1176);
  await expect(page.getByRole("complementary").getByRole("heading", { level: 2 })).toBeVisible();
  await orders(1);
});

test("the warp and the task of a waypoint", async ({ page }) => {
  const { orders, pane, value } = await open(page);
  await pane.getByRole("button", { name: "Gates" }).click();
  await expect(value("Travel Time")).toHaveText("9 years");
  const warp = pane.getByRole("slider", { name: "Warp Factor" });
  await warp.fill("6");
  await expect(value("Warp Factor")).toHaveText("Warp 6");
  await orders(1);
  await warp.fill("11");
  await expect(value("Warp Factor")).toHaveText("Use Stargate");
  await warp.fill("5");
  await expect(value("Warp Factor")).toHaveText("Warp 5");

  const task = pane.getByRole("combobox", { name: "Waypoint Task" });
  await expect(task).toHaveValue("Transport");
  await pane.getByRole("button", { name: "QuikDrop" }).click();
  await expect(pane.getByRole("combobox", { name: "Colonists" })).toHaveValue("Unload All");
  await expect(pane.getByRole("combobox", { name: "Fuel" })).toHaveValue("Load Optimal");
  await pane.getByRole("combobox", { name: "Ironium" }).selectOption("Set Amount to");
  const amount = pane.getByRole("textbox", { name: "Amount of Ironium" });
  await amount.fill("5000");
  await amount.press("Enter");
  await expect(amount).toHaveValue("4000");

  await task.selectOption("Colonize");
  await expect(pane.getByText("Warning: The colonize mission cannot be carried out")).toBeVisible();
  await task.selectOption("Patrol");
  await pane.getByRole("combobox", { name: "Intercept" }).selectOption("any enemy");
  await pane.getByRole("checkbox", { name: "Repeat Orders" }).check();
  await orders(1);
  await page.getByRole("button", { name: "Orders (1)" }).click();
  const dialog = page.getByRole("dialog");
  await expect(dialog).toContainText("Medium Freighter #2");
  await expect(dialog).toContainText("Gates, Warp 5 - Patrol");
  await expect(dialog).toContainText("Repeat Orders");

  // What will not work, before the player submits
  await page.keyboard.press("Escape");
  await task.selectOption("Lay Mine Field");
  await expect(pane.getByText("Warning: This fleet has no mine laying pods.")).toBeVisible();
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(dialog.getByRole("list", { name: "Warnings" }).getByRole("listitem").filter({ hasText: "Medium Freighter #2" })).toContainText(
    "Gates: Warning: This fleet has no mine laying pods.",
  );
});

test("zip orders: transport orders kept for all the fleets", async ({ page }) => {
  const { orders, pane } = await open(page);
  await pane.getByRole("button", { name: "Gates" }).click();
  const zips = pane.getByRole("group", { name: "Custom Orders" });
  const dialog = page.getByRole("dialog");
  await pane.getByRole("combobox", { name: "Colonists" }).selectOption("Load Exactly");
  await pane.getByRole("textbox", { name: "Amount of Colonists" }).fill("25");
  await page.keyboard.press("Tab");
  await orders(1);
  await zips.getByRole("button", { name: "<Customize>" }).click();
  await expect(dialog.getByText("Empty Custom Slot")).toBeVisible();
  await dialog.getByRole("radio", { name: "<Unused 2>" }).check();
  await dialog.getByRole("button", { name: "Import" }).click();
  await expect(dialog).toHaveAttribute("aria-label", "Rename Zip Order");
  await dialog.getByLabel("New Name:").fill("Settlers");
  await page.keyboard.press("Enter");
  await expect(dialog.getByText("Load Exactly 25kT")).toBeVisible();
  await dialog.getByRole("button", { name: "OK" }).click();

  // At another waypoint, and still there next time
  await pane.getByRole("button", { name: "Status" }).click();
  await zips.getByRole("button", { name: "Settlers" }).click();
  await expect(pane.getByRole("combobox", { name: "Colonists" })).toHaveValue("Load Exactly");
  await expect(pane.getByRole("textbox", { name: "Amount of Colonists" })).toHaveValue("25");
  await page.getByRole("button", { name: "Fleets", exact: true }).click();
  await expect(page.getByRole("row", { name: "Medium Freighter #2" })).toContainText("Settlers");
  await page.reload();
  await open(page);
  await pane.getByRole("button", { name: "Status" }).click();
  await expect(zips.getByRole("button", { name: "Settlers" })).toBeVisible();
});
