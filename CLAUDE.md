# Claude Instructions for Lilbots

## Makefile Maintenance

- Review and update Makefile to incorporate bash/cli commands and args for re-use
- Any long or messy or complicated commands that have recently run multiple times are eligible
- Check `make help` for available commands before writing raw bash

## Development Commands

**Always use the Makefile for common operations. Never write raw bash commands for these tasks.**

```bash
make help          # Show all commands
make server        # Start server (background, logs to /tmp/lilbots.log)
make server-fg     # Start server (foreground)
make restart       # Stop and start server fresh
make logs          # Tail server logs
make logs-clear    # Clear server logs
make stop          # Stop server
make status        # Check server status
make test          # Run all tests
make test-engine   # Run meta preset engine tests
make test-e2e      # Run Playwright tests
make debate        # Run CLI debate
make telephone     # Run CLI telephone game
make trivia        # Run CLI trivia game
```

## Key Files

- `lib/lilbots/agent.ex` - Agent GenServer
- `lib/lilbots/agent_supervisor.ex` - DynamicSupervisor for agents
- `lib/lilbots/llm.ex` - LLM client with provider routing (Groq/Anthropic/Gemini)
- `lib/lilbots/llm/anthropic.ex` - Anthropic Messages API provider
- `lib/lilbots/llm/gemini.ex` - Google Gemini API provider
- `lib/lilbots/tools/web_search.ex` - Brave Search API integration
- `lib/lilbots/tools/executor.ex` - Tool execution with result logging
- `lib/lilbots_web/live/dashboard_live.ex` - Main LiveView UI
- `lib/lilbots/meta_presets/engine.ex` - Meta preset state machine
- `e2e/golden-path.spec.ts` - Playwright e2e tests

## Notes

- Agents use `restart: :temporary` so they don't respawn when stopped
- Sequential IDs (a001, a002...) for stable ordering
- Logs go to `/tmp/lilbots.log` when using `make server` or `make restart`
- 4 agents spawn on startup with `openai/gpt-oss-20b` as default model
- Dynamic date context injected into all system prompts at chat time
- `.env` file auto-loaded via dotenvy (no need to source manually)
- `ANTHROPIC_API_KEY` enables Claude models (optional, warning-only if missing)
- `GEMINI_API_KEY` enables Gemini models (optional, warning-only if missing)
- `BRAVE_SEARCH_API_KEY` enables web_search tool (optional, 1 req/sec rate limit)
- Chat logs stored in `priv/logs/chats/`
