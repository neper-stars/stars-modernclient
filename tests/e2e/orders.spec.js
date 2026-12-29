import { expect, test } from "@playwright/test";
import { chooseIn } from "./turn.js";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page) {
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("scores/game.xy"), file("scores/game.m2"), file("scores/game.h2")]);
}

const tab = (page, name) => page.getByRole("button", { name, exact: true });

test("research: the forecast follows the orders, and undo gives the turn back", async ({ page }) => {
  await page.goto("/");
  await open(page);
  await tab(page, "Research").click();
  const time = page.getByText("Estimated time to completion:").locator("+ dd");
  await expect(time).toHaveText("3 years");
  const percent = page.getByLabel("Resources budgeted for research:");
  await expect(percent).toHaveValue("15");
  await expect(tab(page, "Undo")).toBeDisabled();

  // All the 143 resources of the year
  await percent.fill("100");
  await percent.press("Enter");
  await expect(time).toHaveText("2 years");
  await expect(page.getByText("Next year's projected research budget:").locator("+ dd")).toHaveText("143");
  await page.getByRole("radio", { name: "Weapons" }).check();
  await expect(page.getByText("Weapons, Tech Level 4")).toBeVisible();
  await page.getByLabel("Next field to research:").selectOption("<Lowest field>");
  await tab(page, "Orders (1)").click();
  const orders = page.getByRole("dialog");
  await expect(orders).toContainText("Currently Researching: Weapons");
  await expect(orders).toContainText("Next field to research: <Lowest field>");
  await expect(orders).toContainText("100%");
  await expect(orders.getByRole("button", { name: "Submit Turn" })).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(orders).toHaveCount(0);

  // The same browser finds them again
  await page.reload();
  await open(page);
  await expect(tab(page, "Orders (1)")).toBeVisible();
  await tab(page, "Research").click();
  await expect(page.getByText("Weapons, Tech Level 4")).toBeVisible();
  await tab(page, "Undo").click();
  await expect(tab(page, "Orders")).toBeVisible();
  await expect(percent).toHaveValue("15");
  await expect(time).toHaveText("3 years");
});

test("production: nothing is ordered before OK", async ({ page }) => {
  await page.goto("/");
  await open(page);
  const pane = page.getByRole("region", { name: "Command pane" });
  const change = pane.getByRole("button", { name: "Change" });
  await change.click();
  const dialog = page.getByRole("dialog");
  const queue = dialog.getByRole("list", { name: "Production Queue" });
  const products = dialog.getByRole("list", { name: "Products" });
  await expect(dialog).toHaveAttribute("aria-label", /^Production Queue for /);
  const before = await queue.getByRole("button").allTextContents();

  await queue.getByRole("button", { name: "Top of the Queue" }).click();
  await products.getByRole("button", { name: "Mineral Alchemy" }).click();
  await dialog.getByRole("button", { name: "x10", exact: true }).click();
  await dialog.getByRole("button", { name: "Add ->" }).click();
  const alchemy = queue.getByRole("button", { name: "10 Mineral Alchemy" });
  await expect(alchemy).toContainText("year"); // the engine answered
  await expect(dialog.getByText(/% Done, Completion /)).toBeVisible();
  await dialog.getByRole("button", { name: "Cancel" }).click();
  await expect(tab(page, "Orders")).toBeVisible();

  await change.click();
  await expect(queue.getByRole("button")).toHaveText(before);
  await dialog.getByRole("button", { name: "Clear" }).click();
  await expect(queue.getByRole("button")).toHaveCount(1);
  await dialog.getByLabel("Contribute only leftover resources to research").check();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(tab(page, "Orders (2)")).toBeVisible();
  await expect(pane.getByText("--- Queue is Empty ---")).toBeVisible();
  await expect(pane.getByText("Contribute only leftover resources to research")).toBeVisible();

  // One OK, one undo
  await tab(page, "Undo").click();
  await expect(tab(page, "Orders")).toBeVisible();
  await expect(pane.getByText("--- Queue is Empty ---")).toHaveCount(0);
});

test("production: Shift is for 10, Ctrl for 100", async ({ page }) => {
  await page.goto("/");
  await open(page);
  await page.getByRole("region", { name: "Command pane" }).getByRole("button", { name: "Change" }).click();
  const dialog = page.getByRole("dialog");
  const queue = dialog.getByRole("list", { name: "Production Queue" });
  const [add, remove] = ["Add ->", "<- Remove"].map((name) => dialog.getByRole("button", { name }));
  const mines = dialog.getByRole("list", { name: "Products" }).getByRole("button", { name: "Mines (Auto Build)" });
  const has = (count) => expect(queue.getByRole("button").nth(1)).toContainText(new RegExp(`^${count} Mines \\(Auto\\)`));
  await dialog.getByRole("button", { name: "Clear" }).click();
  await mines.click();
  await add.click();
  await has(1);
  await add.click({ modifiers: ["Shift"] });
  await has(11);
  await add.click({ modifiers: ["Control"] });
  await has(111);
  await mines.dblclick({ modifiers: ["Shift"] });
  await has(121);
  await remove.click({ modifiers: ["Control"] });
  await has(21);
  await queue.getByRole("button").nth(1).dblclick({ modifiers: ["Shift"] });
  await has(11);
  await remove.click({ modifiers: ["Control", "Shift"] });
  await expect(queue.getByRole("button")).toHaveCount(1);
});

