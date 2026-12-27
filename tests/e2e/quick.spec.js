import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

// Changes several fields at once, before the page can show the first change: a list by the name of its choice, a number, or a box to click.
const together = (page, changes) =>
  page.evaluate((list) => {
    for (const [selector, value] of list) {
      const field = document.querySelector(selector);
      if (value === undefined) {
        field.click();
        continue;
      }
      field.value = field.tagName === "SELECT" ? [...field.options].find((option) => option.text === value).value : value;
      field.dispatchEvent(new Event("change", { bubbles: true }));
    }
  }, changes);

test("a quick change of a battle plan keeps the one before it", async ({ page }) => {
  const { orders } = await openTurn(page, "engine/game.xy", "engine/game.m1");
  await page.getByRole("button", { name: "Battle Plans", exact: true }).click();
  const chosen = (name) => page.getByRole("dialog").getByRole("combobox", { name, exact: true }).locator("option:checked");
  await expect(chosen("Primary Target")).toHaveText("Armed Ships");
  await together(page, [["[role=dialog] [aria-label='Primary Target'], dialog [aria-label='Primary Target']", "Freighters"], ["[aria-label='Tactic']", "Disengage"], ["[role=dialog] [type=checkbox], dialog [type=checkbox]"]]);
  await expect(page.getByRole("dialog").getByLabel("Dump Cargo")).toBeChecked();
  await expect(page.getByText("Attempt to run away")).toBeVisible();
  await page.getByRole("dialog").getByRole("button", { name: "Close" }).click();
  await orders(1);
  await page.getByRole("button", { name: "Orders (1)" }).click();
  for (const line of ["Primary Target: Freighters", "Tactic: Disengage", "Dump Cargo"]) await expect(page.getByRole("dialog").getByText(line, { exact: true })).toBeVisible();
});

test("a quick change of the research keeps the one before it", async ({ page }) => {
  const { orders } = await openTurn(page, "engine/game.xy", "engine/game.m1");
  await page.getByRole("button", { name: "Research", exact: true }).click();
  await expect(page.getByRole("radio", { name: "Weapons" })).not.toBeChecked();
  await together(page, [["input[type=number][max='100'].w-20", "42"], ["tr:nth-child(2) input[name=field]"]]);
  await expect(page.getByRole("radio", { name: "Weapons" })).toBeChecked();
  await expect(page.getByLabel("Resources budgeted for research:")).toHaveValue("42");
  await orders(1);
});

test("a quick change of the cargo keeps the one before it", async ({ page }) => {
  const { command, pane, orders } = await openTurn(page, "engine/game.xy", "engine/game.m1");
  await command("Fleets", "Teamster #4");
  await pane.getByRole("combobox", { name: "Waypoint Task" }).selectOption("Transport");
  await expect(pane.getByRole("combobox", { name: "Ironium" })).toBeVisible();
  await together(page, [["[aria-label='Ironium']", "Load Exactly"], ["[aria-label='Boranium']", "Unload All"]]);
  const action = (name) => pane.getByRole("combobox", { name }).locator("option:checked");
  await expect(action("Boranium")).toHaveText("Unload All");
  await expect(action("Ironium")).toHaveText("Load Exactly");
  await expect(pane.getByRole("textbox", { name: "Amount of Ironium" })).toHaveValue("0");
  await together(page, [["[aria-label='Amount of Ironium']", "70"], ["[aria-label='Ironium']", "Unload Exactly"]]);
  await expect(action("Ironium")).toHaveText("Unload Exactly");
  await expect(pane.getByRole("textbox", { name: "Amount of Ironium" })).toHaveValue("70");
  await orders(1);
});
