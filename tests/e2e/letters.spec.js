import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

async function open(page, folder) {
  const tools = await openTurn(page, `${folder}/game.xy`, `${folder}/game.m1`);
  const pane = page.getByRole("region", { name: "Messages" });
  const button = (name) => pane.getByRole("button", { name, exact: true });
  return { ...tools, pane, button, text: pane.getByRole("textbox"), to: pane.getByRole("combobox"), envelope: button("Sending Messages to Other Players") };
}

test("the player writes messages, and changes them", async ({ page }) => {
  const { button, envelope, orders, pane, text, to, undo } = await open(page, "engine");
  await envelope.click();
  await expect(text).toBeFocused();
  await expect(pane.getByText("Send Messages (1 of 0)")).toBeVisible();
  await expect(to.locator("option")).toHaveCount(3);
  await expect(to.locator("option:checked")).toHaveText("Everybody");
  // The keys of the map are for the text
  await page.keyboard.type("Hello 123");
  await page.keyboard.press("Enter");
  await page.keyboard.type("Peace?");
  await expect(text).toHaveValue("Hello 123\nPeace?");
  await button("Next").click();
  await orders(1);
  await expect(pane.getByText("Send Messages (2 of 1)")).toBeVisible();
  await expect(text).toHaveValue("");

  await to.selectOption({ label: "Player 2" });
  await text.fill("Only for you");
  await button("Prev").click();
  await expect(text).toHaveValue("Hello 123\nPeace?");
  await expect(to.locator("option:checked")).toHaveText("Everybody");
  await orders(2);
  await button("Next").click();
  await expect(to.locator("option:checked")).toHaveText("Player 2");
  await text.fill("Changed");
  await button("Done").click();
  await expect(text).toHaveCount(0);

  await page.getByRole("button", { name: "Orders (2)" }).click();
  const dialog = page.getByRole("dialog");
  await expect(dialog.getByText("To: Player 2")).toBeVisible();
  await expect(dialog.getByText("Changed")).toBeVisible();
  await page.keyboard.press("Escape");

  await envelope.click();
  await expect(text).toHaveValue("Changed");
  await undo();
  await expect(text).toHaveValue("Only for you");
  await button("Delete").click();
  await orders(1);
  await expect(text).toHaveValue("Hello 123\nPeace?");
  await text.fill("");
  await button("Done").click();
  await orders(0);
});

test("a message is not lost when the player goes elsewhere without Done", async ({ page }) => {
  const { envelope, orders, text } = await open(page, "engine");
  await envelope.click();
  await text.fill("Hello");
  await page.getByRole("button", { name: "Orders", exact: true }).click();
  await expect(page.getByRole("dialog").getByText("Hello")).toBeVisible();
  await page.keyboard.press("Escape");
  await orders(1);
});

test("the player answers a message, and finds the answer again", async ({ page }) => {
  const { button, orders, pane, text, to } = await open(page, "mail");
  await button("Next").click({ modifiers: ["Shift"] });
  await expect(pane.getByText("And another one to make it 3 ^")).toBeVisible();
  await button("Reply").click();
  await expect(to.locator("option:checked")).toHaveText("Halflings");
  await text.fill("Three is enough");
  await button("Done").click();
  await orders(1);

  // From the keyboard, for another message
  await page.evaluate(() => document.activeElement.blur());
  await page.keyboard.press("ArrowUp");
  await expect(pane.getByText("Oh and here is message 2 for this year")).toBeVisible();
  await page.keyboard.press("Enter");
  await expect(text).toHaveValue("");
  await button("Done").click();
  await button("Next").click();
  await button("Reply").click();
  await expect(text).toHaveValue("Three is enough");
  await orders(1);
});

test("nobody to write to in a game without other humans", async ({ page }) => {
  const { button, envelope } = await open(page, "alone");
  await expect(button("Next")).toBeVisible();
  await expect(envelope).toHaveCount(0);
});
