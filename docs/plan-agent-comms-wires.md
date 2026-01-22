# Agent Communication & Wires Implementation Plan

## Overview

Two related features:
1. **lilbots-3bu**: Multi-agent communication (agents message each other, auto-respond)
2. **lilbots-frn**: Visual wires connecting agents on the grid

---

## Phase 1: Agent-to-Agent Messaging (lilbots-3bu.1)

### Changes to Agent Module

```elixir
# lib/lilbots/agent.ex additions

# New function to send message to another agent
def send_to(from_id, to_id, message) do
  GenServer.cast(via_tuple(from_id), {:send_to, to_id, message})
end

# In init/1 - subscribe to agent's direct topic
Phoenix.PubSub.subscribe(Lilbots.PubSub, "agent:#{state.id}")

# New handle_info for incoming messages
def handle_info({:agent_message, from_id, message}, state) do
  # Auto-respond if connected to sender
  if from_id in state.connections do
    # Process and respond
    Task.start(fn ->
      case chat_sync(state.id, message) do
        {:ok, response} ->
          send_to(state.id, from_id, response)
        _ -> :ok
      end
    end)
  end
  {:noreply, state}
end

# Handle outgoing message
def handle_cast({:send_to, to_id, message}, state) do
  Phoenix.PubSub.broadcast(Lilbots.PubSub, "agent:#{to_id}",
    {:agent_message, state.id, message})

  # Notify UI of message sent
  Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents",
    {:message_sent, state.id, to_id, message})

  {:noreply, state}
end
```

### Connection Management

```elixir
# Add/remove connections
def connect(agent_id, other_id) do
  GenServer.call(via_tuple(agent_id), {:connect, other_id})
end

def disconnect(agent_id, other_id) do
  GenServer.call(via_tuple(agent_id), {:disconnect, other_id})
end
```

### Conversation Loop Prevention

Add a simple depth/turn limit to prevent infinite loops:

```elixir
defstruct [
  # ... existing fields
  :conversation_depth  # Track depth of current conversation chain
]

# In handle_info for incoming messages
if state.conversation_depth < 10 do  # Max 10 back-and-forth
  # Process and respond
end
```

---

## Phase 2: Connection UI Panel (lilbots-3bu.2)

### Dashboard Changes

Add a "CONNECTIONS" panel in sidebar:

```heex
<!-- Connection Panel -->
<div class="neo-panel p-4">
  <h2 class="text-sm font-mono text-[#ff66aa] uppercase tracking-wider mb-4">
    CONNECTIONS
  </h2>

  <%= if @selected_agent do %>
    <div class="space-y-2">
      <%= for agent <- @agents, agent.id != @selected_agent do %>
        <div class="flex items-center justify-between p-2 bg-[#0a0a0f] border border-[#2a2a35]">
          <span class="text-sm font-mono">{agent.name}</span>
          <button
            phx-click={if connected?(@selected_agent, agent.id), do: "disconnect", else: "connect"}
            phx-value-target={agent.id}
            class="neo-btn px-2 py-1 text-xs"
          >
            {if connected?(@selected_agent, agent.id), do: "UNPLUG", else: "PLUG IN"}
          </button>
        </div>
      <% end %>
    </div>
  <% else %>
    <p class="text-gray-500 text-sm">Select an agent to manage connections</p>
  <% end %>
</div>
```

### Events

```elixir
def handle_event("connect", %{"target" => target_id}, socket) do
  Agent.connect(socket.assigns.selected_agent, target_id)
  Agent.connect(target_id, socket.assigns.selected_agent)  # Bidirectional
  {:noreply, socket}
end

def handle_event("disconnect", %{"target" => target_id}, socket) do
  Agent.disconnect(socket.assigns.selected_agent, target_id)
  Agent.disconnect(target_id, socket.assigns.selected_agent)
  {:noreply, socket}
end
```

---

## Phase 3: Visual Wires (lilbots-frn)

### SVG Wire Component

