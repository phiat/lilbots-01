defmodule LilbotsWeb.MetaPresetLive do
  @moduledoc """
  LiveView for managing meta preset sessions.
  Allows users to select patterns, assign agents to roles, and run interactions.
  """

  use LilbotsWeb, :live_view

  alias Lilbots.{Agent, AgentSupervisor, CostTracker}
  alias Lilbots.MetaPresets.{Engine, MetaPreset, Registry}
  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Components.Wire
  import LilbotsWeb.Components.GameBoards
  import LilbotsWeb.Components.CostDisplay

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "costs")
    end

    agents = load_agents()
    presets = Registry.all()

    # Try to restore from an active session (check if any agent has session_id set)
    {session_id, session_state, results, selected_preset, role_assignments, topic} =
      restore_active_session(agents, presets)

    # Subscribe to game topic if session is active
    if connected?(socket) && session_id do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "game:#{session_id}")
    end

    game_topic = if session_id, do: "game:#{session_id}", else: nil

    {:ok,
     socket
     |> assign(:agents, agents)
     |> assign(:presets, presets)
     |> assign(:selected_preset, selected_preset)
     |> assign(:role_assignments, role_assignments)
     |> assign(:session_id, session_id)
     |> assign(:session_state, session_state)
     |> assign(:topic, topic)
     |> assign(:run_task, nil)
     |> assign(:results, results)
     |> assign(:wire_positions, %{})
     |> assign(:expanded_results, MapSet.new())
     |> assign(:run_timeout_ref, nil)
     |> assign(:board_state, nil)
     |> assign(:board_game_type, nil)
     |> assign(:game_topic, game_topic)
     |> assign(:global_cost, CostTracker.get_global_cost())}
  end

  @impl true
  def terminate(_reason, socket) do
    if topic = socket.assigns[:game_topic] do
      Phoenix.PubSub.unsubscribe(Lilbots.PubSub, topic)
    end

    :ok
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[#0a0a0f] text-gray-100 p-6">
      <div class="max-w-7xl mx-auto">
        <!-- Header -->
        <div class="flex items-center justify-between mb-6">
          <div>
            <h1 class="text-2xl font-bold text-[#ff66aa]">META PRESETS</h1>
            <p class="text-sm text-gray-500 font-mono">Structured multi-agent interactions</p>
          </div>
          <.link navigate="/" class="neo-btn px-4 py-2 text-[#00ffff] border-[#00ffff]">
            &larr; DASHBOARD
          </.link>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- Left Column: Pattern Selection + Role Assignment (1/3) -->
          <div class="space-y-4">
            <!-- Preset Selection -->
            <div class="neo-panel p-4">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-3">
                SELECT PATTERN
              </h2>
              <div class="space-y-2 max-h-48 overflow-y-auto">
                <%= for {id, preset} <- @presets do %>
                  <button
                    phx-click="select_preset"
                    phx-value-id={id}
                    class={"w-full text-left p-2 border transition-all font-mono text-xs " <>
                      if @selected_preset && @selected_preset.id == id do
                        "bg-[#ff66aa]/20 border-[#ff66aa] text-[#ff66aa]"
                      else
                        "bg-[#111118] border-[#2a2a35] hover:border-[#ff66aa]/50"
                      end}
                  >
                    <div class="font-bold">{preset.name}</div>
                    <div class="text-[10px] text-gray-600">
                      {preset.topology} | {length(preset.roles)} roles
                    </div>
                  </button>
                <% end %>
              </div>
            </div>
            
    <!-- Role Assignment -->
            <div class="neo-panel p-4">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-3">
                ASSIGN ROLES
              </h2>

              <%= if @selected_preset do %>
                <div class="space-y-3">
                  <form phx-change="form_change" phx-submit="start_session">
                    <%= for role <- @selected_preset.roles do %>
                      <% assigned_agents = get_role_agents(@role_assignments, role.id) %>
                      <% role_max = MetaPreset.role_max_agents(role) %>
                      <% role_min = MetaPreset.role_min_agents(role) %>
                      <div class="p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                        <div class="flex items-center justify-between mb-1">
                          <span class="font-mono text-xs text-[#ffaa00]">
                            {role.name}
                            <%= if role.required do %>
                              <span class="text-[#ff4444]">*</span>
                            <% end %>
                            <span class="text-gray-500 text-[10px]">
                              ({length(assigned_agents)}/{if role_max > 1,
                                do: "#{role_min}-#{role_max}",
                                else: "1"})
                            </span>
                          </span>
                        </div>
                        
    <!-- Assigned agents as chips -->
                        <%= if length(assigned_agents) > 0 do %>
                          <div class="flex flex-wrap gap-1 mb-2">
                            <%= for agent_id <- assigned_agents do %>
                              <% agent = get_agent(@agents, agent_id) %>
                              <%= if agent do %>
                                <span class="bg-[#ff66aa]/20 border border-[#ff66aa] px-2 py-0.5 text-[10px] rounded flex items-center gap-1">
                                  {agent.name}
                                  <button
                                    type="button"
                                    phx-click="remove_agent"
                                    phx-value-role={role.id}
                                    phx-value-agent={agent_id}
                                    class="text-[#ff4444] hover:text-white ml-1"
                                  >
                                    x
                                  </button>
                                </span>
                              <% end %>
                            <% end %>
                          </div>
                        <% end %>
                        
    <!-- Add agent dropdown (only if under max) -->
                        <%= if length(assigned_agents) < role_max do %>
                          <select
                            id={"add_agent_#{role.id}_#{length(assigned_agents)}"}
                            name={"role_#{role.id}"}
                            class="w-full bg-[#111118] border border-[#2a2a35] text-gray-100 p-1.5 font-mono text-xs cursor-pointer hover:border-[#ff66aa]/50"
                          >
                            <option value="">+ Add agent</option>
                            <%= for agent <- available_agents_for_role(@agents, @role_assignments, role.id) do %>
                              <option value={agent.id}>{agent.name}</option>
                            <% end %>
                          </select>
                        <% end %>
                      </div>
                    <% end %>
                    
    <!-- Topic Input -->
                    <div class="p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                      <label class="block font-mono text-xs text-[#ffaa00] mb-1">TOPIC</label>
                      <input
                        type="text"
                        name="topic"
                        value={@topic}
                        placeholder="Enter topic..."
                        class="w-full bg-[#111118] border border-[#2a2a35] text-gray-100 p-1.5 font-mono text-xs"
                      />
                    </div>
                  </form>
                  
    <!-- Start Button -->
                  <button
                    phx-click="start_session"
                    disabled={not can_start?(@selected_preset, @role_assignments)}
                    class={"w-full py-2 font-mono text-sm uppercase tracking-wider transition-all mt-2 " <>
                      if can_start?(@selected_preset, @role_assignments) do
                        "bg-[#00ff88]/20 text-[#00ff88] border border-[#00ff88] hover:bg-[#00ff88]/30"
                      else
                        "bg-gray-800 text-gray-600 border border-gray-700 cursor-not-allowed"
                      end}
                  >
                    START
                  </button>
                </div>
              <% else %>
                <p class="text-gray-500 text-xs">Select a pattern to begin</p>
              <% end %>
            </div>
          </div>
          
    <!-- Right Column: Session & Results (2/3) -->
          <div class="lg:col-span-2 neo-panel p-4 flex flex-col" style="min-height: 80vh;">
            <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-4">
              SESSION
            </h2>
            
    <!-- Topology Visualization (when roles assigned) -->
            <%= if @selected_preset && map_size(@role_assignments) > 0 do %>
              <div class="mb-4 p-3 bg-[#0a0a0f] border border-[#2a2a35]">
                <div class="text-xs font-mono text-[#ff66aa] uppercase tracking-wider mb-2">
                  TOPOLOGY: {@selected_preset.topology}
                </div>
                <div class="relative" id="meta-wire-container" phx-hook="WireTracker">
                  <!-- Wire overlay -->
                  <.wire_overlay
                    connections={topology_connections(@selected_preset, @role_assignments)}
                    positions={@wire_positions}
                    active_wires={%{}}
                    in_front={true}
                  />
                  <!-- Agent nodes -->
                  <div class="flex flex-wrap gap-3 justify-center py-4">
                    <%= for {role_id, agent_ids} <- @role_assignments do %>
                      <%= for agent_id <- List.wrap(agent_ids) do %>
                        <% agent = get_agent(@agents, agent_id) %>
                        <%= if agent do %>
                          <div
                            class="p-2 bg-[#111118] border border-[#ff66aa]/50 text-center min-w-[80px]"
                            data-agent-id={agent_id}
                          >
                            <div class="flex items-center justify-center gap-1 mb-1">
                              <span class="w-2 h-2 rounded-full bg-[#00ff88]"></span>
                              <span class="connection-port w-3 h-3 rounded-full border-2 bg-[#ff66aa]/30 border-[#ff66aa]">
                              </span>
                            </div>
                            <div class="text-xs font-mono text-gray-300 truncate max-w-[70px]">
                              {agent.name}
                            </div>
                            <div class="text-[10px] font-mono text-[#ffaa00]">
                              {role_id}
                            </div>
                          </div>
                        <% end %>
                      <% end %>
                    <% end %>
                  </div>
                </div>
              </div>
            <% end %>

            <%= if @session_state do %>
              <!-- Session Info -->
              <div class="mb-4 p-3 bg-[#0a0a0f] border border-[#2a2a35]">
                <div class="flex justify-between text-xs font-mono">
                  <span class="text-gray-500">STATUS</span>
                  <span class={status_color(@session_state.status)}>
                    {@session_state.status}
                  </span>
                </div>
                <div class="flex justify-between text-xs font-mono mt-1">
                  <span class="text-gray-500">PHASE</span>
                  <span class="text-[#ffaa00]">
                    {phase_name(@session_state)}
                  </span>
                </div>
                <div class="flex justify-between text-xs font-mono mt-1">
                  <span class="text-gray-500">TURN</span>
                  <span class="text-gray-300">
                    {@session_state.current_turn}
                  </span>
                </div>
                <div class="flex justify-between items-center text-xs font-mono mt-1">
                  <span class="text-gray-500">COST</span>
                  <.cost_badge cost={@global_cost.total_cost} tokens={@global_cost.total_tokens} />
                </div>
              </div>
              
    <!-- Game Board (visual rendering) -->
              <%= if @board_state do %>
                <.game_board game_type={@board_game_type} board={@board_state} />
              <% end %>
              
    <!-- Controls -->
              <div class="flex gap-2 mb-4">
                <button
                  phx-click="step"
                  disabled={@session_state.status in [:running, :completed]}
                  class="flex-1 py-2 font-mono text-sm bg-[#00ffff]/20 text-[#00ffff] border border-[#00ffff] disabled:opacity-50 transition-all"
                >
                  <%= if @session_state.status == :running do %>
                    <span class="inline-flex items-center gap-2">
                      <span class="animate-spin">⟳</span> RUNNING...
                    </span>
                  <% else %>
                    STEP
                  <% end %>
                </button>
                <button
                  phx-click="run_all"
                  disabled={@session_state.status in [:running, :completed]}
                  class="flex-1 py-2 font-mono text-sm bg-[#ff66aa]/20 text-[#ff66aa] border border-[#ff66aa] disabled:opacity-50 transition-all"
                >
                  <%= if @session_state.status == :running do %>
                    <span class="inline-flex items-center gap-2">
                      <span class="animate-spin">⟳</span> RUNNING...
                    </span>
                  <% else %>
                    RUN ALL
                  <% end %>
                </button>
              </div>
              
    <!-- Results Header -->
              <div class="flex items-center justify-between mb-2">
                <span class="text-xs font-mono text-gray-500">{length(@results)} responses</span>
                <%= if length(@results) > 0 do %>
                  <div class="flex gap-2">
                    <button
                      phx-click="expand_all"
                      class="text-[10px] font-mono text-[#00ffff] hover:underline"
                    >
                      Expand All
                    </button>
                    <button
                      phx-click="collapse_all"
                      class="text-[10px] font-mono text-gray-500 hover:underline"
                    >
                      Collapse All
                    </button>
                  </div>
                <% end %>
              </div>
              
    <!-- Results -->
              <div class="flex-1 overflow-y-auto space-y-3">
                <%= for {result, idx} <- Enum.with_index(Enum.reverse(@results)) do %>
                  <% is_expanded = MapSet.member?(@expanded_results, idx) %>
                  <% result_key = "result-#{idx}" %>
                  <div class="bg-[#0a0a0f] border border-[#2a2a35]">
                    <!-- Header (always visible, clickable) -->
                    <button
                      phx-click="toggle_result"
                      phx-value-idx={idx}
                      class="w-full p-3 flex items-center justify-between hover:bg-[#111118] transition-colors"
                    >
                      <div class="flex items-center gap-3">
                        <span class={"transform transition-transform " <> if is_expanded, do: "rotate-90", else: ""}>
                          ▶
                        </span>
                        <span class="text-[#ffaa00] font-mono text-sm font-bold">
                          {result.role_id}
                        </span>
                        <span class="text-gray-500 text-xs">{result.phase_id}</span>
                      </div>
                      <%= if Map.has_key?(result, :metrics) do %>
                        <span class="text-gray-600 text-[10px] font-mono">
                          {result.metrics.completion_tokens} tokens
                        </span>
                      <% end %>
                    </button>
                    
    <!-- Content (collapsible) -->
                    <div
                      class={"px-3 pb-3 " <> if is_expanded, do: "", else: "hidden"}
                      id={result_key}
                    >
                      <%= if Map.has_key?(result, :content) do %>
                        <div class="text-gray-300 prose prose-invert prose-sm max-w-none text-sm leading-relaxed">
                          {Markdown.render(result.content)}
                        </div>
                        <%= if Map.has_key?(result, :metrics) do %>
                          <div class="mt-2 pt-2 border-t border-[#2a2a35] text-[10px] font-mono text-gray-600">
                            {result.metrics.duration_ms}ms | {result.metrics.total_tokens} tokens | {result.metrics.tokens_per_second} tok/s
                          </div>
                        <% end %>
                      <% else %>
                        <p class="text-[#ff4444] text-sm">Error: {inspect(result.error)}</p>
                      <% end %>
                    </div>
                  </div>
                <% end %>
              </div>
            <% else %>
              <p class="text-gray-500 text-sm">No active session</p>
            <% end %>
          </div>
        </div>
      </div>
    </div>
    """
  end

  # Event Handlers

  @impl true
  def handle_event("select_preset", %{"id" => id}, socket) do
    preset_atom = safe_to_atom(id)

    case preset_atom && Registry.get(preset_atom) do
      {:ok, preset} ->
        {:noreply,
         socket
         |> assign(:selected_preset, preset)
         |> assign(:role_assignments, %{})
         |> assign(:session_id, nil)
         |> assign(:session_state, nil)
         |> assign(:results, [])
         |> assign(:board_state, nil)
         |> assign(:board_game_type, nil)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("form_change", params, socket) do
    # Handle topic change
    socket =
      if Map.has_key?(params, "topic") do
        assign(socket, :topic, params["topic"])
      else
        socket
      end

    # Handle role assignments - add agent to role's list
    socket =
      params
      |> Enum.filter(fn {k, _v} -> String.starts_with?(k, "role_") end)
      |> Enum.reduce(socket, &maybe_assign_role/2)

    {:noreply, socket}
  end

  def handle_event("remove_agent", %{"role" => role_str, "agent" => agent_id}, socket) do
    role_id = safe_to_atom(role_str)

    if role_id do
      current_list = get_role_agents(socket.assigns.role_assignments, role_id)
      new_list = Enum.reject(current_list, &(&1 == agent_id))

      assignments =
        if new_list == [] do
          Map.delete(socket.assigns.role_assignments, role_id)
        else
          Map.put(socket.assigns.role_assignments, role_id, new_list)
        end

      {:noreply, assign(socket, :role_assignments, assignments)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("start_session", _params, socket) do
    require Logger
    preset = socket.assigns.selected_preset
    assignments = socket.assigns.role_assignments
    topic = socket.assigns.topic

    Logger.warning(
      "START_SESSION: preset=#{inspect(preset.id)}, assignments=#{inspect(assignments)}"
    )

    opts = if topic != "", do: [topic: topic], else: []

    try do
      case Engine.start_session(preset.id, assignments, opts) do
        {:ok, session_id} ->
          Logger.warning("START_SESSION: success, session_id=#{session_id}")
          state = Engine.get_state(session_id)

          # Unsubscribe from previous game topic if any
          if old_topic = socket.assigns[:game_topic] do
            Phoenix.PubSub.unsubscribe(Lilbots.PubSub, old_topic)
          end

          # Subscribe to game board updates for this session
          new_topic = "game:#{session_id}"

          if connected?(socket) do
            Phoenix.PubSub.subscribe(Lilbots.PubSub, new_topic)
          end

          {:noreply,
           socket
           |> assign(:session_id, session_id)
           |> assign(:session_state, state)
           |> assign(:results, [])
           |> assign(:board_state, nil)
           |> assign(:board_game_type, detect_game_type(preset))
           |> assign(:game_topic, new_topic)}

        {:error, reason} ->
          Logger.warning("START_SESSION: error=#{inspect(reason)}")
          {:noreply, put_flash(socket, :error, "Failed to start: #{inspect(reason)}")}
      end
    rescue
      e ->
        Logger.error("START_SESSION: exception=#{inspect(e)}")
        {:noreply, put_flash(socket, :error, "Exception: #{inspect(e)}")}
    end
  end

  def handle_event("step", _params, socket) do
    send(self(), :do_step)
    session_state = %{socket.assigns.session_state | status: :running}
    {:noreply, assign(socket, :session_state, session_state)}
  end

  def handle_event("run_all", _params, socket) do
    require Logger
    session_id = socket.assigns.session_id

    Logger.info("RUN_ALL: Starting autonomous run for session #{session_id}")

    # Start autonomous execution - Engine runs independently
    Engine.run_autonomous(session_id)

    session_state = %{socket.assigns.session_state | status: :running}

    {:noreply, assign(socket, :session_state, session_state)}
  end

  def handle_event("toggle_result", %{"idx" => idx_str}, socket) do
    idx = String.to_integer(idx_str)
    expanded = socket.assigns.expanded_results

    updated =
      if MapSet.member?(expanded, idx) do
        MapSet.delete(expanded, idx)
      else
        MapSet.put(expanded, idx)
      end

    {:noreply, assign(socket, :expanded_results, updated)}
  end

  def handle_event("expand_all", _params, socket) do
    result_count = length(socket.assigns.results)

    expanded =
      if result_count > 0,
        do: MapSet.new(0..(result_count - 1)),
        else: MapSet.new()

    {:noreply, assign(socket, :expanded_results, expanded)}
  end

  def handle_event("collapse_all", _params, socket) do
    {:noreply, assign(socket, :expanded_results, MapSet.new())}
  end

  def handle_event("wire_positions_updated", %{"positions" => positions}, socket) do
    wire_positions =
      positions
      |> Enum.map(fn {id, %{"x" => x, "y" => y}} -> {id, %{x: x, y: y}} end)
      |> Map.new()

    {:noreply, assign(socket, :wire_positions, wire_positions)}
  end

  @impl true
  def handle_info(:do_step, socket) do
    session_id = socket.assigns.session_id

    case Engine.step(session_id) do
      {:ok, responses} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:session_state, state)
         |> assign(:results, socket.assigns.results ++ responses)}

      {:done, responses} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:session_state, state)
         |> assign(:results, socket.assigns.results ++ responses)}

      {:error, reason} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:session_state, state)
         |> put_flash(:error, "Step failed: #{inspect(reason)}")}
    end
  end

  # Handle successful task completion from Task.Supervisor.async_nolink
  def handle_info({ref, {:ok, all_results}}, socket) when is_reference(ref) do
    # Flush the DOWN message since the task completed normally
    Process.demonitor(ref, [:flush])
    cancel_timeout(socket)

    state = Engine.get_state(socket.assigns.session_id)
    flat_results = List.flatten(all_results)

    {:noreply,
     socket
     |> assign(:run_task, nil)
     |> assign(:run_timeout_ref, nil)
     |> assign(:session_state, state)
     |> assign(:results, flat_results)}
  end

  def handle_info({ref, {:error, reason, partial_results}}, socket) when is_reference(ref) do
    # Flush the DOWN message since we handled the result
    Process.demonitor(ref, [:flush])
    cancel_timeout(socket)

    state = Engine.get_state(socket.assigns.session_id)
    flat_results = List.flatten(partial_results)

    {:noreply,
     socket
     |> assign(:run_task, nil)
     |> assign(:run_timeout_ref, nil)
     |> assign(:session_state, state)
     |> assign(:results, flat_results)
     |> put_flash(:error, "Run failed: #{inspect(reason)}")}
  end

  # Handle task crash (DOWN message from monitored task)
  def handle_info({:DOWN, ref, :process, _pid, reason}, socket) do
    require Logger

    # Only handle if this is our run_task
    case socket.assigns[:run_task] do
      %Task{ref: ^ref} ->
        cancel_timeout(socket)
        Logger.error("RUN_ALL: Task crashed with reason: #{inspect(reason)}")

        session_state = %{socket.assigns.session_state | status: :error}

        {:noreply,
         socket
         |> assign(:run_task, nil)
         |> assign(:run_timeout_ref, nil)
         |> assign(:session_state, session_state)
         |> put_flash(:error, "Task crashed: #{inspect(reason)}")}

      _ ->
        # Not our task, ignore
        {:noreply, socket}
    end
  end

  def handle_info({:board_updated, %{game_type: game_type, board: board}}, socket) do
    {:noreply,
     socket
     |> assign(:board_state, board)
     |> assign(:board_game_type, game_type)}
  end

  def handle_info({:agent_created, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  def handle_info({:agent_removed, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  # Refresh agent display when status/response changes
  def handle_info({:agent_updated, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  def handle_info({:agent_responded, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  def handle_info({:cost_updated, summary}, socket) do
    {:noreply, assign(socket, :global_cost, summary)}
  end

  # Real-time agent response from Engine (broadcast after each agent completes)
  def handle_info({:agent_response, response}, socket) do
    # Append to results immediately so UI updates in real-time
    # Also refresh agents to show updated last_response
    {:noreply,
     socket
     |> assign(:results, socket.assigns.results ++ [response])
     |> assign(:agents, load_agents())}
  end

  # Autonomous mode: phase progress
  def handle_info({:phase_progress, _responses, _phase_idx, _turn}, socket) do
    case safe_get_state(socket.assigns.session_id) do
      {:ok, state} ->
        {:noreply,
         socket
         |> assign(:session_state, state)
         |> assign(:results, state.results)
         |> assign(:agents, load_agents())}

      :error ->
        {:noreply, socket |> assign(:session_id, nil) |> assign(:session_state, nil)}
    end
  end

  # Autonomous mode: phase complete
  def handle_info({:phase_complete, _responses, _phase_idx}, socket) do
    case safe_get_state(socket.assigns.session_id) do
      {:ok, state} ->
        {:noreply,
         socket
         |> assign(:session_state, state)
         |> assign(:results, state.results)
         |> assign(:agents, load_agents())}

      :error ->
        {:noreply, socket |> assign(:session_id, nil) |> assign(:session_state, nil)}
    end
  end

  # Autonomous mode: session complete
  def handle_info({:session_complete, _responses, _all_results}, socket) do
    case safe_get_state(socket.assigns.session_id) do
      {:ok, state} ->
        {:noreply,
         socket
         |> assign(:session_state, state)
         |> assign(:results, state.results)
         |> assign(:agents, load_agents())}

      :error ->
        {:noreply, socket |> assign(:session_id, nil) |> assign(:session_state, nil)}
    end
  end

  def handle_info(_, socket), do: {:noreply, socket}

  # Helpers

  defp load_agents do
    AgentSupervisor.list_agents()
    |> Enum.map(&Agent.get_state/1)
    |> Enum.filter(&is_map/1)
    |> Enum.sort_by(& &1.name)
  end

  defp can_start?(nil, _), do: false

  defp can_start?(preset, assignments) do
    # Check each role has at least min_agents assigned (if required)
    Enum.all?(preset.roles, fn role ->
      agent_count = length(get_role_agents(assignments, role.id))
      role_min = MetaPreset.role_min_agents(role)

      if role.required do
        agent_count >= role_min
      else
        # Optional roles can have 0 or >= min_agents
        agent_count == 0 or agent_count >= role_min
      end
    end)
  end

  defp status_color(:ready), do: "text-[#00ffff]"
  defp status_color(:running), do: "text-[#ffaa00]"
  defp status_color(:completed), do: "text-[#00ff88]"
  defp status_color(:paused), do: "text-gray-400"
  defp status_color(:error), do: "text-[#ff4444]"
  defp status_color(_), do: "text-gray-400"

  defp phase_name(%{meta_preset: preset, current_phase_index: idx}) do
    case Enum.at(preset.phases, idx) do
      nil -> "Complete"
      phase -> phase.name
    end
  end

  # Compute connections based on topology and role assignments
  # Returns list of {from_agent_id, to_agent_id} tuples
  defp topology_connections(nil, _), do: []
  defp topology_connections(_, assignments) when map_size(assignments) < 2, do: []

  defp topology_connections(preset, assignments) do
    agent_ids = flatten_agent_ids(assignments)
    ordered_ids = ordered_role_agents(preset, assignments)
    build_topology_edges(preset.topology, agent_ids, ordered_ids)
  end

  defp flatten_agent_ids(assignments) do
    assignments |> Map.values() |> List.flatten() |> Enum.filter(&(&1 != nil))
  end

  defp ordered_role_agents(preset, assignments) do
    Enum.flat_map(preset.roles, fn role -> get_role_agents(assignments, role.id) end)
  end

  defp build_topology_edges(:broadcast, agent_ids, _ordered) do
    for a <- agent_ids, b <- agent_ids, a < b, do: {a, b}
  end

  defp build_topology_edges(:chain, _agent_ids, ordered_ids) do
    sequential_edges(ordered_ids)
  end

  defp build_topology_edges(:ring, _agent_ids, ordered_ids) do
    chain = sequential_edges(ordered_ids)

    if length(ordered_ids) > 2 do
      [{List.last(ordered_ids), List.first(ordered_ids)} | chain]
    else
      chain
    end
  end

  defp build_topology_edges(:star, agent_ids, _ordered) do
    case agent_ids do
      [hub | spokes] -> Enum.map(spokes, fn spoke -> {hub, spoke} end)
      _ -> []
    end
  end

  defp build_topology_edges(:tree, agent_ids, _ordered) do
    case agent_ids do
      [root | children] -> Enum.map(children, fn child -> {root, child} end)
      _ -> []
    end
  end

  defp build_topology_edges(_topology, _agent_ids, _ordered), do: []

  defp sequential_edges(ordered_ids) do
    ordered_ids
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] -> {a, b} end)
  end

  # Detect game type from preset for board rendering
  defp detect_game_type(%{id: :codenames}), do: :codenames
  defp detect_game_type(%{id: :tic_tac_toe}), do: :tic_tac_toe
  defp detect_game_type(_), do: nil

  # Get agent by ID from list
  defp get_agent(agents, id) do
    Enum.find(agents, fn a -> a.id == id end)
  end

  # Safe atom conversion - returns nil if atom doesn't exist
  defp safe_to_atom(str) when is_binary(str) do
    String.to_existing_atom(str)
  rescue
    ArgumentError -> nil
  end

  # Safely get Engine state, returning :error if session is nil or dead
  defp safe_get_state(nil), do: :error

  defp safe_get_state(session_id) do
    {:ok, Engine.get_state(session_id)}
  catch
    :exit, _ -> :error
  end

  # Cancel the timeout timer if it exists
  defp cancel_timeout(socket) do
    case socket.assigns[:run_timeout_ref] do
      nil -> :ok
      ref -> Process.cancel_timer(ref)
    end
  end

  # Get agent IDs for a role, normalizing both list and single-value formats
  defp get_role_agents(role_assignments, role_id) do
    case Map.get(role_assignments, role_id) do
      nil -> []
      ids when is_list(ids) -> ids
      id -> [id]
    end
  end

  # Add an agent to a role's assignment list if valid and not duplicate
  defp maybe_assign_role({key, value}, acc) do
    role_str = String.replace_prefix(key, "role_", "")
    role_id = safe_to_atom(role_str)

    if role_id && value != "" do
      add_agent_to_role(acc, role_id, value)
    else
      acc
    end
  end

  defp add_agent_to_role(socket, role_id, agent_id) do
    current_list = get_role_agents(socket.assigns.role_assignments, role_id)

    if agent_id in current_list do
      socket
    else
      assignments = Map.put(socket.assigns.role_assignments, role_id, current_list ++ [agent_id])
      assign(socket, :role_assignments, assignments)
    end
  end

  # Get agents available to assign to a role (not already assigned to any role)
  defp available_agents_for_role(agents, role_assignments, _role_id) do
    # Get all already-assigned agent IDs
    assigned_ids =
      role_assignments
      |> Map.values()
      |> List.flatten()
      |> MapSet.new()

    # Return agents not already assigned
    Enum.reject(agents, fn agent -> MapSet.member?(assigned_ids, agent.id) end)
  end

  # Restore state from an active Engine session if one exists
  defp restore_active_session(agents, presets) do
    # Find an agent with an active session_id
    case Enum.find(agents, & &1.session_id) do
      nil ->
        {nil, nil, [], nil, %{}, ""}

      agent_with_session ->
        session_id = agent_with_session.session_id

        try do
          state = Engine.get_state(session_id)

          # Find the preset
          selected_preset =
            Enum.find(presets, &(&1.id == state.meta_preset.id))

          # Rebuild role_assignments from agents
          role_assignments =
            agents
            |> Enum.filter(&(&1.session_id == session_id))
            |> Enum.reduce(%{}, fn agent, acc ->
              if agent.current_role do
                Map.update(acc, agent.current_role, [agent.id], &[agent.id | &1])
              else
                acc
              end
            end)

          {session_id, state, state.results, selected_preset, role_assignments, state.topic || ""}
        catch
          :exit, _ ->
            # Engine no longer exists, clear roles from orphaned agents
            agents
            |> Enum.filter(&(&1.session_id == session_id))
            |> Enum.each(&Agent.clear_role(&1.id))

            {nil, nil, [], nil, %{}, ""}
        end
    end
  end
end
