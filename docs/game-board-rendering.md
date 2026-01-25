# Game Board Rendering in Phoenix LiveView

Status: **Research** | Date: 2026-01-25

## Executive Summary

The recommended approach for rendering interactive game boards in Lilbots is **HTML/CSS grid for layout + inline SVG for visual elements**, implemented as a generic `GameBoard` function component with game-specific renderers. Game state changes should propagate via the existing PubSub pattern already used in the meta preset engine, with ETS remaining the state store. No external JS libraries are needed -- pure LiveView server-rendered HTML is sufficient for the board complexity levels required (5x5 Codenames, 3x3 tic-tac-toe, card hands of 5-13 cards).

---

## Context

Lilbots currently runs all games as text-only interactions. The `CodenamesBoard` module (`lib/lilbots/tools/codenames_board.ex`) stores a 5x5 grid in ETS with word assignments, reveal states, and team colors. The meta preset engine (`lib/lilbots/meta_presets/engine.ex`) orchestrates game phases and turns. The `MetaPresetLive` LiveView (`lib/lilbots_web/live/meta_preset_live.ex`) displays session results as a collapsible list of text responses.

The goal is to render **visual game boards alongside the chat transcript** -- not to replace the chat but to augment it. When an agent uses the `reveal_word` tool or makes a tic-tac-toe move, the board should visually update in real time.

---

## Question 1: Rendering Approach -- SVG, Canvas, HTML/CSS Grid, or JS Library?

### Options Evaluated

#### Option A: HTML/CSS Grid with Tailwind (Recommended)

Pure HTML divs arranged with CSS grid, styled with Tailwind classes already in use throughout the project.

**Pros:**
- Zero additional dependencies
- Fully compatible with LiveView's diff system (each cell is a discrete DOM element)
- Tailwind utilities already available (`grid`, `grid-cols-5`, `grid-rows-5`, etc.)
- Matches project's neubrutalist aesthetic (sharp borders, glow effects)
- Individual cells can have `phx-click` handlers trivially
- Accessible by default (screen readers handle HTML better than SVG/Canvas)
- The chess-in-LiveView tutorial by Ben Smithgall uses exactly this pattern: CSS grid for the board, SVG for pieces within cells

**Cons:**
- Less suitable for freeform layouts (not an issue for grid/card games)
- Animations require CSS transitions or JS hooks (but project already has animation CSS)

**Integration complexity:** Minimal. Uses existing Tailwind + CSS patterns.

**Example for a 5x5 Codenames board:**

```heex
<div class="grid grid-cols-5 gap-1">
  <%= for row <- @board.grid, cell <- row do %>
    <div class={[
      "p-2 text-center font-mono text-xs border-2 transition-all cursor-default",
      cell_bg_class(cell, @view_type)
    ]}>
      <span class="text-gray-100 font-bold"><%= cell.word %></span>
    </div>
  <% end %>
</div>
```

#### Option B: Inline SVG

Server-rendered SVG elements within HEEx templates. The project already uses SVG for wire visualization (`lib/lilbots_web/components/wire.ex`).

**Pros:**
- Already proven in the codebase (Wire component)
- Good for visual flourishes (glows, gradients, animations)
- Scales well visually (vector-based)
- The Alembic "Blast" game renders a full Asteroids-style arena at 60fps using LiveView + SVG

