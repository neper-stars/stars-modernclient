import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const open = async (page) => {
  const turn = await openTurn(page, "driver/game.xy", "driver/game.m1");
  await turn.command("Fleets", "Santa Maria #14");
  return { ...turn, dialog: page.getByRole("dialog") };
};

test("cargo goes from a planet to a fleet, then to another one", async ({ page }) => {
  const { dialog, orders, pane, undo } = await open(page);
  const colonists = pane.locator("dt", { hasText: "Colonists" }).locator("xpath=following-sibling::dd[1]");
  await expect(colonists).toHaveText("0kT");
  await pane.getByRole("button", { name: "Transfer" }).click();
  await expect(dialog).toHaveAttribute("aria-label", "Cargo Transfer");
  await expect(dialog.getByText("Fuel")).toHaveCount(0);
  const ours = dialog.getByLabel("Colonists of Santa Maria #14");
  await dialog.getByRole("button", { name: "<- Colonists" }).click();
  await expect(ours).toHaveText("1kT");
  await dialog.getByRole("button", { name: "<- Colonists" }).click({ modifiers: ["Shift"] });
  await expect(ours).toHaveText("11kT");
  await dialog.getByRole("button", { name: "<- Colonists" }).click({ modifiers: ["Control"] });
  await expect(dialog.getByText("Cargo Hold: 25 of 25kT")).toBeVisible();
  await expect(dialog.getByRole("button", { name: "<- Ironium" })).toBeDisabled();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(colonists).toHaveText("25kT");
  await orders(1);

  // The slider gives, and the forecasts have the first transfer
  await pane.getByRole("button", { name: "Cargo Santa Maria #18" }).click();
  await dialog.getByRole("slider", { name: "Colonists" }).fill("10");
  await expect(dialog.getByRole("button", { name: "-> Fuel" })).toBeDisabled(); // both tanks are full
  await expect(dialog.getByLabel("Colonists of Santa Maria #18")).toHaveText("10kT");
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
  await pane.getByRole("button", { name: "Goto" }).click();
  const summary = page.getByRole("complementary");
  await summary.getByText("Population", { exact: true }).click();
  await expect(summary).toContainText(/Your population on Hurl will (grow by [\d,]+ to [\d,]+|not grow) next year\./);
});

test("fleets are merged, split and renamed", async ({ page }) => {
  const { dialog, orders, pane, undo } = await open(page);
  const title = pane.getByRole("heading", { level: 2 });
  const ships = pane.locator("dt", { hasText: /^Santa Maria$/ }).locator("xpath=following-sibling::dd[1]");
  const others = pane.getByRole("button", { name: /^Santa Maria #/ });
  await expect(others).toHaveCount(3);
  await expect(pane.getByRole("button", { name: "Split", exact: true })).toBeDisabled();

  await pane.getByRole("button", { name: "Merge", exact: true }).click();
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
  await dialog.getByRole("slider", { name: "Santa Maria" }).fill("3");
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
  await pane.getByRole("button", { name: "Merge Santa Maria #19" }).click();
  await dialog.getByRole("slider", { name: "Santa Maria" }).fill("3");
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(pane.getByRole("button", { name: "Colonizers" })).toHaveCount(0);
  await expect(title).not.toHaveText("Colonizers");
  await page.getByRole("button", { name: "Orders (3)" }).click();
  await expect(dialog).toContainText("Merge Fleets: #18, #20");
  await expect(dialog).toContainText("Santa Maria: 3 -> Santa Maria #19");
});

test("fuel is given to the fleet of another player", async ({ page }) => {
  const { command, orders, pane } = await openTurn(page, "battle/game.xy", "battle/game.m1");
  const dialog = page.getByRole("dialog");
  await command("Fleets", "Stealth Scout #13");
  await pane.getByRole("button", { name: /^Cargo .*Mini-Miner #6$/ }).click();
  await expect(dialog.getByText("Colonists")).toHaveCount(0);
  await expect(dialog.getByRole("button", { name: "<- Fuel" })).toBeDisabled(); // the player does not see any
  await dialog.getByRole("button", { name: "-> Fuel" }).click({ modifiers: ["Shift"] });
  await dialog.getByRole("button", { name: "OK" }).click();
  await orders(1);
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(dialog).toContainText(/Fuel: 10mg -> .*Mini-Miner #6/);
});

test("a thief takes the minerals that its scanner shows", async ({ page }) => {
  const { command, orders, pane } = await openTurn(page, "thief/game.xy", "thief/game.m1");
  const dialog = page.getByRole("dialog");
  await command("Fleets", "Pickpocket #4");
  await pane.getByRole("button", { name: /^Cargo .*Privateer #4$/ }).click();
  await dialog.getByRole("slider", { name: "Ironium" }).fill("-60"); // the thief gets it
  await expect(dialog.getByRole("button", { name: "<- Boranium" })).toBeDisabled();
  await dialog.getByRole("button", { name: "OK" }).click();
  await orders(1);

  // The rest is what can still be taken. The scanner says nothing of colonists and fuel
  await pane.getByRole("button", { name: /^Cargo .*Privateer #4$/ }).click();
  await expect(dialog.getByLabel(/^Ironium of .*Privateer #4$/)).toHaveText("40kT");
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: "Others' Fleets", exact: true }).click();
  await page.getByRole("table").getByRole("button", { name: /Privateer #4$/ }).click();
  await page.keyboard.press("Escape");
  const summary = page.getByRole("complementary");
  await expect(summary).toContainText(/Ironium\s*40\s*kT/);
  await expect(summary).not.toContainText("Colonists");
});
