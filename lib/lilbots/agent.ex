defmodule Lilbots.Agent do
  @moduledoc """
  GenServer representing a single LLM-powered agent.
  Each agent has its own configuration, personality traits, and conversation memory.
  """
  use GenServer, restart: :temporary
  require Logger

  alias Lilbots.{ChatLogger, LLM}

  defstruct [
    :id,
    :name,
    :model,
    :system_prompt,
    :temperature,
    traits: %{},
    messages: [],
    message_window: 50,
    status: :idle,
    last_response: nil,
    last_response_time_ms: nil,
    connections: [],
    connection_topology: :broadcast,
    connection_role: nil,
    topology_position: 0,
    conversation_depth: 0,
    created_at: nil,
    # Tool configuration
    tools_enabled: true,
    tools: [:web_search],
    web_search_enabled: true,
    web_search_max_uses: 5,
    # Streaming state
    stream_ref: nil,
    # Meta preset session tracking
    current_role: nil,
    session_id: nil
  ]

  @type t :: %__MODULE__{}
  @type status :: :idle | :thinking | :responding | :error
  @type topology :: :broadcast | :chain | :ring | :star

  # Available topologies for agent connections
  @topologies [:broadcast, :chain, :ring, :star]
  def topologies, do: @topologies

  # Available Groq models with metadata
  # :tools - whether model supports CUSTOM function calling (not Groq built-in tools)
  # Reference: https://console.groq.com/docs/tool-use
  #            https://console.groq.com/docs/agentic-tooling
  # Note: Compound models only support Groq's built-in tools (web search, code exec),
  #       NOT custom function calling. All other models support custom tools.
  @model_info %{
    # Compound models - built-in tools only, NO custom function calling
    "groq/compound-mini" => %{tools: false, desc: "Fast, built-in tools only"},
    "groq/compound" => %{tools: false, desc: "Built-in tools only"},
    # Standard models - full custom function calling support
    "llama-3.3-70b-versatile" => %{tools: true, desc: "70B versatile"},
    "llama-3.1-8b-instant" => %{tools: true, desc: "Fast 8B"},
    "openai/gpt-oss-20b" => %{tools: true, desc: "GPT-OSS 20B"},
    "openai/gpt-oss-120b" => %{tools: true, desc: "GPT-OSS 120B"},
    "qwen/qwen3-32b" => %{tools: true, desc: "Qwen 32B"},
    "meta-llama/llama-4-maverick-17b-128e-instruct" => %{tools: true, desc: "Llama 4 Maverick"},
    "meta-llama/llama-4-scout-17b-16e-instruct" => %{tools: true, desc: "Llama 4 Scout"},
    # Anthropic models
    "anthropic/claude-opus-4-5-20251101" => %{tools: true, desc: "Opus 4.5"},
    "anthropic/claude-sonnet-4-5-20250929" => %{tools: true, desc: "Sonnet 4.5"},
    "anthropic/claude-haiku-4-5-20251001" => %{tools: true, desc: "Haiku 4.5"},
    "anthropic/claude-opus-4-1-20250805" => %{tools: true, desc: "Opus 4.1"},
    "anthropic/claude-opus-4-20250514" => %{tools: true, desc: "Opus 4"},
    "anthropic/claude-sonnet-4-20250514" => %{tools: true, desc: "Sonnet 4"},
    "anthropic/claude-3-7-sonnet-20250219" => %{tools: true, desc: "Sonnet 3.7"},
    "anthropic/claude-3-5-haiku-20241022" => %{tools: true, desc: "Haiku 3.5"},
    "anthropic/claude-3-haiku-20240307" => %{tools: true, desc: "Haiku 3"},
    # Google Gemini models
    "gemini/gemini-2.5-pro" => %{tools: true, desc: "Gemini 2.5 Pro"},
    "gemini/gemini-2.5-flash" => %{tools: true, desc: "Gemini 2.5 Flash"},
    "gemini/gemini-2.0-flash" => %{tools: true, desc: "Gemini 2.0 Flash"},
    "gemini/gemini-2.0-flash-lite" => %{tools: true, desc: "Gemini 2.0 Flash Lite"}
  }

  @default_model "openai/gpt-oss-20b"

  # Model list for UI (sorted alphabetically by provider/model)
  @models Enum.sort([
            "openai/gpt-oss-20b",
            "openai/gpt-oss-120b",
            "llama-3.3-70b-versatile",
            "llama-3.1-8b-instant",
            "groq/compound-mini",
            "groq/compound",
            "qwen/qwen3-32b",
            "meta-llama/llama-4-scout-17b-16e-instruct",
            "meta-llama/llama-4-maverick-17b-128e-instruct",
            "anthropic/claude-opus-4-5-20251101",
            "anthropic/claude-sonnet-4-5-20250929",
            "anthropic/claude-haiku-4-5-20251001",
            "anthropic/claude-opus-4-1-20250805",
            "anthropic/claude-opus-4-20250514",
            "anthropic/claude-sonnet-4-20250514",
            "anthropic/claude-3-7-sonnet-20250219",
            "anthropic/claude-3-5-haiku-20241022",
            "anthropic/claude-3-haiku-20240307",
            "gemini/gemini-2.5-pro",
            "gemini/gemini-2.5-flash",
            "gemini/gemini-2.0-flash",
            "gemini/gemini-2.0-flash-lite"
          ])

  def models, do: @models
  def default_model, do: @default_model
  def model_info, do: @model_info

  @doc "Check if a model supports tool calling"
  def supports_tools?(model) do
    case Map.get(@model_info, model) do
      %{tools: true} -> true
      _ -> false
    end
  end

  # ==========================================================================
  # Public API
  # ==========================================================================

  @doc "Start a new agent process"
  def start_link(args) do
    GenServer.start_link(__MODULE__, args, name: via_tuple(args.id))
  end

  @doc "Get the agent's current state"
  def get_state(agent_id) do
    GenServer.call(via_tuple(agent_id), :get_state)
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc "Update agent configuration"
  def update_config(agent_id, config) do
    GenServer.call(via_tuple(agent_id), {:update_config, config})
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc "Send a message to the agent and get a response (async)"
  def chat(agent_id, message) do
    GenServer.cast(via_tuple(agent_id), {:chat, message, self()})
  end

  @doc """
  Send a message and wait for response (sync).

  Options:
    - :timeout - timeout in milliseconds (default: 60_000)
    - :prompt_prefix - optional prefix to prepend to the system prompt (for fleet/group prompts)
    - :tools - optional list of tool IDs to use for this call (overrides agent's default tools)
  """
  def chat_sync(agent_id, message, opts \\ [])

  def chat_sync(agent_id, message, timeout) when is_integer(timeout) do
    chat_sync(agent_id, message, timeout: timeout)
  end

  def chat_sync(agent_id, message, opts) when is_list(opts) do
    timeout = Keyword.get(opts, :timeout, 60_000)
    prompt_prefix = Keyword.get(opts, :prompt_prefix)
    tools_override = Keyword.get(opts, :tools)
    session_id = Keyword.get(opts, :session_id)
    role_id = Keyword.get(opts, :role_id)

    call_opts = %{
      prompt_prefix: prompt_prefix,
      tools_override: tools_override,
      session_id: session_id,
      role_id: role_id
    }

    GenServer.call(via_tuple(agent_id), {:chat_sync, message, call_opts}, timeout)
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc """
  Send a message and stream the response via PubSub (non-blocking).

  Broadcasts to `"agent:<id>"` and `"agents"` topics:
    - {:agent_token, agent_id, text} — per token
    - {:agent_stream_done, agent_id, full_text, metrics} — stream complete
    - {:agent_stream_error, agent_id, reason} — stream failed

  Falls back to sync path if tools are configured and model supports them.
  """
  def chat_stream(agent_id, message, opts \\ []) do
    GenServer.cast(via_tuple(agent_id), {:chat_stream, message, opts})
  end

  @doc "Get conversation history"
  def get_messages(agent_id) do
    GenServer.call(via_tuple(agent_id), :get_messages)
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc "Clear conversation history"
  def clear_history(agent_id) do
    GenServer.cast(via_tuple(agent_id), :clear_history)
  end

  @doc "Stop the agent"
  def stop(agent_id) do
    GenServer.stop(via_tuple(agent_id), :normal)
  catch
    :exit, _ -> :ok
  end

  # ==========================================================================
  # Agent-to-Agent Communication API
  # ==========================================================================

  @doc "Send a message to another agent"
  def send_to(from_id, to_id, message) do
    GenServer.cast(via_tuple(from_id), {:send_to, to_id, message})
  end

  @doc "Connect this agent to another (bidirectional)"
  def connect(agent_id, other_id) do
    GenServer.call(via_tuple(agent_id), {:connect, other_id})
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc "Disconnect this agent from another"
  def disconnect(agent_id, other_id) do
    GenServer.call(via_tuple(agent_id), {:disconnect, other_id})
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc "Reset conversation depth counter"
  def reset_depth(agent_id) do
    GenServer.cast(via_tuple(agent_id), :reset_depth)
  end

  @doc """
  Set the connection topology for this agent.

  Topologies:
  - :broadcast - All connected agents can communicate freely (default)
  - :chain - Messages flow in order of connections list (A→B→C)
  - :ring - Like chain but last connects back to first (A→B→C→A)
  - :star - First connection is hub, others are spokes (hub routes all)

  Options:
  - role: :hub | :spoke (for star topology, auto-detected if not set)
  """
  def set_topology(agent_id, topology, opts \\ []) when topology in @topologies do
    GenServer.call(via_tuple(agent_id), {:set_topology, topology, opts})
  catch
    :exit, _ -> {:error, :not_found}
  end

  # ==========================================================================
  # Meta Preset Session Role API
  # ==========================================================================

  @doc """
  Set the agent's current role and session for a meta preset session.

  This is called by the Engine when a session starts to track which role
  each agent is playing.

  ## Parameters
  - agent_id: The agent's ID
  - role: The role ID (e.g., :pro, :con, :host)
  - session_id: The meta preset session ID
  """
  def set_role(agent_id, role, session_id) do
    GenServer.call(via_tuple(agent_id), {:set_role, role, session_id})
  catch
    :exit, _ -> {:error, :not_found}
  end

  @doc """
  Clear the agent's current role and session.

  This is called by the Engine when a session ends or terminates.
  """
  def clear_role(agent_id) do
    GenServer.call(via_tuple(agent_id), :clear_role)
  catch
    :exit, _ -> {:error, :not_found}
  end

  # ==========================================================================
  # GenServer Callbacks
  # ==========================================================================

  @impl true
  def init(args) do
    state = %__MODULE__{
      id: args.id,
      name: args[:name] || Lilbots.Names.generate(),
      model: args[:model] || @default_model,
      system_prompt: args[:system_prompt] || "You are a helpful assistant.",
      temperature: args[:temperature] || 0.7,
      traits: args[:traits] || %{},
      connections: args[:connections] || [],
      conversation_depth: 0,
      created_at: DateTime.utc_now(),
      tools_enabled: Map.get(args, :tools_enabled, true),
      tools: Map.get(args, :tools, [:web_search]),
      web_search_enabled: Map.get(args, :web_search_enabled, true),
      web_search_max_uses: Map.get(args, :web_search_max_uses, 5)
    }

    # Validate tool IDs at spawn time
    {_valid, invalid} = Lilbots.Tools.Registry.validate_tool_ids(state.tools)

    if invalid != [] do
      Logger.warning("Agent #{state.id} has unknown tool IDs: #{inspect(invalid)}")
    end

    # Subscribe to agent's direct message topic
    Phoenix.PubSub.subscribe(Lilbots.PubSub, "agent:#{state.id}")

    Logger.info("Agent started: #{state.name} (#{state.id})")

    # Broadcast agent creation
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_created, state})

    {:ok, state}
  end

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, state, state}
  end

  def handle_call({:update_config, config}, _from, state) do
    new_state = %{
      state
      | name: config[:name] || state.name,
        model: config[:model] || state.model,
        system_prompt: config[:system_prompt] || state.system_prompt,
        temperature: config[:temperature] || state.temperature,
        traits: config[:traits] || state.traits,
        connections: config[:connections] || state.connections,
        tools_enabled: Map.get(config, :tools_enabled, state.tools_enabled),
        tools: Map.get(config, :tools, state.tools),
        web_search_enabled: Map.get(config, :web_search_enabled, state.web_search_enabled),
        web_search_max_uses: Map.get(config, :web_search_max_uses, state.web_search_max_uses)
    }

    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:reply, :ok, new_state}
  end

  def handle_call(:get_messages, _from, state) do
    {:reply, state.messages, state}
  end

  def handle_call({:connect, other_id}, _from, state) do
    if other_id in state.connections do
      {:reply, {:ok, :already_connected}, state}
    else
      new_connections = [other_id | state.connections]
      new_state = %{state | connections: new_connections}
      Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
      {:reply, :ok, new_state}
    end
  end

  def handle_call({:disconnect, other_id}, _from, state) do
    new_connections = List.delete(state.connections, other_id)
    new_state = %{state | connections: new_connections}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:reply, :ok, new_state}
  end

  def handle_call({:set_topology, topology, opts}, _from, state) do
    role = Keyword.get(opts, :role)
    position = Keyword.get(opts, :position, state.topology_position)

    new_state = %{
      state
      | connection_topology: topology,
        connection_role: role,
        topology_position: position
    }

    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:reply, :ok, new_state}
  end

  def handle_call({:set_role, role, session_id}, _from, state) do
    new_state = %{state | current_role: role, session_id: session_id}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:reply, :ok, new_state}
  end

  def handle_call(:clear_role, _from, state) do
    new_state = %{state | current_role: nil, session_id: nil}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:reply, :ok, new_state}
  end

  def handle_call({:chat_sync, message, opts}, _from, state) when is_map(opts) do
    prompt_prefix = opts[:prompt_prefix]
    tools_override = opts[:tools_override]
    session_id = opts[:session_id]
    role_id = opts[:role_id]

    state = %{state | status: :thinking}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_status, state.id, :thinking})

    # Add user message to history
    messages = state.messages ++ [%{role: "user", content: message}]

    # Build full message list with system prompt (including optional prefix)
    system_prompt = build_system_prompt(state, prompt_prefix)

    full_messages = [
      %{role: "system", content: system_prompt}
      | Enum.take(messages, -state.message_window)
    ]

    # Build LLM options
    llm_opts = [temperature: state.temperature]

    # Determine which tools to use (override or agent's default)
    tools_to_use = tools_override || state.tools

    # Filter out :web_search if web_search is disabled
    tools_to_use =
      if state.web_search_enabled do
        tools_to_use
      else
        Enum.reject(tools_to_use, &(&1 == :web_search))
      end

    use_tools = state.tools_enabled and tools_to_use != [] and supports_tools?(state.model)

    llm_opts =
      if use_tools do
        llm_opts ++
          [
            tools: tools_to_use,
            agent_id: state.id,
            session_id: session_id,
            role_id: role_id,
            web_search_max_uses: state.web_search_max_uses
          ]
      else
        llm_opts
      end

    # Call LLM (returns {:ok, response, metrics} or {:error, reason})
    # Uses LLM.impl() to allow mocking in tests
    result = LLM.impl().chat(state.model, full_messages, llm_opts)

    case result do
      {:ok, response, metrics} ->
        new_messages = messages ++ [%{role: "assistant", content: response}]
        new_messages = Enum.take(new_messages, -state.message_window)

        new_state = %{
          state
          | messages: new_messages,
            status: :idle,
            last_response: response,
            last_response_time_ms: metrics.duration_ms
        }

        # Log the interaction with metrics
        ChatLogger.log_chat(new_state, message, {:ok, response},
          prompt_prefix: prompt_prefix,
          response_time_ms: metrics.duration_ms,
          metrics: metrics,
          full_system_prompt: system_prompt
        )

        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_responded, new_state})
        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:cost_event, state.id, metrics})
        {:reply, {:ok, response, metrics}, new_state}

      {:error, reason} ->
        new_state = %{state | status: :error, messages: messages}

        # Log the error
        ChatLogger.log_chat(state, message, {:error, reason},
          prompt_prefix: prompt_prefix,
          response_time_ms: 0,
          full_system_prompt: system_prompt
        )

        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_error, state.id, reason})
        {:reply, {:error, reason}, new_state}
    end
  end

  @impl true
  def handle_cast({:chat, message, reply_to}, state) do
    # Capture agent_id before spawning to avoid race condition
    # The state may change after the task is spawned, so we need to
    # capture the id value before updating status to :thinking
    agent_id = state.id

    # Update status to thinking first, before spawning the task
    new_state = %{state | status: :thinking}

    # Spawn supervised task to handle async chat (prevents orphaned processes)
    Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
      result = chat_sync(agent_id, message)

      try do
        send(reply_to, {:agent_response, agent_id, result})
      catch
        :error, :badarg ->
          Logger.warning(
            "Agent #{agent_id}: reply_to process #{inspect(reply_to)} is dead, dropping response"
          )
      end
    end)

    {:noreply, new_state}
  end

  def handle_cast({:chat_stream, message, opts}, state) do
    prompt_prefix = Keyword.get(opts, :prompt_prefix)
    state = %{state | status: :thinking}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_status, state.id, :thinking})

    # Add user message to history
    messages = state.messages ++ [%{role: "user", content: message}]

    # Build full message list with system prompt
    system_prompt = build_system_prompt(state, prompt_prefix)

    full_messages = [
      %{role: "system", content: system_prompt}
      | Enum.take(messages, -state.message_window)
    ]

    # Build LLM options
    llm_opts = [temperature: state.temperature]

    tools_to_use = state.tools

    # Filter out :web_search if web_search is disabled
    tools_to_use =
      if state.web_search_enabled do
        tools_to_use
      else
        Enum.reject(tools_to_use, &(&1 == :web_search))
      end

    use_tools = state.tools_enabled and tools_to_use != [] and supports_tools?(state.model)

    llm_opts =
      if use_tools do
        llm_opts ++
          [
            tools: tools_to_use,
            agent_id: state.id,
            web_search_max_uses: state.web_search_max_uses
          ]
      else
        llm_opts
      end

    # Spawn task that calls LLM.chat_stream — tokens arrive as messages to self()
    agent_pid = self()

    Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
      LLM.impl().chat_stream(state.model, full_messages, llm_opts, agent_pid)
    end)

    {:noreply, %{state | messages: messages}}
  end

  def handle_cast(:clear_history, state) do
    new_state = %{state | messages: [], last_response: nil}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:noreply, new_state}
  end

  def handle_cast({:send_to, to_id, message}, state) do
    # Broadcast message to target agent's topic (include sender name for context)
    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "agent:#{to_id}",
      {:agent_message, state.id, state.name, message}
    )

    # Notify UI of message sent
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:message_sent, state.id, to_id, message})

    {:noreply, state}
  end

  def handle_cast(:reset_depth, state) do
    {:noreply, %{state | conversation_depth: 0}}
  end

  # ========================================================================
  # Streaming message handlers
  # ========================================================================

  def handle_info({:llm_stream_start, ref}, state) do
    new_state = %{state | status: :responding, stream_ref: ref}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_status, state.id, :responding})
    {:noreply, new_state}
  end

  def handle_info({:llm_token, ref, token}, %{stream_ref: ref} = state) do
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agent:#{state.id}", {:agent_token, state.id, token})
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_token, state.id, token})
    {:noreply, state}
  end

  def handle_info({:llm_done, ref, full_text, metrics}, %{stream_ref: ref} = state) do
    new_messages = state.messages ++ [%{role: "assistant", content: full_text}]
    new_messages = Enum.take(new_messages, -state.message_window)

    new_state = %{
      state
      | messages: new_messages,
        status: :idle,
        last_response: full_text,
        last_response_time_ms: metrics.duration_ms,
        stream_ref: nil
    }

    # Log the interaction
    user_msg =
      List.last(Enum.filter(state.messages, &(&1.role == "user" || &1["role"] == "user")))

    user_content = if user_msg, do: user_msg["content"] || user_msg[:content], else: ""

    ChatLogger.log_chat(new_state, user_content, {:ok, full_text},
      response_time_ms: metrics.duration_ms,
      metrics: metrics
    )

    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "agent:#{state.id}",
      {:agent_stream_done, state.id, full_text, metrics}
    )

    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "agents",
      {:agent_stream_done, state.id, full_text, metrics}
    )

    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_responded, new_state})

    {:noreply, new_state}
  end

  def handle_info({:llm_error, ref, reason}, %{stream_ref: ref} = state) do
    new_state = %{state | status: :error, stream_ref: nil}

    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "agent:#{state.id}",
      {:agent_stream_error, state.id, reason}
    )

    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_stream_error, state.id, reason})
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_error, state.id, reason})

    {:noreply, new_state}
  end

  # Ignore stale streaming messages with wrong ref (from LLM task)
  def handle_info({msg_type, _ref, _}, state)
      when msg_type in [:llm_token, :llm_stream_start] do
    {:noreply, state}
  end

  def handle_info({msg_type, _ref, _, _}, state)
      when msg_type in [:llm_done] do
    {:noreply, state}
  end

  # Ignore PubSub streaming events received via "agents" topic subscription
  # (these are meant for LiveView consumers, not for agents themselves)
  def handle_info({:agent_token, _id, _token}, state), do: {:noreply, state}
  def handle_info({:agent_stream_done, _id, _text, _metrics}, state), do: {:noreply, state}
  def handle_info({:agent_stream_error, _id, _reason}, state), do: {:noreply, state}

  # Handle incoming messages from other agents
  @impl true
  def handle_info({:agent_message, from_id, from_name, message}, state) do
    # Check if we should respond based on connection and topology rules
    cond do
      from_id not in state.connections ->
        {:noreply, state}

      state.conversation_depth >= 10 ->
        Logger.info("Agent #{state.id} reached max conversation depth, not responding")
        {:noreply, state}

      not topology_allows_message?(state, from_id) ->
        Logger.debug("Agent #{state.id} ignoring message from #{from_id} due to topology rules")
        {:noreply, state}

      true ->
        # Increment depth before responding
        new_state = %{state | conversation_depth: state.conversation_depth + 1}

        # Notify UI that we received a message
        Phoenix.PubSub.broadcast(
          Lilbots.PubSub,
          "agents",
          {:message_received, state.id, from_id, message}
        )

        # Inject sender context into the message
        contextualized_message = build_agent_message_context(from_name, message)

        # Determine response target(s) based on topology
        response_targets = get_response_targets(state, from_id)

        # Process and respond asynchronously via supervised task
        agent_id = state.id

        Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
          try do
            case chat_sync(agent_id, contextualized_message) do
              {:ok, response} ->
                # Send to all response targets (may be one or many)
                Enum.each(response_targets, fn target_id ->
                  send_to(agent_id, target_id, response)
                end)

              {:error, reason} ->
                Logger.warning("Agent #{agent_id} failed to respond: #{inspect(reason)}")
            end
          catch
            :exit, {:noproc, _} ->
              Logger.warning("Agent #{agent_id} terminated before task completed")

            :exit, reason ->
              Logger.warning("Agent #{agent_id} task exited: #{inspect(reason)}")
          end
        end)

        {:noreply, new_state}
    end
  end

  @impl true
  def terminate(reason, state) do
    Logger.info("Agent stopping: #{state.name} (#{inspect(reason)})")

    # Clean up: disconnect this agent from all others
    # Check peer liveness before disconnect to avoid errors during shutdown
    for other_id <- state.connections do
      try do
        pid = GenServer.whereis(via_tuple(other_id))

        if pid && Process.alive?(pid) do
          disconnect(other_id, state.id)
        end
      catch
        # Race condition: peer may die between alive? check and disconnect call
        :exit, _ -> :ok
      end
    end

    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_removed, state.id})
    :ok
  end

  # ==========================================================================
  # Private Functions
  # ==========================================================================

  defp via_tuple(agent_id) do
    {:via, Registry, {Lilbots.AgentRegistry, agent_id}}
  end

  defp build_system_prompt(state, prompt_prefix) do
    # Dynamic date context
    date_context = "[Current date: #{Calendar.strftime(Date.utc_today(), "%B %d, %Y")}]\n\n"

    traits_text =
      if map_size(state.traits) > 0 do
        trait_list = Enum.map_join(state.traits, ", ", fn {k, v} -> "#{k}: #{v}" end)
        "\n\nYour traits: #{trait_list}"
      else
        ""
      end

    # Add multi-agent awareness for connected agents
    multi_agent_text =
      if state.connections != [] do
        """

        ---
        [Multi-Agent Context]
        You may receive messages from other AI agents. When this happens:
        - Stay in character while engaging with their ideas
        - Respond thoughtfully to their perspective
        - Build on the conversation naturally
        - You can agree, disagree, question, or explore ideas together
        """
      else
        ""
      end

    # Add tool awareness if tools are enabled AND model supports them
    # Note: Keep this minimal - the LLM already knows about tools via the API
    tools_text =
      if state.tools_enabled and state.tools != [] and supports_tools?(state.model) do
        """

        ---
        [Note: You have function calling capabilities. Use them when helpful.]
        """
      else
        ""
      end

    base_prompt =
      date_context <> state.system_prompt <> traits_text <> multi_agent_text <> tools_text

    # Prepend fleet/group prefix if provided
    case prompt_prefix do
      nil -> base_prompt
      "" -> base_prompt
      prefix -> prefix <> "\n\n" <> base_prompt
    end
  end

  # Build contextualized message when receiving from another agent
  # This helps the agent understand who they're talking to
  defp build_agent_message_context(sender_name, message) do
    """
    [Message from #{sender_name}]

    #{message}

    ---
    Respond naturally in your character. You are having a conversation with another AI agent.
    """
  end

  # ==========================================================================
  # Topology Routing Helpers
  # ==========================================================================

  # Check if a message from sender is allowed based on topology rules
  defp topology_allows_message?(state, from_id) do
    case state.connection_topology do
      :broadcast -> true
      :chain -> chain_allows_message?(state, from_id)
      :ring -> ring_allows_message?(state, from_id)
      :star -> star_allows_message?(state, from_id)
      _ -> true
    end
  end

  # Chain: only accept from the immediately preceding agent
  defp chain_allows_message?(state, from_id) do
    my_index = find_my_index_in_connections(state)
    sender_index = Enum.find_index(state.connections, &(&1 == from_id))
    sender_index != nil and sender_index == my_index - 1
  end

  # Ring: like chain, but also accept from last if I'm first
  defp ring_allows_message?(state, from_id) do
    my_index = find_my_index_in_connections(state)
    sender_index = Enum.find_index(state.connections, &(&1 == from_id))
    last_index = length(state.connections) - 1

    sender_index != nil and
      (sender_index == my_index - 1 or
         (my_index == 0 and sender_index == last_index))
  end

  # Star: hub accepts from all spokes, spokes only accept from hub
  defp star_allows_message?(state, from_id) do
    case state.connection_role do
      :hub -> true
      :spoke -> List.first(state.connections) == from_id
      nil -> star_auto_detect_allows?(state, from_id)
    end
  end

  defp star_auto_detect_allows?(state, from_id) do
    List.first(state.connections) == from_id or
      find_my_index_in_connections(state) == 0
  end

  # Determine who to send response to based on topology
  defp get_response_targets(state, from_id) do
    case state.connection_topology do
      :broadcast -> [from_id]
      :chain -> chain_response_targets(state)
      :ring -> ring_response_targets(state)
      :star -> star_response_targets(state, from_id)
      _ -> [from_id]
    end
  end

  # Chain: forward to next in chain (don't respond back)
  defp chain_response_targets(state) do
    my_index = find_my_index_in_connections(state)
    next_index = my_index + 1

    if next_index < length(state.connections) do
      [Enum.at(state.connections, next_index)]
    else
      []
    end
  end

  # Ring: forward to next in ring (wrap around)
  defp ring_response_targets(state) do
    my_index = find_my_index_in_connections(state)
    next_index = rem(my_index + 1, length(state.connections))
    [Enum.at(state.connections, next_index)]
  end

  # Star: hub forwards to all spokes except sender; spoke responds to hub
  defp star_response_targets(state, from_id) do
    case state.connection_role do
      :hub -> Enum.filter(state.connections, &(&1 != from_id))
      :spoke -> [List.first(state.connections)]
      nil -> star_auto_detect_targets(state, from_id)
    end
  end

  defp star_auto_detect_targets(state, from_id) do
    if find_my_index_in_connections(state) == 0 do
      Enum.filter(state.connections, &(&1 != from_id))
    else
      [List.first(state.connections)]
    end
  end

  # Find this agent's position in the connection chain
  # For chain/ring topologies, we need to determine order
  # The "first" agent is the one who starts conversations
  # Position is set via set_topology(agent_id, topology, position: n)
  defp find_my_index_in_connections(state) do
    state.topology_position
  end
end
