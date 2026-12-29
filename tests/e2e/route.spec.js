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
  const { choose, orders, pane, value } = await open(page);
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
  await choose("Zip Orders", "QuikDrop");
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
  const { choose, orders, pane } = await open(page);
  await pane.getByRole("button", { name: "Gates" }).click();
  const dialog = page.getByRole("dialog");
  await pane.getByRole("combobox", { name: "Colonists" }).selectOption("Load Exactly");
  await pane.getByRole("textbox", { name: "Amount of Colonists" }).fill("25");
  await page.keyboard.press("Tab");
  await orders(1);
  await choose("Zip Orders", "<Customize>");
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
  await choose("Zip Orders", "Settlers");
  await expect(pane.getByRole("combobox", { name: "Colonists" })).toHaveValue("Load Exactly");
  await expect(pane.getByRole("textbox", { name: "Amount of Colonists" })).toHaveValue("25");
  await page.getByRole("button", { name: "Fleets", exact: true }).click();
  await expect(page.getByRole("row", { name: "Medium Freighter #2" })).toContainText("Settlers");
  await page.reload();
  await open(page);
  await pane.getByRole("button", { name: "Status" }).click();
  await pane.getByRole("button", { name: "Zip Orders" }).click();
  await expect(page.getByRole("menuitem")).toHaveText(["QuikLoad", "QuikDrop", "WaitLoad", "Clear", "Settlers", "<Customize>"]);
});

for (const button of ["left", "right"]) {
  test(`the menu of a blue diamond: press, slide, release (${button} button)`, async ({ page }) => {
    const { orders, pane } = await open(page);
    await pane.getByRole("button", { name: "Gates" }).click();
    const diamond = pane.getByRole("button", { name: "Zip Orders" });
    const menu = page.getByRole("menu", { name: "Zip Orders" });
    const colonists = pane.getByRole("combobox", { name: "Colonists" });
    const press = async () => {
      await diamond.hover();
      await page.mouse.down({ button });
      await expect(menu).toBeFocused();
    };
    await press();
    await menu.getByRole("menuitem", { name: "QuikDrop" }).hover();
    await page.mouse.up({ button });
    await expect(menu).toHaveCount(0);
    await expect(colonists).toHaveValue("Unload All");
    await orders(1);

    // Released elsewhere, nothing is chosen
    await press();
    await page.mouse.move(700, 300);
    await page.mouse.up({ button });
    await expect(menu).toHaveCount(0);
    await expect(colonists).toHaveValue("Unload All");
  });
}

test("a blue diamond with the keyboard, and the target of a waypoint", async ({ page }) => {
  const { choose, orders, pane } = await open(page);
  await pane.getByRole("button", { name: "Gates" }).click();
  await pane.getByRole("button", { name: "Zip Orders" }).focus();
  await page.keyboard.press("Enter");
  const menu = page.getByRole("menu");
  await expect(menu).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(menu).toHaveCount(0);
  await expect(pane.getByRole("button", { name: "Zip Orders" })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(menu).toBeFocused();
  await page.keyboard.press("ArrowUp");
  await page.keyboard.press("ArrowUp");
  await expect(page.getByRole("menuitem", { name: "Clear" })).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(pane.getByRole("combobox", { name: "Colonists" })).toHaveValue("(no action)");
  await orders(1);

  await pane.getByRole("button", { name: "Waypoint target" }).click();
  await expect(page.getByRole("menuitemradio", { name: "Gates" })).toBeChecked();
  const fleet = await page.getByRole("menuitemradio").nth(1).textContent();
  await page.keyboard.press("Escape");
  await choose("Waypoint target", fleet.replace("✓", ""));
  await pane.getByRole("button", { name: "Waypoint target" }).click();
  await expect(page.getByRole("menuitemradio").nth(1)).toBeChecked();
});

test("remote mining: the rate of each mineral in its color", async ({ page }) => {
  const { click, command, pane, tile } = await openTurn(page, "objects/game.xy", "objects/game.m1");
  await command("Fleets", "Maxi-Miner #5");
  await click(1211, 1387, ["Shift"]);
  await expect(pane.getByRole("button", { pressed: true })).toHaveText("Almighty");
  await pane.getByRole("combobox", { name: "Waypoint Task" }).selectOption("Remote Mining");
  const task = tile("Waypoint Task");
  await expect(task.getByText("Mining Rate per Year:", { exact: true })).toBeVisible();
  const color = (text) => text.evaluate((node) => getComputedStyle(node).color);
  const colors = new Set();
  for (const name of ["Ironium", "Boranium", "Germanium"]) {
    const amount = task.getByTitle(name);
    await expect(amount).toHaveText("270kT");
    colors.add(await color(amount.getByText("270", { exact: true })));
  }
  expect(colors.size).toBe(3);
});
