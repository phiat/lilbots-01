defmodule Lilbots.MetaPresets.Engine do
  @moduledoc """
  GenServer that manages execution of a meta preset session.

  The engine tracks:
  - Current phase and turn within the interaction
  - Role assignments (which agent plays which role)
  - Accumulated messages/context
  - Session status

  ## Usage

      {:ok, session_id} = Engine.start_session(:debate, %{
        pro: "agent_abc",
        con: "agent_xyz"
      }, topic: "AI will benefit humanity")

      # Step through manually
      {:ok, response} = Engine.step(session_id)

      # Or run to completion
      {:ok, results} = Engine.run_to_completion(session_id)
  """

  use GenServer
  require Logger

  alias Lilbots.{Agent, ChatLogger}
  alias Lilbots.MetaPresets.{Registry, Topology}

  alias Lilbots.Tools.{
    CodenamesBoard,
    ForbiddenWords,
    Score,
    TicTacToeBoard,
    Timer,
    Vote,
    Whisper,
    WordTracker
  }

  @type session_id :: String.t()
  @type status :: :initializing | :ready | :running | :paused | :completed | :error

  defstruct [
    :id,
    :meta_preset,
    :role_assignments,
    :topic,
    :initial_message,
    status: :initializing,
    current_phase_index: 0,
    current_turn: 0,
    messages: [],
    results: [],
    started_at: nil,
    ended_at: nil
  ]

  # Client API

  @doc """
  Starts a new meta preset session.

  ## Parameters
  - preset_id: Atom ID of the meta preset (e.g., :debate)
  - role_assignments: Map of role_id => agent_id
  - opts: Additional options
    - :topic - Topic/prompt for the interaction
    - :initial_message - Starting message (for chain topologies)
  """
  def start_session(preset_id, role_assignments, opts \\ []) do
    session_id = generate_session_id()

    case GenServer.start_link(__MODULE__, {preset_id, role_assignments, opts, session_id},
           name: via_tuple(session_id)
         ) do
      {:ok, _pid} -> {:ok, session_id}
      error -> error
    end
  end

  @doc """
  Executes the next turn in the session.
  Returns {:ok, responses} or {:done, final_results} when complete.
  """
  def step(session_id) do
    GenServer.call(via_tuple(session_id), :step, 120_000)
  end

  @doc """
  Runs the session to completion.
  """
  def run_to_completion(session_id, opts \\ []) do
    max_turns = Keyword.get(opts, :max_turns, 100)
    do_run_to_completion(session_id, max_turns, [])
  end

  defp do_run_to_completion(_session_id, 0, results) do
    {:error, :max_turns_exceeded, Enum.reverse(results)}
  end

  defp do_run_to_completion(session_id, remaining, results) do
    case step(session_id) do
      {:ok, responses} ->
        do_run_to_completion(session_id, remaining - 1, [responses | results])

      {:done, final_results} ->
        {:ok, Enum.reverse([final_results | results])}

      {:error, reason} ->
        {:error, reason, Enum.reverse(results)}
    end
  catch
    :exit, reason ->
      # Handle socket disconnection or other exits gracefully
      {:error, {:exit, reason}, Enum.reverse(results)}
  end

  @doc """
  Gets the current session state.
  """
  def get_state(session_id) do
    GenServer.call(via_tuple(session_id), :get_state)
  end

  @doc """
  Pauses the session.
  """
  def pause(session_id) do
    GenServer.call(via_tuple(session_id), :pause)
  end

  @doc """
  Resumes a paused session.
  """
  def resume(session_id) do
    GenServer.call(via_tuple(session_id), :resume)
  end

  @doc """
  Stops and cleans up a session.
  """
  def stop(session_id) do
    GenServer.stop(via_tuple(session_id), :normal)
  end

  @doc """
  Starts autonomous execution - Engine runs to completion on its own.
  Results are broadcast via PubSub to "game:{session_id}" topic.
  """
  def run_autonomous(session_id) do
    GenServer.cast(via_tuple(session_id), :run_autonomous)
  end

  # Server Callbacks

  @impl true
  def init({preset_id, role_assignments, opts, session_id}) do
    case Registry.get(preset_id) do
      {:ok, preset} ->
        topic = Keyword.get(opts, :topic)

        state = %__MODULE__{
          id: session_id,
          meta_preset: preset,
          role_assignments: role_assignments,
          topic: topic,
          initial_message: Keyword.get(opts, :initial_message) || topic,
          status: :ready,
          started_at: DateTime.utc_now()
        }

        # Set role on each agent in the session
        set_agent_roles(role_assignments, session_id)

        Logger.info("MetaPreset session started: #{session_id} (#{preset.name})")
        {:ok, state}

      {:error, :not_found} ->
        {:stop, {:error, :preset_not_found}}
    end
  end

  @impl true
  def handle_call(:step, _from, %{status: :paused} = state) do
    {:reply, {:error, :paused}, state}
  end

  def handle_call(:step, _from, %{status: :completed} = state) do
    {:reply, {:done, state.results}, state}
  end

  def handle_call(:step, _from, state) do
    state = %{state | status: :running}

    case execute_turn(state) do
      {:continue, responses, new_state} ->
        {:reply, {:ok, responses}, new_state}

      {:phase_complete, responses, new_state} ->
        new_state = advance_phase(new_state)
        {:reply, {:ok, responses}, new_state}

      {:done, responses, new_state} ->
        final_state = %{new_state | status: :completed, ended_at: DateTime.utc_now()}
        {:reply, {:done, responses}, final_state}
    end
  end

  def handle_call(:get_state, _from, state) do
    {:reply, state, state}
  end

  def handle_call(:pause, _from, state) do
    {:reply, :ok, %{state | status: :paused}}
  end

  def handle_call(:resume, _from, %{status: :paused} = state) do
    {:reply, :ok, %{state | status: :ready}}
  end

  def handle_call(:resume, _from, state) do
    {:reply, {:error, :not_paused}, state}
  end

  @impl true
  def handle_cast(:run_autonomous, state) do
    # Start autonomous execution
    send(self(), :auto_step)
    {:noreply, %{state | status: :running}}
  end

  @impl true
  def handle_info(:auto_step, %{status: :running} = state) do
    case execute_turn(state) do
      {:continue, responses, new_state} ->
        # Broadcast progress
        Phoenix.PubSub.broadcast(
          Lilbots.PubSub,
          "game:#{state.id}",
          {:phase_progress, responses, new_state.current_phase_index, new_state.current_turn}
        )

        # Continue to next step
        send(self(), :auto_step)
        {:noreply, new_state}

      {:phase_complete, responses, new_state} ->
        new_state = advance_phase(new_state)

        Phoenix.PubSub.broadcast(
          Lilbots.PubSub,
          "game:#{state.id}",
          {:phase_complete, responses, new_state.current_phase_index}
        )

        # Continue to next phase
        send(self(), :auto_step)
        {:noreply, new_state}

      {:done, responses, new_state} ->
        final_state = %{new_state | status: :completed, ended_at: DateTime.utc_now()}

        Phoenix.PubSub.broadcast(
          Lilbots.PubSub,
          "game:#{state.id}",
          {:session_complete, responses, final_state.results}
        )

        {:noreply, final_state}
    end
  end

  def handle_info(:auto_step, state) do
    # Not running, ignore
    {:noreply, state}
  end

  @impl true
  def terminate(_reason, state) do
    # Clean up ETS tables for this session
    session_id = state.id
    Logger.info("MetaPreset session terminating: #{session_id}")

    # Clear roles from all agents in this session
    clear_agent_roles(state.role_assignments)

    # Clean up whispers for this session
    Whisper.clear_session(session_id)

    # Clean up scores for this session (game_id = session_id)
    Score.reset_game(session_id)

    # Clean up polls for this session
    Vote.clear_session(session_id)

    # Clean up timers - timers are keyed by agent_id, not session_id
    # So we clean up timers for all agents in this session
    state.role_assignments
    |> Map.values()
    |> List.flatten()
    |> Enum.each(&Timer.clear/1)

    # Clean up word game tools
    ForbiddenWords.clear_session(session_id)
    WordTracker.clear_session(session_id)
    CodenamesBoard.clear_session(session_id)
    TicTacToeBoard.clear_session(session_id)

    :ok
  end

  # Private Functions

  defp execute_turn(state) do
    preset = state.meta_preset
    phase = Enum.at(preset.phases, state.current_phase_index)

    if is_nil(phase) do
      {:done, state.results, state}
    else
      execute_phase_turn(state, phase)
    end
  end

  defp execute_phase_turn(state, phase) do
    preset = state.meta_preset

    # Skip phases where requires_role has no assigned agents (e.g., word_chain
    # judge review phases paired with unassigned player slots)
    required_role = Map.get(phase, :requires_role)

    if required_role && get_role_agents(state.role_assignments, required_role) == [] do
      skip_phase(phase, preset, state)
    else
      execute_phase_with_filtered_speakers(state, phase, preset)
    end
  end

  defp execute_phase_with_filtered_speakers(state, phase, preset) do
    # Filter out speakers that have no agents assigned (e.g., unassigned player
    # slots in word_chain when fewer than max players are present)
    speakers =
      Enum.filter(phase.speakers, fn role_id ->
        get_role_agents(state.role_assignments, role_id) != []
      end)

    if speakers == [] do
      skip_phase(phase, preset, state)
    else
      execute_phase_with_speakers(state, phase, preset, speakers)
    end
  end

  defp skip_phase(phase, preset, state) do
    new_turn = state.current_turn + 1
    new_state = %{state | current_turn: new_turn}
    check_phase_completion([], new_turn, phase, preset, new_state)
  end

  defp execute_phase_with_speakers(state, phase, preset, speakers) do
    # Reset buzzer at the start of buzz phases (for trivia and similar games)
    if Map.get(phase, :reset_buzzer, false) do
      Timer.reset_buzzer(state.id)
    end

    # Build context based on topology
    topology_opts = build_topology_opts(state)

    # Execute speakers - parallel for simultaneous/broadcast, sequential otherwise
    responses = execute_speakers(speakers, state, phase, topology_opts)

    # Update state with new messages
    new_messages = state.messages ++ responses
    new_results = state.results ++ responses
    new_turn = state.current_turn + 1

    new_state = %{state | messages: new_messages, results: new_results, current_turn: new_turn}

    check_phase_completion(responses, new_turn, phase, preset, new_state)
  end

  defp check_phase_completion(responses, turn, phase, preset, state) do
    cond do
      turn < phase.turns ->
        {:continue, responses, state}

      state.current_phase_index >= length(preset.phases) - 1 ->
        {:done, responses, state}

      true ->
        {:phase_complete, responses, state}
    end
  end

  defp advance_phase(state) do
    %{state | current_phase_index: state.current_phase_index + 1, current_turn: 0}
  end

  # Determine if speakers should execute in parallel
  defp should_execute_parallel?(state, phase) do
    # Parallel if:
    # 1. Phase explicitly sets turn_order to :simultaneous
    # 2. OR preset topology is :broadcast AND phase doesn't override to :sequential
    phase_order = Map.get(phase, :turn_order)
    preset_topology = state.meta_preset.topology

    cond do
      phase_order == :simultaneous -> true
      phase_order == :sequential -> false
      preset_topology == :broadcast -> true
      true -> false
    end
  end

  # Execute speakers - parallel or sequential based on phase/topology settings
  defp execute_speakers(speakers, state, phase, topology_opts) do
    if should_execute_parallel?(state, phase) do
      execute_speakers_parallel(speakers, state, phase, topology_opts)
    else
      execute_speakers_sequential(speakers, state, phase, topology_opts)
    end
  end

  defp execute_speakers_sequential(speakers, state, phase, topology_opts) do
    speakers
    |> Enum.map(&execute_speaker(&1, state, phase, topology_opts))
    |> Enum.reject(&is_nil/1)
    |> List.flatten()
  end

  defp execute_speakers_parallel(speakers, state, phase, topology_opts) do
    # Use Task.async_stream for parallel execution with timeout
    speakers
    |> Task.async_stream(
      fn role_id -> execute_speaker(role_id, state, phase, topology_opts) end,
      timeout: 90_000,
      max_concurrency: 10,
      on_timeout: :kill_task
    )
    |> Enum.map(fn
      {:ok, result} -> result
      {:exit, :timeout} -> nil
      {:exit, _reason} -> nil
    end)
    |> Enum.reject(&is_nil/1)
    |> List.flatten()
  end

  # Execute all agents assigned to a role sequentially
  # Returns a list of responses (one per agent in the role)
  defp execute_speaker(role_id, state, phase, topology_opts) do
    agent_ids = get_role_agents(state.role_assignments, role_id)

    if agent_ids == [] do
      nil
    else
      # Execute each agent in the role sequentially
      responses =
        Enum.map(agent_ids, fn agent_id ->
          execute_single_agent(role_id, agent_id, state, phase, topology_opts)
        end)
        |> Enum.reject(&is_nil/1)

      # Return nil if no responses, first response if one, or all responses
      case responses do
        [] -> nil
        [single] -> single
        multiple -> multiple
      end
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

  # Execute a single agent for a role
  defp execute_single_agent(role_id, agent_id, state, phase, topology_opts) do
    context =
      Topology.build_context(state.meta_preset.topology, role_id, state.messages, topology_opts)

    prompt = build_prompt(state, phase, role_id, context)

    # Get tools for this role (if defined in the preset)
    role_tools = get_role_tools(state.meta_preset, role_id)

    # Build options with session/role context for tool execution
    opts =
      []
      |> Keyword.put(:session_id, state.id)
      |> Keyword.put(:role_id, role_id)
      |> then(fn o -> if role_tools, do: Keyword.put(o, :tools, role_tools), else: o end)

    result = Agent.chat_sync(agent_id, prompt, opts)

    # Log the meta preset interaction
    ChatLogger.log_meta_preset(
      state.id,
      state.meta_preset.id,
      role_id,
      agent_id,
      prompt,
      result,
      metadata: %{phase_id: phase.id, turn: state.current_turn}
    )

    response = build_response(role_id, agent_id, phase.id, state.current_turn, result)

    # Broadcast immediately so dashboard/UI can show real-time updates
    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "game:#{state.id}",
      {:agent_response, response}
    )

    response
  end

  defp build_response(role_id, agent_id, phase_id, turn, {:ok, response, metrics}) do
    %{
      role_id: role_id,
      agent_id: agent_id,
      content: response,
      phase_id: phase_id,
      turn: turn + 1,
      timestamp: DateTime.utc_now(),
      metrics: metrics
    }
  end

  defp build_response(role_id, agent_id, phase_id, turn, {:error, reason}) do
    %{
      role_id: role_id,
      agent_id: agent_id,
      error: reason,
      phase_id: phase_id,
      turn: turn + 1,
      timestamp: DateTime.utc_now()
    }
  end

  defp build_prompt(state, phase, role_id, context) do
    template = phase.prompt_template || ""
    role_names = build_role_names(state)

    placeholders = %{
      "{{topic}}" => state.topic || "",
      "{{last_response}}" => extract_last_response(context, state),
      "{{opponent_response}}" => extract_opponent_response(context, role_id, state),
      "{{transcript}}" => build_transcript(context),
      "{{role}}" => to_string(role_id),
      "{{participants}}" => build_participants(role_names)
    }

    base_prompt =
      template
      |> replace_placeholders(placeholders)
      |> replace_role_name_placeholders(role_names)

    append_whispers(base_prompt, state.id, role_id)
  end

  defp extract_last_response(context, state) do
    context
    |> Enum.filter(&Map.has_key?(&1, :content))
    |> List.last()
    |> then(fn
      nil -> state.initial_message || ""
      msg -> msg.content
    end)
  end

  defp extract_opponent_response(context, role_id, state) do
    context
    |> Enum.filter(&(Map.has_key?(&1, :content) and &1.role_id != role_id))
    |> List.last()
    |> then(fn
      nil -> state.initial_message || ""
      msg -> msg.content
    end)
  end

  defp build_transcript(context) do
    context
    |> Enum.filter(&Map.has_key?(&1, :content))
    |> Enum.map_join("\n\n---\n\n", fn msg ->
      role = msg.role_id |> to_string() |> String.upcase()
      "[#{role}]: #{msg.content}"
    end)
  end

  defp build_participants(role_names) do
    Enum.map_join(role_names, "\n", fn {role, name} ->
      role_label = role |> to_string() |> String.capitalize()
      "- #{role_label}: #{name}"
    end)
  end

  defp replace_placeholders(template, placeholders) do
    Enum.reduce(placeholders, template, fn {key, value}, acc ->
      String.replace(acc, key, value)
    end)
  end

  defp replace_role_name_placeholders(template, role_names) do
    Enum.reduce(role_names, template, fn {role, name}, acc ->
      String.replace(acc, "{{#{role}_name}}", name)
    end)
  end

  defp append_whispers(prompt, session_id, role_id) do
    case Whisper.format_whispers_for_context(session_id, role_id) do
      nil -> prompt
      whispers -> prompt <> "\n\n" <> whispers
    end
  end

  # Build map of role_id -> agent_name(s)
  # For roles with multiple agents, names are joined with ", "
  defp build_role_names(state) do
    state.role_assignments
    |> Enum.map(fn {role_id, agent_ids} ->
      ids = if is_list(agent_ids), do: agent_ids, else: [agent_ids]

      names =
        ids
        |> Enum.reject(&is_nil/1)
        |> Enum.map(&get_agent_name/1)

      name =
        case names do
          [] -> "Unassigned"
          list -> Enum.join(list, ", ")
        end

      {role_id, name}
    end)
    |> Map.new()
  end

  defp get_agent_name(agent_id) do
    case Agent.get_state(agent_id) do
      {:error, :not_found} -> "Agent #{agent_id}"
      agent_state -> agent_state.name
    end
  catch
    :exit, _ -> "Agent #{agent_id}"
  end

  defp build_topology_opts(state) do
    preset = state.meta_preset
    roles = Enum.map(preset.roles, & &1.id)

    case preset.topology do
      :chain ->
        [order: roles]

      :ring ->
        [order: roles]

      :star ->
        [hub: List.first(roles)]

      :tree ->
        root = List.first(roles)
        children = %{root => Enum.drop(roles, 1)}
        parent = for {p, kids} <- children, kid <- kids, into: %{}, do: {kid, p}
        [root: root, children: children, parent: parent]

      _ ->
        []
    end
  end

  # Get tools for a specific role from the preset definition
  defp get_role_tools(preset, role_id) do
    case Enum.find(preset.roles, &(&1.id == role_id)) do
      %{tools: tools} when is_list(tools) -> tools
      _ -> nil
    end
  end

  defp generate_session_id do
    :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
  end

  defp via_tuple(session_id) do
    {:via, Elixir.Registry, {Lilbots.MetaPresetRegistry, session_id}}
  end

  # Set role on each agent assigned to a role in the session
  defp set_agent_roles(role_assignments, session_id) do
    role_assignments
    |> Enum.each(fn {role_id, agent_ids} ->
      agent_ids
      |> List.wrap()
      |> Enum.each(fn agent_id ->
        Agent.set_role(agent_id, role_id, session_id)
      end)
    end)
  end

  # Clear roles from all agents in the session
  defp clear_agent_roles(role_assignments) do
    role_assignments
    |> Map.values()
    |> List.flatten()
    |> Enum.each(&Agent.clear_role/1)
  end
end
