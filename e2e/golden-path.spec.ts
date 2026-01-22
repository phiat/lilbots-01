import { test, expect, Page } from '@playwright/test';

/**
 * Golden Path E2E Test for Lilbots
 *
 * Tests the complete user journey:
 * 1. Dashboard loads correctly
 * 2. Create agents (quick spawn + custom config)
 * 3. Select and configure an agent
 * 4. Run a broadcast step
 * 5. Verify results display with markdown
 * 6. Check conversation history expand/collapse
 * 7. Navigate to meta presets
 * 8. Clean up with purge all
 */

test.describe('Lilbots Golden Path', () => {
  test.beforeEach(async ({ page }) => {
    // Start fresh - navigate to dashboard
    await page.goto('/');
    await expect(page.locator('h1')).toContainText('LILBOTS');

    // Clear any existing agents for clean slate
    const purgeButton = page.locator('button:has-text("PURGE ALL")');
    if (await purgeButton.isEnabled()) {
      await purgeButton.click();
      // Wait for agents to be removed
      await expect(page.locator('text=NO UNITS DEPLOYED')).toBeVisible({ timeout: 5000 });
    }
  });

  test('dashboard loads with correct elements', async ({ page }) => {
    // Header elements
    await expect(page.locator('h1')).toContainText('LILBOTS');
    await expect(page.locator('text=MULTI-AGENT CONTROL SYSTEM')).toBeVisible();

    // Status bar
    await expect(page.locator('text=Units Online')).toBeVisible();
    await expect(page.locator('[data-tutorial="status-bar"]')).toBeVisible();

    // Control buttons
    await expect(page.locator('button:has-text("QUICK SPAWN")')).toBeVisible();
    await expect(page.locator('button:has-text("CONFIG NEW")')).toBeVisible();
    await expect(page.locator('a:has-text("META PRESETS")')).toBeVisible();

    // Help button
    await expect(page.locator('button:has-text("HELP")')).toBeVisible();

    // Empty state
    await expect(page.locator('text=NO UNITS DEPLOYED')).toBeVisible();
  });

  test('quick spawn creates an agent', async ({ page }) => {
    // Click quick spawn
    await page.locator('button:has-text("QUICK SPAWN")').click();

    // Wait for agent card to appear
    await expect(page.locator('[data-tutorial="agent-grid"] .neo-panel')).toBeVisible({ timeout: 5000 });

    // Verify agent count updated
    await expect(page.locator('text=01/10')).toBeVisible();

    // Verify agent card has required elements
    const agentCard = page.locator('[data-tutorial="agent-grid"] .neo-panel').first();
    await expect(agentCard.locator('.status-indicator')).toBeVisible();
    await expect(agentCard.locator('text=groq/')).toBeVisible(); // Model name contains groq/
  });

  test('config new creates a custom agent', async ({ page }) => {
    // Open config form
    await page.locator('button:has-text("CONFIG NEW")').click();
    await expect(page.locator('text=INITIALIZE NEW UNIT')).toBeVisible();

    // Fill out the form
    await page.locator('input[name="agent[name]"]').fill('TestBot-001');
    await page.locator('textarea[name="agent[system_prompt]"]').fill('You are a helpful test assistant.');

    // Adjust temperature
    await page.locator('input[name="agent[temperature]"]').fill('0.5');

    // Deploy
    await page.locator('button:has-text("DEPLOY UNIT")').click();

    // Verify agent created with correct name
    await expect(page.locator('text=TestBot-001')).toBeVisible({ timeout: 5000 });
  });

  test('select agent and edit configuration', async ({ page }) => {
    // Create an agent first
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('[data-tutorial="agent-grid"] .neo-panel')).toBeVisible({ timeout: 5000 });

    // Click on the agent card to select it
    await page.locator('[data-tutorial="agent-grid"] .neo-panel').first().click();

    // Verify config panel opens
    await expect(page.locator('text=UNIT CONFIG')).toBeVisible();
    await expect(page.locator('[data-tutorial="config-panel"]')).toBeVisible();

    // Edit the name
    const nameInput = page.locator('[data-tutorial="config-panel"] input[name="agent[name]"]');
    await nameInput.clear();
    await nameInput.fill('RenamedBot');

    // Trigger the change (blur)
    await nameInput.blur();

    // Verify name updated on card
    await expect(page.locator('[data-tutorial="agent-grid"]').locator('text=RenamedBot')).toBeVisible({ timeout: 3000 });

    // Edit system prompt
    const promptTextarea = page.locator('[data-tutorial="config-panel"] textarea[name="agent[system_prompt]"]');
    await promptTextarea.fill('You are a renamed test bot.');
    await promptTextarea.blur();

    // Close config panel
    await page.locator('[data-tutorial="config-panel"] button[aria-label="Close agent configuration panel"]').click();
    await expect(page.locator('[data-tutorial="config-panel"]')).not.toBeVisible();
  });

  test('run broadcast step and verify results', async ({ page }) => {
    // Create two agents
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=01/10')).toBeVisible({ timeout: 5000 });

    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=02/10')).toBeVisible({ timeout: 5000 });

    // Enter a broadcast message
    const messageInput = page.locator('[data-tutorial="broadcast-panel"] textarea[name="message"]');
    await messageInput.fill('Say "Hello from test" in exactly those words.');

    // Execute step
    await page.locator('button:has-text("EXECUTE STEP")').click();

    // Wait for processing indicator
    await expect(page.locator('text=PROCESSING...')).toBeVisible({ timeout: 5000 });

    // Wait for results (longer timeout for API calls)
    await expect(page.locator('[data-tutorial="results-panel"]')).toBeVisible({ timeout: 60000 });

    // Verify results panel has responses
    await expect(page.locator('[data-tutorial="results-panel"]').locator('text=RESULTS PANEL')).toBeVisible();
    await expect(page.locator('text=2 RESPONSES')).toBeVisible();

    // Verify command executed shows
    await expect(page.locator('text=COMMAND EXECUTED')).toBeVisible();

    // Verify copy buttons exist
    await expect(page.locator('button:has-text("COPY")')).toHaveCount(2);

    // Clear results
    await page.locator('button:has-text("CLEAR RESULTS")').click();
    await expect(page.locator('[data-tutorial="results-panel"]')).not.toBeVisible();
  });

  test('conversation history displays and can be viewed', async ({ page }) => {
    // Create an agent
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('[data-tutorial="agent-grid"] .neo-panel')).toBeVisible({ timeout: 5000 });

    // Send a message to create history
    const messageInput = page.locator('[data-tutorial="broadcast-panel"] textarea[name="message"]');
    await messageInput.fill('Respond with just the word "test"');
    await page.locator('button:has-text("EXECUTE STEP")').click();

    // Wait for response
    await expect(page.locator('[data-tutorial="results-panel"]')).toBeVisible({ timeout: 60000 });

    // Select the agent to view config
    await page.locator('[data-tutorial="agent-grid"] .neo-panel').first().click();
    await expect(page.locator('[data-tutorial="config-panel"]')).toBeVisible();

    // Verify conversation history section appears
    await expect(page.locator('text=COMMS LOG')).toBeVisible();

    // Should show at least 2 messages (user + assistant)
    await expect(page.locator('[data-tutorial="config-panel"]').locator('text=> INPUT')).toBeVisible();
    await expect(page.locator('[data-tutorial="config-panel"]').locator('text=< OUTPUT')).toBeVisible();

    // Test copy button in history
    const copyButtons = page.locator('[data-tutorial="config-panel"] button:has-text("[COPY]")');
    await expect(copyButtons.first()).toBeVisible();
  });

  test('clear history works', async ({ page }) => {
    // Create an agent and send a message
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('[data-tutorial="agent-grid"] .neo-panel')).toBeVisible({ timeout: 5000 });

    const messageInput = page.locator('[data-tutorial="broadcast-panel"] textarea[name="message"]');
    await messageInput.fill('Say hi');
    await page.locator('button:has-text("EXECUTE STEP")').click();
    await expect(page.locator('[data-tutorial="results-panel"]')).toBeVisible({ timeout: 60000 });

    // Select agent
    await page.locator('[data-tutorial="agent-grid"] .neo-panel').first().click();
    await expect(page.locator('text=COMMS LOG')).toBeVisible();

    // Clear history
    await page.locator('button:has-text("CLEAR MEMORY BUFFER")').click();

    // History should be gone
    await expect(page.locator('text=COMMS LOG')).not.toBeVisible({ timeout: 3000 });
  });

  test('navigate to meta presets page', async ({ page }) => {
    // Click meta presets link
    await page.locator('a:has-text("META PRESETS")').click();

    // Verify we're on the meta presets page
    await expect(page).toHaveURL('/meta');
    await expect(page.locator('h1:has-text("META PRESETS")')).toBeVisible();

    // Verify page elements
    await expect(page.locator('text=SELECT PATTERN')).toBeVisible();
    await expect(page.locator('text=ASSIGN ROLES')).toBeVisible();
    await expect(page.locator('text=SESSION')).toBeVisible();

    // Verify presets are listed (debate and telephone)
    await expect(page.locator('text=Debate')).toBeVisible();
    await expect(page.locator('text=Telephone')).toBeVisible();

    // Navigate back to dashboard
    await page.locator('a:has-text("DASHBOARD")').click();
    await expect(page).toHaveURL('/');
  });

  test('select meta preset and assign roles', async ({ page }) => {
    // First create some agents on dashboard
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=01/10')).toBeVisible({ timeout: 5000 });
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=02/10')).toBeVisible({ timeout: 5000 });

    // Go to meta presets
    await page.locator('a:has-text("META PRESETS")').click();
    await expect(page).toHaveURL('/meta');

    // Select Telephone preset (simpler - only needs 2 agents)
    await page.locator('button:has-text("Telephone")').click();

    // Verify role assignment section updates
    await expect(page.locator('text=ASSIGN ROLES')).toBeVisible();
    await expect(page.locator('text=Select a pattern to begin')).not.toBeVisible();

    // Assign agents to roles using dropdowns
    const roleSelects = page.locator('select[name^="role_"]');
    const selectCount = await roleSelects.count();
    expect(selectCount).toBeGreaterThan(0);
  });

  test('tutorial modal opens and navigates', async ({ page }) => {
    // Open tutorial
    await page.locator('button:has-text("HELP")').click();

    // Verify tutorial modal
    await expect(page.locator('text=MISSION BRIEFING')).toBeVisible();
    await expect(page.locator('text=WELCOME TO LILBOTS')).toBeVisible();

    // Navigate forward
    await page.locator('button:has-text("NEXT")').click();
    await expect(page.locator('text=SYSTEM STATUS BAR')).toBeVisible();

    // Navigate back
    await page.locator('button:has-text("BACK")').click();
    await expect(page.locator('text=WELCOME TO LILBOTS')).toBeVisible();

    // Skip tutorial
    await page.locator('button:has-text("SKIP TUTORIAL")').click();
    await expect(page.locator('text=MISSION BRIEFING')).not.toBeVisible();
  });

  test('purge all removes all agents', async ({ page }) => {
    // Create multiple agents
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=01/10')).toBeVisible({ timeout: 5000 });
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=02/10')).toBeVisible({ timeout: 5000 });
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('text=03/10')).toBeVisible({ timeout: 5000 });

    // Purge all
    await page.locator('button:has-text("PURGE ALL")').click();

    // Verify all agents removed
    await expect(page.locator('text=NO UNITS DEPLOYED')).toBeVisible({ timeout: 5000 });
    await expect(page.locator('text=00/10')).toBeVisible();
  });

  test('agent group assignment works', async ({ page }) => {
    // Create an agent
    await page.locator('button:has-text("QUICK SPAWN")').click();
    await expect(page.locator('[data-tutorial="agent-grid"] .neo-panel')).toBeVisible({ timeout: 5000 });

    // Select the agent
    await page.locator('[data-tutorial="agent-grid"] .neo-panel').first().click();
    await expect(page.locator('[data-tutorial="config-panel"]')).toBeVisible();

    // Find and use the group selector
    const groupSelect = page.locator('[data-tutorial="config-panel"] select[name="group"]');
    await expect(groupSelect).toBeVisible();

    // Select a group (Alpha is one of the predefined groups)
    await groupSelect.selectOption('Alpha');

    // Verify group badge appears on the card
    await expect(page.locator('[data-tutorial="agent-grid"]').locator('text=Alpha')).toBeVisible({ timeout: 3000 });
  });

  test('fleet prompt can be toggled and edited', async ({ page }) => {
    // Find fleet config panel
    await expect(page.locator('text=FLEET CONFIG')).toBeVisible();

    // Toggle fleet prompt on
    const toggleButton = page.locator('button:has-text("[OFF]")').first();
    if (await toggleButton.isVisible()) {
      await toggleButton.click();
      await expect(page.locator('button:has-text("[ON]")').first()).toBeVisible();
    }

    // Edit fleet prompt
    const fleetPromptTextarea = page.locator('textarea[name="fleet_prompt"]');
    await fleetPromptTextarea.fill('You are part of the Lilbots test fleet.');
    await fleetPromptTextarea.blur();

    // Toggle off
    await page.locator('button:has-text("[ON]")').first().click();
    await expect(page.locator('button:has-text("[OFF]")').first()).toBeVisible();
  });

  test('preset selector in new agent form works', async ({ page }) => {
    // Open config form
    await page.locator('button:has-text("CONFIG NEW")').click();
    await expect(page.locator('text=INITIALIZE NEW UNIT')).toBeVisible();

    // Select a preset
    const presetSelect = page.locator('select[name="preset"]');
    await presetSelect.selectOption({ index: 1 }); // Select first actual preset

    // Verify system prompt gets populated (non-empty)
    const systemPrompt = page.locator('textarea[name="agent[system_prompt]"]');
    const promptValue = await systemPrompt.inputValue();
    expect(promptValue.length).toBeGreaterThan(0);

    // Close form
    await page.locator('button:has-text("ABORT")').click();
    await expect(page.locator('text=INITIALIZE NEW UNIT')).not.toBeVisible();
  });
});

// Helper function to wait for agent to be created
async function waitForAgentCount(page: Page, count: number) {
  const countText = count.toString().padStart(2, '0') + '/10';
  await expect(page.locator(`text=${countText}`)).toBeVisible({ timeout: 5000 });
}
