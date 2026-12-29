import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const open = async (page) => {
  const turn = await openTurn(page, "driver/game.xy", "driver/game.m1");
  await turn.command("Fleets", "Santa Maria #14");
  return { ...turn, dialog: page.getByRole("dialog") };
};

// The transfer with another fleet at the same place
async function cargo(tile, name) {
  const others = tile("Other Fleets Here");
  await others.getByRole("combobox").selectOption(await others.getByRole("option", { name }).textContent().then((label) => ({ label })));
  await others.getByRole("button", { name: "Cargo", exact: true }).click();
}

test("cargo goes from a planet to a fleet, then to another one", async ({ page }) => {
  const { dialog, orders, pane, tile, undo } = await open(page);
  const others = tile("Other Fleets Here");
  const colonists = pane.locator("dt", { hasText: "Colonists" }).locator("xpath=following-sibling::dd[1]");
  await expect(colonists).toHaveText("0kT");
  await pane.getByRole("button", { name: "Transfer" }).click();
  await expect(dialog).toHaveAttribute("aria-label", "Cargo Transfer");
  await expect(dialog.getByText("Fuel")).toHaveCount(0);
  const ours = dialog.getByLabel("Colonists of Santa Maria #14");
  await dialog.getByRole("button", { name: "<- Colonists" }).click();
  await expect(ours).toHaveAttribute("aria-valuetext", "1kT");
  await dialog.getByRole("button", { name: "<- Colonists" }).click({ modifiers: ["Shift"] });
  await expect(ours).toHaveAttribute("aria-valuetext", "11kT");
  await dialog.getByRole("button", { name: "<- Colonists" }).click({ modifiers: ["Control"] });
  await expect(dialog.getByText("25 of 25kT")).toBeVisible();
  await expect(dialog.getByRole("button", { name: "<- Ironium" })).toBeDisabled();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(colonists).toHaveText("25kT");
  await orders(1);

  // The gauge of the other fleet gives, and the forecasts have the first transfer
  await others.getByRole("combobox").selectOption("Santa Maria #18");
  await others.getByRole("button", { name: "Cargo", exact: true }).click();
  await dialog.getByRole("slider", { name: "Colonists of Santa Maria #18" }).fill("10");
  await expect(dialog.getByRole("button", { name: "-> Fuel" })).toBeDisabled(); // both tanks are full
  await expect(dialog.getByLabel("Colonists of Santa Maria #14")).toHaveAttribute("aria-valuetext", "15kT");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(colonists).toHaveText("15kT");
  await orders(2);
  await page.getByRole("button", { name: "Orders (2)" }).click();
  await expect(dialog).toContainText("Colonists: 25kT <- Hurl");
  await expect(dialog).toContainText("Colonists: 10kT -> Santa Maria #18");
  await page.keyboard.press("Escape");
  await undo();
  await expect(colonists).toHaveText("25kT");

  // Cancel changes nothing. The button that has the focus is disabled first: nothing is left to give
  await pane.getByRole("button", { name: "Transfer" }).click();
  await dialog.getByRole("button", { name: "-> Colonists" }).click({ modifiers: ["Control"] });
  await expect(dialog.getByRole("button", { name: "-> Colonists" })).toBeDisabled();
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
  await expect(colonists).toHaveText("25kT");
  await orders(1);

  // The planet has them no more
  await tile("Orbiting Hurl").getByRole("button", { name: "Goto" }).click();
  const summary = page.getByRole("complementary");
  await summary.getByRole("button", { name: /^Population/ }).click();
  await expect(page.getByRole("dialog")).toContainText(/Your population on Hurl will (grow by [\d,]+ to [\d,]+|not grow) next year\./);
});

