defmodule LilbotsWeb.DashboardLive do
  use LilbotsWeb, :live_view

  alias Lilbots.{Agent, AgentSupervisor, CostTracker, Fleet, Presets}
  alias Lilbots.Tools.WebSearchRateLimiter
  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Components.AgentCard
  import LilbotsWeb.Components.AgentConfigPanel
  import LilbotsWeb.Components.CostDisplay
  import LilbotsWeb.Components.NewAgentModal
  import LilbotsWeb.Components.TutorialModal
  import LilbotsWeb.Components.Wire

  @max_agents 12
  @max_token_buffer 10_000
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

  # Apply config from the selected agent to all other agents
  def handle_event("apply_to_all", %{"field" => field}, socket) do
    source = Enum.find(socket.assigns.agents, &(&1.id == socket.assigns.selected_agent))

    if source do
      {:noreply, broadcast_config_to_all(socket, field, source)}
    else
      {:noreply, socket}
    end
  end

  # Randomize selected agent's config (preset + model + temp)
  def handle_event("randomize_agent", _params, socket) do
    agent_id = socket.assigns.selected_agent

    if agent_id do
      preset = Presets.random()
      model = Enum.random(Agent.models())
      temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)

      Agent.update_config(agent_id, %{
        system_prompt: preset.system_prompt,
        temperature: temp,
        model: model
      })

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  # Shuffle all agents' configs
  def handle_event("shuffle_all", %{"field" => field}, socket) do
    Enum.each(socket.assigns.agents, &shuffle_agent(&1.id, field))
    {:noreply, socket}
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

  # ===========================================================================
  # Streaming event handlers
  # ===========================================================================

  def handle_info({:agent_token, agent_id, token}, socket) do
    # Buffer tokens instead of re-rendering per token
    token_buffer = Map.update(socket.assigns.token_buffer, agent_id, token, &(&1 <> token))
    new_buffer = Map.get(token_buffer, agent_id, "")

    # Schedule a flush if one isn't already pending
    socket =
      if socket.assigns.flush_pending do
        assign(socket, :token_buffer, token_buffer)
      else
        Process.send_after(self(), :flush_tokens, 50)
        assign(socket, token_buffer: token_buffer, flush_pending: true)
      end

    # If buffer exceeds max, force an immediate flush
    socket =
      if byte_size(new_buffer) > @max_token_buffer do
        send(self(), :flush_tokens)
        socket
      else
        socket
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
    Enum.find(steps, fn s -> s.id == step_num end) || List.first(steps)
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

  # ── Apply-to-all helpers ─────────────────────────────────────────────

  defp broadcast_config_to_all(socket, field, source) do
    targets = Enum.reject(socket.assigns.agents, &(&1.id == source.id))
    config = extract_config(field, source)

    # Apply non-group config to each target agent
    if config != %{} do
      Enum.each(targets, fn agent -> Agent.update_config(agent.id, config) end)
    end

    # Apply group assignment for "group" and "all" fields
    apply_group_to_all(socket, field, source, targets)
  end

  defp extract_config("model", source), do: %{model: source.model}
  defp extract_config("temperature", source), do: %{temperature: source.temperature}
  defp extract_config("system_prompt", source), do: %{system_prompt: source.system_prompt}
  defp extract_config("tools_enabled", source), do: %{tools_enabled: source.tools_enabled}

  defp extract_config("web_search_enabled", source),
    do: %{web_search_enabled: source.web_search_enabled}

  defp extract_config("web_search_max_uses", source),
    do: %{web_search_max_uses: source.web_search_max_uses}

  defp extract_config("tool_config", source) do
    %{
      tools_enabled: source.tools_enabled,
      web_search_enabled: source.web_search_enabled,
      web_search_max_uses: source.web_search_max_uses
    }
  end

  defp extract_config("all", source) do
    %{
      model: source.model,
      temperature: source.temperature,
      system_prompt: source.system_prompt,
      tools_enabled: source.tools_enabled,
      web_search_enabled: source.web_search_enabled,
      web_search_max_uses: source.web_search_max_uses
    }
  end

  defp extract_config("group", _source), do: %{}
  defp extract_config(_unknown, _source), do: %{}

  defp apply_group_to_all(socket, field, source, targets)
       when field in ["group", "all"] do
    source_group = Fleet.get_agent_group(socket.assigns.fleet_config, source.id)

    fleet_config =
      Enum.reduce(targets, socket.assigns.fleet_config, fn agent, fc ->
        Fleet.assign_agent_to_group(fc, agent.id, source_group)
      end)

    assign(socket, :fleet_config, fleet_config)
  end

  defp apply_group_to_all(socket, _field, _source, _targets), do: socket

  # ── Shuffle helpers ────────────────────────────────────────────────────

  defp shuffle_agent(agent_id, "presets") do
    preset = Presets.random()
    Agent.update_config(agent_id, %{system_prompt: preset.system_prompt})
  end

  defp shuffle_agent(agent_id, "models"), do: shuffle_model(agent_id, Agent.models())
  defp shuffle_agent(agent_id, "models_cheap"), do: shuffle_model(agent_id, cheap_models())
  defp shuffle_agent(agent_id, "models_premium"), do: shuffle_model(agent_id, premium_models())
  defp shuffle_agent(agent_id, "models_groq"), do: shuffle_model(agent_id, groq_models())
  defp shuffle_agent(agent_id, "models_gemini"), do: shuffle_model(agent_id, gemini_models())

  defp shuffle_agent(agent_id, "models_anthropic"),
    do: shuffle_model(agent_id, anthropic_models())

  defp shuffle_agent(agent_id, "temps") do
    temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)
    Agent.update_config(agent_id, %{temperature: temp})
  end

  defp shuffle_agent(agent_id, "all") do
    preset = Presets.random()
    model = Enum.random(Agent.models())
    temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)

    Agent.update_config(agent_id, %{
      system_prompt: preset.system_prompt,
      model: model,
      temperature: temp
    })
  end

  defp shuffle_agent(_agent_id, _field), do: :ok

  defp shuffle_model(agent_id, models),
    do: Agent.update_config(agent_id, %{model: Enum.random(models)})

  # ── Model category helpers for shuffle functionality ──────────────────

  # Cheap: input < $0.30/1M tokens
  defp cheap_models do
    [
      "groq/compound-mini",
      "groq/compound",
      "llama-3.1-8b-instant",
      "gemini/gemini-2.0-flash-lite",
      "openai/gpt-oss-20b",
      "gemini/gemini-2.0-flash",
      "meta-llama/llama-4-scout-17b-16e-instruct",
      "qwen/qwen3-32b",
      "anthropic/claude-3-haiku-20240307"
    ]
  end

  # Premium: input >= $0.30/1M tokens
  defp premium_models do
    [
      "openai/gpt-oss-120b",
      "gemini/gemini-2.5-flash",
      "meta-llama/llama-4-maverick-17b-128e-instruct",
      "llama-3.3-70b-versatile",
      "anthropic/claude-3-5-haiku-20241022",
      "anthropic/claude-haiku-4-5-20251001",
      "gemini/gemini-2.5-pro",
      "anthropic/claude-sonnet-4-20250514",
      "anthropic/claude-3-7-sonnet-20250219",
      "anthropic/claude-sonnet-4-5-20250929",
      "anthropic/claude-opus-4-5-20251101",
      "anthropic/claude-opus-4-20250514",
      "anthropic/claude-opus-4-1-20250805"
    ]
  end

  defp groq_models do
    Agent.models()
    |> Enum.reject(&(String.starts_with?(&1, "anthropic/") or String.starts_with?(&1, "gemini/")))
  end

  defp gemini_models do
    Agent.models()
    |> Enum.filter(&String.starts_with?(&1, "gemini/"))
  end

  defp anthropic_models do
    Agent.models()
    |> Enum.filter(&String.starts_with?(&1, "anthropic/"))
  end
end
