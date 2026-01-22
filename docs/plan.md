# Lilbots - Multi-Agent Elixir Experiment

## Vision
A Phoenix-based platform for spawning, configuring, and orchestrating LLM-powered agents that can interact with each other. Each agent maintains its own personality, traits, and conversation context.

## Architecture Options

### Option A: Agent-Registry Pattern (Recommended for MVP)
```
┌─────────────────────────────────────────────────────────┐
│                    Phoenix LiveView                      │
│  ┌─────────┐  ┌─────────┐  ┌─────────┐  ┌─────────┐    │
│  │ Agent 1 │  │ Agent 2 │  │ Agent 3 │  │ Agent N │    │
│  │  Card   │  │  Card   │  │  Card   │  │  Card   │    │
│  └────┬────┘  └────┬────┘  └────┬────┘  └────┬────┘    │
└───────┼────────────┼────────────┼────────────┼──────────┘
        │            │            │            │
        ▼            ▼            ▼            ▼
┌─────────────────────────────────────────────────────────┐
│                   Phoenix PubSub                         │
│              (agent:*, system:*, room:*)                 │
└─────────────────────────────────────────────────────────┘
        │            │            │            │
        ▼            ▼            ▼            ▼
┌─────────────────────────────────────────────────────────┐
│                  DynamicSupervisor                       │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐              │
│  │GenServer │  │GenServer │  │GenServer │   ...        │
│  │(Agent 1) │  │(Agent 2) │  │(Agent 3) │              │
│  │ - config │  │ - config │  │ - config │              │
│  │ - traits │  │ - traits │  │ - traits │              │
│  │ - memory │  │ - memory │  │ - memory │              │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘              │
└───────┼─────────────┼─────────────┼─────────────────────┘
        │             │             │
        ▼             ▼             ▼
┌─────────────────────────────────────────────────────────┐
│                    LLM Client Pool                       │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │   Groq API   │  │ OpenAI OSS   │  │   Future...  │  │
│  │  - compound  │  │  - gpt-oss   │  │              │  │
│  │  - comp-mini │  │    20b/120b  │  │              │  │
│  └──────────────┘  └──────────────┘  └──────────────┘  │
└─────────────────────────────────────────────────────────┘
```

**Pros:** Simple, single BEAM VM, easy to develop and debug
**Cons:** Not truly distributed (but can add later)

### Option B: Distributed Erlang Nodes
- Actual separate BEAM VMs communicating
- True fault isolation
- More complex setup
- Better for production multi-machine scenarios

### Option C: Hybrid with Horde
- Use Horde for distributed registry/supervisor
- Can scale to multiple nodes later
- More complexity upfront

---

## Recommended MVP Approach (Option A)

### Core Components

#### 1. Agent GenServer (`Lilbots.Agent`)
```elixir
defmodule Lilbots.Agent do
  use GenServer

  defstruct [
    :id,
    :name,
    :model,           # :groq_compound, :groq_compound_mini, :gpt_oss_20b, :gpt_oss_120b
    :system_prompt,
    :traits,          # %{personality: "curious", tone: "friendly", ...}
    :temperature,
    :memory,          # conversation history
    :connections,     # other agent IDs this agent can talk to
    :status           # :idle, :thinking, :responding
  ]
end
```

#### 2. Agent Registry (`Lilbots.AgentRegistry`)
- Uses Elixir Registry for named process lookup
- Tracks all active agents
- Provides listing/discovery

#### 3. LLM Client (`Lilbots.LLM`)
- Unified interface for multiple providers
- Handles API calls, retries, rate limiting
- Streams responses back

#### 4. Conversation Router (`Lilbots.Router`)
- Routes messages between agents
- Supports different topologies (1:1, broadcast, ring, custom)
- Logs all interactions

### Models Available (All via Groq API)

| Model ID | Context | Max Output | Use Case |
|----------|---------|------------|----------|
| `groq/compound` | 131k | 8k | Agentic, tool use, reasoning |
| `groq/compound-mini` | 131k | 8k | Faster agentic tasks |
| `openai/gpt-oss-20b` | 131k | 65k | Medium capability, long output |
| `openai/gpt-oss-120b` | 131k | 65k | High capability, long output |
| `llama-3.3-70b-versatile` | 131k | 32k | General purpose |
| `qwen/qwen3-32b` | 131k | 40k | Good all-rounder |
| `moonshotai/kimi-k2-instruct` | 131k | 16k | Alternative option |

