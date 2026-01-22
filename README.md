# Lilbots

![Lilbots Dashboard](docs/dashboard.png)

A multi-agent orchestration system built with Phoenix LiveView. Create, configure, and coordinate multiple AI agents in real-time collaborative or competitive interactions.

## Features

- **Agent Management**: Spawn up to 12 concurrent AI agents with individual configurations
- **Presets Library**: 40+ personality presets (philosophers, scientists, characters, specialists)
- **Fleet Configuration**: Group agents, apply shared prompts, coordinate responses
- **Real-time Dashboard**: LiveView-powered UI with instant updates
- **Meta Presets**: Structured multi-agent interaction patterns (Debate, Telephone, Panel, etc.)
- **Multiple LLM Support**: Groq API integration with model selection per agent

## Quick Start

```bash
# Install dependencies
mix setup

# Set your API key
export GROQ_API_KEY=your_key_here

# Start the server
mix phx.server
```

Visit [`localhost:4000`](http://localhost:4000) to access the dashboard.

## Architecture

See [docs/architecture.md](docs/architecture.md) for the full system diagram.

```
┌─────────────────────────────────────────────────────────────┐
│                    Phoenix LiveView                         │
│                   (Dashboard UI)                            │
└─────────────────────┬───────────────────────────────────────┘
                      │ PubSub
┌─────────────────────▼───────────────────────────────────────┐
│                    Orchestrator                             │
│         (Coordinates multi-agent interactions)              │
└─────────────────────┬───────────────────────────────────────┘
                      │
┌─────────────────────▼───────────────────────────────────────┐
│                  AgentSupervisor                            │
│              (DynamicSupervisor)                            │
└───┬─────────┬─────────┬─────────┬─────────┬────────────────┘
    │         │         │         │         │
┌───▼───┐ ┌───▼───┐ ┌───▼───┐ ┌───▼───┐ ┌───▼───┐
│Agent 1│ │Agent 2│ │Agent 3│ │Agent 4│ │Agent N│
│(GenSrv)│ │(GenSrv)│ │(GenSrv)│ │(GenSrv)│ │(GenSrv)│
└───┬───┘ └───┬───┘ └───┬───┘ └───┬───┘ └───┬───┘
    └─────────┴─────────┴────┬────┴─────────┘
                             │
                    ┌────────▼────────┐
                    │    LLM Module   │
                    │   (Groq API)    │
                    └─────────────────┘
```

## Core Modules

| Module | Purpose |
|--------|---------|
| `Lilbots.Agent` | GenServer managing individual agent state and chat |
| `Lilbots.AgentSupervisor` | DynamicSupervisor for agent lifecycle |
| `Lilbots.Orchestrator` | Coordinates parallel/sequential agent interactions |
| `Lilbots.Fleet` | Group management, shared prompts, agent configuration |
| `Lilbots.Presets` | 40+ agent personality definitions |
| `Lilbots.LLM` | Groq API integration |
| `LilbotsWeb.DashboardLive` | Real-time dashboard UI |

## Meta Presets (Interaction Patterns)

Structured patterns for multi-agent interactions:

| Pattern | Topology | Description |
|---------|----------|-------------|
| **Debate** | Broadcast | Pro vs Con with optional moderator |
| **Telephone** | Chain | Message transforms through sequential agents |
| **Panel Discussion** | Star | Moderator-centered expert panel |
| **Free-for-All** | Broadcast | Open chat room, no turn order |
| **Peer Review** | Star | Creator + reviewers feedback loop |
| **Consensus Builder** | Broadcast | Iterative agreement building |
| **Story Chain** | Ring | Collaborative storytelling |
| **Jeopardy** | Star | Quiz game with scoring |

See [docs/meta-presets.md](docs/meta-presets.md) for detailed pattern documentation.

## Agent Tools (Planned)

70+ tools across 10 categories for agent capabilities:
- Information (search, calculate, fact-check)
- Memory & State (scratchpad, scores, facts)
- Communication (private message, broadcast, whisper)
- Voting & Consensus (polls, ranked choice)
- Game mechanics (dice, timers, buzzers)

See [docs/agent-tools.md](docs/agent-tools.md) for the full catalog.

## Configuration

### Environment Variables

```bash
GROQ_API_KEY=your_groq_api_key  # Required
PHX_HOST=localhost              # Production host
SECRET_KEY_BASE=...             # Production secret
```

### Agent Configuration

```elixir
%{
  name: "Agent Name",
  model: "llama-3.3-70b-versatile",  # or other Groq models
  system_prompt: "You are a helpful assistant.",
  temperature: 0.7
}
```

## Development

```bash
# Run tests
mix test

# Format code
mix format

# Start interactive console
iex -S mix phx.server
```

## Project Structure

```
lilbots/
├── lib/
│   ├── lilbots/
│   │   ├── agent.ex           # Agent GenServer
│   │   ├── agent_supervisor.ex
│   │   ├── application.ex
│   │   ├── fleet.ex           # Fleet configuration
│   │   ├── llm.ex             # Groq API client
│   │   ├── names.ex           # Random name generator
│   │   ├── orchestrator.ex    # Multi-agent coordination
│   │   └── presets.ex         # Agent personalities
│   └── lilbots_web/
│       ├── live/
│       │   └── dashboard_live.ex
│       └── router.ex
├── assets/
│   └── js/
│       └── app.js
└── docs/
    ├── agent-tools.md
    ├── meta-presets.md
    └── architecture.md
```

## License

MIT
