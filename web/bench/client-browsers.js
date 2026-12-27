// Measures the client in the browsers of Playwright, one after the other: they would slow each other down.
// The third run slows the processor down 6 times, as a stand-in for a phone.
// usage: node client-browsers.js URL MAP.xy TURN.m1
import { chromium, firefox } from "@playwright/test";

const [url, ...files] = process.argv.slice(2);
const script = new URL("client.js", import.meta.url).pathname;
for (const [type, slowdown] of [[chromium, 1], [firefox, 1], [chromium, 6]]) {
  const browser = await type.launch();
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  await page.goto(url);
  if (slowdown > 1) await (await page.context().newCDPSession(page)).send("Emulation.setCPUThrottlingRate", { rate: slowdown });
  const chooser = page.waitForEvent("filechooser");
  await page.getByRole("button", { name: "Open a turn" }).click();
  const start = performance.now();
  await (await chooser).setFiles(files);
  await page.locator("#map canvas").waitFor();
  const opened = performance.now() - start;
  console.log(`${type.name()} ${browser.version()}${slowdown > 1 ? `, ${slowdown} times slower` : ""}: ${(await page.locator("aside").innerText()).split("\n").filter(Boolean).slice(0, 3).join(", ")}`);
  console.log(`opened in ${opened.toFixed(0)} ms`);
  await page.addScriptTag({ path: script });
  await page.waitForFunction(() => document.title === "done", null, { timeout: 90_000 });
  console.log(await page.evaluate(() => window.report));
  await browser.close();
}
