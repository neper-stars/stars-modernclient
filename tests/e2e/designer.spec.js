import { expect, test } from "@playwright/test";
import { openTurn } from "./turn.js";

const open = async (page, folder = "engine") => {
  const turn = await openTurn(page, `${folder}/game.xy`, `${folder}/game.m1`);
  await page.getByRole("button", { name: "Ship Design", exact: true }).click();
  const figure = (name) => page.locator("dt", { hasText: name }).last().locator("xpath=following-sibling::dd[1]");
  const button = (name) => page.getByRole("button", { name, exact: true });
  const design = page.getByRole("combobox", { name: "Design", exact: true });
  return { ...turn, figure, button, design, dialog: page.getByRole("dialog"), name: page.getByRole("textbox", { name: "Design", exact: true }) };
};

test("a new design goes to the queue of a planet, then changes and disappears", async ({ page }) => {
  const { button, design, dialog, figure, name, orders } = await open(page);
  await page.getByLabel("Available Hull Types").check();
  await design.selectOption("Destroyer");
  await expect(page.getByText("Cost of one Destroyer Hull")).toBeVisible();
  await expect(figure("Armor:")).toHaveText("200dp");
  await button("Copy Selected Design").click();
  await expect(name).toHaveValue("Destroyer");
  await expect(button("OK")).toBeDisabled();

  // The empty slots have their drawing
  const drawing = button("Engine, needs 1").locator("img");
  await expect(drawing).toHaveAttribute("src", "pictures/slots/engine.svg");
  await expect.poll(() => drawing.evaluate((image) => image.naturalWidth)).toBeGreaterThan(0);

  // A part, then its slot: the engine calculates the ship
  await button("Long Hump 6").click();
  await button("Engine, needs 1").click();
  await expect(button("Long Hump 6, 1 of 1")).toBeVisible();
  await expect(page.getByText("does not have any engines")).toHaveCount(0);
  await button("Long Hump 6").click();
  await button("Long Hump 6, 1 of 1").click();

  // A slot, then its part: all that the slot can have
  await button("Armor, up to 2").click();
  await expect(page.getByText("Can hold up to 2 Armor")).toBeVisible();
  await expect(button("Long Hump 6")).toHaveCount(0);
  await button("Tritanium").click();
  await expect(button("Tritanium, 2 of 2")).toBeVisible();
  await expect(figure("Armor:")).toHaveText("300dp");
  await button("Remove Tritanium").click();
  await expect(figure("Armor:")).toHaveText("250dp");
  await expect(button("Tritanium, 1 of 2")).toBeVisible();
  await name.fill("Guard");
  await button("OK").click();
  await orders(1);
  await expect(design.locator("option:checked")).toHaveText("Guard");
  await expect(page.getByText("0 / 0")).toBeVisible();

  // The planet can build it
  await button("Planets").click();
  await button("Sparta").click();
  const pane = page.getByRole("region", { name: "Command pane" });
  await pane.getByRole("button", { name: "Change" }).click();
  await dialog.getByRole("option", { name: "Guard" }).or(dialog.getByRole("button", { name: /^Guard/ })).first().click();
  await dialog.getByRole("button", { name: /^Add/ }).first().click();
  await dialog.getByRole("button", { name: "OK" }).click();
  await orders(2);

  // Its docks are without limit: the change needs no question
  await button("Ship Design").click();
  await button("Edit Selected Design").click();
  await expect(name).toHaveValue("Guard");
  await name.fill("Watch");
  await button("OK").click();
  await orders(3);
  await button("Delete Selected Design").click();
  await expect(dialog).toHaveAttribute("aria-label", "Delete Design");
  await expect(dialog).toContainText("You currently have 1 Watch in production queues. If you delete this design, these ships will be removed from the queues. Are you sure?");
  await dialog.getByRole("button", { name: "No" }).click();
  await orders(3);
  await button("Delete Selected Design").click();
  await dialog.getByRole("button", { name: "Yes" }).click();
  await orders(4);
  await expect(design.locator("option", { hasText: "Watch" })).toHaveCount(0);
  await button("Orders (4)").click();
  await expect(dialog).toContainText("Delete Design");
  await expect(dialog).toContainText("1 Tritanium");
});

test("ships that exist are deleted with their design, which cannot change", async ({ page }) => {
  const { button, design, dialog, orders, undo } = await open(page);
  await design.selectOption("Armed Probe");
  await expect(button("Edit Selected Design")).toBeDisabled();
  await button("Delete Selected Design").click();
  await expect(dialog).toContainText("You currently have 1 Armed Probe. If you delete this design, these ships will be destroyed. Are you sure?");
  await dialog.getByRole("button", { name: "Yes" }).click();
  await orders(1);
  await button("Fleets").click();
  await expect(page.getByRole("button", { name: /^Armed Probe/ })).toHaveCount(0);
  await undo();
  await expect(page.getByRole("button", { name: /^Armed Probe/ })).not.toHaveCount(0);

  // The copy has another name
  await button("Ship Design").click();
  await design.selectOption("Armed Probe");
  await button("Copy Selected Design").click();
  await button("OK").click();
  await expect(design.locator("option:checked")).toHaveText("Armed Probe (2)");
});