test("production: the dialog keeps its height", async ({ page }) => {
  await page.goto("/");
  await open(page);
  await page.getByRole("region", { name: "Command pane" }).getByRole("button", { name: "Change" }).click();
  const dialog = page.getByRole("dialog");
  const queue = dialog.getByRole("list", { name: "Production Queue" });
  const add = dialog.getByRole("button", { name: "Add ->" });
  const boxes = async () => [await add.boundingBox(), await dialog.getByRole("button", { name: "OK" }).boundingBox()];
  const details = dialog.getByText(/% Done, Completion /).filter({ visible: true });
  await queue.getByRole("button", { name: "Top of the Queue" }).click();
  await expect(details).toHaveCount(0);
  const before = await boxes();
  await dialog.getByRole("list", { name: "Products" }).getByRole("button", { name: "Factory", exact: true }).click();
  expect(await boxes()).toEqual(before);
  await add.click();
  await expect(details).toHaveCount(1);
  expect(await boxes()).toEqual(before);
  await dialog.getByRole("button", { name: "Clear" }).click();
  await expect(details).toHaveCount(0);
  expect(await boxes()).toEqual(before);
});

test("production templates: automatic orders for the queues of a game", async ({ page }) => {
  await page.goto("/");
  await open(page);
  const pane = page.getByRole("region", { name: "Command pane" });
  const change = pane.getByRole("button", { name: "Change" });
  await change.click();
  const dialog = page.getByRole("dialog");
  const queue = dialog.getByRole("list", { name: "Production Queue" });
  const products = dialog.getByRole("list", { name: "Products" });
  const choose = (name) => chooseIn(page, "Production templates", name);
  const add = async (name) => {
    await products.getByRole("button", { name, exact: true }).click();
    await dialog.getByRole("button", { name: "Add ->" }).click();
  };
  await dialog.getByRole("button", { name: "Clear" }).click();
  await add("Mineral Alchemy");
  await add("Factories (Auto Build)");
  await add("Mines (Auto Build)");
  await dialog.getByLabel("Contribute only leftover resources to research").check();
  await choose("<Customize>");
  await expect(dialog).toHaveAttribute("aria-label", "Customize Production Templates");
  await expect(dialog.getByText("<No Auto Build Orders>")).toBeVisible();
  await expect(dialog.getByRole("button", { name: "Delete" })).toBeDisabled();
  await dialog.getByRole("button", { name: "Import" }).click();
  await dialog.getByRole("radio", { name: "<Unused 3>" }).check();
  await dialog.getByRole("button", { name: "Import" }).click();
  await expect(dialog.getByLabel("New Name:")).toHaveValue("Custom #2");
  await dialog.getByLabel("New Name:").fill("New colony");
  await page.keyboard.press("Enter");
  await expect(dialog.getByRole("radio", { name: "New colony" })).toBeChecked();
  await expect(dialog.getByRole("listitem")).toHaveText(["1 Factories (Auto)", "1 Mines (Auto)"]);
  await expect(dialog.getByText("Don't contribute to research")).toBeVisible();
  await dialog.getByRole("button", { name: "OK" }).click();
  await dialog.getByRole("button", { name: "Cancel" }).click();

  // The first template is for the new colonies too: this is an order
  await page.getByRole("button", { name: "Orders (1)" }).click();
  await expect(dialog).toContainText("Default production template");
  await expect(dialog).toContainText("1 Mines (Auto)");
  await dialog.getByRole("button", { name: "Undo" }).click();
  await dialog.getByRole("button", { name: "Done" }).click();
  await change.click();

  // Now it has nothing: only the automatic orders of the queue go
  await choose("<Default>");
  await expect(queue.getByRole("listitem").filter({ hasText: "(Auto)" })).toHaveCount(0);
  await expect(dialog.getByLabel("Contribute only leftover resources to research")).not.toBeChecked();
  await dialog.getByRole("button", { name: "Cancel" }).click();

  // The same browser finds them again for this game
  await page.reload();
  await open(page);
  await change.click();
  await choose("New colony");
  await expect(queue.getByRole("button", { name: "1 Factories (Auto)" })).toBeVisible();
  await expect(queue.getByRole("button", { name: "1 Mines (Auto)" })).toBeVisible();
  await expect(dialog.getByLabel("Contribute only leftover resources to research")).toBeChecked();
  await dialog.getByRole("button", { name: "OK" }).click();
  await expect(tab(page, "Orders (2)")).toBeVisible();
});