**Cons:**
- More verbose markup for simple grids
- LiveView has had historical issues with SVG in stateful LiveComponents (GitHub issue #856)
- Grid alignment requires manual coordinate math
- Less natural for text-heavy boards (Codenames words)
- SVG performance ceiling at ~5000 nodes (irrelevant for our scale)

**Integration complexity:** Low-Medium. SVG patterns already exist but grid math is manual.

**Best for:** Decorative overlays, animated state transitions, game piece icons.

#### Option C: HTML Canvas via JS Hook

A JavaScript canvas element managed by a LiveView hook, receiving state updates from the server.

**Pros:**
- Best raw rendering performance
- Full pixel control

**Cons:**
- Breaks LiveView's server-rendering model
- Requires significant JS code (project currently has minimal JS)
- Canvas is not accessible (no DOM elements for screen readers)
- State sync is manual (push events from server, render in JS)
- Cannot use `phx-click` on canvas elements -- must implement click detection in JS
- Overkill for simple grid/card games

**Integration complexity:** High. Would require a new JS hook per game type.

**Not recommended** for this use case.

#### Option D: External JS Library (e.g., Phaser, PixiJS, Konva)

A JS game framework rendering into a canvas/WebGL context, managed by a LiveView hook.

**Pros:**
- Professional game rendering capabilities
- Rich animation and interaction systems

**Cons:**
- Massive bundle size (Phaser: ~1MB, PixiJS: ~500KB)
- Completely disconnected from LiveView rendering
- Requires JS expertise the project may not need
- Overkill by orders of magnitude for tic-tac-toe and word grids
- Creates two separate rendering pipelines (LiveView + game engine)

**Integration complexity:** Very High.

**Not recommended.**

### Verdict

**Use HTML/CSS Grid for board layout. Use inline SVG for decorative elements (icons, status indicators, team markers).** This is the lightest-weight approach, fully aligned with the project's existing patterns, and sufficient for every game type listed in `docs/agent-games.md`.

---

## Question 2: Game State Propagation -- PubSub to LiveView

### Current Architecture

The meta preset engine already follows this flow:

```
Engine.step() -> Agent.chat_sync() -> Tool.execute() -> ETS update
                                                          |
MetaPresetLive <- Engine.get_state() (polled after step)
```

The issue: board state in ETS is updated by tools (e.g., `reveal_word`), but the LiveView only sees results after the full step completes. There is no real-time push of board changes.

### Recommended Architecture

Add PubSub broadcasts from game tool modules when state changes:

```
Tool.execute() -> ETS update -> PubSub.broadcast("game:#{session_id}", {:board_updated, board})
                                    |
MetaPresetLive.handle_info({:board_updated, board}) -> assign(:board_state, board)
```

**Implementation approach:**

1. **In tool modules** (e.g., `CodenamesBoard.execute_reveal/1`), after updating ETS:

```elixir
# After :ets.insert(@table, {key, new_board})
Phoenix.PubSub.broadcast(
  Lilbots.PubSub,
  "game:#{session_id}",
  {:board_updated, %{game_type: :codenames, board: new_board}}
)
```

2. **In MetaPresetLive.mount/3**, subscribe to game topic:

```elixir
if connected?(socket) do
  Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
  # Subscribe to game events if session exists
  if socket.assigns.session_id do
    Phoenix.PubSub.subscribe(Lilbots.PubSub, "game:#{socket.assigns.session_id}")
  end
end
```

3. **In MetaPresetLive.handle_info/2**, handle board updates:

```elixir
def handle_info({:board_updated, %{game_type: game_type, board: board}}, socket) do
  {:noreply,
   socket
   |> assign(:board_state, board)
   |> assign(:board_game_type, game_type)}
end
```

This pattern is identical to how the dashboard already handles `:agent_created` and `:agent_removed` events. The MetaPresetLive already has a catch-all `handle_info(_, socket)` clause.

### When to Subscribe

Subscribe when a session starts (in the `start_session` event handler), not at mount time:

```elixir
def handle_event("start_session", _params, socket) do
  # ... existing session start logic ...
  case Engine.start_session(preset.id, assignments, opts) do
    {:ok, session_id} ->
      if connected?(socket) do
        Phoenix.PubSub.subscribe(Lilbots.PubSub, "game:#{session_id}")
      end
      # ... rest of handler ...
  end
end
```

---

## Question 3: Existing Elixir/Phoenix Game Board Libraries

### Libraries Found

There are **no established Elixir/Phoenix libraries** specifically for game board rendering. This is expected -- LiveView's component system makes it straightforward to build game boards without a dedicated library.

**Related libraries:**
- **Contex** -- Server-side SVG chart rendering for LiveView (bar charts, line charts). Not useful for game boards but demonstrates the SVG-in-LiveView pattern.
- **Surface UI** -- Component library built on LiveView with declarative properties. Could be used but adds a dependency the project does not otherwise need.
- **SaladUI** -- Phoenix LiveView component library inspired by shadcn UI. Provides general UI components but nothing game-specific.

### Established Patterns

Several open-source Phoenix LiveView games demonstrate proven patterns:

1. **Chess in LiveView** (bensmithgall.com) -- CSS grid board, SVG pieces, `phx-click` for moves. The most directly applicable reference.
2. **Blast** (Alembic) -- Full SVG arena rendered at 60fps. Demonstrates GenServer -> PubSub -> LiveView -> SVG pipeline.
3. **Demon Spirit** -- Abstract board game on 5x5 grid using LiveView.
4. **generals.io clone** -- Strategy game with grid-based territory.

The consistent pattern across all of these: **no external library, just LiveView function components rendering HTML/SVG**.

### Verdict

Build custom function components. The project already has the exact patterns needed (`Wire` component, `WireTracker` hook, neubrutalist CSS). A library would add dependency risk without meaningful time savings.

---

## Question 4: Generic Game Renderer Architecture

### Design: Protocol-Based Game Renderer

Define a behaviour (protocol) that each game implements, then use a single generic board component that dispatches to the appropriate renderer.

#### The GameRenderer Behaviour

```elixir
# lib/lilbots/games/game_renderer.ex
defmodule Lilbots.Games.GameRenderer do
  @moduledoc """
  Behaviour for rendering game boards.
  Each game type implements this to provide visual representation.
  """

  @doc "Returns the game type atom (e.g., :codenames, :tic_tac_toe)"
  @callback game_type() :: atom()

  @doc "Extracts renderable board state from ETS/raw game state"
  @callback board_state(session_id :: String.t()) :: {:ok, map()} | {:error, atom()}

  @doc "Returns CSS classes for the board container"
  @callback board_classes() :: String.t()
end
```

#### Game-Specific Renderers as Function Components

Rather than using the behaviour for rendering (which would fight LiveView's HEEx model), use the behaviour for state extraction and put rendering in function components:

```elixir
# lib/lilbots_web/components/game_boards.ex
defmodule LilbotsWeb.Components.GameBoards do
  use Phoenix.Component

  @doc """
  Generic game board dispatcher.
  Renders the appropriate board based on game_type.
  """
  attr :game_type, :atom, required: true
  attr :board, :map, required: true
  attr :view_type, :string, default: "spectator"

  def game_board(assigns) do
    ~H"""
    <div class="neo-panel p-3 mb-4">
      <div class="text-xs font-mono text-[#ff66aa] uppercase tracking-wider mb-2">
        GAME BOARD
      </div>
      <%= case @game_type do %>
        <% :codenames -> %>
          <.codenames_board board={@board} view_type={@view_type} />
        <% :tic_tac_toe -> %>
          <.tic_tac_toe_board board={@board} />
        <% :connect_four -> %>
          <.connect_four_board board={@board} />
        <% :battleship -> %>
          <.battleship_board board={@board} view_type={@view_type} />
        <% :card_game -> %>
          <.card_hand board={@board} />
        <% _ -> %>
          <.text_board board={@board} />
      <% end %>
    </div>
    """
  end

  # ── Codenames (5x5 word grid) ──

  attr :board, :map, required: true
  attr :view_type, :string, default: "spectator"

  def codenames_board(assigns) do
    ~H"""
    <div class="space-y-2">
      <!-- Score bar -->
      <div class="flex justify-between text-xs font-mono">
        <span class="text-red-400">RED: <%= @board.red_remaining %></span>
        <span class={[
          "px-2 py-0.5 border",
          if(@board.status == :game_over,
            do: "text-[#ff4444] border-[#ff4444]",
            else: "text-[#00ffff] border-[#00ffff]")
        ]}>
          <%= if @board.status == :game_over, do: "GAME OVER", else: "IN PLAY" %>
        </span>
        <span class="text-blue-400">BLUE: <%= @board.blue_remaining %></span>
      </div>

      <!-- Board grid -->
      <div class="grid grid-cols-5 gap-1">
        <%= for row <- @board.grid, cell <- row do %>
          <div class={[
            "p-2 text-center font-mono text-[11px] border-2 transition-all min-h-[48px] flex items-center justify-center",
            codenames_cell_class(cell, @view_type)
          ]}>
            <span class={[
              "font-bold leading-tight",
              if(cell.revealed, do: "text-white", else: "text-gray-200")
            ]}>
              <%= String.upcase(cell.word) %>
            </span>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp codenames_cell_class(cell, view_type) do
    cond do
      cell.revealed ->
        case cell.team do
          :red -> "bg-red-900/60 border-red-500 glow-pulse-red"
          :blue -> "bg-blue-900/60 border-blue-500"
          :neutral -> "bg-gray-800/60 border-gray-600"
          :assassin -> "bg-black border-[#ff4444] glow-pulse-red"
        end

      view_type == "spymaster" ->
        case cell.team do
          :red -> "bg-red-900/20 border-red-800/50"
          :blue -> "bg-blue-900/20 border-blue-800/50"
          :neutral -> "bg-[#111118] border-[#2a2a35]"
          :assassin -> "bg-[#111118] border-[#ff4444]/30"
        end

      true ->
        "bg-[#111118] border-[#2a2a35] hover:border-[#ff66aa]/50"
    end
  end

  # ── Tic-Tac-Toe (3x3 grid) ──

  attr :board, :map, required: true

  def tic_tac_toe_board(assigns) do
    ~H"""
    <div class="grid grid-cols-3 gap-1 max-w-[200px] mx-auto">
      <%= for {cell, idx} <- Enum.with_index(List.flatten(@board.grid)) do %>
        <div class={[
          "aspect-square flex items-center justify-center border-2 font-mono text-3xl font-bold transition-all",
          ttt_cell_class(cell)
        ]}>
          <%= case cell do %>
            <% :x -> %><span class="text-[#00ffff]">X</span>
            <% :o -> %><span class="text-[#ff66aa]">O</span>
            <% nil -> %><span class="text-gray-700"><%= idx + 1 %></span>
          <% end %>
        </div>
      <% end %>
    </div>
    <div class="text-center mt-2 font-mono text-xs text-gray-500">
      <%= case @board.status do %>
        <% :in_progress -> %>
          <span class="text-[#ffaa00]">
            <%= String.upcase(to_string(@board.current_turn)) %>'s turn
          </span>
        <% :x_wins -> %><span class="text-[#00ffff]">X WINS</span>
        <% :o_wins -> %><span class="text-[#ff66aa]">O WINS</span>
        <% :draw -> %><span class="text-gray-400">DRAW</span>
      <% end %>
    </div>
    """
  end

  defp ttt_cell_class(cell) do
    case cell do
      :x -> "bg-[#00ffff]/10 border-[#00ffff]/50"
      :o -> "bg-[#ff66aa]/10 border-[#ff66aa]/50"
      nil -> "bg-[#111118] border-[#2a2a35]"
    end
  end

  # ── Card Hand (horizontal row of cards) ──

  attr :board, :map, required: true

  def card_hand(assigns) do
    ~H"""
    <div class="space-y-3">
      <%= for {player, hand} <- @board.hands do %>
        <div>
          <div class="text-xs font-mono text-[#ffaa00] mb-1">
            <%= String.upcase(to_string(player)) %>
          </div>
          <div class="flex gap-1 flex-wrap">
            <%= for card <- hand do %>
              <div class={[
                "w-12 h-16 border-2 flex items-center justify-center font-mono text-sm font-bold",
                card_class(card)
              ]}>
                <%= card.display %>
              </div>
            <% end %>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp card_class(card) do
    case card.suit do
      :hearts -> "bg-red-900/30 border-red-700 text-red-400"
      :diamonds -> "bg-red-900/30 border-red-700 text-red-400"
      :clubs -> "bg-[#111118] border-gray-600 text-gray-300"
      :spades -> "bg-[#111118] border-gray-600 text-gray-300"
      _ -> "bg-[#111118] border-[#2a2a35] text-gray-400"
    end
  end

  # ── Connect Four (7x6 grid) ──

  attr :board, :map, required: true

  def connect_four_board(assigns) do
    ~H"""
    <div class="space-y-1">
      <!-- Column numbers -->
      <div class="grid grid-cols-7 gap-1 max-w-[280px] mx-auto">
        <%= for col <- 1..7 do %>
          <div class="text-center font-mono text-[10px] text-gray-600"><%= col %></div>
        <% end %>
      </div>
      <!-- Board (top row = row 6, bottom = row 1) -->
      <div class="grid grid-cols-7 gap-1 max-w-[280px] mx-auto bg-blue-900/30 border-2 border-blue-800 p-1">
        <%= for row <- Enum.reverse(@board.grid), cell <- row do %>
          <div class="aspect-square rounded-full border-2 flex items-center justify-center"
               style={c4_cell_style(cell)}>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp c4_cell_style(cell) do
    case cell do
      :red -> "background: #dc2626; border-color: #f87171;"
      :yellow -> "background: #eab308; border-color: #facc15;"
      nil -> "background: #0a0a0f; border-color: #2a2a35;"
    end
  end

  # ── Battleship (10x10 grid) ──

  attr :board, :map, required: true
  attr :view_type, :string, default: "spectator"

  def battleship_board(assigns) do
    ~H"""
    <div class="grid grid-cols-2 gap-4">
      <%= for {label, grid} <- [{"YOUR BOARD", @board.own_grid}, {"TRACKING", @board.tracking_grid}] do %>
        <div>
          <div class="text-[10px] font-mono text-[#ffaa00] mb-1"><%= label %></div>
          <div class="grid grid-cols-10 gap-px">
            <%= for row <- grid, cell <- row do %>
              <div class={[
                "w-5 h-5 border text-[8px] flex items-center justify-center font-mono",
                battleship_cell_class(cell)
              ]}>
                <%= battleship_cell_marker(cell) %>
              </div>
            <% end %>
          </div>
        </div>
      <% end %>
    </div>
    """
  end

  defp battleship_cell_class(cell) do
    case cell do
      :empty -> "bg-blue-950/50 border-blue-900/30"
      :ship -> "bg-gray-700 border-gray-600"
      :hit -> "bg-red-900/60 border-red-500"
      :miss -> "bg-blue-900/30 border-blue-700"
      _ -> "bg-[#111118] border-[#2a2a35]"
    end
  end

  defp battleship_cell_marker(cell) do
    case cell do
      :hit -> "X"
      :miss -> "~"
      _ -> ""
    end
  end

  # ── Fallback: Text Board ──

  attr :board, :map, required: true

  def text_board(assigns) do
    ~H"""
    <pre class="font-mono text-xs text-gray-400 bg-[#0a0a0f] p-3 border border-[#2a2a35] overflow-x-auto">
      <%= inspect(@board, pretty: true, limit: :infinity) %>
    </pre>
    """
  end
end
```

### Supported Game Types

| Game Type | Grid Size | Renderer | Visual Elements |
|-----------|-----------|----------|-----------------|
| Codenames | 5x5 | `codenames_board/1` | Colored word tiles, reveal animation |
| Tic-Tac-Toe | 3x3 | `tic_tac_toe_board/1` | X/O markers, win highlight |
| Connect Four | 7x6 | `connect_four_board/1` | Colored discs in blue frame |
| Battleship | 10x10 x2 | `battleship_board/1` | Dual grids, hit/miss markers |
| Card games | Variable | `card_hand/1` | Suit-colored card faces |
| Hangman | N/A | `text_board/1` (or custom) | ASCII art figure |
| Others | N/A | `text_board/1` | Formatted game state dump |

---

## Question 5: LiveComponent vs Function Component

### Analysis

**Function components** (recommended) are stateless functions that receive assigns and return HEEx. They are simpler, composable, and sufficient when the parent LiveView owns the state.

**LiveComponents** are stateful, with their own lifecycle (`mount`, `update`, `handle_event`). They are appropriate when a component needs to manage its own state independently.

### Recommendation: Function Components

For game boards in Lilbots, **function components are the right choice** because:

1. **The LiveView already owns the state.** The MetaPresetLive assigns `:board_state` and `:board_game_type` from PubSub events. The board component just renders what it receives.

2. **No independent board interactions.** Agents interact with the board via tools, not via user clicks. The human user is a spectator. There are no `phx-click` events needed on board cells (agents use text commands, not UI clicks).

3. **Simpler mental model.** Function components have no lifecycle to manage. They re-render whenever their assigns change, which is exactly the behavior needed.

4. **Consistent with project patterns.** The existing `Wire` component (`lib/lilbots_web/components/wire.ex`) is a function component. The game board components should follow the same pattern.

5. **Performance.** Function components have less overhead than LiveComponents. LiveView efficiently diffs the output of function components when assigns change.

If future requirements add human-interactive boards (e.g., clicking a cell to make a move as a player, not spectator), a LiveComponent could be considered. But even then, sending a `phx-click` event from a function component to the parent LiveView is straightforward.

### File Organization

```
lib/lilbots_web/components/
  wire.ex                    # Existing wire/cable component
  game_boards.ex             # New: all game board function components
```

One file with multiple `def` function components is cleaner than separate files per game, given that each renderer is 20-40 lines. If the file grows beyond ~500 lines, split into `game_boards/codenames.ex`, `game_boards/tic_tac_toe.ex`, etc.

---

## Question 6: Bridging ETS Game State to Visual Rendering

### Current Codenames Board State (in ETS)

From `lib/lilbots/tools/codenames_board.ex`:

```elixir
board = %{
  grid: [
    [%{word: "apple", team: :red, revealed: false}, ...],  # row 1 (5 cells)
    ...                                                      # rows 2-5
  ],
  red_remaining: 9,
  blue_remaining: 8,
  current_team: :red,
  status: :in_progress
}
```

This structure is **already directly renderable**. The `grid` is a list of rows, each row a list of cell maps. The function component iterates `for row <- @board.grid, cell <- row` and renders each cell.

### Bridge Strategy

The bridge is minimal because the ETS state is already well-structured:

1. **Reading state**: The `CodenamesBoard.get_board(session_id)` function already exists and returns `{:ok, board}`. Call it when the session starts or when a board update event arrives.

2. **Pushing updates**: Add a PubSub broadcast in `execute_reveal/1` and `execute_generate/1` after the ETS insert. This is a 3-line addition per function.

3. **Assigning to socket**: In `MetaPresetLive`, store the board in assigns:

```elixir
# In handle_event("start_session", ...) after Engine.start_session succeeds:
board_state = case CodenamesBoard.get_board(session_id) do
  {:ok, board} -> board
  _ -> nil
end
socket = assign(socket, :board_state, board_state)
socket = assign(socket, :board_game_type, detect_game_type(preset))

# In handle_info({:board_updated, payload}, socket):
def handle_info({:board_updated, %{board: board, game_type: type}}, socket) do
  {:noreply,
   socket
   |> assign(:board_state, board)
   |> assign(:board_game_type, type)}
end
```

4. **Rendering in template**: Insert the board component between the topology visualization and the results list:

```heex
<!-- In MetaPresetLive render/1, after topology visualization, before results -->
<%= if @board_state do %>
  <.game_board game_type={@board_game_type} board={@board_state} />
<% end %>
```

### For New Game Types

When adding a new game (e.g., tic-tac-toe):

1. Create an ETS-backed tool module (`lib/lilbots/tools/tic_tac_toe_board.ex`) following the `CodenamesBoard` pattern
2. Include PubSub broadcasts in state-mutating functions
3. Add a function component clause in `game_boards.ex`
4. Add the game type atom to the `case` in `game_board/1`
5. Clean up ETS in `Engine.terminate/2` (add to existing cleanup list)

### State Shape Contract

Each game tool module should export a `get_board/1` function returning a map. The map structure varies by game but should include:

```elixir
# Required keys for all game types
%{
  status: :in_progress | :game_over,
  # ... game-specific fields
}

# Codenames adds: grid, red_remaining, blue_remaining, current_team
# Tic-tac-toe adds: grid (3x3), current_turn, winner
# Connect Four adds: grid (6x7), current_player
# Card games add: hands (map of player -> cards), discard_pile, deck_size
```

---

## Integration Plan

### Phase 1: Foundation (Minimal Viable Board)

**Effort: 2-4 hours**

1. Create `/home/phiat/lab/lab26/lilbots/lib/lilbots_web/components/game_boards.ex` with:
   - `game_board/1` dispatcher
   - `codenames_board/1` renderer
   - `text_board/1` fallback

2. Add PubSub broadcast to `CodenamesBoard.execute_generate/1` and `CodenamesBoard.execute_reveal/1`

3. Add to `MetaPresetLive`:
   - `:board_state` and `:board_game_type` assigns
   - PubSub subscription on session start
   - `handle_info` for `:board_updated`
   - Board component in template

4. Import `GameBoards` in `MetaPresetLive`

### Phase 2: Tic-Tac-Toe Board

**Effort: 3-5 hours**

1. Create `lib/lilbots/tools/tic_tac_toe_board.ex` (ETS-backed, following CodenamesBoard pattern)
2. Add `tic_tac_toe_board/1` function component
3. Create tic-tac-toe meta preset pattern
4. Add cleanup to `Engine.terminate/2`

### Phase 3: Additional Games

**Effort: 2-3 hours per game**

Follow the same pattern for Connect Four, Battleship, card games, etc.

### Phase 4: Polish

**Effort: 3-5 hours**

1. Add CSS animations for state transitions (cell reveals, piece placements)
2. Add glow effects matching the neubrutalist theme
3. Consider a "board history" showing previous states (optional)

---

## Risk Analysis

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| PubSub messages arrive before LiveView subscribes | Low | Low | Read initial board state from ETS on session start |
| Board re-render causes layout shift in results panel | Medium | Low | Use fixed-height board container |
| ETS cleanup missed for new game types | Medium | Medium | Add test that verifies Engine.terminate cleans all tool tables |
| Board state grows large for complex games | Low | Low | Only track essential state; archive completed games |
| Multiple browser tabs showing same session | Low | Low | PubSub handles this naturally -- all tabs update |

---

## References

- [Building a chess application with Phoenix LiveView](https://bensmithgall.com/blog/live-view-chess-the-board) -- CSS grid board + SVG pieces pattern
- [Pushing Phoenix LiveView to the limit (Blast game)](https://alembic.com.au/blog/pushing-phoenix-liveview-to-the-limit) -- Real-time SVG game rendering at 60fps
- [Real-Time SVG Charts with Contex and LiveView](https://elixirschool.com/blog/server-side-svg-charts-with-contex-and-liveview) -- Server-side SVG rendering patterns
- [Building Real-Time Features with Phoenix LiveView and PubSub](https://elixirschool.com/blog/live-view-with-pub-sub) -- PubSub integration patterns
- [Phoenix LiveView Patterns That Scale](https://hexshift.medium.com/phoenix-liveview-patterns-that-scale-proven-architectures-for-real-time-applications-3f81c8b4c0bc) -- ETS + PubSub + LiveView architecture
- [Phoenix.LiveComponent documentation](https://hexdocs.pm/phoenix_live_view/Phoenix.LiveComponent.html) -- Board-and-cards example
- [Latency and rendering optimizations in Phoenix LiveView](https://dashbit.co/blog/latency-rendering-liveview) -- LiveView diff system performance
- [SVG vs Canvas vs WebGL Performance (2025)](https://www.svggenie.com/blog/svg-vs-canvas-vs-webgl-performance-2025) -- Rendering technology comparison
- [Build Interactive Phoenix LiveView UIs (AppSignal)](https://blog.appsignal.com/2022/01/11/build-interactive-phoenix-liveview-uis-with-components.html) -- "Arcade" game UI patterns
- Existing codebase: `lib/lilbots/tools/codenames_board.ex`, `lib/lilbots_web/components/wire.ex`, `lib/lilbots_web/live/meta_preset_live.ex`
