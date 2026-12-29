import { expect } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

// Opens a turn, and gives what the tests of the orders use. The places are those of the map.
export async function openTurn(page, universe, turn) {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file(universe), file(turn)]);
  const map = page.locator("#map[data-scale]");
  await map.waitFor();
  const at = async (x, y) => {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    return { x: left + x * scale, y: top - y * scale };
  };
  const pane = page.getByRole("region", { name: "Command pane" });
  return {
    pane,
    tile: (name) => pane.getByRole("group", { name, exact: true }),
    drag: async (from, to) => {
      const box = await map.boundingBox();
      const [a, b] = [await at(...from), await at(...to)];
      await page.mouse.move(box.x + a.x, box.y + a.y);
      await page.mouse.down();
      await page.mouse.move(box.x + b.x, box.y + b.y, { steps: 5 });
      await page.mouse.up();
    },
    click: async (x, y, modifiers = []) => map.click({ position: await at(x, y), modifiers }),
    // From the report, that covers the map until Escape
    command: async (report, name) => {
      await page.getByRole("button", { name: report, exact: true }).click();
      await page.getByRole("table").getByRole("button", { name, exact: true }).click();
      await page.keyboard.press("Escape");
      await expect(pane.getByRole("heading", { level: 2 })).toHaveText(name);
    },
    value: (name) => pane.locator("dt", { hasText: name }).locator("xpath=following-sibling::dd[1]"),
    // An entry of the menu of a blue diamond
    choose: (diamond, name) => chooseIn(page, diamond, name),
    orders: (count) => expect(page.getByRole("button", { name: count ? `Orders (${count})` : "Orders", exact: true })).toBeVisible(),
    undo: () => page.getByRole("banner").getByRole("button", { name: "Undo", exact: true }).click(),
  };
}

// A click on a blue diamond leaves its menu open
export async function chooseIn(page, diamond, name) {
  await page.getByRole("button", { name: diamond, exact: true }).click();
  await page.getByRole("menu", { name: diamond }).getByText(name, { exact: true }).click();
}
