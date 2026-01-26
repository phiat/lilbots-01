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

## All Models Configured in Lilbots

All 9 API models are supported. The `anthropic/` prefix triggers automatic
routing to the Anthropic provider in `llm.ex`.

| Lilbots Model Key | Display Name | Input $/1M | Output $/1M |
|-------------------|-------------|-----------|------------|
| `anthropic/claude-opus-4-5-20251101` | Opus 4.5 | $5.00 | $25.00 |
| `anthropic/claude-sonnet-4-5-20250929` | Sonnet 4.5 | $3.00 | $15.00 |
| `anthropic/claude-haiku-4-5-20251001` | Haiku 4.5 | $1.00 | $5.00 |
| `anthropic/claude-opus-4-1-20250805` | Opus 4.1 | $15.00 | $75.00 |
| `anthropic/claude-opus-4-20250514` | Opus 4 | $15.00 | $75.00 |
| `anthropic/claude-sonnet-4-20250514` | Sonnet 4 | $3.00 | $15.00 |
| `anthropic/claude-3-7-sonnet-20250219` | Sonnet 3.7 | $3.00 | $15.00 |
| `anthropic/claude-3-5-haiku-20241022` | Haiku 3.5 | $0.80 | $4.00 |
| `anthropic/claude-3-haiku-20240307` | Haiku 3 | $0.25 | $1.25 |

To update models, edit `@model_info` and `@models` in `agent.ex`,
and `@pricing` in `cost_tracker.ex`.
