import { expect, test } from "@playwright/test";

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
  const energy = page.getByRole("row", { name: /^Energy/ }).locator("td");
  await expect(energy).toHaveText(["3", "188", "3 years"]);
  const percent = page.getByLabel("Resources budgeted for research:");
  await expect(percent).toHaveValue("15");
  await expect(tab(page, "Undo")).toBeDisabled();

  // All the 143 resources of the year
  await percent.fill("100");
  await percent.press("Enter");
  await expect(energy).toHaveText(["3", "188", "2 years"]);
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
  await expect(energy).toHaveText(["3", "188", "3 years"]);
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
