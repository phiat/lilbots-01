# Prompt Flow Diagram

This document explains how prompts are constructed and flow through the Lilbots system.

## Overview

Prompts in Lilbots are assembled from multiple sources before being sent to the LLM. The system supports three main interaction modes:

1. **Direct Chat** - User sends a message to an agent
2. **Broadcast** - User sends a message to all agents simultaneously
3. **Agent-to-Agent** - Agents communicate with each other autonomously

## Prompt Assembly

```
┌─────────────────────────────────────────────────────────────────────┐
│                        SYSTEM PROMPT                                 │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Fleet Prompt (optional)                                     │   │
│  │  "You are part of a research team..."                        │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Group Prompt (optional)                                     │   │
│  │  "Focus on technical accuracy..."                            │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Base System Prompt (from preset or custom)                  │   │
│  │  "You are Socrates, the classical Greek philosopher..."      │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Traits (auto-appended)                                      │   │
│  │  "Your traits: curiosity: 10, humility: 9, wisdom: 9"        │   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Multi-Agent Context (if agent has connections)              │   │
│  │  "[Multi-Agent Context]                                      │   │
│  │   You may receive messages from other AI agents..."          │   │
│  └─────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────────┐
│                      MESSAGE HISTORY                                 │
│  ┌───────────────────────────────────────────────────────────────┐ │
│  │ [user]: What is virtue?                                        │ │
│  │ [assistant]: Ah, a most excellent question! But first...       │ │
│  │ [user]: I think virtue is doing the right thing.               │ │
│  │ ...                                                            │ │
│  │ (last N messages, where N = message_window, default 50)        │ │
│  └───────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────────┐
│                      CURRENT MESSAGE                                 │
│  ┌───────────────────────────────────────────────────────────────┐ │
│  │ [user]: But what about courage?                                │ │
│  └───────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────────┘
                              ↓
                         ┌─────────┐
                         │   LLM   │
                         └─────────┘
```

## Agent-to-Agent Message Flow

When agents communicate with each other, additional context is injected:

```
┌─────────────────────────────────────────────────────────────────────┐
│                    AGENT A (Socrates)                                │
│                                                                      │
│  Receives message from Agent B (Nietzsche)                          │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Context Wrapper (build_agent_message_context)               │   │
│  │  ┌─────────────────────────────────────────────────────────┐│   │
│  │  │ [Message from Nietzsche]                                 ││   │
│  │  │                                                          ││   │
│  │  │ {original message content}                               ││   │
│  │  │                                                          ││   │
│  │  │ ---                                                      ││   │
│  │  │ Respond naturally in your character. You are having a    ││   │
│  │  │ conversation with another AI agent.                      ││   │
│  │  └─────────────────────────────────────────────────────────┘│   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│              (processed through normal chat flow)                    │
│                              ↓                                       │
│                    Response sent back to Agent B                     │
└─────────────────────────────────────────────────────────────────────┘
```

### Connection Rules

- Agents only auto-respond to **connected** agents
- Maximum conversation depth: **10 turns** (prevents infinite loops)
- Depth counter can be reset manually via UI

## Meta Preset Prompt Flow

Meta presets use a different prompt construction with templates:

```
┌─────────────────────────────────────────────────────────────────────┐
│                    META PRESET ENGINE                                │
│                                                                      │
│  Phase: "opening_statements"                                         │
│  Role: "pro"                                                         │
│  Template: "Present your opening argument for: {{topic}}"            │
│                              ↓                                       │
│  ┌─────────────────────────────────────────────────────────────┐   │
│  │  Template Processing                                         │   │
│  │  ┌─────────────────────────────────────────────────────────┐│   │
│  │  │ {{topic}} → "AI will benefit humanity"                   ││   │
│  │  │ {{last_response}} → (previous speaker's message)         ││   │
│  │  │ {{role}} → "pro"                                         ││   │
│  │  └─────────────────────────────────────────────────────────┘│   │
│  └─────────────────────────────────────────────────────────────┘   │
│                              ↓                                       │
│              Final: "Present your opening argument for:              │
│                      AI will benefit humanity"                       │
│                              ↓                                       │
│                    Sent to assigned agent                            │
└─────────────────────────────────────────────────────────────────────┘
```

