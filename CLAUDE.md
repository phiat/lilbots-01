# Claude Instructions for Lilbots

## Development Commands

**Always use the Makefile for common operations. Never write raw bash commands for these tasks.**

```bash
make help          # Show all commands
make server-log    # Start server with logging (background)
make restart-log   # Restart with fresh logs
make logs          # Tail server logs
make stop          # Stop server
make status        # Check server status
make test-e2e      # Run Playwright tests
```

## Key Files

- `lib/lilbots/agent.ex` - Agent GenServer
- `lib/lilbots/agent_supervisor.ex` - DynamicSupervisor for agents
- `lib/lilbots_web/live/dashboard_live.ex` - Main LiveView UI
- `e2e/golden-path.spec.ts` - Playwright e2e tests

## Notes

- Agents use `restart: :temporary` so they don't respawn when stopped
- Sequential IDs (a001, a002...) for stable ordering
- Logs go to `/tmp/lilbots.log` when using `make server-log` or `make restart-log`
- 4 agents spawn on startup with `groq/compound-mini` as default model
- Dynamic date context injected into all system prompts at chat time
- Chat logs include full system prompt in `metadata.full_system_prompt`
- Chat logs stored in `priv/logs/chats/`
