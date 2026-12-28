import { readFile } from "node:fs/promises";
import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const menu = (page) => page.getByRole("button", { name: "View ▾" }).click();

const dump = async (page, title) => {
  await menu(page);
  const started = page.waitForEvent("download");
  await page.getByRole("button", { name: title }).click();
  const download = await started;
  return { name: download.suggestedFilename(), content: await readFile(await download.path(), "utf8") };
};

const reference = (name) => readFile(new URL(`../../testdata/dump/${name}.txt`, import.meta.url), "latin1");

test("the text files are those of the original", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  for (const [title, extension, name] of [["Universe Definition", "map", "universe"], ["Planet Information", "pla", "planets"], ["Fleet Information", "fle", "fleets"]]) {
    expect(await dump(page, title)).toEqual({ name: `Minefield01.${extension}`, content: await reference(name) });
  }
});

test("the text file of a planet that fleets mine", async ({ page }) => {
  await openTurn(page, "scores/game.xy", "scores/game.m2");
  expect((await dump(page, "Planet Information")).content).toBe(await reference("remote-mining"));
});

test("printing leaves only the map", async ({ page }) => {
  await page.addInitScript(() => {
    window.print = () => { window.printed = true; };
  });
  await openTurn(page, "map/game.xy", "map/game.m1");
  await menu(page);
  await page.getByRole("button", { name: "Print Map" }).click();
  expect(await page.evaluate(() => window.printed)).toBe(true);
  await page.emulateMedia({ media: "print" });
  await expect(page.locator("#map canvas")).toBeVisible();
  await expect(page.getByRole("banner")).toBeHidden();
  await expect(page.locator(".layout-command")).toBeHidden();
});

test("F1 shows the keys", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  await page.keyboard.press("F1");
  const dialog = page.getByRole("dialog", { name: "Keyboard Shortcuts" });
  await expect(dialog).toContainText("Delete the selected waypoint");
  await page.keyboard.press("Escape");
  await expect(dialog).toHaveCount(0);
});
