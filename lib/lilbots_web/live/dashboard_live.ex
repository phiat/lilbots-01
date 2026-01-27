defmodule LilbotsWeb.DashboardLive do
  use LilbotsWeb, :live_view

  alias Lilbots.{Agent, AgentSupervisor, CostTracker, Fleet, Presets}
  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Components.CostDisplay
  import LilbotsWeb.Components.Wire

  @max_agents 10
  @build_timestamp NaiveDateTime.utc_now()
                   |> NaiveDateTime.truncate(:second)
                   |> NaiveDateTime.to_string()

  @tutorial_steps [
    %{
      id: 1,
      title: "WELCOME TO LILBOTS CONTROL SYSTEM",
      description:
        "This is your command center for managing multiple AI agents. Each agent operates independently with its own model, personality, and conversation history. Let's walk through the key features of this control interface.",
      highlight_selector: nil,
      icon: "terminal"
    },
    %{
      id: 2,
      title: "SYSTEM STATUS BAR",
      description:
        "The status bar displays real-time information about your deployed units. Monitor active agent count, status breakdown (idle, processing, error), and system capacity at a glance.",
      highlight_selector: "[data-tutorial='status-bar']",
      icon: "chart"
    },
    %{
      id: 3,
      title: "QUICK SPAWN",
      description:
        "Deploy a new agent instantly with randomized parameters. Quick spawn creates a unit with default settings and an auto-generated designation. Ideal for rapid prototyping and testing.",
      highlight_selector: "[data-tutorial='quick-spawn']",
      icon: "bolt"
    },
    %{
      id: 4,
      title: "CONFIG NEW",
      description:
        "Create a fully customized agent. Choose from preset personality templates, select your preferred model architecture, set a custom system directive, and fine-tune the entropy (temperature) level.",
      highlight_selector: "[data-tutorial='config-new']",
      icon: "gear"
    },
    %{
      id: 5,
      title: "AGENT GRID",
      description:
        "Your deployed units appear here as interactive cards. Each card displays the agent's designation, model, status indicator, and a preview of their last response. Click any card to access its configuration panel.",
      highlight_selector: "[data-tutorial='agent-grid']",
      icon: "grid"
    },
    %{
      id: 6,
      title: "AGENT CONFIGURATION PANEL",
      description:
        "When you select an agent, this panel lets you modify its parameters in real-time. Update the designation, swap models, rewrite the system directive, adjust entropy levels, or clear the memory buffer.",
      highlight_selector: "[data-tutorial='config-panel']",
      icon: "sliders"
    },
    %{
      id: 7,
      title: "BROADCAST COMMAND",
      description:
        "Send a single message to ALL active agents simultaneously. Each agent will process the message independently based on its unique configuration. Results appear in the response panel below.",
      highlight_selector: "[data-tutorial='broadcast-panel']",
      icon: "broadcast"
    },
    %{
      id: 8,
      title: "RESULTS PANEL",
      description:
        "After executing a broadcast, all agent responses are collected here. Compare outputs side-by-side, view response times, and copy individual responses to your clipboard.",
      highlight_selector: "[data-tutorial='results-panel']",
      icon: "output"
    },
    %{
      id: 9,
      title: "TIPS AND BEST PRACTICES",
      description:
        "// Deploy diverse agents with different models and prompts for varied perspectives.\n// Use lower entropy (0.0-0.3) for factual tasks, higher (0.7-1.2) for creative output.\n// Clear memory buffers periodically to reset conversation context.\n// Monitor status indicators - amber means processing, red indicates errors.",
      highlight_selector: nil,
      icon: "lightbulb"
    },
    %{
      id: 10,
      title: "MISSION BRIEFING COMPLETE",
      description:
        "You're ready to command your AI fleet. Deploy agents, configure their parameters, and broadcast messages to see them respond in parallel. Click the [?] HELP button in the header anytime to revisit this guide. Good luck, operator.",
      highlight_selector: nil,
      icon: "check"
    }
  ]

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "costs")
    end

    agents = load_agents()

    {:ok,
     socket
     |> assign(:agents, agents)
     |> assign(:global_cost, CostTracker.get_global_cost())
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
     |> assign(:show_tutorial, false)
     |> assign(:tutorial_step, 1)
     |> assign(:tutorial_steps, @tutorial_steps)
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
      model: params["model"] || "openai/gpt-oss-20b",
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

  def handle_event("show_tutorial", _params, socket) do
    {:noreply, assign(socket, show_tutorial: true, tutorial_step: 1)}
  end

  def handle_event("hide_tutorial", _params, socket) do
    {:noreply, assign(socket, show_tutorial: false)}
  end

  def handle_event("tutorial_next", _params, socket) do
    total_steps = length(@tutorial_steps)
    current_step = socket.assigns.tutorial_step

    if current_step >= total_steps do
      {:noreply, assign(socket, show_tutorial: false)}
    else
      {:noreply, assign(socket, tutorial_step: current_step + 1)}
    end
  end

  def handle_event("tutorial_prev", _params, socket) do
    current_step = socket.assigns.tutorial_step

    if current_step > 1 do
      {:noreply, assign(socket, tutorial_step: current_step - 1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tutorial_goto", %{"step" => step}, socket) do
    step_num = String.to_integer(step)
    total_steps = length(@tutorial_steps)

    if step_num >= 1 and step_num <= total_steps do
      {:noreply, assign(socket, tutorial_step: step_num)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tutorial_complete", _params, socket) do
    {:noreply, assign(socket, show_tutorial: false)}
  end

  # Fleet/Group event handlers
  def handle_event("update_fleet_prompt", %{"fleet_prompt" => prompt}, socket) do
    fleet_config = Fleet.update_fleet_prompt(socket.assigns.fleet_config, prompt)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("toggle_fleet_prompt", _params, socket) do
    fleet_config = Fleet.toggle_fleet_prompt(socket.assigns.fleet_config)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("assign_agent_group", %{"agent-id" => agent_id, "group" => ""}, socket) do
    fleet_config = Fleet.assign_agent_to_group(socket.assigns.fleet_config, agent_id, nil)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("assign_agent_group", %{"agent-id" => agent_id, "group" => group}, socket) do
    fleet_config = Fleet.assign_agent_to_group(socket.assigns.fleet_config, agent_id, group)
    # Also ensure the group exists in config
    fleet_config = Fleet.add_group(fleet_config, group)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("update_group_prompt", %{"group" => group, "prompt" => prompt}, socket) do
    fleet_config = Fleet.update_group_prompt(socket.assigns.fleet_config, group, prompt)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("toggle_group", %{"group" => group}, socket) do
    fleet_config = Fleet.toggle_group(socket.assigns.fleet_config, group)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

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

  # Cost tracking updates
  def handle_info({:cost_updated, summary}, socket) do
    {:noreply, assign(socket, :global_cost, summary)}
  end

  # ===========================================================================
  # Streaming event handlers
  # ===========================================================================

  def handle_info({:agent_token, agent_id, token}, socket) do
    # Buffer tokens instead of re-rendering per token
    token_buffer = Map.update(socket.assigns.token_buffer, agent_id, token, &(&1 <> token))

    # Schedule a flush if one isn't already pending
    socket =
      if socket.assigns.flush_pending do
        assign(socket, :token_buffer, token_buffer)
      else
        Process.send_after(self(), :flush_tokens, 50)
        assign(socket, token_buffer: token_buffer, flush_pending: true)
      end

    {:noreply, socket}
  end

  def handle_info(:flush_tokens, socket) do
    buffer = socket.assigns.token_buffer
    streaming = socket.assigns.streaming_responses

    # Merge buffered tokens into streaming_responses
    updated_streaming =
      Enum.reduce(buffer, streaming, fn {agent_id, text}, acc ->
        Map.update(acc, agent_id, text, &(&1 <> text))
      end)

    {:noreply,
     assign(socket,
       streaming_responses: updated_streaming,
       token_buffer: %{},
       flush_pending: false
     )}
  end

  def handle_info({:agent_stream_done, agent_id, full_text, metrics}, socket) do
    # Move from streaming to final results.
    # Don't delete from streaming_responses here — the template hides streaming
    # when step_results exists, and maybe_finalize_streaming clears it in bulk.
    # This avoids a race where buffered tokens haven't flushed yet.
    step_results = Map.put(socket.assigns.step_results, agent_id, {:ok, full_text})
    step_timings = Map.put(socket.assigns.step_timings, agent_id, metrics.duration_ms)
    stream_complete = MapSet.put(socket.assigns.stream_complete, agent_id)

    # Track tool usage per agent
    agent_tools = Map.get(metrics, :tools_used, %{})

    tools_used =
      if map_size(agent_tools) > 0,
        do: Map.put(socket.assigns.tools_used, agent_id, agent_tools),
        else: socket.assigns.tools_used

    # Stop buffering tokens for this agent (no more will arrive)
    buffer = Map.delete(socket.assigns.token_buffer, agent_id)

    socket =
      assign(socket,
        step_results: step_results,
        step_timings: step_timings,
        stream_complete: stream_complete,
        token_buffer: buffer,
        tools_used: tools_used
      )

    {:noreply, maybe_finalize_streaming(socket)}
  end

  def handle_info({:agent_stream_error, agent_id, reason}, socket) do
    step_results = Map.put(socket.assigns.step_results, agent_id, {:error, reason})
    stream_complete = MapSet.put(socket.assigns.stream_complete, agent_id)
    buffer = Map.delete(socket.assigns.token_buffer, agent_id)

    socket =
      assign(socket,
        step_results: step_results,
        stream_complete: stream_complete,
        token_buffer: buffer
      )

    {:noreply, maybe_finalize_streaming(socket)}
  end

  # Check if all agents finished streaming; if so, unsubscribe and reset state.
  defp maybe_finalize_streaming(socket) do
    all_done =
      socket.assigns.agents != [] and
        MapSet.size(socket.assigns.stream_complete) >= length(socket.assigns.agents)

    if all_done do
      Enum.each(socket.assigns.stream_subscriptions, fn topic ->
        Phoenix.PubSub.unsubscribe(Lilbots.PubSub, topic)
      end)

      assign(socket,
        stepping: false,
        stream_subscriptions: [],
        streaming_responses: %{},
        token_buffer: %{},
        flush_pending: false
      )
    else
      socket
    end
  end

  defp reload_agents(socket), do: assign(socket, :agents, load_agents())

  defp load_agents do
    AgentSupervisor.list_agents()
    |> Enum.map(&Agent.get_state/1)
    |> Enum.filter(&is_map/1)
    |> Enum.sort_by(& &1.id)
  end

  defp default_agent_config do
    %{name: "", model: "openai/gpt-oss-20b", system_prompt: "", temperature: 0.7}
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

  defp status_color(:idle), do: "bg-[#00ff88]"
  defp status_color(:thinking), do: "bg-[#ffaa00] led-blink"
  defp status_color(:responding), do: "bg-[#00ffff]"
  defp status_color(:error), do: "bg-[#ff4444]"
  defp status_color(_), do: "bg-gray-500"

  defp status_glow(:idle), do: "glow-pulse-green"
  defp status_glow(:thinking), do: "glow-pulse-amber"
  defp status_glow(:responding), do: "glow-pulse-cyan"
  defp status_glow(:error), do: "glow-pulse-red"
  defp status_glow(_), do: ""

  defp status_label(:idle), do: "IDLE"
  defp status_label(:thinking), do: "PROCESSING"
  defp status_label(:responding), do: "TRANSMITTING"
  defp status_label(:error), do: "ERROR"
  defp status_label(_), do: "UNKNOWN"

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
    Enum.find(steps, fn s -> s.id == step_num end) || List.first(steps)
  end

  # Get unique bidirectional connections (deduplicated)
  defp get_unique_connections(agents) do
    agents
    |> Enum.flat_map(fn agent ->
      agent.connections
      |> Enum.map(fn target_id ->
        # Normalize to ensure consistent ordering (smaller id first)
        if agent.id < target_id do
          {agent.id, target_id}
        else
          {target_id, agent.id}
        end
      end)
    end)
    |> Enum.uniq()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[#0a0a0f] text-gray-100 scanlines grid-pattern data-stream neo-scrollbar">
      <!-- Header Bar -->
      <header class="sticky top-0 z-40 bg-[#0a0a0f]/95 backdrop-blur border-b-2 border-[#2a2a35] px-4 py-3 md:px-6">
        <div class="max-w-7xl mx-auto flex items-center justify-between">
          <div class="flex items-center gap-4">
            <!-- Logo / Title -->
            <div class="flex items-center gap-3">
              <div class="w-10 h-10 bg-[#111118] border-2 border-[#00ffff] flex items-center justify-center">
                <div class="w-4 h-4 bg-[#00ffff] animate-pulse"></div>
              </div>
              <div>
                <h1 class="text-xl md:text-2xl font-bold tracking-tight gradient-text terminal-flicker">
                  LILBOTS
                </h1>
                <p class="text-xs text-gray-400 font-mono tracking-wider hidden sm:block">
                  MULTI-AGENT CONTROL SYSTEM v1.0
                </p>
              </div>
            </div>
          </div>
          
    <!-- Connection Status -->
          <div class="flex items-center gap-4">
            <div class="hidden md:flex items-center gap-2 text-xs font-mono text-gray-400">
              <div class="w-2 h-2 rounded-full bg-[#00ff88] connection-pulse"></div>
              <span>CONNECTED</span>
              <span class="text-gray-400">|</span>
              <span>{format_timestamp(@mounted_at)} UTC</span>
            </div>
            
    <!-- Help Button -->
            <button
              phx-click="show_tutorial"
              id="tutorial-trigger"
              phx-hook="Tutorial"
              class="neo-btn px-3 py-2 bg-[#ffaa00]/10 text-[#ffaa00] border-[#ffaa00] font-mono text-sm uppercase tracking-wider rounded-none touch-target"
            >
              [?] HELP
            </button>
            
    <!-- Mobile sidebar toggle -->
            <button
              phx-click="toggle_sidebar"
              aria-label="Toggle sidebar menu"
              class="lg:hidden neo-btn px-3 py-2 bg-[#111118] text-[#00ffff] border-[#00ffff] rounded"
            >
              <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="square" stroke-width="2" d="M4 6h16M4 12h16M4 18h16" />
              </svg>
            </button>
          </div>
        </div>
      </header>

      <main class="max-w-7xl mx-auto px-4 py-6 md:px-6">
        <!-- System Status Bar -->
        <div
          data-tutorial="status-bar"
          class="mb-6 p-4 neo-panel rounded-none flex flex-wrap items-center justify-between gap-4"
        >
          <div class="flex items-center gap-6 flex-wrap">
            <!-- Agent Count -->
            <div class="flex items-center gap-3">
              <div class="text-xs font-mono text-gray-400 uppercase tracking-wider">Units Online</div>
              <div class="flex items-center gap-1">
                <div
                  :for={i <- 1..@max_agents}
                  :key={i}
                  class={"w-3 h-6 border border-[#2a2a35] " <>
                    if(i <= length(@agents), do: "bg-[#00ffff]", else: "bg-[#111118]")}
                >
                </div>
              </div>
              <span class="font-mono text-[#00ffff] text-lg">
                {String.pad_leading(Integer.to_string(length(@agents)), 2, "0")}/{@max_agents}
              </span>
            </div>
            
    <!-- Status Summary -->
            <div class="hidden md:flex items-center gap-4 text-xs font-mono">
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#00ff88]"></div>
                <span class="text-gray-400">IDLE:</span>
                <span class="text-[#00ff88]">{Enum.count(@agents, &(&1.status == :idle))}</span>
              </div>
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#ffaa00]"></div>
                <span class="text-gray-400">PROC:</span>
                <span class="text-[#ffaa00]">{Enum.count(@agents, &(&1.status == :thinking))}</span>
              </div>
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#ff4444]"></div>
                <span class="text-gray-400">ERR:</span>
                <span class="text-[#ff4444]">{Enum.count(@agents, &(&1.status == :error))}</span>
              </div>
              <%!-- Session cost badge --%>
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#00ff88]"></div>
                <span class="text-gray-400">COST:</span>
                <.cost_badge cost={@global_cost.total_cost} tokens={@global_cost.total_tokens} />
              </div>
            </div>
          </div>
          
    <!-- Control Buttons -->
          <div class="flex gap-2 flex-wrap">
            <button
              phx-click="spawn_agent"
              data-tutorial="quick-spawn"
              class="neo-btn px-4 py-2 bg-[#00ffff]/10 text-[#00ffff] border-[#00ffff] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={length(@agents) >= @max_agents}
            >
              [+] QUICK SPAWN
            </button>
            <button
              phx-click="show_new_form"
              data-tutorial="config-new"
              class="neo-btn px-4 py-2 bg-[#aa66ff]/10 text-[#aa66ff] border-[#aa66ff] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={length(@agents) >= @max_agents}
            >
              [+] CONFIG NEW
            </button>
            <a
              href="/meta"
              class="neo-btn px-4 py-2 bg-[#ff66aa]/10 text-[#ff66aa] border-[#ff66aa] font-mono text-sm uppercase tracking-wider rounded-none touch-target"
            >
              [M] META PRESETS
            </a>
            <button
              phx-click="clear_all"
              class="neo-btn px-4 py-2 bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={@agents == []}
            >
              [X] PURGE ALL
            </button>
          </div>
        </div>
        
    <!-- New Agent Form Modal -->
        <%= if @show_new_agent_form do %>
          <div class="fixed inset-0 bg-black/70 modal-backdrop flex items-center justify-center z-50 p-4">
            <div class="neo-panel w-full max-w-lg p-6 corner-brackets">
              <div class="flex items-center justify-between mb-6">
                <h2 class="text-xl font-bold text-[#00ffff] font-mono uppercase tracking-wider">
                  // INITIALIZE NEW UNIT
                </h2>
                <button
                  phx-click="hide_new_form"
                  aria-label="Close new agent form"
                  class="w-8 h-8 flex items-center justify-center text-gray-500 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-[#2a2a35] hover:border-[#ff4444] transition-colors"
                >
                  X
                </button>
              </div>
              <form phx-change="update_new_agent" phx-submit="create_agent">
                <div class="space-y-5">
                  <!-- Preset Selector -->
                  <div>
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      Preset Template
                    </label>
                    <select
                      name="preset"
                      phx-change="select_preset"
                      class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono cursor-pointer"
                    >
                      <option value="custom">// Custom Configuration</option>
                      <optgroup
                        :for={category <- Presets.categories()}
                        :key={category}
                        label={category |> Atom.to_string() |> String.upcase()}
                      >
                        <option
                          :for={preset <- Presets.by_category(category)}
                          :key={preset.id}
                          value={preset.id}
                        >
                          {preset.name} - {preset.description}
                        </option>
                      </optgroup>
                    </select>
                    <p class="text-xs text-gray-400 mt-1 font-mono">
                      Select a preset to auto-fill configuration
                    </p>
                  </div>

                  <div class="border-t border-[#2a2a35] pt-5">
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      Designation (Optional)
                    </label>
                    <input
                      type="text"
                      name="agent[name]"
                      value={@new_agent.name}
                      placeholder="Auto-generated if blank"
                      class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono placeholder:text-gray-600"
                    />
                  </div>
                  <div>
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      Model Architecture
                    </label>
                    <select
                      name="agent[model]"
                      class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono cursor-pointer"
                    >
                      <option
                        :for={model <- Lilbots.Agent.models()}
                        :key={model}
                        value={model}
                        selected={model == @new_agent.model}
                      >
                        {model}
                      </option>
                    </select>
                  </div>
                  <div>
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      System Directive
                    </label>
                    <textarea
                      name="agent[system_prompt]"
                      rows="4"
                      placeholder="Initialize behavioral parameters..."
                      class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono placeholder:text-gray-600 resize-none"
                    ><%= @new_agent.system_prompt %></textarea>
                  </div>
                  <div>
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      Entropy Level: <span class="text-[#ffaa00]">{@new_agent.temperature}</span>
                    </label>
                    <div class="relative">
                      <input
                        type="range"
                        name="agent[temperature]"
                        min="0"
                        max="2"
                        step="0.1"
                        value={@new_agent.temperature}
                        class="w-full h-2 bg-[#2a2a35] rounded-none appearance-none cursor-pointer accent-[#00ffff]"
                      />
                      <div class="flex justify-between text-xs font-mono text-gray-400 mt-1">
                        <span>DETERMINISTIC</span>
                        <span>CREATIVE</span>
                      </div>
                    </div>
                  </div>
                </div>
                <div class="flex gap-3 mt-8">
                  <button
                    type="submit"
                    class="neo-btn flex-1 px-4 py-3 bg-[#00ffff]/10 text-[#00ffff] border-[#00ffff] font-mono uppercase tracking-wider rounded-none"
                  >
                    DEPLOY UNIT
                  </button>
                  <button
                    type="button"
                    phx-click="hide_new_form"
                    class="neo-btn px-4 py-3 bg-[#2a2a35]/50 text-gray-400 border-[#2a2a35] font-mono uppercase tracking-wider rounded-none"
                  >
                    ABORT
                  </button>
                </div>
              </form>
            </div>
          </div>
        <% end %>

        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- Agent Grid -->
          <div data-tutorial="agent-grid" class="lg:col-span-2 space-y-4">
            <div class="flex items-center justify-between">
              <h2 class="text-sm font-mono text-gray-400 uppercase tracking-wider flex items-center gap-2">
                <span class="w-2 h-2 bg-[#00ffff]"></span> ACTIVE UNITS
              </h2>
              <div class="flex items-center gap-3">
                <span class="text-xs font-mono text-gray-400">
                  GRID VIEW // {length(@agents)} LOADED
                  <%= if length(get_unique_connections(@agents)) > 0 do %>
                    | WIRES: {length(get_unique_connections(@agents))}
                  <% end %>
                </span>
                <%= if length(get_unique_connections(@agents)) > 0 do %>
                  <button
                    phx-click="toggle_wires_layer"
                    class={"text-xs font-mono px-2 py-1 border transition-colors " <>
                      if(@wires_in_front,
                        do: "text-[#ff66aa] border-[#ff66aa] bg-[#ff66aa]/10",
                        else: "text-gray-500 border-[#2a2a35] hover:border-[#ff66aa]/50")}
                  >
                    {if @wires_in_front, do: "WIRES: FRONT", else: "WIRES: BACK"}
                  </button>
                <% end %>
              </div>
            </div>
            
    <!-- Wire overlay and grid container -->
            <div class="relative" id="wire-container" phx-hook="WireTracker">
              <!-- Wire connections overlay -->
              <.wire_overlay
                connections={get_unique_connections(@agents)}
                positions={@wire_positions}
                active_wires={%{}}
                in_front={@wires_in_front}
              />

              <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <div
                    :for={agent <- @agents}
                    :key={agent.id}
                    class={"neo-panel p-4 transition-all duration-300 agent-card-enter relative " <>
                    if(@selected_agent == agent.id, do: "neo-panel-selected", else: "hover:border-[#00ffff]/50") <>
                    " " <> status_glow(agent.status) <>
                    if(@stepping, do: " animate-pulse border-[#ffaa00]/50", else: "")}
                    data-agent-id={agent.id}
                  >
                    <!-- Processing / Streaming Overlay -->
                    <%= if @stepping do %>
                      <div class="absolute top-2 right-12 flex items-center gap-2">
                        <span class="tech-spinner"></span>
                        <% agent_streaming? = !@step_results[agent.id] and
                             Map.has_key?(@streaming_responses, agent.id) and
                             @streaming_responses[agent.id] != "" %>
                        <span class={"text-[10px] font-mono " <>
                        if(agent_streaming?,
                          do: "text-[#00ffff]",
                          else: "text-[#ffaa00]")}>
                          {if agent_streaming?,
                              do: "STREAMING",
                              else: "PROCESSING"}
                        </span>
                      </div>
                    <% end %>
                    <!-- Card Header -->
                    <div class="flex justify-between items-start mb-3">
                      <div
                        class="flex-1 min-w-0 cursor-pointer"
                        phx-click="select_agent"
                        phx-value-id={agent.id}
                      >
                        <div class="flex items-center gap-2 mb-1">
                          <h3 class="font-bold text-lg text-gray-100 truncate">{agent.name}</h3>
                          <span class={"status-indicator w-2 h-2 rounded-full " <> status_color(agent.status)}>
                          </span>
                          <!-- Connection Port (wire attachment point) -->
                          <span class={"connection-port w-3 h-3 rounded-full border-2 transition-colors " <>
                          if(length(agent.connections) > 0,
                            do: "bg-[#ff66aa]/30 border-[#ff66aa]",
                            else: "bg-transparent border-gray-600")}>
                          </span>
                          <!-- Group Badge -->
                          <%= if group = Fleet.get_agent_group(@fleet_config, agent.id) do %>
                            <span class="px-1.5 py-0.5 bg-[#aa66ff]/20 text-[#aa66ff] text-xs font-mono border border-[#aa66ff]/30">
                              {group}
                            </span>
                          <% end %>
                        </div>
                        <p class="text-xs font-mono text-[#00ffff]/70 truncate">{agent.model}</p>
                      </div>
                      <button
                        phx-click="remove_agent"
                        phx-value-id={agent.id}
                        aria-label={"Remove agent #{agent.name}"}
                        class="w-8 h-8 flex items-center justify-center text-gray-600 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-transparent hover:border-[#ff4444] transition-all touch-target"
                      >
                        <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                          <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                        </svg>
                      </button>
                    </div>
                    
    <!-- Technical Details -->
                    <div class="mb-3 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                      <div class="grid grid-cols-2 gap-2 text-xs font-mono">
                        <div>
                          <span class="text-gray-400">ID:</span>
                          <span class="text-gray-400 ml-1">{truncate_id(agent.id)}</span>
                        </div>
                        <div>
                          <span class="text-gray-400">STATUS:</span>
                          <span class={"ml-1 " <>
                          case agent.status do
                            :idle -> "text-[#00ff88]"
                            :thinking -> "text-[#ffaa00]"
                            :responding -> "text-[#00ffff]"
                            :error -> "text-[#ff4444]"
                            _ -> "text-gray-500"
                          end}>
                            {status_label(agent.status)}
                          </span>
                        </div>
                        <div>
                          <span class="text-gray-400">TEMP:</span>
                          <span class="text-gray-400 ml-1">{agent.temperature}</span>
                        </div>
                        <div>
                          <span class="text-gray-400">MSGS:</span>
                          <span class="text-gray-400 ml-1">{length(agent.messages || [])}</span>
                        </div>
                      </div>
                    </div>
                    
    <!-- Last Response Preview / Streaming Output -->
                    <div class="min-h-[60px]">
                      <% stream_text = !@step_results[agent.id] && @streaming_responses[agent.id] %>
                      <%= if stream_text && stream_text != "" do %>
                        <!-- Streaming in progress -->
                        <div
                          id={"stream-#{agent.id}"}
                          phx-hook="AutoScroll"
                          class="text-sm text-gray-300 max-h-32 overflow-y-auto neo-scrollbar"
                        >
                          <span class="text-[#00ffff] font-mono text-xs">&gt;</span>
                          <span class="whitespace-pre-wrap">{stream_text}</span>
                          <span class="inline-block w-2 h-4 bg-[#00ffff] ml-0.5 animate-pulse"></span>
                        </div>
                      <% else %>
                        <%= unless agent.last_response || @step_results[agent.id] do %>
                          <div class="text-sm text-gray-400 italic font-mono">
                            // Awaiting input...
                          </div>
                        <% end %>
                      <% end %>
                    </div>
                    
    <!-- Tool Usage Badges -->
                    <%= if (agent_tools = @tools_used[agent.id]) && map_size(agent_tools) > 0 do %>
                      <div class="flex flex-wrap gap-1.5 mt-2">
                        <span
                          :for={{tool_name, count} <- Enum.sort_by(agent_tools, fn {_, c} -> -c end)}
                          :key={tool_name}
                          class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-mono bg-[#1a1a2e] border border-[#ff88ff]/30 text-[#ff88ff]"
                        >
                            <span class="opacity-60">fn</span>
                            {tool_name}
                            <%= if count > 1 do %>
                              <span class="text-[#ff88ff]/60">&times;{count}</span>
                            <% end %>
                        </span>
                      </div>
                    <% end %>
                    
    <!-- Step Result -->
                    <%= if result = @step_results[agent.id] do %>
                      <% is_expanded = MapSet.member?(@expanded_outputs, agent.id) %>
                      <div class="mt-3 bg-[#0a0a0f] border-l-2 cascade-reveal">
                        <%= case result do %>
                          <% {:ok, resp} -> %>
                            <div class="border-[#00ff88]">
                              <button
                                phx-click="toggle_output"
                                phx-value-id={agent.id}
                                class="w-full p-3 text-left hover:bg-[#111118] transition-colors"
                              >
                                <div class="flex items-center justify-between">
                                  <div class="text-xs font-mono text-[#00ff88]">
                                    <span class={"transform inline-block transition-transform " <> if is_expanded, do: "rotate-90", else: ""}>
                                      ▶
                                    </span>
                                    OUTPUT
                                  </div>
                                  <span class="text-[10px] text-gray-400 font-mono">
                                    {String.length(resp)} chars
                                  </span>
                                </div>
                              </button>
                              <div class={"px-3 pb-3 text-sm text-gray-300 prose prose-invert prose-sm max-w-none " <> if is_expanded, do: "max-h-[500px] overflow-y-auto", else: "max-h-24 overflow-hidden"}>
                                <%= if is_expanded do %>
                                  {Markdown.render(resp)}
                                <% else %>
                                  {Markdown.render_truncated(resp, 400)}
                                <% end %>
                              </div>
                            </div>
                          <% {:error, err} -> %>
                            <div class="border-[#ff4444] p-3">
                              <div class="text-xs font-mono text-[#ff4444] mb-1">ERROR:</div>
                              <span class="text-sm text-[#ff4444]">{inspect(err)}</span>
                            </div>
                        <% end %>
                      </div>
                    <% end %>
                  </div>

    <!-- Empty State -->
                <%= if @agents == [] do %>
                  <div class="col-span-1 md:col-span-2 neo-panel p-12 text-center">
                    <div class="w-16 h-16 mx-auto mb-4 border-2 border-dashed border-[#2a2a35] flex items-center justify-center">
                      <div class="w-6 h-6 border-2 border-[#00ffff]/30"></div>
                    </div>
                    <p class="text-gray-400 font-mono mb-2">NO UNITS DEPLOYED</p>
                    <p class="text-xs text-gray-400 font-mono">
                      Initialize agents using [+] QUICK SPAWN or [+] CONFIG NEW
                    </p>
                  </div>
                <% end %>
              </div>
            </div>
            <!-- end relative wire container -->
          </div>
          
    <!-- Mobile Sidebar Backdrop -->
          <%= if @sidebar_open do %>
            <div class="fixed inset-0 bg-black/50 z-40 lg:hidden" phx-click="toggle_sidebar"></div>
          <% end %>
          
    <!-- Sidebar -->
          <div class={"lg:block space-y-6 " <>
            if(@sidebar_open, do: "fixed lg:relative inset-0 lg:inset-auto z-50 lg:z-auto bg-[#0a0a0f] lg:bg-transparent p-4 lg:p-0 overflow-y-auto", else: "hidden lg:block")}>
            
    <!-- Mobile close button -->
            <div class="lg:hidden flex justify-end mb-4">
              <button
                phx-click="close_sidebar"
                class="neo-btn px-4 py-2 bg-[#111118] text-gray-400 border-[#2a2a35]"
              >
                CLOSE [X]
              </button>
            </div>
            
    <!-- Agent Configuration -->
            <%= if @selected_agent do %>
              <% agent = Enum.find(@agents, &(&1.id == @selected_agent)) %>
              <%= if agent do %>
                <div data-tutorial="config-panel" class="neo-panel p-4 corner-brackets">
                  <div class="flex justify-between items-center mb-4">
                    <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2">
                      <span class="w-2 h-2 bg-[#00ffff]"></span> UNIT CONFIG
                    </h2>
                    <button
                      phx-click="deselect_agent"
                      aria-label="Close agent configuration panel"
                      class="w-6 h-6 flex items-center justify-center text-gray-500 hover:text-white transition-colors"
                    >
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                      </svg>
                    </button>
                  </div>
                  
    <!-- Agent ID Display -->
                  <div class="mb-4 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                    <div class="text-xs font-mono text-gray-400 mb-1">UNIT ID</div>
                    <div class="text-xs font-mono text-[#00ffff] break-all">{agent.id}</div>
                  </div>
                  
    <!-- Preset Selector -->
                  <div class="mb-4">
                    <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                      Apply Preset
                    </label>
                    <form phx-change="apply_preset">
                      <select
                        name="preset"
                        class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer"
                      >
                        <option value="current">// Current Config</option>
                        <optgroup
                          :for={category <- Presets.categories()}
                          :key={category}
                          label={category |> Atom.to_string() |> String.upcase()}
                        >
                          <option
                            :for={preset <- Presets.by_category(category)}
                            :key={preset.id}
                            value={preset.id}
                          >
                            {preset.name}
                          </option>
                        </optgroup>
                      </select>
                    </form>
                  </div>

                  <form phx-change="update_agent">
                    <div class="space-y-4">
                      <div>
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                          Designation
                        </label>
                        <input
                          type="text"
                          name="agent[name]"
                          value={agent.name}
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm"
                        />
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                          Model
                        </label>
                        <select
                          name="agent[model]"
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer"
                        >
                          <option
                            :for={model <- Lilbots.Agent.models()}
                            :key={model}
                            value={model}
                            selected={model == agent.model}
                          >
                            {model}
                          </option>
                        </select>
                      </div>
                      <!-- Group Selector -->
                      <% agent_group = Fleet.get_agent_group(@fleet_config, agent.id) %>
                      <div>
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                          Group
                        </label>
                        <form phx-change="assign_agent_group">
                          <input type="hidden" name="agent-id" value={agent.id} />
                          <select
                            name="group"
                            class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer border-[#aa66ff]/50"
                          >
                            <option
                              value=""
                              selected={agent_group == nil}
                            >
                              // No Group
                            </option>
                            <option
                              :for={group <- @available_groups}
                              :key={group}
                              value={group}
                              selected={agent_group == group}
                            >
                              {group}
                            </option>
                          </select>
                        </form>
                        <p class="text-xs text-gray-400 mt-1 font-mono">
                          Assign to a group for shared prompts
                        </p>
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                          System Directive
                        </label>
                        <textarea
                          name="agent[system_prompt]"
                          rows="4"
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm resize-none"
                        ><%= agent.system_prompt %></textarea>
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                          Entropy: <span class="text-[#ffaa00]">{agent.temperature}</span>
                        </label>
                        <input
                          type="range"
                          name="agent[temperature]"
                          min="0"
                          max="2"
                          step="0.1"
                          value={agent.temperature}
                          class="w-full h-2 bg-[#2a2a35] rounded-none appearance-none cursor-pointer accent-[#00ffff]"
                        />
                      </div>
                      <!-- Tool Toggles -->
                      <div class="border-t border-[#2a2a35] pt-4 space-y-3">
                        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider">
                          Tool Config
                        </label>
                        <label class="flex items-center gap-3 cursor-pointer group">
                          <input
                            type="hidden"
                            name="agent[tools_enabled]"
                            value="false"
                          />
                          <input
                            type="checkbox"
                            name="agent[tools_enabled]"
                            value="true"
                            checked={agent.tools_enabled}
                            class="w-4 h-4 bg-[#0a0a0f] border border-[#2a2a35] accent-[#00ffff] cursor-pointer"
                          />
                          <span class="text-sm font-mono text-gray-300 group-hover:text-white transition-colors">
                            Tools Enabled
                          </span>
                        </label>
                        <label class="flex items-center gap-3 cursor-pointer group">
                          <input
                            type="hidden"
                            name="agent[web_search_enabled]"
                            value="false"
                          />
                          <input
                            type="checkbox"
                            name="agent[web_search_enabled]"
                            value="true"
                            checked={agent.web_search_enabled}
                            class="w-4 h-4 bg-[#0a0a0f] border border-[#2a2a35] accent-[#00ffff] cursor-pointer"
                          />
                          <span class="text-sm font-mono text-gray-300 group-hover:text-white transition-colors">
                            Web Search
                          </span>
                        </label>
                        <%= if agent.web_search_enabled do %>
                          <div class="ml-7">
                            <label class="block text-xs font-mono text-gray-400 mb-1">
                              Max searches per message
                            </label>
                            <input
                              type="number"
                              name="agent[web_search_max_uses]"
                              value={agent.web_search_max_uses}
                              min="1"
                              max="20"
                              class="neo-input w-20 bg-[#0a0a0f] rounded-none px-2 py-1 text-gray-100 font-mono text-sm"
                            />
                          </div>
                        <% end %>
                      </div>
                      <button
                        type="button"
                        phx-click="clear_history"
                        phx-value-id={agent.id}
                        class="w-full text-left text-xs font-mono text-gray-500 hover:text-[#ff4444] transition-colors py-2 border-t border-[#2a2a35]"
                      >
                        [!] CLEAR MEMORY BUFFER
                      </button>
                    </div>
                  </form>
                  
    <!-- Conversation History -->
                  <%= if length(agent.messages || []) > 0 do %>
                    <div class="mt-4 border-t border-[#2a2a35] pt-4">
                      <h4 class="text-xs font-mono text-[#00ffff] uppercase tracking-wider mb-3 flex items-center gap-2">
                        <span class="w-1.5 h-1.5 bg-[#00ffff]"></span>
                        COMMS LOG ({length(agent.messages)} messages)
                      </h4>
                      <div class="space-y-2 max-h-64 overflow-y-auto neo-scrollbar">
                        <div
                          :for={{msg, idx} <- Enum.with_index(agent.messages || [])}
                          :key={idx}
                          class={"p-3 text-sm font-mono " <>
                            if msg["role"] == "user", do: "bg-[#1a1a25] border-l-2 border-[#00ffff]", else: "bg-[#0f0f18] border-l-2 border-[#00ff88]"}
                        >
                            <div class="flex items-center justify-between mb-1">
                              <span class={"text-xs uppercase tracking-wider " <>
                                if msg["role"] == "user", do: "text-[#00ffff]", else: "text-[#00ff88]"}>
                                {if msg["role"] == "user", do: "> INPUT", else: "< OUTPUT"}
                              </span>
                              <button
                                id={"copy-msg-#{agent.id}-#{idx}"}
                                phx-hook="CopyToClipboard"
                                data-content={msg["content"]}
                                class="text-xs text-gray-500 hover:text-[#aa66ff] transition-colors"
                                aria-label="Copy message"
                              >
                                [COPY]
                              </button>
                            </div>
                            <div class="text-gray-300 break-words prose prose-invert prose-sm max-w-none">
                              {Markdown.render(msg["content"])}
                            </div>
                        </div>
                      </div>
                    </div>
                  <% end %>
                  
    <!-- Agent Connections Panel -->
                  <div class="mt-4 border-t border-[#2a2a35] pt-4">
                    <h4 class="text-xs font-mono text-[#ff66aa] uppercase tracking-wider mb-3 flex items-center gap-2">
                      <span class="w-1.5 h-1.5 bg-[#ff66aa]"></span> CONNECTIONS
                    </h4>
                    <div class="text-xs text-gray-400 mb-3 font-mono">
                      Depth: {agent.conversation_depth}/10
                      <button
                        phx-click="reset_conversation_depth"
                        phx-value-id={agent.id}
                        class="ml-2 text-[#ffaa00] hover:text-[#00ffff]"
                      >
                        [RESET]
                      </button>
                    </div>
                    <!-- Topology Selector -->
                    <div class="mb-3 flex items-center gap-2">
                      <label for={"topology-#{agent.id}"} class="text-xs text-gray-400 font-mono">
                        TOPOLOGY:
                      </label>
                      <select
                        id={"topology-#{agent.id}"}
                        phx-change="set_agent_topology"
                        phx-value-id={agent.id}
                        name="topology"
                        class="bg-[#0a0a0f] border border-[#2a2a35] text-xs text-gray-300 font-mono px-2 py-1 focus:border-[#ff66aa] focus:outline-none"
                      >
                        <option
                          :for={topo <- Lilbots.Agent.topologies()}
                          :key={topo}
                          value={topo}
                          selected={agent.connection_topology == topo}
                        >
                          {topo |> Atom.to_string() |> String.upcase()}
                        </option>
                      </select>
                    </div>
                    <div class="space-y-2 max-h-48 overflow-y-auto neo-scrollbar">
                      <div
                        :for={other <- Enum.reject(@agents, &(&1.id == agent.id))}
                        :key={other.id}
                        class="flex items-center justify-between p-2 bg-[#0a0a0f] border border-[#2a2a35]"
                      >
                          <div class="flex items-center gap-2">
                            <span class={"w-2 h-2 rounded-full " <> status_color(other.status)}>
                            </span>
                            <span class="text-sm font-mono text-gray-300 truncate max-w-[100px]">
                              {other.name}
                            </span>
                          </div>
                          <%= if other.id in agent.connections do %>
                            <button
                              phx-click="disconnect_agents"
                              phx-value-target={other.id}
                              class="neo-btn px-2 py-1 text-xs font-mono bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] rounded-none"
                            >
                              UNPLUG
                            </button>
                          <% else %>
                            <button
                              phx-click="connect_agents"
                              phx-value-target={other.id}
                              class="neo-btn px-2 py-1 text-xs font-mono bg-[#ff66aa]/10 text-[#ff66aa] border-[#ff66aa] rounded-none"
                            >
                              PLUG IN
                            </button>
                          <% end %>
                      </div>
                    </div>
                    <%= if length(agent.connections) > 0 do %>
                      <div class="mt-3 text-xs font-mono text-gray-400">
                        Connected to {length(agent.connections)} agent{if length(agent.connections) !=
                                                                            1,
                                                                          do: "s"}
                      </div>
                    <% end %>
                  </div>
                </div>
              <% end %>
            <% end %>
            
    <!-- Fleet Config Panel -->
            <div class="neo-panel p-4 corner-brackets">
              <h2 class="text-sm font-mono text-[#aa66ff] uppercase tracking-wider flex items-center gap-2 mb-4">
                <span class="w-2 h-2 bg-[#aa66ff]"></span> FLEET CONFIG
              </h2>
              <p class="text-xs text-gray-400 mb-4 font-mono">
                Global prompt prefix applied to all agents.
              </p>
              
    <!-- Fleet Prompt Toggle -->
              <div class="flex items-center justify-between mb-3">
                <label class="text-xs font-mono text-gray-400 uppercase tracking-wider">
                  Fleet Prompt
                </label>
                <button
                  phx-click="toggle_fleet_prompt"
                  class={"neo-btn px-3 py-1 font-mono text-xs uppercase tracking-wider rounded-none " <>
                    if(@fleet_config.fleet_prompt_enabled,
                      do: "bg-[#00ff88]/10 text-[#00ff88] border-[#00ff88]",
                      else: "bg-[#2a2a35]/50 text-gray-500 border-[#2a2a35]")}
                >
                  {if @fleet_config.fleet_prompt_enabled, do: "[ON]", else: "[OFF]"}
                </button>
              </div>
              
    <!-- Fleet Prompt Textarea -->
              <form phx-change="update_fleet_prompt">
                <textarea
                  name="fleet_prompt"
                  rows="3"
                  placeholder="Enter fleet-wide system prompt prefix..."
                  class={"neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm resize-none placeholder:text-gray-600 " <>
                    if(@fleet_config.fleet_prompt_enabled, do: "border-[#aa66ff]", else: "opacity-50")}
                ><%= @fleet_config.fleet_prompt %></textarea>
              </form>
              
    <!-- Active Groups Summary -->
              <% active_groups = Fleet.active_groups(@fleet_config) %>
              <%= if length(active_groups) > 0 do %>
                <div class="mt-4 pt-3 border-t border-[#2a2a35]">
                  <div class="text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                    Active Groups
                  </div>
                  <div class="flex flex-wrap gap-2">
                    <span
                      :for={group <- active_groups}
                      :key={group}
                      class="px-2 py-1 bg-[#aa66ff]/10 text-[#aa66ff] text-xs font-mono border border-[#aa66ff]/30"
                    >
                      {group} ({length(Fleet.agents_in_group(@fleet_config, group))})
                    </span>
                  </div>
                </div>
              <% end %>
              
    <!-- Group Prompt Config (expandable for active groups) -->
              <div
                :for={group <- active_groups}
                :key={group}
                class="mt-3 p-2 bg-[#0a0a0f] border border-[#2a2a35]"
              >
                  <div class="flex items-center justify-between mb-2">
                    <span class="text-xs font-mono text-[#aa66ff]">{group}</span>
                    <% group_config = Map.get(@fleet_config.groups, group, %{enabled: true}) %>
                    <button
                      phx-click="toggle_group"
                      phx-value-group={group}
                      class={"px-2 py-0.5 font-mono text-xs rounded-none " <>
                        if(Map.get(group_config, :enabled, true),
                          do: "text-[#00ff88]",
                          else: "text-gray-500")}
                    >
                      {if Map.get(group_config, :enabled, true), do: "ON", else: "OFF"}
                    </button>
                  </div>
                  <form phx-change="update_group_prompt">
                    <input type="hidden" name="group" value={group} />
                    <textarea
                      name="prompt"
                      rows="2"
                      placeholder="Group prompt prefix..."
                      class="neo-input w-full bg-[#111118] rounded-none px-2 py-1 text-gray-100 font-mono text-xs resize-none placeholder:text-gray-600"
                    ><%= Map.get(Map.get(@fleet_config.groups, group, %{}), :prompt, "") %></textarea>
                  </form>
              </div>
            </div>
            
    <!-- Step Execution Panel -->
            <div data-tutorial="broadcast-panel" class="neo-panel p-4 corner-brackets">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2 mb-4">
                <span class="w-2 h-2 bg-[#00ffff]"></span> BROADCAST COMMAND
              </h2>
              <p class="text-xs text-gray-400 mb-4 font-mono">
                Transmit directive to all active units simultaneously.
              </p>
              <form phx-submit="run_step">
                <textarea
                  name="message"
                  phx-change="update_step_message"
                  value={@step_message}
                  rows="4"
                  placeholder="Enter command directive..."
                  class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm mb-3 resize-none placeholder:text-gray-600"
                  disabled={@stepping}
                ><%= @step_message %></textarea>
                
    <!-- Status Message -->
                <%= if @stepping do %>
                  <% done_count = MapSet.size(@stream_complete) %>
                  <% total_count = length(@agents) %>
                  <% streaming_count = @streaming_responses |> Map.drop(Map.keys(@step_results)) |> map_size() %>
                  <div class={"mb-3 p-2 border flex items-center gap-2 " <>
                    if(streaming_count > 0,
                      do: "bg-[#00ffff]/10 border-[#00ffff]/30",
                      else: "bg-[#ffaa00]/10 border-[#ffaa00]/30")}>
                    <span class="tech-spinner"></span>
                    <span class={"text-xs font-mono " <>
                      if(streaming_count > 0, do: "text-[#00ffff]", else: "text-[#ffaa00]")}>
                      <%= if streaming_count > 0 do %>
                        Streaming {streaming_count} agent{if streaming_count != 1, do: "s"} ({done_count}/{total_count} complete)
                      <% else %>
                        Querying {total_count} agent{if total_count != 1, do: "s"}...
                      <% end %>
                    </span>
                  </div>
                <% end %>

                <button
                  type="submit"
                  class={"neo-btn w-full px-4 py-3 font-mono uppercase tracking-wider rounded-none touch-target " <>
                    if(@stepping,
                      do: "bg-[#ffaa00]/10 text-[#ffaa00] border-[#ffaa00] cursor-wait",
                      else: "bg-[#00ff88]/10 text-[#00ff88] border-[#00ff88] disabled:opacity-50 disabled:cursor-not-allowed")}
                  disabled={@stepping or @step_message == "" or @agents == []}
                >
                  <%= if @stepping do %>
                    <span class="flex items-center justify-center gap-3">
                      <span class="tech-spinner"></span> PROCESSING...
                    </span>
                  <% else %>
                    [>] EXECUTE STEP
                  <% end %>
                </button>
              </form>
            </div>
            
    <!-- Cost Tracking Panel -->
            <.cost_summary_panel global_cost={@global_cost} />
            
    <!-- System Diagnostics -->
            <div class="neo-panel p-4">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2 mb-4">
                <span class="w-2 h-2 bg-[#00ffff]"></span> DIAGNOSTICS
              </h2>
              <div class="space-y-3">
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-400">UNITS ACTIVE</span>
                  <span class="text-sm font-mono text-[#00ffff]">{length(@agents)}</span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-400">IDLE</span>
                  <span class="text-sm font-mono text-[#00ff88]">
                    {Enum.count(@agents, &(&1.status == :idle))}
                  </span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-400">PROCESSING</span>
                  <span class="text-sm font-mono text-[#ffaa00]">
                    {Enum.count(@agents, &(&1.status == :thinking))}
                  </span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-400">ERRORS</span>
                  <span class="text-sm font-mono text-[#ff4444]">
                    {Enum.count(@agents, &(&1.status == :error))}
                  </span>
                </div>
                <div class="flex justify-between items-center py-2">
                  <span class="text-xs font-mono text-gray-400">CAPACITY</span>
                  <div class="flex items-center gap-2">
                    <div class="w-24 h-2 bg-[#2a2a35]">
                      <div
                        class="h-full bg-[#00ffff] transition-all duration-300"
                        style={"width: #{length(@agents) / @max_agents * 100}%"}
                      >
                      </div>
                    </div>
                    <span class="text-xs font-mono text-gray-400">
                      {round(length(@agents) / @max_agents * 100)}%
                    </span>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
        
    <!-- Results Panel - Shows after step execution -->
        <%= if map_size(@step_results) > 0 do %>
          <div data-tutorial="results-panel" class="mt-8 neo-panel p-6 corner-brackets cascade-reveal">
            <!-- Results Header -->
            <div class="flex items-center justify-between mb-6">
              <div class="flex items-center gap-3">
                <h2 class="text-lg font-mono text-[#00ff88] uppercase tracking-wider flex items-center gap-2">
                  <span class="w-3 h-3 bg-[#00ff88]"></span> RESULTS PANEL
                </h2>
                <span class="text-xs font-mono text-gray-400">
                  {map_size(@step_results)} RESPONSE{if map_size(@step_results) != 1, do: "S"}
                </span>
              </div>
              <button
                phx-click="clear_results"
                class="neo-btn px-4 py-2 bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] font-mono text-sm uppercase tracking-wider rounded-none"
              >
                [X] CLEAR RESULTS
              </button>
            </div>
            
    <!-- Command Display -->
            <%= if @last_step_message do %>
              <div class="mb-6 p-4 bg-[#0a0a0f] border-l-4 border-[#00ffff]">
                <div class="text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                  COMMAND EXECUTED
                </div>
                <div class="text-sm font-mono text-[#00ffff]">{@last_step_message}</div>
              </div>
            <% end %>
            
    <!-- Agent Responses -->
            <div class="space-y-4">
              <div :for={agent <- @agents} :key={agent.id}>
                <%= if result = @step_results[agent.id] do %>
                  <div class="neo-panel p-4 bg-[#0a0a0f] cascade-reveal">
                    <!-- Agent Response Header -->
                    <div class="flex items-center justify-between mb-3 pb-3 border-b border-[#2a2a35]">
                      <div class="flex items-center gap-3">
                        <div class="flex items-center gap-2">
                          <span class={"w-2 h-2 rounded-full " <>
                            case result do
                              {:ok, _} -> "bg-[#00ff88]"
                              {:error, _} -> "bg-[#ff4444]"
                            end}>
                          </span>
                          <span class="font-bold text-gray-100">{agent.name}</span>
                        </div>
                        <span class="text-xs font-mono text-gray-400">{truncate_id(agent.id)}</span>
                        <span class="text-xs font-mono text-[#00ffff]/70">{agent.model}</span>
                      </div>
                      <div class="flex items-center gap-3">
                        <!-- Response Time -->
                        <div class="text-xs font-mono text-gray-400">
                          <span class="text-gray-400">TIME:</span>
                          <span class="text-[#ffaa00] ml-1">
                            {format_response_time(@step_timings[agent.id])}
                          </span>
                        </div>
                        <!-- Copy Button -->
                        <button
                          id={"copy-btn-#{agent.id}"}
                          phx-hook="CopyToClipboard"
                          data-content={
                            case result do
                              {:ok, r} -> r
                              {:error, e} -> inspect(e)
                            end
                          }
                          class="neo-btn px-3 py-1 bg-[#aa66ff]/10 text-[#aa66ff] border-[#aa66ff] font-mono text-xs uppercase tracking-wider rounded-none hover:bg-[#aa66ff]/20 transition-colors"
                        >
                          COPY
                        </button>
                      </div>
                    </div>
                    
    <!-- Response Content -->
                    <%= case result do %>
                      <% {:ok, resp} -> %>
                        <div class="max-h-64 overflow-y-auto neo-scrollbar prose prose-invert prose-sm max-w-none">
                          {Markdown.render(resp)}
                        </div>
                      <% {:error, err} -> %>
                        <div class="max-h-64 overflow-y-auto neo-scrollbar">
                          <div class="text-xs font-mono text-[#ff4444] uppercase tracking-wider mb-2">
                            ERROR RESPONSE
                          </div>
                          <pre class="text-sm text-[#ff4444] whitespace-pre-wrap font-mono"><%= inspect(err, pretty: true) %></pre>
                        </div>
                    <% end %>
                  </div>
                <% end %>
              </div>
            </div>
          </div>
        <% end %>
        
    <!-- Footer -->
        <footer class="mt-12 py-4 border-t border-[#2a2a35] text-center space-y-1">
          <p class="text-xs font-mono text-gray-400">
            LILBOTS CONTROL SYSTEM // PHOENIX LIVEVIEW // ELIXIR OTP
          </p>
          <p class="text-xs font-mono text-gray-400">
            BUILD: <span class="text-[#00ffff]/50">{@build_timestamp}</span>
          </p>
        </footer>
      </main>
      
    <!-- Tutorial Modal - Bottom Left positioned to not block highlighted elements -->
      <%= if @show_tutorial do %>
        <% current_step = get_current_tutorial_step(@tutorial_steps, @tutorial_step) %>
        <div
          id="tutorial-modal"
          phx-hook="TutorialHighlight"
          data-selector={current_step.highlight_selector}
          class="fixed inset-0 z-[100] flex items-end justify-start pointer-events-none"
        >
          <!-- Dark Overlay - lighter to keep UI visible -->
          <div class="absolute inset-0 bg-black/50 pointer-events-auto" phx-click="hide_tutorial">
          </div>
          
    <!-- Tutorial Content - Bottom Left -->
          <div class="relative z-10 w-full max-w-md m-4 neo-panel p-0 border-2 border-[#ffaa00] shadow-[0_0_30px_rgba(255,170,0,0.3)] pointer-events-auto">
            <!-- Header -->
            <div class="p-4 border-b-2 border-[#2a2a35] bg-[#111118] flex items-center justify-between">
              <div class="flex items-center gap-3">
                <div class="w-10 h-10 bg-[#0a0a0f] border-2 border-[#ffaa00] flex items-center justify-center">
                  <%= case current_step.icon do %>
                    <% "terminal" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M8 9l3 3-3 3m5 0h3M5 20h14a2 2 0 002-2V6a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z"
                        />
                      </svg>
                    <% "chart" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z"
                        />
                      </svg>
                    <% "bolt" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path stroke-linecap="square" stroke-width="2" d="M13 10V3L4 14h7v7l9-11h-7z" />
                      </svg>
                    <% "gear" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
                        />
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"
                        />
                      </svg>
                    <% "grid" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M4 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2V6zM14 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2V6zM4 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2v-2zM14 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2v-2z"
                        />
                      </svg>
                    <% "sliders" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M12 6V4m0 2a2 2 0 100 4m0-4a2 2 0 110 4m-6 8a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4m6 6v10m6-2a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4"
                        />
                      </svg>
                    <% "broadcast" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M8.111 16.404a5.5 5.5 0 017.778 0M12 20h.01m-7.08-7.071c3.904-3.905 10.236-3.905 14.141 0M1.394 9.393c5.857-5.857 15.355-5.857 21.213 0"
                        />
                      </svg>
                    <% "output" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"
                        />
                      </svg>
                    <% "lightbulb" -> %>
                      <svg
                        class="w-5 h-5 text-[#ffaa00]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M9.663 17h4.673M12 3v1m6.364 1.636l-.707.707M21 12h-1M4 12H3m3.343-5.657l-.707-.707m2.828 9.9a5 5 0 117.072 0l-.548.547A3.374 3.374 0 0014 18.469V19a2 2 0 11-4 0v-.531c0-.895-.356-1.754-.988-2.386l-.548-.547z"
                        />
                      </svg>
                    <% "check" -> %>
                      <svg
                        class="w-5 h-5 text-[#00ff88]"
                        fill="none"
                        stroke="currentColor"
                        viewBox="0 0 24 24"
                      >
                        <path
                          stroke-linecap="square"
                          stroke-width="2"
                          d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"
                        />
                      </svg>
                    <% _ -> %>
                      <div class="w-3 h-3 bg-[#ffaa00]"></div>
                  <% end %>
                </div>
                <div>
                  <div class="text-xs font-mono text-gray-400 uppercase tracking-wider">
                    MISSION BRIEFING // STEP {@tutorial_step}/{length(@tutorial_steps)}
                  </div>
                  <h2 class="text-lg font-bold text-[#ffaa00] font-mono tracking-wide">
                    {current_step.title}
                  </h2>
                </div>
              </div>
              <button
                phx-click="hide_tutorial"
                aria-label="Close tutorial"
                class="w-8 h-8 flex items-center justify-center text-gray-500 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-[#2a2a35] hover:border-[#ff4444] transition-colors"
              >
                X
              </button>
            </div>
            
    <!-- Body -->
            <div class="p-6 bg-[#0a0a0f]">
              <div class="min-h-[120px]">
                <p class="text-gray-300 font-mono text-sm leading-relaxed whitespace-pre-line">
                  {current_step.description}
                </p>
              </div>
              
    <!-- Progress Dots -->
              <div class="flex items-center justify-center gap-2 mt-6 pt-6 border-t border-[#2a2a35]">
                <button
                  :for={step <- @tutorial_steps}
                  :key={step.id}
                  phx-click="tutorial_goto"
                  phx-value-step={step.id}
                  aria-label={"Go to tutorial step #{step.id}"}
                  class={"w-3 h-3 border transition-all duration-200 " <>
                    cond do
                      step.id == @tutorial_step -> "bg-[#ffaa00] border-[#ffaa00] scale-125"
                      step.id < @tutorial_step -> "bg-[#00ff88] border-[#00ff88]"
                      true -> "bg-[#2a2a35] border-[#2a2a35] hover:border-[#ffaa00]/50"
                    end}
                >
                </button>
              </div>
            </div>
            
    <!-- Footer Navigation -->
            <div class="p-4 border-t-2 border-[#2a2a35] bg-[#111118] flex items-center justify-between">
              <button
                phx-click="tutorial_prev"
                class={"neo-btn px-4 py-2 font-mono text-sm uppercase tracking-wider rounded-none " <>
                  if(@tutorial_step > 1,
                    do: "bg-[#2a2a35]/50 text-gray-400 border-[#2a2a35] hover:border-[#00ffff] hover:text-[#00ffff]",
                    else: "opacity-30 cursor-not-allowed bg-[#2a2a35]/50 text-gray-600 border-[#2a2a35]")}
                disabled={@tutorial_step <= 1}
              >
                [&lt;] BACK
              </button>

              <button
                phx-click="hide_tutorial"
                class="neo-btn px-4 py-2 bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] font-mono text-sm uppercase tracking-wider rounded-none"
              >
                SKIP TUTORIAL
              </button>

              <%= if @tutorial_step >= length(@tutorial_steps) do %>
                <button
                  phx-click="tutorial_complete"
                  class="neo-btn px-4 py-2 bg-[#00ff88]/10 text-[#00ff88] border-[#00ff88] font-mono text-sm uppercase tracking-wider rounded-none"
                >
                  COMPLETE [X]
                </button>
              <% else %>
                <button
                  phx-click="tutorial_next"
                  class="neo-btn px-4 py-2 bg-[#ffaa00]/10 text-[#ffaa00] border-[#ffaa00] font-mono text-sm uppercase tracking-wider rounded-none"
                >
                  NEXT [&gt;]
                </button>
              <% end %>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end
end