```elixir
# lib/lilbots_web/components/wire.ex
defmodule LilbotsWeb.Components.Wire do
  use Phoenix.Component

  attr :from, :map, required: true  # {x, y} coordinates
  attr :to, :map, required: true
  attr :active, :boolean, default: false
  attr :color, :string, default: "#ff66aa"

  def wire(assigns) do
    ~H"""
    <svg class="absolute inset-0 pointer-events-none overflow-visible" style="z-index: 5;">
      <defs>
        <linearGradient id={"wire-gradient-#{@from.id}-#{@to.id}"} x1="0%" y1="0%" x2="100%" y2="0%">
          <stop offset="0%" style={"stop-color: #{@color}"} />
          <stop offset="100%" style={"stop-color: #{@color}"} />
        </linearGradient>
        <%= if @active do %>
          <filter id={"wire-glow-#{@from.id}-#{@to.id}"}>
            <feGaussianBlur stdDeviation="3" result="blur" />
            <feMerge>
              <feMergeNode in="blur" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>
        <% end %>
      </defs>
      <path
        d={calculate_cable_path(@from, @to)}
        fill="none"
        stroke={"url(#wire-gradient-#{@from.id}-#{@to.id})"}
        stroke-width="3"
        stroke-linecap="round"
        class={if @active, do: "wire-pulse", else: ""}
        filter={if @active, do: "url(#wire-glow-#{@from.id}-#{@to.id})", else: ""}
      />
      <!-- Connection ports -->
      <circle cx={@from.x} cy={@from.y} r="6" fill={@color} class="wire-port" />
      <circle cx={@to.x} cy={@to.y} r="6" fill={@color} class="wire-port" />
    </svg>
    """
  end

  defp calculate_cable_path(from, to) do
    # Bezier curve for natural cable droop
    mid_y = max(from.y, to.y) + 50  # Droop amount
    "M #{from.x} #{from.y} Q #{(from.x + to.x) / 2} #{mid_y} #{to.x} #{to.y}"
  end
end
```

### CSS Animations

```css
/* Wire pulse animation */
@keyframes wirePulse {
  0% {
    stroke-dashoffset: 100;
    filter: drop-shadow(0 0 2px var(--neo-pink));
  }
  50% {
    filter: drop-shadow(0 0 8px var(--neo-pink));
  }
  100% {
    stroke-dashoffset: 0;
    filter: drop-shadow(0 0 2px var(--neo-pink));
  }
}

.wire-pulse {
  stroke-dasharray: 10 5;
  animation: wirePulse 1s ease-in-out infinite;
}

.wire-port {
  filter: drop-shadow(0 0 4px currentColor);
}

/* Message traveling animation */
@keyframes messageTravel {
  0% { offset-distance: 0%; opacity: 1; }
  100% { offset-distance: 100%; opacity: 0; }
}

.message-dot {
  offset-path: path(...);
  animation: messageTravel 0.5s ease-out forwards;
}
```

### Grid Position Tracking

```elixir
# In dashboard mount, calculate grid positions
defp calculate_agent_positions(agents) do
  agents
  |> Enum.with_index()
  |> Enum.map(fn {agent, idx} ->
    col = rem(idx, 2)  # 2 columns
    row = div(idx, 2)

    # Approximate card center positions (adjust based on actual card size)
    x = 200 + col * 400  # Card width + gap
    y = 300 + row * 250  # Card height + gap

    {agent.id, %{x: x, y: y}}
  end)
  |> Map.new()
end
```

### Dashboard Integration

```heex
<!-- Wire overlay (render before agent cards) -->
<div class="relative">
  <%= for {from_id, to_id} <- @active_connections do %>
    <.wire
      from={@agent_positions[from_id]}
      to={@agent_positions[to_id]}
      active={@recent_messages[{from_id, to_id}]}
      color="#ff66aa"
    />
  <% end %>

  <!-- Agent grid (existing) -->
  <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
    ...
  </div>
</div>
```

---

## Phase 4: Theater Mode (lilbots-3bu.3)

A full-screen view showing message flow in real-time:

- Larger agent cards arranged in a circle/arc
- Animated wires showing all connections
- Message bubbles traveling along wires
- Conversation transcript in center
- "Play/Pause" control to stop auto-responses

---

## Implementation Order

1. **Agent messaging core** (3bu.1) - 1-2 hours
   - Add PubSub subscription to agent topic
   - Implement send_to and message handling
   - Add conversation depth limit

2. **Connection UI** (3bu.2) - 1 hour
   - Add connections panel to sidebar
   - Wire up connect/disconnect events

3. **Visual wires** (frn) - 2-3 hours
   - Create Wire component
   - Add CSS animations
   - Calculate grid positions
   - Handle message pulse on send

4. **Theater mode** (3bu.3) - 2-3 hours
   - New LiveView route /theater
   - Circular layout
   - Real-time message visualization

---

## Files to Create/Modify

| File | Action |
|------|--------|
| `lib/lilbots/agent.ex` | Add messaging, connections |
| `lib/lilbots_web/live/dashboard_live.ex` | Add connection panel, wire overlay |
| `lib/lilbots_web/components/wire.ex` | New - SVG wire component |
| `assets/css/app.css` | Add wire animations |
| `lib/lilbots_web/live/theater_live.ex` | New - Theater mode view |
| `lib/lilbots_web/router.ex` | Add /theater route |
