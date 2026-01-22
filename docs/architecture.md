# Lilbots System Architecture

## High-Level Overview

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                                   BROWSER                                       │
│  ┌───────────────────────────────────────────────────────────────────────────┐  │
│  │                         Dashboard LiveView                                 │  │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────────┐   │  │
│  │  │ Agent Cards │  │ Chat Panel  │  │Fleet Config │  │ Meta Presets    │   │  │
│  │  │  (spawn,    │  │  (input,    │  │  (groups,   │  │  (patterns,     │   │  │
│  │  │   remove,   │  │   history,  │  │   prompts,  │  │   roles,        │   │  │
│  │  │   config)   │  │   stream)   │  │   toggle)   │  │   execution)    │   │  │
│  │  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────────┘   │  │
│  └───────────────────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────────────┘
                                        │
                                        │ WebSocket (Phoenix Channels)
                                        ▼
┌─────────────────────────────────────────────────────────────────────────────────┐
│                              PHOENIX APPLICATION                                │
│                                                                                 │
│  ┌─────────────────────────────────────────────────────────────────────────┐   │
│  │                           PubSub (Phoenix.PubSub)                        │   │
│  │                                                                          │   │
│  │   Topics:                                                                │   │
│  │   • "agents" - agent spawned/removed/updated                            │   │
│  │   • "agent:{id}" - individual agent state changes                       │   │
│  │   • "chat:{id}" - chat responses streaming                              │   │
│  │   • "meta_preset:{id}" - meta preset session updates                    │   │
│  └─────────────────────────────────────────────────────────────────────────┘   │
│                                        │                                        │
│           ┌────────────────────────────┼────────────────────────────┐          │
│           │                            │                            │          │
│           ▼                            ▼                            ▼          │
│  ┌─────────────────┐        ┌─────────────────┐        ┌─────────────────┐    │
│  │  DashboardLive  │        │   Orchestrator  │        │     Fleet       │    │
│  │                 │        │                 │        │                 │    │
│  │ • handle_event  │        │ • step/2        │        │ • groups        │    │
│  │ • handle_info   │◄──────►│ • step_with_ctx │◄──────►│ • prompts       │    │
│  │ • render        │        │ • run_rounds/3  │        │ • assignments   │    │
│  │ • assigns       │        │                 │        │                 │    │
│  └─────────────────┘        └────────┬────────┘        └─────────────────┘    │
│                                      │                                         │
│                                      ▼                                         │
│  ┌─────────────────────────────────────────────────────────────────────────┐   │
│  │                         AgentSupervisor                                  │   │
│  │                       (DynamicSupervisor)                                │   │
│  │                                                                          │   │
│  │   ┌─────────┐   ┌─────────┐   ┌─────────┐   ┌─────────┐   ┌─────────┐   │   │
│  │   │ Agent 1 │   │ Agent 2 │   │ Agent 3 │   │ Agent 4 │   │ Agent N │   │   │
│  │   │         │   │         │   │         │   │         │   │  (max   │   │   │
│  │   │ GenSrv  │   │ GenSrv  │   │ GenSrv  │   │ GenSrv  │   │   12)   │   │   │
│  │   └────┬────┘   └────┬────┘   └────┬────┘   └────┬────┘   └────┬────┘   │   │
│  │        │             │             │             │             │        │   │
│  └────────┼─────────────┼─────────────┼─────────────┼─────────────┼────────┘   │
│           │             │             │             │             │            │
│           └─────────────┴─────────────┴──────┬──────┴─────────────┘            │
│                                              │                                  │
│                                              ▼                                  │
│  ┌─────────────────────────────────────────────────────────────────────────┐   │
│  │                              LLM Module                                  │   │
│  │                                                                          │   │
│  │   • chat/3 - async chat with streaming                                  │   │
│  │   • Models: llama-3.3-70b, mixtral-8x7b, gemma2-9b, etc.               │   │
│  │                                                                          │   │
│  └────────────────────────────────────┬────────────────────────────────────┘   │
│                                       │                                        │
└───────────────────────────────────────┼────────────────────────────────────────┘
                                        │
                                        │ HTTPS (Req)
                                        ▼
                           ┌─────────────────────────┐
                           │       Groq API          │
                           │                         │
                           │  • Fast inference       │
                           │  • Multiple models      │
                           │  • Streaming support    │
                           └─────────────────────────┘
```

## Agent GenServer State Machine

```
                    ┌──────────────┐
                    │   :spawned   │
                    └──────┬───────┘
                           │ init complete
                           ▼
    ┌──────────────────────────────────────────────────┐
    │                                                  │
    │  ┌──────────┐     chat/2      ┌──────────────┐  │
    │  │  :idle   │────────────────►│  :thinking   │  │
    │  │          │◄────────────────│              │  │
    │  └──────────┘   response      └──────────────┘  │
    │       ▲              received        │          │
    │       │                              │          │
    │       │         ┌──────────────┐     │          │
    │       └─────────│  :streaming  │◄────┘          │
    │      complete   │              │   tokens       │
    │                 └──────────────┘   arriving     │
    │                                                  │
    └──────────────────────────────────────────────────┘
                           │
                           │ terminate
                           ▼
                    ┌──────────────┐
                    │  :stopped    │
                    └──────────────┘
