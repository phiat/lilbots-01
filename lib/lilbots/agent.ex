defmodule Lilbots.Agent do
  @moduledoc """
  GenServer representing a single LLM-powered agent.
  Each agent has its own configuration, personality traits, and conversation memory.
  """
  use GenServer
  require Logger

  alias Lilbots.{LLM, ChatLogger}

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
    connections: [],
    conversation_depth: 0,
    created_at: nil
  ]

  @type t :: %__MODULE__{}
  @type status :: :idle | :thinking | :responding | :error

  # Available models (default first)
  @models [
    "openai/gpt-oss-20b",
    "openai/gpt-oss-120b",
    "groq/compound",
    "groq/compound-mini",
    "llama-3.3-70b-versatile",
    "qwen/qwen3-32b"
  ]

  def models, do: @models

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
  """
  def chat_sync(agent_id, message, opts \\ [])

  def chat_sync(agent_id, message, timeout) when is_integer(timeout) do
    chat_sync(agent_id, message, timeout: timeout)
  end

  def chat_sync(agent_id, message, opts) when is_list(opts) do
    timeout = Keyword.get(opts, :timeout, 60_000)
    prompt_prefix = Keyword.get(opts, :prompt_prefix)
    GenServer.call(via_tuple(agent_id), {:chat_sync, message, prompt_prefix}, timeout)
  catch
    :exit, _ -> {:error, :not_found}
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

  # ==========================================================================
  # GenServer Callbacks
  # ==========================================================================

  @impl true
  def init(args) do
    state = %__MODULE__{
      id: args.id,
      name: args[:name] || Lilbots.Names.generate(),
      model: args[:model] || "openai/gpt-oss-20b",
      system_prompt: args[:system_prompt] || "You are a helpful assistant.",
      temperature: args[:temperature] || 0.7,
      traits: args[:traits] || %{},
      connections: args[:connections] || [],
      conversation_depth: 0,
      created_at: DateTime.utc_now()
    }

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
        connections: config[:connections] || state.connections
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

  def handle_call({:chat_sync, message, prompt_prefix}, _from, state) do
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

    # Time the LLM call
    start_time = System.monotonic_time(:millisecond)
    result = LLM.chat(state.model, full_messages, temperature: state.temperature)
    response_time_ms = System.monotonic_time(:millisecond) - start_time

    case result do
      {:ok, response} ->
        new_messages = messages ++ [%{role: "assistant", content: response}]
        new_messages = Enum.take(new_messages, -state.message_window)

        new_state = %{state | messages: new_messages, status: :idle, last_response: response}

        # Log the interaction
        ChatLogger.log_chat(new_state, message, {:ok, response},
          prompt_prefix: prompt_prefix,
          response_time_ms: response_time_ms
        )

        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_responded, new_state})
        {:reply, {:ok, response}, new_state}

      {:error, reason} ->
        new_state = %{state | status: :error, messages: messages}

        # Log the error
        ChatLogger.log_chat(state, message, {:error, reason},
          prompt_prefix: prompt_prefix,
          response_time_ms: response_time_ms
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
      send(reply_to, {:agent_response, agent_id, result})
    end)

    {:noreply, new_state}
  end

  def handle_cast(:clear_history, state) do
    new_state = %{state | messages: [], last_response: nil}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:noreply, new_state}
  end

  def handle_cast({:send_to, to_id, message}, state) do
    # Broadcast message to target agent's topic (include sender name for context)
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agent:#{to_id}",
      {:agent_message, state.id, state.name, message})

    # Notify UI of message sent
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents",
      {:message_sent, state.id, to_id, message})

    {:noreply, state}
  end

  def handle_cast(:reset_depth, state) do
    {:noreply, %{state | conversation_depth: 0}}
  end

  # Handle incoming messages from other agents
  @impl true
  def handle_info({:agent_message, from_id, from_name, message}, state) do
    # Only auto-respond if connected to sender and under depth limit
    if from_id in state.connections and state.conversation_depth < 10 do
      # Increment depth before responding
      new_state = %{state | conversation_depth: state.conversation_depth + 1}

      # Notify UI that we received a message
      Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents",
        {:message_received, state.id, from_id, message})

      # Inject sender context into the message
      contextualized_message = build_agent_message_context(from_name, message)

      # Process and respond asynchronously via supervised task
      agent_id = state.id
      Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
        case chat_sync(agent_id, contextualized_message) do
          {:ok, response} ->
            send_to(agent_id, from_id, response)
          {:error, reason} ->
            Logger.warning("Agent #{agent_id} failed to respond to #{from_id}: #{inspect(reason)}")
        end
      end)

      {:noreply, new_state}
    else
      if state.conversation_depth >= 10 do
        Logger.info("Agent #{state.id} reached max conversation depth, not responding")
      end
      {:noreply, state}
    end
  end

  # Backwards compatibility for old message format (without sender name)
  def handle_info({:agent_message, from_id, message}, state) when is_binary(message) do
    handle_info({:agent_message, from_id, "Unknown Agent", message}, state)
  end

  @impl true
  def terminate(reason, state) do
    Logger.info("Agent stopping: #{state.name} (#{reason})")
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
    traits_text =
      if map_size(state.traits) > 0 do
        trait_list = Enum.map_join(state.traits, ", ", fn {k, v} -> "#{k}: #{v}" end)
        "\n\nYour traits: #{trait_list}"
      else
        ""
      end

    # Add multi-agent awareness for connected agents
    multi_agent_text =
      if length(state.connections) > 0 do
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

    base_prompt = state.system_prompt <> traits_text <> multi_agent_text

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
end