test("starbases, components and the ships of others", async ({ page }) => {
  const { button, figure } = await open(page, "thief");
  await page.getByLabel("Starbases").check();
  await expect(figure("Initiative/Moves:")).toHaveText("14 / --");
  await expect(page.locator("span", { hasText: "Unlimited" })).toBeVisible();
  await page.getByLabel("Components").check();
  await expect(button("Copy Selected Design")).toHaveCount(0);
  await page.getByRole("combobox", { name: "Technology category" }).selectOption("Shields");
  await expect(page.getByRole("article")).toContainText("Shield Strength:");
  await page.getByLabel("Ships").check();
  await page.getByLabel("Enemy Hulls").check();
  await expect(page.getByText(/^Cost of one .* Hull$/)).toBeVisible();
  await button("Copy Selected Design").click();
  await expect(button("Cancel").or(page.getByText("You can't copy this ship design"))).toBeVisible();
});

test("the mouse drags the parts", async ({ page }) => {
  const { button, design, figure } = await open(page);
  await page.getByLabel("Available Hull Types").check();
  await design.selectOption("Destroyer");
  await button("Copy Selected Design").click();
  const drag = async (from, to) => {
    await from.hover();
    await page.mouse.down();
    await to.hover({ force: true });
    await page.mouse.up();
  };
  await drag(button("Long Hump 6"), button("Engine, needs 1"));
  await expect(button("Long Hump 6, 1 of 1")).toBeVisible();
  await page.keyboard.down("Control");
  await drag(button("Tritanium"), button("Armor, up to 2"));
  await page.keyboard.up("Control");
  await expect(button("Tritanium, 2 of 2")).toBeVisible();
  await expect(figure("Armor:")).toHaveText("300dp");
  await drag(button("Tritanium, 2 of 2"), page.getByRole("combobox", { name: "Technology category" }));
  await expect(button("Tritanium, 1 of 2")).toBeVisible();
  // A click still works after that
  await button("Remove Tritanium").click();
  await expect(button("Armor, up to 2")).toBeVisible();
});

test("a drag that ends where it began changes nothing", async ({ page }) => {
  const { button, design } = await open(page);
  await page.getByLabel("Available Hull Types").check();
  await design.selectOption("Destroyer");
  await button("Copy Selected Design").click();
  const selection = page.getByTestId("selection");
  const height = async () => (await selection.boundingBox()).height;
  const place = async () => (await selection.getByText("Ironium").boundingBox()).y - (await selection.boundingBox()).y;
  const nothing = await height();
  // Away and back, where the browser makes a click of it
  const away = async (part) => {
    await part.scrollIntoViewIfNeeded();
    const box = await part.boundingBox();
    const [x, y] = [box.x + box.width / 2, box.y + box.height / 2];
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x + 200, y, { steps: 3 });
    await page.mouse.move(x, y, { steps: 3 });
    await page.mouse.up();
    // The click, if any, came before
    await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  };
  const tritanium = button("Tritanium");
  for (let i = 0; i < 2; i++) {
    await away(tritanium);
    await expect(selection).toHaveText("");
    await expect(tritanium).toHaveAttribute("aria-pressed", "false");
  }

  // A click selects it, and a drag leaves it so
  await tritanium.click();
  for (let i = 0; i < 2; i++) {
    await away(tritanium);
    await expect(selection).toContainText("Cost of one Tritanium");
    await expect(tritanium).toHaveAttribute("aria-pressed", "true");
  }
  const [high, top] = [await height(), await place()];
  expect(high).toBe(nothing);

  // The same for a slot, and what the page tells is at the same place
  await button("Armor, up to 2").click();
  const slot = button("Tritanium, 1 of 2");
  await expect(button("Remove Tritanium")).toBeVisible();
  expect(await height()).toBe(high);
  expect(await place()).toBe(top);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/designer-${test.info().project.name}.png` });
  const pressed = await slot.getAttribute("aria-pressed");
  for (let i = 0; i < 2; i++) {
    await away(slot);
    await expect(slot).toHaveAttribute("aria-pressed", pressed);
  }
});

test("the picture of a ship is as large as a slot", async ({ page }) => {
  await openTurn(page, "map/game.xy", "map/game.m1");
  await page.getByRole("button", { name: "Ship Design", exact: true }).click();
  const picture = page.getByTestId("hull-picture");
  await expect(picture).toBeVisible();
  const slot = await page.locator("[data-testid=hull-picture] + div .absolute.p-0\\.5").last().boundingBox();
  expect((await picture.boundingBox()).width).toBeCloseTo(slot.width, 0);
  if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/ship.png` });
});
