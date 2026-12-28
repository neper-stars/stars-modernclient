import { expect, test } from "@playwright/test";

const file = (name) => new URL(`../../testdata/${name}`, import.meta.url).pathname;

async function open(page) {
  await page.goto("/");
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open..." }).click();
  await (await chooser).setFiles([file("map/game.xy"), file("map/game.m1")]);
  const map = page.locator("#map[data-scale]");
  await map.waitFor();
  const click = async (x, y) => {
    const [scale, left, top] = await Promise.all(["scale", "x", "y"].map(async (name) => Number(await map.getAttribute(`data-${name}`))));
    await map.click({ position: { x: left + x * scale, y: top - y * scale } });
  };
  const pane = page.getByRole("region", { name: "Command pane" });
  const value = (name) => pane.locator("dt", { hasText: name }).locator("xpath=following-sibling::dd[1]");
  return { click, pane, value, summary: page.getByRole("complementary") };
}

test("the second click gives the orders", async ({ page }) => {
  const { click, pane, summary, value } = await open(page);
  const title = (part, name) => expect(part.getByRole("heading", { level: 2 })).toHaveText(name);
  // The first planet of the player, until another object is chosen
  await title(pane, "Status");
  await click(1289, 1239);
  await title(summary, "Gates (HW)");
  await title(pane, "Status");
  await click(1289, 1239);
  await title(pane, "Gates");
  await expect(value("Defenses")).toHaveText(/ of /);
  await click(1289, 1239);
  await title(pane, "Santa Maria #12");
  await expect(pane.getByText("Orbiting Gates")).toBeVisible();
  await expect(value("Est. Range")).toHaveText("625 l.y.");
  // Not what the others have
  await click(1150, 1176);
  await click(1150, 1176);
  await title(pane, "Santa Maria #12");
  await pane.getByRole("group", { name: "Orbiting Gates" }).getByRole("button", { name: "Goto" }).click();
  await title(pane, "Gates");
});

test("the waypoints of a fleet", async ({ page }) => {
  const { pane, value } = await open(page);
  await page.getByRole("button", { name: "Fleets", exact: true }).click();
  await page.getByRole("button", { name: "Medium Freighter #2" }).click();
  await expect(value("Next Way Pt")).toHaveText("Status");
  await expect(value("Travel Time")).toHaveText("1 year");
  await expect(pane.getByText("22mg")).toBeVisible();
  await expect(pane.getByRole("combobox", { name: "Waypoint Task" })).toHaveValue("(no task here)");
  await expect(pane.getByText("79 of 450mg")).toBeVisible();
  await pane.getByRole("button", { name: "Gates" }).click();
  await expect(value("Coming From")).toHaveText("Status");
  await expect(value("Travel Time")).toHaveText("9 years");
  await expect(pane.getByText("417mg")).toBeVisible();
  await expect(pane.getByRole("combobox", { name: "Waypoint Task" })).toHaveValue("Transport");
  await expect(pane.getByRole("combobox", { name: "Colonists" })).toHaveValue("Load All Available");
  // Another fleet starts from where it is
  await pane.getByRole("button", { name: "Next" }).click();
  await expect(pane.getByRole("button", { pressed: true })).toHaveCount(1);
  await expect(value("Coming From")).toBeHidden();
});
