import { defineConfig, devices } from "@playwright/test";

const port = 4173;

export default defineConfig({
  testDir: "tests/e2e",
  outputDir: "build/playwright",
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  use: { actionTimeout: 8000, baseURL: `http://127.0.0.1:${port}` },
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
