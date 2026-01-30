defmodule LilbotsWeb.DashboardLive do
  use LilbotsWeb, :live_view

  alias Lilbots.{Agent, AgentSupervisor, CostTracker, Fleet, Presets}
  alias Lilbots.Tools.WebSearchRateLimiter
  alias LilbotsWeb.DashboardLive.{FleetHandlers, Shuffle, Streaming, Tutorial}
  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Components.AgentCard
  import LilbotsWeb.Components.AgentConfigPanel
  import LilbotsWeb.Components.CostDisplay
  import LilbotsWeb.Components.NewAgentModal
  import LilbotsWeb.Components.TutorialModal
  import LilbotsWeb.Components.Wire

  @max_agents 12
  @build_timestamp NaiveDateTime.utc_now()
                   |> NaiveDateTime.truncate(:second)
                   |> NaiveDateTime.to_string()

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "costs")
    end

    agents = load_agents()

    tutorial_assigns = Tutorial.default_assigns()

    {:ok,
     socket
     |> assign(:agents, agents)
     |> assign(:global_cost, CostTracker.get_global_cost())
     |> assign(:web_search_count, WebSearchRateLimiter.get_search_count())
     |> assign(:max_agents, @max_agents)
     |> assign(:step_message, "")
     |> assign(:step_results, %{})
     |> assign(:expanded_outputs, MapSet.new())
     |> assign(:step_timings, %{})
     |> assign(:last_step_message, nil)
     |> assign(:stepping, false)
     |> assign(:selected_agent, nil)
     |> assign(:show_new_agent_form, false)
     |> assign(:new_agent, default_agent_config())
     |> assign(:sidebar_open, false)
     |> assign(:mounted_at, DateTime.utc_now())
     |> assign(:build_timestamp, @build_timestamp)
     |> assign(:show_tutorial, tutorial_assigns.show_tutorial)
     |> assign(:tutorial_step, tutorial_assigns.tutorial_step)
     |> assign(:tutorial_steps, tutorial_assigns.tutorial_steps)
     |> assign(:fleet_config, Fleet.default_config())
     |> assign(:available_groups, Fleet.available_groups())
     |> assign(:wire_positions, %{})
     |> assign(:wires_in_front, false)
     |> assign(:streaming_responses, %{})
     |> assign(:stream_complete, MapSet.new())
     |> assign(:token_buffer, %{})
     |> assign(:flush_pending, false)
     |> assign(:stream_subscriptions, [])
     |> assign(:tools_used, %{})}
  end

  @impl true
  def handle_event("spawn_agent", _params, socket) do
    require Logger
    Logger.warning("SPAWN_AGENT: current count=#{length(socket.assigns.agents)}")

    if length(socket.assigns.agents) < @max_agents do
      {:ok, _pid, id} = AgentSupervisor.spawn_agent()
      Logger.warning("SPAWN_AGENT: spawned id=#{id}")
      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "Maximum #{@max_agents} agents allowed")}
    end
  end

  def handle_event("show_new_form", _params, socket) do
    {:noreply, assign(socket, :show_new_agent_form, true)}
  end

  def handle_event("hide_new_form", _params, socket) do
    {:noreply, assign(socket, show_new_agent_form: false, new_agent: default_agent_config())}
  end

  def handle_event("update_new_agent", %{"agent" => params}, socket) do
    new_agent = %{
      name: params["name"] || "",
      model: params["model"] || Lilbots.Agent.default_model(),
      system_prompt: params["system_prompt"] || "",
      temperature: parse_float(params["temperature"], 0.7)
    }

    {:noreply, assign(socket, :new_agent, new_agent)}
  end

  def handle_event("select_preset", %{"preset" => "custom"}, socket) do
    {:noreply, assign(socket, :new_agent, default_agent_config())}
  end

  def handle_event("select_preset", %{"preset" => preset_id}, socket) do
    preset_atom =
      try do
        String.to_existing_atom(preset_id)
      rescue
        ArgumentError -> nil
      end

    case preset_atom && Presets.get(preset_atom) do
      {:ok, preset} ->
        new_agent = %{
          name: preset.name,
          model: socket.assigns.new_agent.model,
          system_prompt: String.trim(preset.system_prompt),
          temperature: preset.temperature
        }

        {:noreply, assign(socket, :new_agent, new_agent)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("create_agent", _params, socket) do
    config = socket.assigns.new_agent

    if length(socket.assigns.agents) < @max_agents do
      name = if config.name == "", do: nil, else: config.name

      {:ok, _pid, _id} =
        AgentSupervisor.spawn_agent(%{
          name: name,
          model: config.model,
          system_prompt: config.system_prompt,
          temperature: config.temperature
        })

      {:noreply, assign(socket, show_new_agent_form: false, new_agent: default_agent_config())}
    else
      {:noreply, put_flash(socket, :error, "Maximum #{@max_agents} agents allowed")}
    end
  end

  def handle_event("clone_agent", %{"id" => id}, socket) do
    if length(socket.assigns.agents) < @max_agents do
      case Agent.get_state(id) do
        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Agent not found")}

        state ->
          config = %{
            model: state.model,
            system_prompt: state.system_prompt,
            temperature: state.temperature,
            tools_enabled: state.tools_enabled,
            tools: state.tools,
            web_search_enabled: state.web_search_enabled,
            web_search_max_uses: state.web_search_max_uses,
            message_window: state.message_window
          }

          {:ok, _pid, new_id} = AgentSupervisor.spawn_agent(config)
          {:noreply, assign(socket, :selected_agent, new_id)}
      end
    else
      {:noreply, put_flash(socket, :error, "Maximum #{@max_agents} agents allowed")}
    end
  end

  def handle_event("remove_agent", %{"id" => id}, socket) do
    require Logger
    agent_ids = Enum.map(socket.assigns.agents, & &1.id)
    Logger.warning("REMOVE_AGENT: id=#{id}, current_agents=#{inspect(agent_ids)}")
    result = AgentSupervisor.stop_agent(id)
    Logger.warning("REMOVE_AGENT: result=#{inspect(result)}")
    {:noreply, socket}
  end

  def handle_event("clear_all", _params, socket) do
    AgentSupervisor.stop_all()
    {:noreply, assign(socket, agents: [], step_results: %{})}
  end

  def handle_event("select_agent", %{"id" => id}, socket) do
    {:noreply, assign(socket, selected_agent: id, sidebar_open: true)}
  end

  def handle_event("deselect_agent", _params, socket) do
    {:noreply, assign(socket, :selected_agent, nil)}
  end

  def handle_event("toggle_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, !socket.assigns.sidebar_open)}
  end

  def handle_event("close_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, false)}
  end

  def handle_event("update_agent", %{"agent" => params}, socket) do
    id = socket.assigns.selected_agent

    if id do
      Agent.update_config(id, %{
        name: params["name"],
        model: params["model"],
        system_prompt: params["system_prompt"],
        temperature: parse_float(params["temperature"], 0.7),
        tools_enabled: params["tools_enabled"] == "true",
        web_search_enabled: params["web_search_enabled"] == "true",
        web_search_max_uses: parse_int(params["web_search_max_uses"], 5)
      })
    end

    {:noreply, socket}
  end

  def handle_event("apply_preset", %{"preset" => "current"}, socket) do
    {:noreply, socket}
  end

  def handle_event("apply_preset", %{"preset" => preset_id}, socket) do
    id = socket.assigns.selected_agent

    preset_atom =
      try do
        String.to_existing_atom(preset_id)
      rescue
        ArgumentError -> nil
      end

    case {id, preset_atom && Presets.get(preset_atom)} do
      {id, {:ok, preset}} when id != nil ->
        Agent.update_config(id, %{
          name: preset.name,
          system_prompt: String.trim(preset.system_prompt),
          temperature: preset.temperature
        })

      _ ->
        :ok
    end

    {:noreply, socket}
  end

  def handle_event("update_step_message", %{"message" => message}, socket) do
    {:noreply, assign(socket, :step_message, message)}
  end

  def handle_event("run_step", _params, socket) do
    message = socket.assigns.step_message

    if message != "" and not socket.assigns.stepping do
      send(self(), {:run_step, message})
      {:noreply, assign(socket, stepping: true, step_results: %{})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("clear_history", %{"id" => id}, socket) do
    Agent.clear_history(id)
    {:noreply, socket}
  end

  def handle_event("clear_results", _params, socket) do
    {:noreply,
     assign(socket, step_results: %{}, step_timings: %{}, last_step_message: nil, tools_used: %{})}
  end

  def handle_event("toggle_output", %{"id" => agent_id}, socket) do
    expanded = socket.assigns.expanded_outputs

    updated =
      if MapSet.member?(expanded, agent_id) do
        MapSet.delete(expanded, agent_id)
      else
        MapSet.put(expanded, agent_id)
      end

    {:noreply, assign(socket, :expanded_outputs, updated)}
  end

  # Delegated: Tutorial events
  def handle_event("show_tutorial" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  def handle_event("hide_tutorial" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  def handle_event("tutorial_next" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  def handle_event("tutorial_prev" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  def handle_event("tutorial_goto" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  def handle_event("tutorial_complete" = ev, params, socket),
    do: Tutorial.handle_event(ev, params, socket)

  # Delegated: Fleet/Group events
  def handle_event("update_fleet_prompt" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  def handle_event("toggle_fleet_prompt" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  def handle_event("assign_agent_group" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  def handle_event("update_group_prompt" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  def handle_event("toggle_group" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  def handle_event("apply_to_all" = ev, params, socket),
    do: FleetHandlers.handle_event(ev, params, socket)

  # Delegated: Shuffle events
  def handle_event("randomize_agent" = ev, params, socket),
    do: Shuffle.handle_event(ev, params, socket)

  def handle_event("shuffle_all" = ev, params, socket),
    do: Shuffle.handle_event(ev, params, socket)

  # Agent connection events
  def handle_event("connect_agents", %{"target" => target_id}, socket) do
    selected_id = socket.assigns.selected_agent

    if selected_id && selected_id != target_id do
      # Bidirectional connection
      Agent.connect(selected_id, target_id)
      Agent.connect(target_id, selected_id)
    end

    {:noreply, socket}
  end

  def handle_event("disconnect_agents", %{"target" => target_id}, socket) do
    selected_id = socket.assigns.selected_agent

    if selected_id do
      # Bidirectional disconnect
      Agent.disconnect(selected_id, target_id)
      Agent.disconnect(target_id, selected_id)
    end

    {:noreply, socket}
  end

  def handle_event("send_agent_message", %{"target" => target_id, "message" => message}, socket) do
    selected_id = socket.assigns.selected_agent

    if selected_id && message != "" do
      Agent.send_to(selected_id, target_id, message)
    end

    {:noreply, socket}
  end

  def handle_event("reset_conversation_depth", %{"id" => agent_id}, socket) do
    Agent.reset_depth(agent_id)
    {:noreply, socket}
  end

  def handle_event("set_agent_topology", %{"id" => agent_id, "topology" => topology}, socket) do
    topology_atom = safe_to_atom(topology)

    if topology_atom do
      Agent.set_topology(agent_id, topology_atom)
    end

    {:noreply, socket}
  end

  # Handle wire position updates from JS hook
  def handle_event("wire_positions_updated", %{"positions" => positions}, socket)
      when is_map(positions) do
    # Convert string keys to the format we need, with validation
    wire_positions =
      positions
      |> Enum.flat_map(fn
        {id, %{"x" => x, "y" => y}} when is_binary(id) and is_number(x) and is_number(y) ->
          [{id, %{x: x, y: y}}]

        _invalid ->
          # Skip invalid entries silently - JS may send partial data during transitions
          []
      end)
      |> Map.new()

    # Only re-render if positions actually changed
    if wire_positions == socket.assigns.wire_positions do
      {:noreply, socket}
    else
      {:noreply, assign(socket, :wire_positions, wire_positions)}
    end
  end

  # Handle malformed wire position events gracefully
  def handle_event("wire_positions_updated", _params, socket) do
    # Ignore malformed events - don't crash
    {:noreply, socket}
  end

  def handle_event("toggle_wires_layer", _params, socket) do
    {:noreply, assign(socket, :wires_in_front, !socket.assigns.wires_in_front)}
  end

  @impl true
  def handle_info({:run_step, message}, socket) do
    agents = socket.assigns.agents
    fleet_config = socket.assigns.fleet_config

    # Subscribe to each agent's topic for streaming events
    topics = Enum.map(agents, fn agent -> "agent:#{agent.id}" end)
    Enum.each(topics, &Phoenix.PubSub.subscribe(Lilbots.PubSub, &1))

    # Initialize streaming state
    streaming_responses = Map.new(agents, fn agent -> {agent.id, ""} end)

    # Fire off streaming requests for all agents (non-blocking, parallel)
    Enum.each(agents, fn agent ->
      prompt_prefix = Fleet.build_prompt_prefix(fleet_config, agent.id)
      Agent.chat_stream(agent.id, message, prompt_prefix: prompt_prefix)
    end)

    {:noreply,
     assign(socket,
       stepping: true,
       step_results: %{},
       step_timings: %{},
       tools_used: %{},
       last_step_message: message,
       streaming_responses: streaming_responses,
       stream_complete: MapSet.new(),
       token_buffer: %{},
       flush_pending: false,
       stream_subscriptions: topics
     )}
  end

  def handle_info({:agent_created, _agent}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:agent_updated, _agent}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:agent_removed, id}, socket) do
    agents = load_agents()
    agent_ids = MapSet.new(Enum.map(agents, & &1.id))

    # Clear selection if deleted agent was selected
    selected =
      if socket.assigns.selected_agent in agent_ids do
        socket.assigns.selected_agent
      else
        nil
      end

    # Clean up wire_positions for deleted agents
    wire_positions =
      socket.assigns.wire_positions
      |> Map.drop([id])
      |> Map.filter(fn {agent_id, _pos} -> agent_id in agent_ids end)

    {:noreply,
     assign(socket, agents: agents, selected_agent: selected, wire_positions: wire_positions)}
  end

  def handle_info({:agent_responded, _agent}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:agent_status, _id, _status}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:agent_error, _id, _reason}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:message_sent, _from_id, _to_id, _message}, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info({:message_received, _to_id, _from_id, _message}, socket) do
    {:noreply, reload_agents(socket)}
  end

  # Cost event from chat_sync (meta presets) - just reload agents to show new response
  def handle_info({:cost_event, _agent_id, _metrics}, socket) do
    {:noreply, reload_agents(socket)}
  end

  # Cost tracking updates
  def handle_info({:cost_updated, summary}, socket) do
    {:noreply,
     socket
     |> assign(:global_cost, summary)
     |> assign(:web_search_count, WebSearchRateLimiter.get_search_count())}
  end

  # Delegated: Streaming events
  def handle_info({:agent_token, _agent_id, _token} = msg, socket),
    do: Streaming.handle_info(msg, socket)

  def handle_info(:flush_tokens = msg, socket),
    do: Streaming.handle_info(msg, socket)

  def handle_info({:agent_stream_done, _agent_id, _full_text, _metrics} = msg, socket),
    do: Streaming.handle_info(msg, socket)

  def handle_info({:agent_stream_error, _agent_id, _reason} = msg, socket),
    do: Streaming.handle_info(msg, socket)

  defp reload_agents(socket), do: assign(socket, :agents, load_agents())

  defp load_agents do
    AgentSupervisor.list_agents()
    |> Enum.map(&Agent.get_state/1)
    |> Enum.filter(&is_map/1)
    |> Enum.sort_by(& &1.id)
  end

  defp default_agent_config do
    %{name: "", model: Lilbots.Agent.default_model(), system_prompt: "", temperature: 0.7}
  end

  defp parse_float(str, default) do
    case Float.parse(str || "") do
      {f, _} -> f
      :error -> default
    end
  end

  defp parse_int(str, default) do
    case Integer.parse(str || "") do
      {i, _} -> i
      :error -> default
    end
  end

  # Safe atom conversion - returns nil if atom doesn't exist
  defp safe_to_atom(str) when is_binary(str) do
    String.to_existing_atom(str)
  rescue
    ArgumentError -> nil
  end

  defp truncate_id(id) when is_binary(id) do
    String.slice(id, 0..7)
  end

  defp truncate_id(_), do: "--------"

  defp format_timestamp(nil), do: "--:--:--"

  defp format_timestamp(dt) do
    Calendar.strftime(dt, "%H:%M:%S")
  end

  defp format_response_time(nil), do: "---"
  defp format_response_time(ms) when ms < 1000, do: "#{ms}ms"
  defp format_response_time(ms), do: "#{Float.round(ms / 1000, 2)}s"

  defp get_current_tutorial_step(steps, step_num) do
    Tutorial.get_current_tutorial_step(steps, step_num)
  end

  # Get unique bidirectional connections (deduplicated)
  defp get_unique_connections(agents) do
    agents
    |> Enum.flat_map(&normalize_connections/1)
    |> Enum.uniq()
  end

  # Normalize connections so the smaller ID is always first (for deduplication)
  defp normalize_connections(agent) do
    Enum.map(agent.connections, fn target_id ->
      if agent.id < target_id, do: {agent.id, target_id}, else: {target_id, agent.id}
    end)
  end
end
