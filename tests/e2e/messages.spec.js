import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page, names) {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles(names.map(file));
  return page.getByRole("region", { name: "Messages" });
}

test("the messages, with the buttons and the keys of the original", async ({ page }) => {
  const pane = await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  await pane.getByRole("button", { name: "Show all messages" }).click();
  await expect(pane.getByText("Messages: 1 of 32")).toBeVisible();
  await expect(pane.getByText("You have built 3 factories on Sparta.")).toBeVisible();
  await expect(pane.getByRole("button", { name: "Prev" })).toBeDisabled();

  await pane.getByRole("button", { name: "Next" }).click();
  await expect(pane.getByText("You have built 3 mines on Sparta.")).toBeVisible();
  await pane.getByRole("button", { name: "Goto" }).click();
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();

  await pane.getByRole("button", { name: "Next" }).click({ modifiers: ["Shift"] });
  await expect(pane.getByText("Speed Turtle #4 has increased a minefield by 160 mines.")).toBeVisible();
  await expect(pane.getByRole("button", { name: "Next" })).toBeDisabled();

  await page.evaluate(() => document.activeElement.blur());
  await page.keyboard.press("ArrowUp");
  await expect(pane.getByText("Messages: 31 of 32")).toBeVisible();
  await page.keyboard.press("Enter");
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Little Hen #3" })).toBeVisible();
  await page.keyboard.press("Home");
  await expect(pane.getByText("Messages: 1 of 32")).toBeVisible();
  await page.keyboard.press("ArrowDown");
  await expect(pane.getByText("Messages: 2 of 32")).toBeVisible();
  await page.keyboard.press("End");
  await expect(pane.getByText("Messages: 32 of 32")).toBeVisible();
});

test("the messages that the player filters are only shown on demand", async ({ page }) => {
  const pane = await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  await expect(pane.getByText("All the messages you have been sent this year are filtered out.")).toBeVisible();
  await expect(pane.getByRole("button", { name: "Next" })).toBeDisabled();
  await pane.getByRole("button", { name: "Show all messages" }).click();
  await expect(pane.getByText("FILTERED")).toBeVisible();
  await expect(pane.getByText("You have built 3 factories on Sparta.")).toBeVisible();
  // Shown again, also next time
  const filter = pane.getByRole("checkbox", { name: "Filter these types of messages" });
  await expect(filter).not.toBeChecked();
  await filter.check();
  await expect(pane.getByText("FILTERED")).toBeHidden();
  await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  await expect(pane.getByText("You have built 3 factories on Sparta.")).toBeVisible();
  await filter.uncheck();
  await expect(pane.getByText("This message type has been filtered out and will not be shown by default anymore.")).toBeVisible();
  await expect(pane.getByText("You have built 3 factories on Sparta.")).toBeHidden();
});

test("the message about a new hull goes to the designs", async ({ page }) => {
  const pane = await open(page, ["hull/game.xy", "hull/game.m1"]);
  const hull = pane.getByText("has also given you the Privateer hull type");
  for (let shown = 1; !(await hull.isVisible()); shown++) {
    await pane.getByRole("button", { name: "Next" }).click();
    await expect(pane.getByText(`Messages: ${shown + 1} of `)).toBeVisible();
  }
  await expect(hull).toBeVisible();
  await pane.getByRole("button", { name: "Goto" }).click();
  await expect(page.getByRole("button", { name: "Ship Design", exact: true })).toHaveAttribute("aria-current", "page");
});

test("Goto centers the map and shows a cross, then the button opens the production", async ({ page }) => {
  const pane = await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  const map = page.locator("#map[data-scale]");
  const button = (name) => pane.getByRole("button", { name, exact: true });
  await pane.getByRole("button", { name: "Show all messages" }).click();
  const empty = pane.getByText("Sparta has completed its orders. The production queue is empty.");
  for (let shown = 1; !(await empty.isVisible()); shown++) {
    await button("Next").click();
    await expect(pane.getByText(`Messages: ${shown + 1} of `)).toBeVisible();
  }
  for (let i = 0; i < 4; i++) await page.getByRole("button", { name: "Zoom in" }).click();
  const place = async () => {
    const [scale, x, y] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    return { x: x + 1201 * scale, y: y - 1307 * scale };
  };
  const { width, height } = await map.boundingBox();

  await button("Goto").click();
  const flash = page.getByTestId("flash").locator("div").first();
  await expect(flash).toBeVisible();
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/goto.png` });
  await expect(flash).toHaveCount(0);
  expect((await place()).x).toBeCloseTo(width / 2, 0);
  expect((await place()).y).toBeCloseTo(height / 2, 0);

  await button("View").click();
  await expect(page.getByRole("dialog", { name: "Production Queue for Sparta" })).toBeVisible();
  await page.keyboard.press("Escape");
  await button("Prev").click();
  await expect(button("Goto")).toBeVisible();
});

test("the name in a message does the same as Goto", async ({ page }) => {
  const pane = await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  await pane.getByRole("button", { name: "Show all messages" }).click();
  const name = pane.getByRole("button", { name: "Sparta", exact: true });
  const empty = pane.getByText("Sparta has completed its orders. The production queue is empty.");
  for (let shown = 1; !(await empty.isVisible()); shown++) {
    await pane.getByRole("button", { name: "Next", exact: true }).click();
    await expect(pane.getByText(`Messages: ${shown + 1} of `)).toBeVisible();
  }
  if (process.env.SHOTS) await pane.screenshot({ path: `${process.env.SHOTS}/link.png` });

  await name.click();
  await expect(page.getByTestId("flash").locator("div").first()).toBeVisible();
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
  await expect(pane.getByRole("button", { name: "View", exact: true })).toBeVisible();
  await name.click();
  await expect(page.getByRole("dialog", { name: "Production Queue for Sparta" })).toBeVisible();
});
