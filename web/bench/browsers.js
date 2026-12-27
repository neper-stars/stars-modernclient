// Runs the benchmark of the map in the browsers of Playwright, one after the other: they would
// slow each other down. usage: node browsers.js URL
//
// Without a window, these browsers usually draw without the graphics card: real ones are faster.
// For WebKit, see webkitgtk.py.
import { chromium, firefox } from "@playwright/test";

const url = process.argv[2];
for (const type of [chromium, firefox]) {
  const browser = await type.launch();
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  await page.goto(url);
  console.log(`${type.name()} ${browser.version()}`);
  console.log(await page.locator("#results").textContent({ timeout: 90_000 }));
  await browser.close();
}
