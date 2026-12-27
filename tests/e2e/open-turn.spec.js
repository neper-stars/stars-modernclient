import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page, names) {
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a turn" }).click();
  await (await chooser).setFiles(names.map(file));
}

test("shows a turn", async ({ page }) => {
  await page.goto("/");
  await open(page, ["map/game.xy", "map/game.m1"]);
  await expect(page.getByText("Minefield01, year 2480")).toBeVisible();
  await expect(page.getByText("32 planets, 13 own planets")).toBeVisible();
  await expect(page.getByText("14 fleets")).toBeVisible();
});

test("explains a problem, and can then open another turn", async ({ page }) => {
  await page.goto("/");
  await open(page, ["map/game.m1"]);
  await expect(page.getByRole("alert")).toContainText("the map (.xy)");
  await open(page, ["map/game.xy", "engine/game.m1"]);
  await expect(page.getByRole("alert")).toContainText("different games");
  await open(page, ["map/game.xy", "map/game.m1"]);
  await expect(page.getByText("Minefield01, year 2480")).toBeVisible();
});
