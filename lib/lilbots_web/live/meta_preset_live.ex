defmodule LilbotsWeb.MetaPresetLive do
  @moduledoc """
  LiveView for managing meta preset sessions.
  Allows users to select patterns, assign agents to roles, and run interactions.
  """

  use LilbotsWeb, :live_view

  alias Lilbots.Agent
  alias Lilbots.AgentSupervisor
  alias Lilbots.MetaPresets.{Registry, Engine}
  alias LilbotsWeb.Helpers.Markdown

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
    end

    agents = load_agents()
    presets = Registry.all()

    {:ok,
     socket
     |> assign(:agents, agents)
     |> assign(:presets, presets)
     |> assign(:selected_preset, nil)
     |> assign(:role_assignments, %{})
     |> assign(:session_id, nil)
     |> assign(:session_state, nil)
     |> assign(:topic, "")
     |> assign(:running, false)
     |> assign(:results, [])}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[#0a0a0f] text-gray-100 p-6">
      <div class="max-w-6xl mx-auto">
        <!-- Header -->
        <div class="flex items-center justify-between mb-8">
          <div>
            <h1 class="text-2xl font-bold text-[#ff66aa]">META PRESETS</h1>
            <p class="text-sm text-gray-500 font-mono">Structured multi-agent interactions</p>
          </div>
          <a href="/" class="neo-btn px-4 py-2 text-[#00ffff] border-[#00ffff]">
            &larr; DASHBOARD
          </a>
        </div>

        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- Left: Preset Selection -->
          <div class="neo-panel p-4">
            <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-4">
              SELECT PATTERN
            </h2>
            <div class="space-y-2">
              <%= for {id, preset} <- @presets do %>
                <button
                  phx-click="select_preset"
                  phx-value-id={id}
                  class={"w-full text-left p-3 border transition-all font-mono text-sm " <>
                    if @selected_preset && @selected_preset.id == id do
                      "bg-[#ff66aa]/20 border-[#ff66aa] text-[#ff66aa]"
                    else
                      "bg-[#111118] border-[#2a2a35] hover:border-[#ff66aa]/50"
                    end}
                >
                  <div class="font-bold"><%= preset.name %></div>
                  <div class="text-xs text-gray-500 mt-1"><%= preset.description %></div>
                  <div class="text-xs text-gray-600 mt-1">
                    <%= preset.topology %> | <%= length(preset.roles) %> roles | <%= length(preset.phases) %> phases
                  </div>
                </button>
              <% end %>
            </div>
          </div>

          <!-- Middle: Role Assignment -->
          <div class="neo-panel p-4">
            <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-4">
              ASSIGN ROLES
            </h2>

            <%= if @selected_preset do %>
              <div class="space-y-4">
                <%= for role <- @selected_preset.roles do %>
                  <div class="p-3 bg-[#0a0a0f] border border-[#2a2a35]">
                    <div class="flex items-center justify-between mb-2">
                      <span class="font-mono text-sm text-[#ffaa00]">
                        <%= role.name %>
                        <%= if role.required do %>
                          <span class="text-[#ff4444]">*</span>
                        <% end %>
                      </span>
                    </div>
                    <p class="text-xs text-gray-500 mb-2"><%= role.description %></p>
                    <select
                      phx-change="assign_role"
                      name={"role_#{role.id}"}
                      class="w-full bg-[#111118] border border-[#2a2a35] text-gray-100 p-2 font-mono text-sm"
                    >
                      <option value="">-- Select Agent --</option>
                      <%= for agent <- @agents do %>
                        <option
                          value={agent.id}
                          selected={Map.get(@role_assignments, role.id) == agent.id}
                        >
                          <%= agent.name %>
                        </option>
                      <% end %>
                    </select>
                  </div>
                <% end %>

                <!-- Topic Input -->
                <div class="p-3 bg-[#0a0a0f] border border-[#2a2a35]">
                  <label class="block font-mono text-sm text-[#ffaa00] mb-2">TOPIC</label>
                  <input
                    type="text"
                    name="topic"
                    value={@topic}
                    phx-change="update_topic"
                    placeholder="Enter debate topic or initial message..."
                    class="w-full bg-[#111118] border border-[#2a2a35] text-gray-100 p-2 font-mono text-sm"
                  />
                </div>

                <!-- Start Button -->
                <button
                  phx-click="start_session"
                  disabled={not can_start?(@selected_preset, @role_assignments)}
                  class={"w-full py-3 font-mono uppercase tracking-wider transition-all " <>
                    if can_start?(@selected_preset, @role_assignments) do
                      "bg-[#00ff88]/20 text-[#00ff88] border border-[#00ff88] hover:bg-[#00ff88]/30"
                    else
                      "bg-gray-800 text-gray-600 border border-gray-700 cursor-not-allowed"
                    end}
                >
                  START INTERACTION
                </button>
              </div>
            <% else %>
              <p class="text-gray-500 text-sm">Select a pattern to begin</p>
            <% end %>
          </div>

          <!-- Right: Session & Results -->
          <div class="neo-panel p-4">
            <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider mb-4">
              SESSION
            </h2>

            <%= if @session_state do %>
              <!-- Session Info -->
              <div class="mb-4 p-3 bg-[#0a0a0f] border border-[#2a2a35]">
                <div class="flex justify-between text-xs font-mono">
                  <span class="text-gray-500">STATUS</span>
                  <span class={status_color(@session_state.status)}>
                    <%= @session_state.status %>
                  </span>
                </div>
                <div class="flex justify-between text-xs font-mono mt-1">
                  <span class="text-gray-500">PHASE</span>
                  <span class="text-[#ffaa00]">
                    <%= phase_name(@session_state) %>
                  </span>
                </div>
                <div class="flex justify-between text-xs font-mono mt-1">
                  <span class="text-gray-500">TURN</span>
                  <span class="text-gray-300">
                    <%= @session_state.current_turn %>
                  </span>
                </div>
              </div>

              <!-- Controls -->
              <div class="flex gap-2 mb-4">
                <button
                  phx-click="step"
                  disabled={@running or @session_state.status == :completed}
                  class="flex-1 py-2 font-mono text-sm bg-[#00ffff]/20 text-[#00ffff] border border-[#00ffff] disabled:opacity-50"
                >
                  STEP
                </button>
                <button
                  phx-click="run_all"
                  disabled={@running or @session_state.status == :completed}
                  class="flex-1 py-2 font-mono text-sm bg-[#ff66aa]/20 text-[#ff66aa] border border-[#ff66aa] disabled:opacity-50"
                >
                  RUN ALL
                </button>
              </div>

              <!-- Results -->
              <div class="space-y-2 max-h-96 overflow-y-auto">
                <%= for result <- Enum.reverse(@results) do %>
                  <div class="p-2 bg-[#0a0a0f] border border-[#2a2a35] text-xs">
                    <div class="flex justify-between mb-1">
                      <span class="text-[#ffaa00] font-mono"><%= result.role_id %></span>
                      <span class="text-gray-600"><%= result.phase_id %></span>
                    </div>
                    <%= if Map.has_key?(result, :content) do %>
                      <div class="text-gray-300 prose prose-invert prose-sm max-w-none">
                        {Markdown.render_truncated(result.content, 500)}
                      </div>
                    <% else %>
                      <p class="text-[#ff4444]">Error: <%= inspect(result.error) %></p>
                    <% end %>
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
    case Registry.get(String.to_existing_atom(id)) do
      {:ok, preset} ->
        {:noreply,
         socket
         |> assign(:selected_preset, preset)
         |> assign(:role_assignments, %{})
         |> assign(:session_id, nil)
         |> assign(:session_state, nil)
         |> assign(:results, [])}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("assign_role", params, socket) do
    # Extract role_id from param name like "role_pro"
    {role_id, agent_id} =
      params
      |> Enum.find(fn {k, _v} -> String.starts_with?(k, "role_") end)
      |> case do
        {key, value} ->
          role = key |> String.replace_prefix("role_", "") |> String.to_existing_atom()
          {role, if(value == "", do: nil, else: value)}

        nil ->
          {nil, nil}
      end

    if role_id do
      assignments =
        if agent_id do
          Map.put(socket.assigns.role_assignments, role_id, agent_id)
        else
          Map.delete(socket.assigns.role_assignments, role_id)
        end

      {:noreply, assign(socket, :role_assignments, assignments)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("update_topic", %{"topic" => topic}, socket) do
    {:noreply, assign(socket, :topic, topic)}
  end

  def handle_event("start_session", _params, socket) do
    preset = socket.assigns.selected_preset
    assignments = socket.assigns.role_assignments
    topic = socket.assigns.topic

    opts = if topic != "", do: [topic: topic], else: []

    case Engine.start_session(preset.id, assignments, opts) do
      {:ok, session_id} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:session_id, session_id)
         |> assign(:session_state, state)
         |> assign(:results, [])}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Failed to start: #{inspect(reason)}")}
    end
  end

  def handle_event("step", _params, socket) do
    session_id = socket.assigns.session_id

    socket = assign(socket, :running, true)

    case Engine.step(session_id) do
      {:ok, responses} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:running, false)
         |> assign(:session_state, state)
         |> assign(:results, socket.assigns.results ++ responses)}

      {:done, responses} ->
        state = Engine.get_state(session_id)

        {:noreply,
         socket
         |> assign(:running, false)
         |> assign(:session_state, state)
         |> assign(:results, socket.assigns.results ++ responses)}

      {:error, reason} ->
        {:noreply,
         socket
         |> assign(:running, false)
         |> put_flash(:error, "Step failed: #{inspect(reason)}")}
    end
  end

  def handle_event("run_all", _params, socket) do
    session_id = socket.assigns.session_id

    socket = assign(socket, :running, true)

    # Run in a task to not block
    Task.start(fn ->
      result = Engine.run_to_completion(session_id)
      send(self(), {:run_complete, result})
    end)

    {:noreply, socket}
  end

  @impl true
  def handle_info({:run_complete, {:ok, all_results}}, socket) do
    state = Engine.get_state(socket.assigns.session_id)
    flat_results = List.flatten(all_results)

    {:noreply,
     socket
     |> assign(:running, false)
     |> assign(:session_state, state)
     |> assign(:results, flat_results)}
  end

  def handle_info({:run_complete, {:error, reason, partial_results}}, socket) do
    state = Engine.get_state(socket.assigns.session_id)
    flat_results = List.flatten(partial_results)

    {:noreply,
     socket
     |> assign(:running, false)
     |> assign(:session_state, state)
     |> assign(:results, flat_results)
     |> put_flash(:error, "Run failed: #{inspect(reason)}")}
  end

  def handle_info({:agent_created, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  def handle_info({:agent_removed, _}, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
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
    required_roles =
      preset.roles
      |> Enum.filter(& &1.required)
      |> Enum.map(& &1.id)

    Enum.all?(required_roles, &Map.has_key?(assignments, &1))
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
end
