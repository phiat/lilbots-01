# Model Pricing

Pricing per 1M tokens. Source: `lib/lilbots/cost_tracker.ex`

## Price Table (sorted by input cost)

| Model | Input | Output | Tier | Provider |
|-------|-------|--------|------|----------|
| `groq/compound-mini` | $0.04 | $0.04 | $ | Groq |
| `groq/compound` | $0.04 | $0.04 | $ | Groq |
| `llama-3.1-8b-instant` | $0.05 | $0.08 | $ | Groq |
| `gemini/gemini-2.0-flash-lite` | $0.075 | $0.30 | $ | Gemini |
| `openai/gpt-oss-20b` | $0.10 | $0.30 | $ | Groq |
| `gemini/gemini-2.0-flash` | $0.10 | $0.40 | $ | Gemini |
| `meta-llama/llama-4-scout-17b-16e-instruct` | $0.11 | $0.34 | $ | Groq |
| `qwen/qwen3-32b` | $0.20 | $0.50 | $ | Groq |
| `anthropic/claude-3-haiku-20240307` | $0.25 | $1.25 | $ | Anthropic |
| `openai/gpt-oss-120b` | $0.30 | $1.20 | $$ | Groq |
| `gemini/gemini-2.5-flash` | $0.30 | $2.50 | $$ | Gemini |
| `meta-llama/llama-4-maverick-17b-128e-instruct` | $0.50 | $0.77 | $$ | Groq |
| `llama-3.3-70b-versatile` | $0.59 | $0.79 | $$ | Groq |
| `anthropic/claude-3-5-haiku-20241022` | $0.80 | $4.00 | $$ | Anthropic |
| `anthropic/claude-haiku-4-5-20251001` | $1.00 | $5.00 | $$ | Anthropic |
| `gemini/gemini-2.5-pro` | $1.25 | $10.00 | $$ | Gemini |
| `anthropic/claude-sonnet-4-20250514` | $3.00 | $15.00 | $$ | Anthropic |
| `anthropic/claude-3-7-sonnet-20250219` | $3.00 | $15.00 | $$ | Anthropic |
| `anthropic/claude-sonnet-4-5-20250929` | $3.00 | $15.00 | $$ | Anthropic |
| `anthropic/claude-opus-4-5-20251101` | $5.00 | $25.00 | $$ | Anthropic |
| `anthropic/claude-opus-4-20250514` | $15.00 | $75.00 | $$ | Anthropic |
| `anthropic/claude-opus-4-1-20250805` | $15.00 | $75.00 | $$ | Anthropic |

## Shuffle Tiers

Used by the SHUFFLE dropdown in the dashboard.

- **$ Cheap**: Input < $0.30/1M tokens (9 models)
- **$$ Premium**: Input >= $0.30/1M tokens (13 models)

## Provider Groups

- **Groq**: All models without `anthropic/` or `gemini/` prefix
- **Gemini**: Models starting with `gemini/`
- **Anthropic**: Models starting with `anthropic/`