test("fleets are merged, split and renamed", async ({ page }) => {
  const { dialog, orders, pane, tile, undo } = await open(page);
  const composition = tile("Fleet Composition");
  const title = pane.getByRole("heading", { level: 2 });
  const ships = pane.locator("dt", { hasText: /^Santa Maria$/ }).locator("xpath=following-sibling::dd[1]");
  const others = tile("Other Fleets Here").getByRole("option", { name: /^Santa Maria #/ });
  await expect(others).toHaveCount(3);
  await expect(pane.getByRole("button", { name: "Split", exact: true })).toBeDisabled();

  await composition.getByRole("button", { name: "Merge" }).click();
  await expect(dialog.getByRole("button", { name: "OK" })).toBeDisabled();
  await dialog.getByRole("checkbox", { name: "Santa Maria #18" }).check();
  await dialog.getByRole("checkbox", { name: "Santa Maria #20" }).check();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(ships).toHaveText("3");
  await expect(others).toHaveCount(1);
  await orders(1);

  // To a new fleet, that can be opened
  await pane.getByRole("button", { name: "Split", exact: true }).click();
  await expect(dialog).toHaveAttribute("aria-label", "Ship Transfer");
  await dialog.getByRole("slider", { name: /^Santa Maria of/ }).last().fill("3");
  await expect(dialog.getByRole("button", { name: "OK" })).toBeDisabled();
  await dialog.getByRole("button", { name: "<- Santa Maria" }).click();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(ships).toHaveText("1");
  await expect(others).toHaveCount(2);

  // One OK, one undo
  await undo();
  await expect(ships).toHaveText("3");
  await pane.getByRole("button", { name: "Split All" }).click();
  await expect(ships).toHaveText("1");
  await expect(others).toHaveCount(3);
  await orders(3);
  await undo();
  await expect(ships).toHaveText("3");
  await orders(1);

  await pane.getByRole("button", { name: "Rename" }).click();
  await dialog.getByLabel("New Name:").fill("Colonizers");
  await page.keyboard.press("Enter");
  await expect(title).toHaveText("Colonizers");
  await orders(2);

  // All the ships go to the other fleet: it receives the orders then
  await tile("Other Fleets Here").getByRole("combobox").selectOption("Santa Maria #19");
  await tile("Other Fleets Here").getByRole("button", { name: "Merge" }).click();
  // Shift moves 10 ships, or all there are
  await dialog.getByRole("button", { name: "-> Santa Maria" }).click({ modifiers: ["Shift"] });
  await expect(dialog.getByRole("slider", { name: /^Santa Maria of/ }).last()).toHaveValue("4");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(tile("Other Fleets Here").getByRole("option", { name: "Colonizers" })).toHaveCount(0);
  await expect(title).not.toHaveText("Colonizers");
  await page.getByRole("button", { name: "Orders (3)" }).click();
  await expect(dialog).toContainText("Merge Fleets: #18, #20");
  await expect(dialog).toContainText("Santa Maria: 3 -> Santa Maria #19");
});

test("fuel is given to the fleet of another player", async ({ page }) => {
  const { command, orders, tile } = await openTurn(page, "battle/game.xy", "battle/game.m1");
  const dialog = page.getByRole("dialog");
  await command("Fleets", "Stealth Scout #13");
  await cargo(tile, /Mini-Miner #6$/);
  await expect(tile("Other Fleets Here").getByRole("slider")).toHaveCount(0);
  await expect(dialog.getByText("Colonists")).toHaveCount(0);
  await expect(dialog.getByRole("button", { name: "<- Fuel" })).toBeDisabled(); // the player does not see any
  await dialog.getByRole("button", { name: "-> Fuel" }).click({ modifiers: ["Shift"] });
  await dialog.getByRole("button", { name: "OK" }).click();
  await orders(1);
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(dialog).toContainText(/Fuel: 10mg -> .*Mini-Miner #6/);
});

test("a thief takes the minerals that its scanner shows", async ({ page }) => {
  const { command, orders, tile } = await openTurn(page, "thief/game.xy", "thief/game.m1");
  const dialog = page.getByRole("dialog");
  await command("Fleets", "Pickpocket #4");
  await cargo(tile, /Privateer #4$/);
  await dialog.getByRole("slider", { name: "Ironium of Pickpocket #4" }).fill("60");
  await expect(dialog.getByRole("button", { name: "<- Boranium" })).toBeDisabled();
  await dialog.getByRole("button", { name: "OK" }).click();
  await orders(1);

  // The rest is what can still be taken. The scanner says nothing of colonists and fuel
  await cargo(tile, /Privateer #4$/);
  await expect(dialog.getByLabel(/^Ironium of .*Privateer #4$/)).toHaveText("40kT");
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: "Others' Fleets", exact: true }).click();
  await page.getByRole("table").getByRole("button", { name: /Privateer #4$/ }).click();
  await page.keyboard.press("Escape");
  const summary = page.getByRole("complementary");
  await expect(summary).toContainText(/Ironium\s*40\s*kT/);
  await expect(summary).not.toContainText("Colonists");
});

test("cargo is thrown away in deep space, and taken back", async ({ page }) => {
  const { command, orders, pane, tile, value } = await openTurn(page, "map/game.xy", "map/game.m1");
  const dialog = page.getByRole("dialog");
  await command("Fleets", "Medium Freighter #2");
  await expect(value("Colonists")).toHaveText("210kT");
  await tile("In Deep Space").getByRole("button", { name: "Jettison" }).click();
  await expect(dialog).toContainText("Deep Space");
  await dialog.getByRole("slider", { name: "Colonists of Medium Freighter #2" }).fill("160");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(value("Colonists")).toHaveText("160kT");
  await orders(1);

  await pane.getByRole("button", { name: "Jettison" }).click();
  await expect(dialog.getByLabel("Colonists of Deep Space")).toHaveText("50kT");
  await dialog.getByRole("button", { name: "<- Colonists" }).click();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(value("Colonists")).toHaveText("161kT");
  await page.getByRole("button", { name: "Orders (2)" }).click();
  await expect(dialog).toContainText("Colonists: 50kT -> Deep Space");
  await expect(dialog).toContainText("Colonists: 1kT <- Deep Space");
});

// From where the gauge is now to a part of its width
async function drag(page, gauge, part) {
  await gauge.scrollIntoViewIfNeeded();
  const { x, y, width, height } = await gauge.boundingBox();
  await page.mouse.move(x + width / 2, y + height / 2);
  await page.mouse.down();
  await page.mouse.move(x + width * part, y + height / 2, { steps: 8 });
}

test("the gauges go from 0 on the left to all that fits on the right", async ({ page }) => {
  const { dialog, pane } = await open(page);
  await pane.getByRole("button", { name: "Transfer" }).click();
  const colonists = dialog.getByRole("slider", { name: "Colonists of Santa Maria #14" });
  await drag(page, colonists, 0.8);
  await expect(colonists).toHaveAttribute("aria-valuetext", "20kT");
  await page.mouse.move(0, 0);
  await expect(colonists).toHaveAttribute("aria-valuetext", "0kT");
  await page.mouse.up();
  await expect(dialog.getByRole("button", { name: "-> Colonists" })).toBeDisabled();
});

test("fuel is dragged from a fleet to another one, without a dialog", async ({ page }) => {
  const { command, orders, tile, undo } = await openTurn(page, "battle-starbase/game.xy", "battle-starbase/game.m6");
  await command("Fleets", "Long John Silver #21");
  const others = tile("Other Fleets Here");
  await others.getByRole("combobox").selectOption("Long John Silver #26");
  const [ours, theirs] = [tile("Fuel & Cargo"), others.getByRole("slider", { name: "Fuel of Long John Silver #26" })];
  await expect(ours).toContainText("27 of 900mg");
  await expect(theirs).toHaveAttribute("aria-valuetext", "27 of 900mg");

  // Both gauges follow the mouse, and the order is given when it leaves
  await drag(page, theirs, 0.98);
  await expect(theirs).toHaveAttribute("aria-valuetext", "54 of 900mg");
  await expect(ours).toContainText("0 of 900mg");
  await orders(0);
  await page.mouse.move(0, 300);
  await expect(ours).toContainText("54 of 900mg");
  await page.mouse.up();
  await orders(1);
  await expect(theirs).toHaveAttribute("aria-valuetext", "0 of 900mg");
  await undo();
  await expect(theirs).toHaveAttribute("aria-valuetext", "27 of 900mg");
});

test("a click on the cargo of the other fleet opens the transfer", async ({ page }) => {
  const { dialog, tile } = await open(page);
  await tile("Other Fleets Here").getByRole("button", { name: /^Cargo \d/ }).click();
  await expect(dialog).toHaveAttribute("aria-label", "Cargo Transfer");
});
