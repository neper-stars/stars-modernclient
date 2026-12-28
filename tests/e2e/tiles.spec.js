import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const names = (pane) => pane.getByRole("group").evaluateAll((tiles) => tiles.map((tile) => tile.getAttribute("aria-label")).filter((name) => !["Custom Orders"].includes(name)));
const first = ["Santa Maria #14", "Orbiting Hurl", "Fleet Waypoints", "Waypoint Task", "Fuel & Cargo", "Fleet Composition", "Other Fleets Here"];

const open = async (page) => {
  const turn = await openTurn(page, "driver/game.xy", "driver/game.m1");
  await turn.command("Fleets", "Santa Maria #14");
  return turn;
};

const moved = (from, before) => {
  const list = first.filter((name) => name !== from);
  list.splice(before ? list.indexOf(before) : list.length, 0, from);
  return list;
};

test("tiles are collapsed, and stay so", async ({ page }) => {
  const { command, tile } = await open(page);
  const cargo = tile("Fuel & Cargo");
  await cargo.getByRole("button", { name: "Collapse Fuel & Cargo" }).click();
  await expect(cargo.getByText("Colonists")).toHaveCount(0);
  await page.reload();
  await open(page);
  await expect(cargo.getByText("Colonists")).toHaveCount(0);
  // Those of planets are apart
  await command("Planets", "Hurl");
  await expect(tile("Minerals On Hand").getByText("Ironium")).toBeVisible();
  await command("Fleets", "Santa Maria #14");
  await cargo.getByRole("button", { name: "Expand Fuel & Cargo" }).click();
  await expect(cargo.getByText("Colonists")).toBeVisible();
});

test("tiles are moved with the mouse, also to the other column", async ({ page }) => {
  const { pane, tile } = await open(page);
  expect(await names(pane)).toEqual(first);
  const [composition, waypoints] = ["Fleet Composition", "Fleet Waypoints"].map((name) => tile(name).getByRole("heading"));
  const [from, to] = [await composition.boundingBox(), await waypoints.boundingBox()];
  await page.mouse.move(from.x + 40, from.y + 8);
  await page.mouse.down();
  await expect(tile("Fleet Composition")).toHaveClass(/opacity-50/); // held
  await page.mouse.move(to.x + 40, to.y + 4, { steps: 5 });
  await page.mouse.up();
  await expect.poll(() => names(pane)).toEqual(moved("Fleet Composition", "Fleet Waypoints"));
  await page.reload();
  await open(page);
  expect(await names(pane)).toEqual(moved("Fleet Composition", "Fleet Waypoints"));
});

test("tiles are moved with the keyboard, and the map stays", async ({ page }) => {
  const { pane } = await open(page);
  const grip = pane.getByRole("button", { name: "Move Waypoint Task" });
  await grip.focus();
  await page.keyboard.press("ArrowUp");
  await expect.poll(() => names(pane)).toEqual(moved("Waypoint Task", "Fleet Waypoints"));
  await expect(grip).toBeFocused();
  await page.keyboard.press("ArrowDown");
  await expect.poll(() => names(pane)).toEqual(first);
  await expect(page.getByText("Messages: 1 of")).toBeVisible();
});

test.describe("with a finger", () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true });

  test("tiles are moved by their grip", async ({ page, browserName }) => {
    test.skip(browserName !== "chromium", "only Chromium makes real touches here");
    const { pane } = await open(page);
    const grip = pane.getByRole("button", { name: "Move Waypoint Task" });
    await grip.scrollIntoViewIfNeeded();
    const [from, to] = [await grip.boundingBox(), await pane.getByRole("button", { name: "Move Fleet Waypoints" }).boundingBox()];
    const client = await page.context().newCDPSession(page);
    const touch = (type, ...touchPoints) => client.send("Input.dispatchTouchEvent", { type, touchPoints });
    await touch("touchStart", { x: from.x + 5, y: from.y + 8 });
    for (let i = 1; i <= 5; i++) await touch("touchMove", { x: from.x + 5, y: from.y + 8 + ((to.y - from.y - 4) * i) / 5 });
    await touch("touchEnd");
    await expect.poll(() => names(pane)).toEqual(moved("Waypoint Task", "Fleet Waypoints"));
  });
});
