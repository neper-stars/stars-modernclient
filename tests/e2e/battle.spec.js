import { test, expect } from "@playwright/test";
import { openTurn } from "./turn.js";

// The texts are those of the screenshots of the original in testdata/scenario-message/event/battle of houston.

const lines = async (section) => (await section.innerText()).split("\n").map((line) => line.trim()).filter(Boolean);

const parts = (page) => {
  const dialog = page.getByRole("dialog", { name: "Battle VCR" });
  return {
    dialog,
    phase: dialog.getByRole("region", { name: "Phase" }),
    selection: dialog.getByRole("region", { name: "Selection" }),
    press: (name, options) => dialog.getByRole("button", { name, exact: true }).click(options),
  };
};

test("a battle, from its message", async ({ page }) => {
  await openTurn(page, "battle/game.xy", "battle/game.m1");
  const pane = page.getByRole("region", { name: "Messages" });
  while (!(await pane.getByText(/battle took place|a battle/i).count())) {
    const count = pane.getByText(/^Messages: \d+ of/);
    const before = await count.innerText();
    await pane.getByRole("button", { name: "Next" }).click();
    await expect(count).not.toHaveText(before);
  }
  await expect(pane.getByRole("button", { name: "View" })).toBeHidden();
  await pane.getByRole("button", { name: "Goto" }).click();
  await expect(page.getByRole("complementary").getByRole("button", { name: "Redmond" })).toBeVisible();
  await pane.getByRole("button", { name: "View" }).click();

  const { dialog, phase, selection, press } = parts(page);
  await expect(phase).toContainText("Phase 1 of 68");
  await expect(phase).toContainText("Round 1 of 16");
  await expect(dialog.getByRole("button", { name: "previous", exact: true })).toBeDisabled();
  await press("next", { modifiers: ["Shift"] });
  await press("next", { modifiers: ["Shift"] });
  await press("next");
  await press("next");
  await expect(phase).toContainText("Phase 23 of 68");
  expect(await lines(phase)).toEqual([
    "Phase 23 of 68", "Round 3 of 16", "Playback Speed: 2", "−", "+", "The Hobbits", "Armed Probe", "attacks the Halflings", "Armed Probe",
    "at (5, 6), doing", "12 damage to armor,", "destroying 1 ship.",
  ]);
  expect(await lines(selection)).toEqual([
    "Selection: (4, 6)", "The Hobbits", "Armed Probe", "Initiative: 10", "Movement: 1", "Armor: 16", "Damage: 1@20%", "Shields: (none)",
    "Tactic: Maximize damage ratio", "Primary Target: Armed Ships", "Secondary Target: Any", "?",
  ]);

  // The one that is destroyed is there until the next phase
  const square = dialog.getByRole("button", { name: /^\(5, 6\)/ });
  await expect(square).toHaveAccessibleName("(5, 6), Halflings Armed Probe * 1 (-1)");
  await square.click();
  await expect(selection).toContainText("<Dead>");
  await press("next");
  await expect(square).toHaveAccessibleName("(5, 6)");

  await page.keyboard.press("Home");
  await expect(phase).toContainText("Phase 1 of 68");
  await page.keyboard.press("End");
  await expect(phase).toContainText("Phase 68 of 68");
  await expect(dialog.getByRole("button", { name: "next", exact: true })).toBeDisabled();
  await page.keyboard.press("ArrowLeft");
  await expect(phase).toContainText("Phase 67 of 68");
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();

  // Another message, and the button is the first one again
  await pane.getByRole("button", { name: "Prev" }).click();
  await pane.getByRole("button", { name: "Next" }).click();
  await expect(pane.getByRole("button", { name: "Goto" })).toBeVisible();
});

test("a battle plays, from the report", async ({ page }) => {
  await openTurn(page, "battle-shields/game.xy", "battle-shields/game.m1");
  await page.getByRole("button", { name: "Battles", exact: true }).click();
  await page.getByRole("row", { name: "Redmond" }).getByRole("button", { name: "View" }).click();
  const { dialog, phase, selection, press } = parts(page);

  // The two transports are on the same square
  await press("next");
  await dialog.getByRole("button", { name: /^\(1, 4\)/ }).click();
  await expect(selection).toContainText("Tactic: Disengage in 7 moves.");
  await selection.getByRole("button", { name: "Hobbits Long Range Scout * 1" }).click();
  await expect(selection).toContainText("Movement: 1");
  await expect(selection).toContainText("Armor: 20");

  for (let i = 0; i < 3; i++) await press("Faster");
  await expect(phase).toContainText("Playback Speed: 5");
  await expect(dialog.getByRole("button", { name: "Faster" })).toBeDisabled();
  await press("play");
  await expect(dialog.getByRole("button", { name: "pause" })).toBeVisible();
  await expect(phase).toContainText("Phase 61 of 61", { timeout: 20000 });
  await expect(dialog.getByRole("button", { name: "play" })).toBeDisabled();
  expect((await lines(phase)).slice(5)).toEqual([
    "The Hobbits", "Cruiser", "attacks the Halflings", "Stalwart Defender", "at (7, 4), doing", "1 damage to armor,", "destroying 1 ship.",
  ]);
  await expect(selection).toContainText("Damage: 1@2%");
  await press("Ship Design");
  await expect(dialog.getByText("Alpha Torpedo")).toBeVisible();
  await press("Done");
  await expect(dialog).toBeHidden();

  // The speed is a setting
  await page.getByRole("row", { name: "Redmond" }).getByRole("button", { name: "View" }).click();
  await expect(phase).toContainText("Playback Speed: 5");
});
