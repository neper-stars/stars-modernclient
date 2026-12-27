import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page, folder) {
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a turn" }).click();
  await (await chooser).setFiles([file(`${folder}/game.xy`), file(`${folder}/game.m1`)]);
  await page.locator("#map canvas").waitFor();
}

test("the settings are there next time, but the designs only for the same game", async ({ page }) => {
  const pressed = (name) => expect(page.getByRole("button", { name, exact: true }));
  await page.goto("/");
  await open(page, "map");
  await page.keyboard.press("Digit4");
  await page.getByRole("button", { name: "Names", exact: true }).click();
  await page.getByRole("button", { name: "Choose your designs" }).click();
  await page.getByLabel("Santa Maria").check();

  await page.reload();
  await open(page, "map");
  await pressed("Value").toHaveAttribute("aria-pressed", "true");
  await pressed("Names").toHaveAttribute("aria-pressed", "false");
  await pressed("My ships").toHaveAttribute("aria-pressed", "true");

  await open(page, "objects");
  await pressed("Value").toHaveAttribute("aria-pressed", "true");
  await pressed("My ships").toHaveAttribute("aria-pressed", "false");
});

test("damaged settings, or no storage, do not stop the client", async ({ page }) => {
  await page.addInitScript(() => localStorage.setItem("stars-modernclient.settings", "{damaged"));
  await page.goto("/");
  await open(page, "map");
  await expect(page.getByRole("button", { name: "Normal", exact: true })).toHaveAttribute("aria-pressed", "true");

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
  await expect(page.getByRole("button", { name: "Value", exact: true })).toHaveAttribute("aria-pressed", "true");
});
