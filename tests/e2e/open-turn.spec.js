import { expect, test } from "@playwright/test";

import { mapImage } from "./image.js";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page, names) {
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles(names.map(file));
}

test("shows a turn", async ({ page }) => {
  await page.goto("/");
  await open(page, ["map/game.xy", "map/game.m1"]);
  await expect(page.getByRole("heading", { name: "Minefield01" })).toBeVisible();
  await expect(page.getByText("Year: 2480")).toBeVisible();
  await expect(page.getByRole("complementary").getByText("MineMongers")).toBeVisible();
});

test("selects on the map, moves and zooms", async ({ page }) => {
  await page.goto("/");
  await open(page, ["map/game.xy", "map/game.m1"]);
  const map = page.locator("#map[data-scale]");
  const place = async (x, y) => {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    return { x: left + x * scale, y: top - y * scale };
  };

  const sparta = await place(1201, 1307);
  await map.click({ position: sparta });
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
  await expect(page.getByRole("complementary").getByText("134,000", { exact: true })).toBeVisible();
  // As on the screen of the original game
  for (const text of ["69%", "(76%)", "4.88g", "64°C", "23mR"]) await expect(page.getByText(text, { exact: true })).toBeVisible();

  // The toolbar draws another image
  const image = () => mapImage(page);
  const normal = await image();
  const value = page.getByRole("button", { name: "Planet Value View" });
  await expect(value).toHaveAttribute("aria-pressed", "false");
  await value.click();
  await expect(value).toHaveAttribute("aria-pressed", "true");
  await expect.poll(image).not.toBe(normal);
  await page.getByRole("button", { name: "Normal View" }).click();
  await expect.poll(image).toBe(normal);

  // Whole pixels: some browsers round the position of the pointer
  const box = await map.boundingBox();
  const pointer = { x: Math.round(box.x + sparta.x), y: Math.round(box.y + sparta.y) };
  const scale = async () => Number(await map.getAttribute("data-scale"));
  const before = await scale();
  await page.mouse.move(pointer.x, pointer.y);
  await page.mouse.wheel(0, -400);
  await expect.poll(scale).toBeGreaterThan(before * 1.5);
  const zoomed = await place(1201, 1307);
  expect(Math.abs(zoomed.x - sparta.x)).toBeLessThan(2);

  await page.mouse.down();
  await page.mouse.move(pointer.x - 150, pointer.y + 40, { steps: 5 });
  await page.mouse.up();
  await expect.poll(async () => (await place(1201, 1307)).x).toBeCloseTo(zoomed.x - 150, 3);
  // Moving is not clicking
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
});

test("explains a problem, and can then open another turn", async ({ page }) => {
  await page.goto("/");
  await open(page, ["map/game.m1"]);
  await expect(page.getByRole("alert")).toContainText("the map (.xy)");
  await open(page, ["map/game.xy", "engine/game.m1"]);
  await expect(page.getByRole("alert")).toContainText("different games");
  await open(page, ["map/game.xy", "map/game.m1"]);
  await expect(page.getByRole("heading", { name: "Minefield01" })).toBeVisible();
});

test("shows where a mineral packet goes and what it carries", async ({ page }) => {
  await page.goto("/");
  await open(page, ["packets/game.xy", "packets/game.m1"]);
  const map = page.locator("#map[data-scale]");
  const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
  await map.click({ position: { x: left + 1439 * scale, y: top - 1485 * scale } });
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Mineral Packet" })).toBeVisible();
  for (const [name, value] of [["Warp", "7"], ["Destination", "Tsagigla'lal"], ["Ironium", "120 kT"]]) {
    await expect(page.getByRole("complementary").locator("dt", { hasText: name }).locator("xpath=following-sibling::dd[1]")).toHaveText(value);
  }
});

test("the history gives the old reports of planets", async ({ page }) => {
  const map = page.locator("#map[data-scale]");
  const select = async (x, y) => {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    await map.click({ position: { x: left + x * scale, y: top - y * scale } });
  };
  await page.goto("/");
  await open(page, ["map/game.xy", "map/game.m1"]);
  await select(1114, 1365);
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Doris" })).toBeVisible();
  await expect(page.getByText("???")).toBeVisible();

  await open(page, ["map/game.xy", "map/game.m1", "map/game.h1"]);
  await map.waitFor();
  await select(1114, 1365);
  await expect(page.getByText("Report is 45 years old")).toBeVisible();
  await expect(page.getByText("Gravity")).toBeVisible();
  await select(1201, 1307);
  await expect(page.getByRole("complementary").getByRole("heading", { name: "Sparta" })).toBeVisible();
  await expect(page.getByText("Report is current")).toBeVisible();

  await open(page, ["objects/game.xy", "objects/game.m1", "map/game.h1"]);
  await expect(page.getByRole("alert")).toContainText("different games");
});
