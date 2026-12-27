import { defineConfig, devices } from "@playwright/test";

const port = 4173;

export default defineConfig({
  testDir: "tests/e2e",
  outputDir: "build/playwright",
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  // Long: a computer that does other things too is slow to draw the map, above all in WebKit
  timeout: 90000,
  expect: { timeout: 20000 },
  use: { actionTimeout: 20000, baseURL: `http://127.0.0.1:${port}` },
  projects: [
    { name: "chromium", use: devices["Desktop Chrome"] },
    { name: "firefox", use: devices["Desktop Firefox"] },
    { name: "webkit", use: devices["Desktop Safari"] },
  ],
  webServer: {
    command: `node tools/serve.js dist ${port}`,
    port,
    reuseExistingServer: false,
  },
});
