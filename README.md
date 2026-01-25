# Lilbots

![Lilbots Dashboard](docs/dashboard.png)

A multi-agent orchestration system built with Phoenix LiveView. Create, configure, and coordinate multiple AI agents in real-time collaborative or competitive interactions.

## Features

- **Agent Management**: Spawn up to 10 concurrent AI agents with individual configurations
- **Agent-to-Agent Communication**: Connect agents for autonomous conversations with context-aware messaging
- **Wire Visualization**: Visual cables show agent connections with topology-based routing
- **Presets Library**: 28 personality presets across 5 categories (historical, fictional, professional, personality, fun)
- **Fleet Configuration**: Group agents, apply shared prompts, coordinate responses
- **Real-time Dashboard**: LiveView-powered UI with instant updates
- **Meta Presets**: Structured multi-agent interaction patterns (Debate, Telephone, Panel, etc.)
- **Multiple LLM Support**: Groq/OpenRouter API integration with model selection per agent
- **Supervised Tasks**: Robust async processing with OTP supervision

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

**On startup:** 4 agents spawn automatically using `groq/compound-mini` (with web search). All agents receive dynamic date context in their system prompts.

## Architecture

See [docs/architecture.md](docs/architecture.md) for the full system diagram.
See [docs/prompt-diagram.md](docs/prompt-diagram.md) for prompt flow details.

```
┌─────────────────────────────────────────────────────────────┐
│                    Phoenix LiveView                         │
│              (Dashboard + Meta Presets UI)                  │
│                   Wire Visualization                        │
└─────────────────────┬───────────────────────────────────────┘
                      │ PubSub
┌─────────────────────▼───────────────────────────────────────┐
│              Orchestrator / MetaPreset Engine               │
│    (Coordinates interactions, manages topologies)           │
└─────────────────────┬───────────────────────────────────────┘
                      │
┌─────────────────────▼───────────────────────────────────────┐
│                  AgentSupervisor                            │
│              (DynamicSupervisor)                            │
└───┬─────────┬─────────┬─────────┬─────────┬────────────────┘
    │         │         │         │         │
┌───▼───┐ ┌───▼───┐ ┌───▼───┐ ┌───▼───┐ ┌───▼───┐
│Agent 1│◄──────►│Agent 2│◄──────►│Agent 3│ │Agent 4│ │Agent N│
│(GenSrv)│ PubSub │(GenSrv)│ PubSub │(GenSrv)│ │(GenSrv)│ │(GenSrv)│
└───┬───┘        └───┬───┘        └───┬───┘ └───┬───┘ └───┬───┘
    └─────────┴─────────┴────┬────┴─────────┘
                             │
┌────────────────────────────▼────────────────────────────────┐
│                    TaskSupervisor                           │
│           (Supervised async LLM calls)                      │
└────────────────────────────┬────────────────────────────────┘
                             │
                    ┌────────▼────────┐
                    │    LLM Module   │
                    │  (Groq/OpenRouter)│
                    └─────────────────┘
```

## Core Modules

| Module | Purpose |
|--------|---------|
| `Lilbots.Agent` | GenServer managing individual agent state, chat, and connections |
| `Lilbots.AgentSupervisor` | DynamicSupervisor for agent lifecycle |
| `Lilbots.Orchestrator` | Coordinates parallel/sequential agent interactions |
| `Lilbots.Fleet` | Group management, shared prompts, agent configuration |
| `Lilbots.Presets` | 28 agent personality definitions |
| `Lilbots.MetaPresets.Engine` | State machine for structured multi-agent sessions |
| `Lilbots.LLM` | Groq/OpenRouter API integration |
| `LilbotsWeb.DashboardLive` | Real-time dashboard UI with wire visualization |
| `LilbotsWeb.MetaPresetLive` | Meta preset session management UI |
| `LilbotsWeb.Components.Wire` | SVG wire component for connection visualization |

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
│   │   ├── agent.ex              # Agent GenServer with connections
│   │   ├── agent_supervisor.ex   # DynamicSupervisor
│   │   ├── application.ex        # OTP application + TaskSupervisor
│   │   ├── fleet.ex              # Fleet/group configuration
│   │   ├── llm.ex                # LLM API client
│   │   ├── names.ex              # Random name generator
│   │   ├── orchestrator.ex       # Multi-agent coordination
│   │   ├── presets.ex            # Agent personalities
│   │   └── meta_presets/
│   │       ├── engine.ex         # Session state machine
│   │       ├── registry.ex       # Preset definitions
│   │       └── topology.ex       # Message routing
│   └── lilbots_web/
│       ├── components/
│       │   └── wire.ex           # SVG wire visualization
│       ├── live/
│       │   ├── dashboard_live.ex # Main dashboard
│       │   └── meta_preset_live.ex
│       └── router.ex
├── assets/
│   ├── css/app.css               # Neubrutalist styling
│   └── js/app.js                 # Hooks (WireTracker, etc.)
└── docs/
    ├── architecture.md
    ├── prompt-diagram.md         # Prompt flow documentation
    ├── theater-design.md         # Theater mode design (planned)
    ├── meta-presets.md
    └── agent-tools.md
```

## License

MIT
