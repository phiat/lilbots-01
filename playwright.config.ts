import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './e2e',
  fullyParallel: false, // Run tests sequentially for stateful app
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: 1,
  reporter: 'html',

  use: {
    baseURL: 'http://localhost:4002', // Separate test server port
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
    video: 'off',
    headless: true, // Always run headless, use Playwright's bundled browser
  },

  projects: [
    {
      name: 'chromium',
      use: {
        ...devices['Desktop Chrome'],
        // Use Playwright's bundled Chromium, not system Chrome
        channel: undefined,
      },
    },
  ],

  // Start a separate Phoenix server on port 4002 for isolated testing
  webServer: {
    command: 'set -a && . ./.env && set +a && PORT=4002 LILBOTS_AGENT_COUNT=0 mix phx.server',
    url: 'http://localhost:4002',
    reuseExistingServer: false, // Always start fresh server
    timeout: 180 * 1000, // 3 minutes for first compile
    stdout: 'pipe',
    stderr: 'pipe',
  },
});
