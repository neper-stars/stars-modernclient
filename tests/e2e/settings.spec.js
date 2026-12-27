import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page, folder) {
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file(`${folder}/game.xy`), file(`${folder}/game.m1`)]);
  await page.locator("#map canvas").waitFor();
}

test("the settings are there next time, but the designs only for the same game", async ({ page }) => {
  const pressed = (name) => expect(page.getByRole("button", { name, exact: true }));
  await page.goto("/");
  await open(page, "map");
  await page.keyboard.press("Digit4");
  await page.getByRole("button", { name: "Planet Names Overlay" }).click();
  await page.getByRole("button", { name: "Design Filter Menu" }).click();
  await page.getByLabel("Santa Maria").check();

  await page.reload();
  await open(page, "map");
  await pressed("Planet Value View").toHaveAttribute("aria-pressed", "true");
  await pressed("Planet Names Overlay").toHaveAttribute("aria-pressed", "false");
  await pressed("Ship Design Filter").toHaveAttribute("aria-pressed", "true");

  await open(page, "objects");
  await pressed("Planet Value View").toHaveAttribute("aria-pressed", "true");
  await pressed("Ship Design Filter").toHaveAttribute("aria-pressed", "false");
});

test("damaged settings, or no storage, do not stop the client", async ({ page }) => {
  await page.addInitScript(() => localStorage.setItem("stars-modernclient.settings", "{damaged"));
  await page.goto("/");
  await open(page, "map");
  await expect(page.getByRole("button", { name: "Normal View" })).toHaveAttribute("aria-pressed", "true");

  await page.addInitScript(() =>
    Object.defineProperty(window, "localStorage", {
      get() {
        throw new Error("refused");
      },
    }),
  );
  await page.reload();
  await open(page, "map");
  await page.keyboard.press("Digit4");
  await expect(page.getByRole("button", { name: "Planet Value View" })).toHaveAttribute("aria-pressed", "true");
});

test("a game opens at the place where its map was left", async ({ page }) => {
  const map = page.locator("#map[data-scale]");
  const place = async () => {
    await map.waitFor();
    return map.evaluate(({ dataset }) => [dataset.scale, dataset.x, dataset.y].map((value) => Number(Number(value).toFixed(3))));
  };
  // It is saved when the movement stops
  const saved = () => page.evaluate(() => JSON.parse(localStorage.getItem("stars-modernclient.settings"))?.games[0].place ?? null);
  await page.goto("/");
  await open(page, "map");
  const whole = await place();
  for (let i = 0; i < 3; i++) await page.keyboard.press("+");
  await page.keyboard.press("Shift+ArrowLeft");
  await expect.poll(place).not.toEqual(whole);
  // Where the saved place is on the screen: in the middle once the last movement is saved
  const { width } = await map.boundingBox();
  const middle = async () => {
    const { x } = (await saved()) ?? { x: 0 };
    return map.evaluate(({ dataset }, x) => Number(dataset.x) + x * Number(dataset.scale), x);
  };
  await expect.poll(middle).toBeCloseTo(width / 2, 1);
  const left = await place();
  expect(left).not.toEqual(whole);

  await page.reload();
  await open(page, "map");
  expect(await place()).toEqual(left);

  // Another game has its own place
  await open(page, "objects");
  await expect(page.getByRole("heading", { level: 1 })).not.toContainText("Minefield01");
  await expect.poll(place).not.toEqual(left);
  await open(page, "map");
  await expect.poll(place).toEqual(left);

  // The whole map is still whole in another window
  await page.getByRole("button", { name: "Show the whole map" }).click();
  await expect.poll(saved).toBe(null);
  await page.setViewportSize({ width: 700, height: 500 });
  await page.reload();
  await open(page, "map");
  expect((await place())[0]).toBeLessThan(whole[0]);
});
