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
make check         # Run all checks (format + credo + compile warnings + test)
make format        # Format Elixir code
make credo         # Run credo strict
make dialyzer      # Run Dialyzer static analysis
make deps-outdated # Check for outdated dependencies
make debate        # Run CLI debate
make telephone     # Run CLI telephone game
make trivia        # Run CLI trivia game
```

## Key Files

### Core
- `lib/lilbots/agent.ex` - Agent GenServer (chat, streaming, connections)
- `lib/lilbots/agent_supervisor.ex` - DynamicSupervisor for agent lifecycle
- `lib/lilbots/cost_tracker.ex` - Real-time LLM cost tracking (ETS)
- `lib/lilbots/orchestrator.ex` - Multi-agent coordination
- `lib/lilbots/presets.ex` - 78 agent personality presets (5 categories)

### LLM Providers
- `lib/lilbots/llm.ex` - LLM client with provider routing (Groq/Anthropic/Gemini)
- `lib/lilbots/llm/anthropic.ex` - Anthropic Messages API provider
- `lib/lilbots/llm/gemini.ex` - Google Gemini API provider
- `lib/lilbots/llm/behaviour.ex` - Provider behaviour contract + shared helpers (web_search_limit_reached?)
- `lib/lilbots/llm/tool_loop.ex` - Recursive tool-use loop for LLM calls
- `lib/lilbots/llm/sse_parser.ex` - SSE parser (OpenAI-compatible / Groq)
- `lib/lilbots/llm/sse_parser_anthropic.ex` - SSE parser (Anthropic format)
- `lib/lilbots/llm/sse_parser_gemini.ex` - SSE parser (Gemini format)

### Tools
- `lib/lilbots/tools/executor.ex` - Tool execution with result logging
- `lib/lilbots/tools/registry.ex` - Tool registration and lookup
- `lib/lilbots/tools/web_search.ex` - Brave Search API integration
- `lib/lilbots/tools/` - 19 tool modules (calculator, dice, memory, score, vote, etc.)

### Meta Presets
- `lib/lilbots/meta_presets/engine.ex` - Session state machine
- `lib/lilbots/meta_presets/topology.ex` - Agent topology and message routing
- `lib/lilbots/meta_presets/registry.ex` - Preset registration
- `lib/lilbots/meta_presets/patterns/` - 11 interaction patterns (debate, trivia, etc.)

### Web / LiveView
- `lib/lilbots_web/live/dashboard_live.ex` - Main dashboard LiveView
- `lib/lilbots_web/live/dashboard_live.html.heex` - Dashboard template
- `lib/lilbots_web/live/dashboard/fleet.ex` - Fleet management handlers
- `lib/lilbots_web/live/dashboard/shuffle.ex` - Shuffle/randomization handlers
- `lib/lilbots_web/live/dashboard/streaming.ex` - Streaming response handlers
- `lib/lilbots_web/live/dashboard/tutorial.ex` - Tutorial flow handlers
- `lib/lilbots_web/live/meta_preset_live.ex` - Meta preset session UI

### Shared Helpers
- `lib/lilbots_web/helpers/markdown.ex` - Markdown rendering with XSS sanitization (Earmark + HtmlSanitizeEx)
- `lib/lilbots_web/helpers/status_helpers.ex` - Shared agent status display helpers (status_color)
- `lib/lilbots_web/controllers/health_controller.ex` - Health check endpoint (`/health`)

### Dashboard Components (extracted from monolithic template)
- `lib/lilbots_web/components/agent_card.ex` - Agent grid cards
- `lib/lilbots_web/components/agent_config_panel.ex` - Sidebar config panel
- `lib/lilbots_web/components/new_agent_modal.ex` - Agent creation modal
- `lib/lilbots_web/components/tutorial_modal.ex` - Tutorial/mission briefing modal
- `lib/lilbots_web/components/cost_display.ex` - SVG cost badges and sparklines
- `lib/lilbots_web/components/game_boards.ex` - SVG game board rendering
- `lib/lilbots_web/components/wire.ex` - SVG wire visualization

### Tests
- `e2e/golden-path.spec.ts` - Playwright e2e tests
- `test/` - 385 unit/integration tests

## Notes

- Agents use `restart: :temporary` so they don't respawn when stopped
- Sequential IDs (a001, a002...) for stable ordering
- Logs go to `/tmp/lilbots.log` when using `make server` or `make restart`
- 4 agents spawn on startup by default (configurable via `LILBOTS_AGENT_COUNT` env var) with `openai/gpt-oss-20b` as default model
- Dynamic date context injected into all system prompts at chat time
- `.env` file auto-loaded via dotenvy (no need to source manually)
- `ANTHROPIC_API_KEY` enables Claude models (optional, warning-only if missing)
- `GEMINI_API_KEY` enables Gemini models (optional, warning-only if missing)
- `BRAVE_SEARCH_API_KEY` enables web_search tool (optional, 1 req/sec rate limit)
- `LILBOTS_AGENT_COUNT` sets startup agent count (optional, default: 4)
- Chat logs stored in `priv/logs/chats/`
- Full `mix credo --strict` compliance (0 issues) -- maintain this standard
- Dashboard UI uses extracted function components (agent_card, agent_config_panel, new_agent_modal, tutorial_modal) rather than inline template blocks
- LLM providers implement `Lilbots.LLM.Behaviour` -- add new providers under `lib/lilbots/llm/`
- Model pricing in `docs/model-pricing.md` ($ cheap < $0.30, $$ premium >= $0.30 per 1M input tokens)
