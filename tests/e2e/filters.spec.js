import { expect, test } from "@playwright/test";

import { mapImage } from "./image.js";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

for (const [screen, viewport] of [["desktop", { width: 1300, height: 850 }], ["phone", { width: 390, height: 844 }]]) {
  test(`the menus of the toolbar, on a ${screen}`, async ({ page }) => {
    await page.setViewportSize(viewport);
    await page.goto("/");
    const chooser = page.waitForEvent("filechooser");
    await page.getByRole("button", { name: "Open..." }).click();
    await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
    await page.locator("#map canvas").waitFor();
    const image = () => mapImage(page);
    const filter = page.getByRole("button", { name: "Ship Design Filter" });
    const everything = await image();

    // Choosing a design turns the filter on, and the menu stays open
    await page.getByRole("button", { name: "Design Filter Menu" }).click();
    const menu = page.getByRole("group", { name: "Design Filter Menu" });
    await menu.getByLabel("Santa Maria").check();
    await expect(filter).toHaveAttribute("aria-pressed", "true");
    await expect.poll(image).not.toBe(everything);
    const box = await menu.boundingBox();
    expect(box.x).toBeGreaterThanOrEqual(0);
    expect(box.x + box.width).toBeLessThanOrEqual(viewport.width);
    await menu.getByRole("button", { name: "All Designs" }).click();
    await expect(menu.getByLabel("Little Hen")).toBeChecked();
    await expect.poll(image).toBe(everything);

    await page.keyboard.press("Escape");
    await expect(menu).toBeHidden();

    // Typed as a player does: fill() makes other events
    const percent = page.getByRole("textbox", { name: "Scanner Effective %" });
    await percent.click();
    await page.keyboard.press("ControlOrMeta+a");
    await page.keyboard.type("1");
    // The page changes when the mouse moves on the map: it must not erase the field
    await page.mouse.move(150, 400);
    await page.mouse.move(160, 410);
    await image();
    await page.keyboard.press("Enter");
    await expect(percent).toHaveValue("2");
    await expect.poll(image).not.toBe(everything);
    await page.getByRole("button", { name: "Scanner Effective %" }).click();
    await page.getByRole("button", { name: "100%" }).click();
    await expect(percent).toHaveValue("100");
    await expect.poll(image).toBe(everything);
  });
}
