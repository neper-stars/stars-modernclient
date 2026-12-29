import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const change = (page, edit) =>
  page.evaluate((source) => {
    const key = Object.keys(localStorage).find((name) => name.startsWith("stars-modernclient.draft"));
    const saved = JSON.parse(localStorage.getItem(key));
    new Function("draft", source)(saved.draft);
    localStorage.setItem(key, JSON.stringify(saved));
  }, edit);

const open = (page) => openTurn(page, "demolition/game.xy", "demolition/game.m1");

test("the orders stay with a new version, and the message about lost ones closes", async ({ page }) => {
  const { command, orders } = await open(page);
  await command("Planets", "Red Storm");
  await page.locator(".layout-summary").getByRole("button", { name: "Sapper Mine Field" }).first().click();
  await page.getByRole("checkbox", { name: "Detonate Mine Field Next Year" }).check();
  await orders(1);

  await change(page, "draft.schema = 29");
  await (await open(page)).orders(1);
  await expect(page.getByRole("alert")).toHaveCount(0);

  await change(page, "draft.schema = 1");
  await (await open(page)).orders(0);
  await expect(page.getByRole("alert")).toContainText("cannot be read");
  await page.getByRole("button", { name: "Close the message" }).click();
  await expect(page.getByRole("alert")).toHaveCount(0);
});
