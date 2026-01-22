# Theater Mode - Design Document

Status: **Planning** | Task: `lilbots-3bu.3`

## Core Concept

A **dedicated full-screen view** for watching multi-agent conversations unfold in real-time - like watching a play where AI agents are the actors.

---

## Layout Options

### Option A: Circular Arena
```
              [Agent 1]
         ╱                ╲
    [Agent 4]    📜    [Agent 2]
         ╲                ╱
              [Agent 3]

    📜 = Transcript area in center
```
- Agents arranged in a circle
- Wires cross through center
- Transcript panel in middle or below

### Option B: Stage/Amphitheater
```
    ┌─────────────────────────────────────┐
    │         [Agent 1] [Agent 2]          │  ← Stage (speakers)
    │               ↕↕↕                    │
    ├─────────────────────────────────────┤
    │                                      │
    │    Transcript / Message Flow         │  ← Audience view
    │                                      │
    └─────────────────────────────────────┘
    [Agent 3] [Agent 4] [Agent 5]          ← Waiting/queue
```
- Active speakers on "stage"
- Transcript as main view
- Other agents below/waiting

### Option C: Network Graph (Dynamic)
- Force-directed layout that moves based on who's talking
- Active speakers drift to center
- Wires animate with message "particles" flowing
- More organic, less structured

---

## Visual Elements

### 1. Agent Cards (larger than dashboard)
- Avatar/icon (could use preset-based icons)
- Name + current role (if in meta preset session)
- Status indicator (thinking, speaking, idle)
- "Typing..." animation when generating response
- Glow/highlight when actively speaking

### 2. Message Visualization
- Animated particles/pulses traveling along wires
- Color-coded by sender
- Speed could indicate message length
- Direction arrows for non-broadcast topologies

### 3. Transcript Panel
- Auto-scrolling conversation log
- Speaker labels with avatars/colors
- Timestamps (relative or absolute)
- Option to expand/collapse long messages
- Search/filter capability?

### 4. Wires
- Reuse existing `Wire` component from dashboard
- Enhanced glow effect when active
- Direction indicators for chain/ring/star topologies
- Thickness could indicate message frequency

---

## Controls

| Control | Description |
|---------|-------------|
| **Play/Pause** | Stop auto-responses (agents receive but don't reply) |
| **Speed** | Delay between responses (0.5x, 1x, 2x) |
| **Inject Message** | Send a message as any agent or as "narrator" |
| **Mute Agent** | Temporarily disable an agent's responses |
| **Reset Depths** | Clear all conversation depth counters |
| **Clear Transcript** | Clear the message log |
| **Exit** | Return to dashboard |

### Advanced Controls (Nice-to-have)
- **Focus Mode** - Highlight specific agent, dim others
- **Replay** - Scroll back through conversation history
- **Export** - Save transcript as markdown/JSON
- **Screenshot** - Capture current state

---

## Open Questions

### Layout & Entry
1. **Layout preference?** Circle, stage, or dynamic graph?
2. **Entry point?**
   - New route `/theater` with agent selection?
   - "Watch Mode" button from dashboard that opens with current agents?
   - Both?

### Scope & Filtering
3. **Scope of agents shown?**
   - All agents always visible?
   - Only connected agents?
   - Filter by group?

### Visual Style
4. **Transcript style?**
   - Chat bubbles (like iMessage)?
   - Linear log (like IRC)?
   - Cards per message?

5. **Message particles?**
   - Simple pulse along wire (current behavior)?
   - Animated dot/icon traveling along wire?
   - Text preview snippet traveling along wire?

### Polish & UX
6. **Sound effects?**
   - Subtle audio cues for messages sent/received?
   - Or keep it silent?

7. **Mobile/responsive?**
   - Full desktop experience only?
   - Or should it work on tablets?

### Integration
8. **Meta Preset integration?**
   - Should theater mode be the primary way to watch meta preset sessions?
   - Show phase/turn info overlay?
   - Combine with meta preset page or separate?

---

## Technical Considerations

### New Files Needed
```
lib/lilbots_web/live/theater_live.ex    # Main theater LiveView
lib/lilbots_web/router.ex               # Add /theater route
assets/css/theater.css                  # Theater-specific styles (optional)
```

### PubSub Events to Subscribe
- `:agent_responded` - New message from agent
- `:message_sent` - Agent-to-agent message initiated
- `:message_received` - Agent received a message
- `:agent_status` - Thinking/idle status changes
- `:agent_updated` - Connection/topology changes

### State to Track
```elixir
%{
  agents: [],                    # All agents to display
  transcript: [],                # Message history
  active_wires: %{},             # Currently animating wires
  paused: false,                 # Play/pause state
  speed: 1.0,                    # Playback speed multiplier
  layout: :circle,               # Current layout mode
  wire_positions: %{},           # For wire rendering
  focused_agent: nil,            # Optional focus mode
  meta_preset_session: nil       # If watching a meta preset
}
```

### Reusable Components
- `Wire` component (already exists)
- `WireTracker` JS hook (already exists)
- Agent status colors (from dashboard)
- Markdown rendering (for transcript)

---

## Mockup Ideas

### Minimal MVP
- Circle layout with 4-6 agent positions
- Simple transcript below
- Play/pause only
- Reuse existing wire component

### Full Vision
- Dynamic force-directed graph
- Animated message particles
- Sound effects
- Meta preset phase overlay
- Export/screenshot capabilities

---

## Decision Log

| Decision | Choice | Rationale |
|----------|--------|-----------|
| *Layout* | TBD | |
| *Entry point* | TBD | |
| *Transcript style* | TBD | |
| *Sound* | TBD | |

---

## References

- Original plan: `docs/plan-agent-comms-wires.md` (Phase 4)
- Wire component: `lib/lilbots_web/components/wire.ex`
- Dashboard wires: `lib/lilbots_web/live/dashboard_live.ex`
