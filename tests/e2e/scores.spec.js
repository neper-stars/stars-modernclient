import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

test("the scores, the victory conditions and the timeline", async ({ page }) => {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("scores/game.xy"), file("scores/game.m2"), file("scores/game.h2")]);
  await page.getByRole("button", { name: "Score", exact: true }).click();
  const row = (name) => page.getByRole("row", { name, exact: false }).locator("td").filter({ hasText: /./ });
  for (const [name, value] of [["Unarmed Ships", "5"], ["Tech Levels", "18"], ["Resources", "143"], ["Rank", "2"]]) {
    await expect(row(name)).toHaveText([value]);
  }

  await page.getByRole("button", { name: "Victory Conditions" }).click();
  await expect(page.getByText("Has the highest score after")).toBeVisible();
  await expect(page.getByText(/^Winner must meet \d of the above selected criteria\.$/)).toBeVisible();

  await page.getByRole("button", { name: "Progress Timeline" }).click();
  await page.getByLabel("History of").selectOption("Resources");
  const chart = page.getByRole("group", { name: "Progress Timeline" });
  await expect(chart.locator("polyline")).toHaveCount(1);
  // The values of a year, with the keys then with the pointer
  await chart.press("ArrowRight");
  const status = page.getByRole("status").filter({ hasText: "Year: " });
  await expect(status).toContainText("143");
  await chart.press("ArrowLeft");
  await expect(status).not.toContainText("143");
  const { width, height } = await chart.boundingBox();
  await chart.hover({ position: { x: 1, y: height / 2 } });
  await expect(status).toContainText("Year: 2400");
  await chart.hover({ position: { x: width - 2, y: height / 2 } });
  await expect(status).toContainText("143");
});