```

## Meta Preset Execution Engine (Planned)

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        MetaPreset Engine                                │
│                                                                         │
│  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐                 │
│  │   Phase 1   │───►│   Phase 2   │───►│   Phase 3   │───► Complete   │
│  │  (Opening)  │    │  (Rebuttal) │    │  (Closing)  │                 │
│  └──────┬──────┘    └──────┬──────┘    └──────┬──────┘                 │
│         │                  │                  │                         │
│    ┌────▼────┐        ┌────▼────┐        ┌────▼────┐                   │
│    │ Turn 1  │        │ Turn 1  │        │ Turn 1  │                   │
│    │ Turn 2  │        │ Turn 2  │        │ Turn 2  │                   │
│    │  ...    │        │  ...    │        │  ...    │                   │
│    └─────────┘        └─────────┘        └─────────┘                   │
│                                                                         │
│  Topologies:                                                            │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐ │
│  │Broadcast │  │  Chain   │  │   Ring   │  │   Star   │  │   Tree   │ │
│  │  ┌───┐   │  │ A→B→C→D │  │ A→B→C→A │  │   ┌─┐    │  │    R     │ │
│  │ ┌┴─┬─┴┐  │  │          │  │          │  │ ┌─┼─┐   │  │   /│\    │ │
│  │ A  B  C  │  │          │  │          │  │ A B C   │  │  A B C   │ │
│  └──────────┘  └──────────┘  └──────────┘  └──────────┘  └──────────┘ │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

## Message Flow: User Chat to All Agents

```
User types message
        │
        ▼
┌───────────────────┐
│ DashboardLive     │
│ handle_event      │
│ "send_message"    │
└────────┬──────────┘
         │
         ▼
┌───────────────────┐
│ Orchestrator.step │
│                   │
│ 1. Get agent_ids  │
│ 2. Build context  │
│ 3. Spawn Tasks    │
└────────┬──────────┘
         │
    ┌────┴────┬────────────┬────────────┐
    ▼         ▼            ▼            ▼
┌───────┐ ┌───────┐   ┌───────┐    ┌───────┐
│Task 1 │ │Task 2 │   │Task 3 │    │Task N │
│Agent.1│ │Agent.2│   │Agent.3│    │Agent.N│
│chat   │ │chat   │   │chat   │    │chat   │
└───┬───┘ └───┬───┘   └───┬───┘    └───┬───┘
    │         │           │            │
    │         │           │            │
    ▼         ▼           ▼            ▼
┌─────────────────────────────────────────────┐
│              LLM.chat (parallel)            │
│                                             │
│  Each request hits Groq API independently   │
│  Responses stream back via PubSub           │
└──────────────────────┬──────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────┐
│              PubSub Broadcast               │
│                                             │
│  {:chat_response, agent_id, chunk}          │
│  {:agent_complete, agent_id, full_response} │
└──────────────────────┬──────────────────────┘
                       │
                       ▼
┌─────────────────────────────────────────────┐
│           DashboardLive.handle_info         │
│                                             │
│  Update assigns, re-render UI               │
└─────────────────────────────────────────────┘
```

## Data Structures

### Agent State
```elixir
%{
  id: "agent_abc123",
  name: "Aristotle",
  model: "llama-3.3-70b-versatile",
  system_prompt: "You are Aristotle...",
  temperature: 0.7,
  status: :idle | :thinking | :streaming,
  messages: [%{role: "user" | "assistant", content: "..."}]
}
```

### Fleet Configuration
```elixir
%Fleet{
  groups: %{
    "philosophers" => %{prompt: "Respond with wisdom..."},
    "scientists" => %{prompt: "Be empirical..."}
  },
  agent_groups: %{
    "agent_abc" => "philosophers",
    "agent_xyz" => "scientists"
  },
  fleet_prompt: "All agents should...",
  fleet_prompt_enabled: true
}
```

### Meta Preset Definition
```elixir
%MetaPreset{
  id: :debate,
  name: "Debate",
  topology: :broadcast,
  roles: [
    %{id: :pro, name: "Pro", required: true},
    %{id: :con, name: "Con", required: true},
    %{id: :moderator, name: "Moderator", required: false}
  ],
  phases: [
    %{id: :opening, speakers: [:pro, :con], turns: 1},
    %{id: :rebuttal, speakers: [:con, :pro], turns: 2},
    %{id: :closing, speakers: [:pro, :con], turns: 1}
  ]
}
```

## Supervision Tree

```
┌─────────────────────────────────────────────┐
│            Lilbots.Application              │
│              (Application)                  │
└───────────────────┬─────────────────────────┘
                    │
    ┌───────────────┼───────────────┬─────────────────────┐
    │               │               │                     │
    ▼               ▼               ▼                     ▼
┌───────┐    ┌───────────┐   ┌───────────────┐   ┌──────────────┐
│PubSub │    │  Finch    │   │AgentSupervisor│   │LilbotsWeb    │
│       │    │(HTTP Pool)│   │(DynamicSup)   │   │.Endpoint     │
└───────┘    └───────────┘   └───────┬───────┘   └──────────────┘
                                     │
                         ┌───────────┼───────────┐
                         │           │           │
                         ▼           ▼           ▼
                    ┌────────┐  ┌────────┐  ┌────────┐
                    │Agent 1 │  │Agent 2 │  │Agent N │
                    │GenServer│ │GenServer│ │GenServer│
                    └────────┘  └────────┘  └────────┘
```
