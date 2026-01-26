# Anthropic Models Reference

Fetched from Anthropic API on 2026-01-26.

| Model ID | Display Name | Created |
|----------|-------------|---------|
| `claude-opus-4-5-20251101` | Claude Opus 4.5 | 2025-11-24 |
| `claude-haiku-4-5-20251001` | Claude Haiku 4.5 | 2025-10-15 |
| `claude-sonnet-4-5-20250929` | Claude Sonnet 4.5 | 2025-09-29 |
| `claude-opus-4-1-20250805` | Claude Opus 4.1 | 2025-08-05 |
| `claude-opus-4-20250514` | Claude Opus 4 | 2025-05-22 |
| `claude-sonnet-4-20250514` | Claude Sonnet 4 | 2025-05-22 |
| `claude-3-7-sonnet-20250219` | Claude Sonnet 3.7 | 2025-02-24 |
| `claude-3-5-haiku-20241022` | Claude Haiku 3.5 | 2024-10-22 |
| `claude-3-haiku-20240307` | Claude Haiku 3 | 2024-03-07 |

## Currently Configured in Lilbots

| Lilbots Model Key | API Model ID | Notes |
|-------------------|-------------|-------|
| `anthropic/claude-3-5-haiku-20241022` | `claude-3-5-haiku-20241022` | Fast, cheap |
| `anthropic/claude-sonnet-4-20250514` | `claude-sonnet-4-20250514` | Balanced |
| `anthropic/claude-opus-4-20250514` | `claude-opus-4-20250514` | Most capable |

To add more models, add entries to `@model_info` and `@models` in `agent.ex`,
and `@pricing` in `cost_tracker.ex`. The `anthropic/` prefix triggers automatic
routing to the Anthropic provider in `llm.ex`.
