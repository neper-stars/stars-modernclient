import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

// The turn has the 5 plans of a new player, and only its first fleet has another one than Default.
const open = async (page) => {
  const turn = await openTurn(page, "engine/game.xy", "engine/game.m1");
  const dialog = page.getByRole("dialog");
  return {
    ...turn,
    dialog,
    choice: (name) => dialog.getByRole("combobox", { name, exact: true }),
    button: (name) => dialog.getByRole("button", { name, exact: true }),
    chosen: (name) => dialog.getByRole("combobox", { name, exact: true }).locator("option:checked"),
    ofFleet: turn.pane.getByRole("combobox", { name: "Battle Plan", exact: true }),
  };
};

test("a copied plan is renamed, changed and given to a fleet", async ({ page }) => {
  const { button, choice, chosen, command, dialog, ofFleet, orders, pane, undo } = await open(page);
  await command("Fleets", "Stalwart Defender #5");
  await expect(ofFleet.locator("option:checked")).toHaveText("Default");
  await pane.getByRole("button", { name: "Battle Plans..." }).click();
  await expect(chosen("Plan")).toHaveText("Default");
  await expect(button("Rename...")).toBeDisabled();
  await expect(button("Delete")).toBeDisabled();
  await expect(chosen("Primary Target")).toHaveText("Armed Ships");
  await expect(chosen("Tactic")).toHaveText("Maximize damage ratio");
  await expect(chosen("Attack Who")).toHaveText("Neutrals & Enemies");

  await choice("Plan").selectOption("Sniper");
  await expect(chosen("Secondary Target")).toHaveText("None/Disengage");
  await button("Copy").click();
  const name = dialog.getByRole("textbox", { name: "New Name:" });
  await expect(name).toHaveValue("Sniper (2)");
  await name.fill("Raid");
  await name.press("Enter");
  await expect(chosen("Plan")).toHaveText("Raid");
  await choice("Primary Target").selectOption("Freighters");
  await expect(chosen("Primary Target")).toHaveText("Freighters");
  await choice("Attack Who").selectOption({ index: 4 });
  await dialog.getByLabel("Dump Cargo").check();
  await expect(dialog.getByLabel("Dump Cargo")).toBeChecked();
  await button("Close").click();
  // Only one order for the plan, with all of this
  await orders(1);

  await ofFleet.selectOption("Raid");
  await orders(2);
  await expect(ofFleet.locator("option:checked")).toHaveText("Raid");
  await page.getByRole("button", { name: "Orders (2)" }).click();
  await expect(dialog.getByText("Battle Plan: Raid")).toHaveCount(2);
  await expect(dialog.getByText("Primary Target: Freighters")).toBeVisible();
  await expect(dialog.getByText("Dump Cargo")).toBeVisible();
  await page.keyboard.press("Escape");
  await undo();
  await expect(ofFleet.locator("option:checked")).toHaveText("Default");
});

test("the fleets of a deleted plan get the one before it", async ({ page }) => {
  const { button, choice, chosen, command, dialog, ofFleet, orders } = await open(page);
  await command("Fleets", "Stalwart Defender #5");
  await ofFleet.selectOption("Max-Defense");
  await orders(1);

  // F6 opens the plan of the fleet, as in the original
  await ofFleet.blur();
  await page.keyboard.press("F6");
  await expect(chosen("Plan")).toHaveText("Max-Defense");
  await button("Delete").click();
  await expect(dialog.getByText("You currently have fleets using this battle plan.")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(chosen("Plan")).toHaveText("Max-Defense");
  await button("Delete").click();
  await button("OK").click();
  await expect(chosen("Plan")).toHaveText("Kill Starbase");
  await expect(choice("Plan").locator("option")).toHaveText(["Default", "Kill Starbase", "Sniper", "Chicken"]);

  // Nobody uses this one: no question
  await choice("Plan").selectOption("Chicken");
  await button("Delete").click();
  await expect(chosen("Plan")).toHaveText("Sniper");
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
  await orders(3);
  await expect(ofFleet.locator("option:checked")).toHaveText("Kill Starbase");
});

test("a player has as many plans as the original allows", async ({ page }) => {
  const { button, choice, orders } = await open(page);
  await page.getByRole("button", { name: "Battle Plans", exact: true }).click();
  for (let count = 5; count < 15; count++) {
    await button("Copy").click();
    await button("Cancel").click();
    await expect(choice("Plan").locator("option")).toHaveCount(count + 1);
  }
  await expect(button("Copy")).toBeDisabled();
  await button("Close").click();
  await orders(10);
});