## Code Locations

| Component | File | Function |
|-----------|------|----------|
| System prompt assembly | `lib/lilbots/agent.ex` | `build_system_prompt/2` |
| Agent message context | `lib/lilbots/agent.ex` | `build_agent_message_context/2` |
| Fleet/group prefix | `lib/lilbots/fleet.ex` | `build_prompt_prefix/2` |
| Meta preset templates | `lib/lilbots/meta_presets/engine.ex` | `build_prompt/3` |
| Traits formatting | `lib/lilbots/agent.ex` | `build_system_prompt/2` |

## Prompt Hierarchy

When multiple prompt sources are active, they combine in this order:

```
1. Fleet Prompt (if enabled)     ─┐
                                  ├─► Prepended to system prompt
2. Group Prompt (if agent in     ─┘
   active group)

3. Base System Prompt            ─┐
                                  ├─► Core agent identity
4. Traits                        ─┘

5. Multi-Agent Context           ─► Only if agent.connections > 0

6. Message History               ─► Sliding window (last N messages)

7. Current Message               ─► User input or agent message
```

## Topologies and Message Routing

Different topologies affect which agents see which messages:

| Topology | Message Flow | Use Case |
|----------|--------------|----------|
| **Broadcast** | All see all | Debates, open discussions |
| **Chain** | A → B → C | Telephone, sequential processing |
| **Ring** | A → B → C → A | Story chains, circular discussions |
| **Star** | Hub ↔ All spokes | Moderated panels, Q&A |
| **Tree** | Root → Children | Hierarchical decisions |

## Example: Complete Flow

User broadcasts "What is consciousness?" to a fleet with Socrates and Nietzsche:

```
User Input: "What is consciousness?"
            │
            ▼
┌──────────────────────────────────────────────────────────────────┐
│ Fleet Config: fleet_prompt = "Keep responses under 200 words"    │
└──────────────────────────────────────────────────────────────────┘
            │
            ├──────────────────────────────┐
            ▼                              ▼
┌─────────────────────┐        ┌─────────────────────┐
│      SOCRATES       │        │     NIETZSCHE       │
├─────────────────────┤        ├─────────────────────┤
│ System Prompt:      │        │ System Prompt:      │
│ "Keep responses..." │        │ "Keep responses..." │
│ +                   │        │ +                   │
│ "You are Socrates,  │        │ "You are Nietzsche, │
│  the classical..."  │        │  the German..."     │
│ +                   │        │ +                   │
│ "Traits: curiosity: │        │ "Traits: intensity: │
│  10, humility: 9"   │        │  10, provocation: 9"│
├─────────────────────┤        ├─────────────────────┤
│ Message:            │        │ Message:            │
│ "What is            │        │ "What is            │
│  consciousness?"    │        │  consciousness?"    │
└─────────────────────┘        └─────────────────────┘
            │                              │
            ▼                              ▼
┌─────────────────────┐        ┌─────────────────────┐
│ Response:           │        │ Response:           │
│ "An excellent       │        │ "Consciousness!     │
│  question! But      │        │  The great lie we   │
│  first, what do     │        │  tell ourselves..." │
│  you mean by..."    │        │                     │
└─────────────────────┘        └─────────────────────┘
```

## Temperature Effects

Each agent has its own temperature setting that affects response creativity:

| Temperature | Effect | Good For |
|-------------|--------|----------|
| 0.0 - 0.3 | Deterministic, focused | Facts, analysis |
| 0.4 - 0.6 | Balanced | General conversation |
| 0.7 - 0.9 | Creative, varied | Creative writing, brainstorming |
| 1.0+ | Highly random | Experimental, chaotic |

Preset temperatures are tuned per character:
- Socrates: 0.7 (thoughtful but varied questions)
- Analyst: 0.4 (systematic, precise)
- Pirate: 0.9 (colorful, unpredictable)