**Note:** All models accessible via single Groq API endpoint with shared key.

### Phoenix LiveView Features

1. **Agent Dashboard**
   - Grid/list of all agents
   - Real-time status updates
   - Spawn new agent button

2. **Agent Card**
   - Name, model, status indicator
   - Mini conversation view
   - Quick actions (pause, reset, delete)

3. **Agent Editor**
   - System prompt textarea
   - Traits configuration (key-value pairs)
   - Model selection dropdown
   - Temperature slider
   - Connection manager (multi-select other agents)

4. **Conversation Theater**
   - Watch agents interact in real-time
   - Message flow visualization
   - Intervention controls (inject message, pause all)

5. **Presets/Templates**
   - Save agent configurations
   - Load from presets
   - Share configurations

---

## Interaction Patterns

### Pattern 1: Direct Messaging
Agent A sends message directly to Agent B
```
A → B → A → B → ...
```

### Pattern 2: Room/Channel
Multiple agents in a shared channel, broadcast messages
```
    ┌─→ B
A ──┼─→ C
    └─→ D
```

### Pattern 3: Chain/Pipeline
Message passes through agents sequentially
```
A → B → C → D → output
```

### Pattern 4: Debate
Two agents argue, third judges
```
A ←→ B
  ↓
  C (judge)
```

---

## Phase 1: Foundation (MVP)
- [ ] Phoenix project setup with LiveView (no Ecto for now)
- [ ] Agent GenServer with basic state (config, traits, memory)
- [ ] LLM client for Groq API (Req-based, streaming)
- [ ] Simple spawn/list/delete UI
- [ ] Single agent chat interface

## Phase 2: Multi-Agent Communication
- [ ] Agent-to-agent messaging via PubSub
- [ ] Connection configuration UI
- [ ] Real-time message visualization (theater mode)
- [ ] Conversation history (in-memory sliding window)

## Phase 3: Interaction Patterns & Tools
- [ ] Chain/pipeline pattern
- [ ] Room/channel broadcast
- [ ] Tool calling support (Groq compound models)
- [ ] Presets and templates
- [ ] Message intervention (inject, pause)

## Phase 4: Games & Simulations
- [ ] Game state management
- [ ] Turn-based interactions
- [ ] Role assignment and acting
- [ ] Scenario templates

## Decisions Made
- **Persistence:** In-memory only (agents die on restart)
- **Triggering:** Agents respond when triggered (no autonomous ticks)
- **Priority:** Watching interactions + configuring agents
- **API:** Single Groq client for all models

---

## Technical Decisions to Discuss

### 1. State Persistence
- **In-memory only** (agents die with server restart)
- **ETS tables** (persist within BEAM lifetime)
- **Database (Postgres)** (full persistence)

### 2. Message History
- Keep full history in agent state?
- Sliding window (last N messages)?
- Summarization after threshold?

### 3. LLM Library
- **Req + manual API calls** (simple, full control)
- **Instructor** (structured outputs)
- **LangChain** (if we want tools/chains)

### 4. Real-time Updates
- **Phoenix PubSub + LiveView** (native, recommended)
- **Phoenix Channels** (if we need non-LiveView clients)

### 5. Agent Naming
- Auto-generated UUIDs
- User-provided names
- Fun random names (adjective-animal pattern)

---

## Open Questions

1. Should agents have "roles" (assistant, critic, summarizer) or just prompts?
2. Do we want structured tool use (function calling) or pure conversation?
3. How do we handle rate limits across multiple chatty agents?
4. Should there be a "supervisor" agent that orchestrates others?
5. What's the minimum viable interaction - two agents chatting?

---

## Getting Started

```bash
# Create Phoenix project
mix phx.new lilbots --live --no-ecto  # or with ecto for persistence

# Add dependencies
# mix.exs: {:req, "~> 0.4"}, {:jason, "~> 1.4"}

# Set up .env
export GROQ_API_KEY="your-key"
```
