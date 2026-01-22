# Meta Presets - Group Interaction Patterns

Multi-agent interaction patterns that define how groups of agents communicate, compete, or collaborate. These "meta presets" create structured conversations beyond simple broadcast.

---

## Core Patterns (User-Defined)

### 1. Debate
**Structure:** 2 opposing sides + optional moderator
**Flow:** Topic announced → Side A argues → Side B rebuts → alternating rounds → closing statements
**Agents:**
- `pro` - Argues in favor of the topic
- `con` - Argues against the topic
- `moderator` (optional) - Introduces topic, enforces rules, summarizes

**Use Cases:** Exploring controversial topics, decision-making, critical thinking exercises

---

### 2. Free-for-All
**Structure:** N agents in open chat room
**Flow:** Any agent can respond to any message, no turn order
**Agents:** 2-10 agents with diverse personalities/models

**Use Cases:** Brainstorming, casual conversation, chaos testing, emergent behavior

---

### 3. Telephone (Chain)
**Structure:** Linear chain of nodes (A → B → C → D)
**Flow:** Message enters at head, each agent transforms/interprets and passes to next
**Agents:** 3-10 agents in sequence

**Use Cases:** Information degradation studies, translation chains, summarization pipelines, game of telephone

**Variations:**
- `lossy` - Each agent summarizes/compresses
- `creative` - Each agent embellishes/transforms
- `translation` - Each agent translates to different language/style

---

### 4. Propagator (Tree)
**Structure:** Tree topology - one root, multiple branches
**Flow:** Message starts at root, propagates down branches, responses bubble up
```
        [Root]
       /      \
    [A]        [B]
   /   \      /   \
 [A1] [A2]  [B1] [B2]
```
**Agents:** 3-15 agents in hierarchical structure

**Use Cases:** Delegation, divide-and-conquer problems, organizational simulations

---

### 5. Jeopardy/Trivia
**Structure:** Host + 2-5 competing teams
**Flow:** Host asks question → Teams buzz in → Correct answer scores points
**Agents:**
- `host` - Asks questions, judges answers, tracks scores
- `team_1..N` - Competing players

**Use Cases:** Knowledge testing, gamification, entertainment

---

## Additional Patterns (Brainstormed)

### 6. Socratic Circle
**Structure:** 1 questioner + 3-6 responders in a circle
**Flow:** Questioner poses deep question → Each responder answers → Questioner probes deeper → Responders build on each other
**Agents:**
- `socrates` - Asks probing questions, never gives answers
- `thinker_1..N` - Respond and build on each other's ideas

**Use Cases:** Philosophy, deep exploration, teaching, critical analysis

---

### 7. Panel Discussion
**Structure:** 1 moderator + 3-5 expert panelists
**Flow:** Moderator introduces topic → Asks each expert → Experts can respond to each other → Audience Q&A phase
**Agents:**
- `moderator` - Guides discussion, manages time, asks questions
- `expert_1..N` - Each has different perspective/specialty

**Use Cases:** Multi-perspective analysis, expert consultation, balanced coverage

---

### 8. Peer Review
**Structure:** 1 creator + 2-4 reviewers
**Flow:** Creator presents work → Reviewers critique independently → Creator responds → Reviewers re-evaluate
**Agents:**
- `creator` - Produces content (code, writing, design)
- `reviewer_1..N` - Each reviews from different angle (quality, style, correctness)

**Use Cases:** Code review simulation, writing workshops, design critique

---

### 9. Story Chain (Exquisite Corpse)
**Structure:** 3-8 agents in round-robin
**Flow:** First agent starts story → Each agent continues (seeing only last N sentences) → Story completes after full round
**Agents:** Writers with different styles/genres

**Configuration:**
- `context_window` - How much previous text each agent sees (0 = blind, all = full context)
- `contribution_length` - Sentences/paragraphs per turn

**Use Cases:** Creative writing, improv, collaborative fiction

---

### 10. Consensus Builder
**Structure:** 3-7 agents with initial positions
**Flow:** Each states position → Discussion rounds → Propose compromises → Vote on final consensus
**Agents:** Agents with different viewpoints/priorities

**Scoring:**
- Track position shifts over rounds
- Measure final agreement level
- Identify remaining disagreements

**Use Cases:** Negotiation practice, policy development, conflict resolution

---

## Implementation Considerations

### Data Model
```elixir
defmodule Lilbots.MetaPreset do
  defstruct [
    :id,
    :name,
    :description,
    :topology,        # :broadcast | :chain | :tree | :ring | :custom
    :roles,           # List of role definitions
    :turn_order,      # :simultaneous | :round_robin | :moderated | :free
    :phases,          # List of interaction phases
    :scoring,         # Optional scoring/tracking rules
    :termination      # When does the interaction end?
  ]
end
```

### Topology Types
- **Broadcast** - All agents see all messages (free-for-all, debate)
- **Chain** - Linear A→B→C (telephone)
- **Tree** - Hierarchical (propagator)
- **Ring** - Circular A→B→C→A (story chain)
- **Star** - Central hub (panel with moderator)
- **Custom** - User-defined connections (wires!)

### Turn Order Types
- **Simultaneous** - All agents respond at once
- **Round Robin** - Fixed order rotation
- **Moderated** - Moderator agent controls who speaks
- **Free** - First come first served (with optional rate limiting)
- **Phased** - Different rules for different phases

### Phase Examples
```elixir
# Debate phases
phases: [
  %{name: "opening", speakers: [:pro, :con], turns: 1},
  %{name: "rebuttal", speakers: [:con, :pro], turns: 2},
  %{name: "cross", speakers: [:pro, :con], turns: 3, interleaved: true},
  %{name: "closing", speakers: [:pro, :con], turns: 1}
]
```

---

## UI/UX Ideas

### Visual Representations
- **Debate:** Split screen, side by side
- **Chain:** Horizontal flow diagram with arrows
- **Tree:** Node graph visualization
- **Ring:** Circular arrangement
- **Panel:** Semicircle with moderator at center

### Status Indicators
- Whose turn it is (highlighted)
- Phase progress bar
- Score/points display (for competitive modes)
- Connection lines (wires) showing message flow

### Controls
- Start/Pause interaction
- Skip to next phase
- Inject moderator message
- Reset scores
- Export transcript

---

## Future Ideas

- **Tournament Bracket** - Elimination-style competition
- **Courtroom** - Judge, prosecution, defense, jury
- **Classroom** - Teacher + students, Q&A format
- **Interview** - Interviewer + candidate, structured questions
- **Improv Theater** - Scene suggestions, "yes and" rules
- **News Room** - Anchor + field reporters, breaking news format
- **Board Meeting** - CEO + department heads, agenda-driven
- **Support Escalation** - Tier 1 → Tier 2 → Tier 3 handoffs
