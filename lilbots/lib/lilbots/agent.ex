defmodule Lilbots.Agent do
  @moduledoc """
  GenServer representing a single LLM-powered agent.
  Each agent has its own configuration, personality traits, and conversation memory.
  """
  use GenServer
  require Logger

  alias Lilbots.LLM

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
    created_at: nil
  ]

  @type t :: %__MODULE__{}
  @type status :: :idle | :thinking | :responding | :error

  # Available models
  @models [
    "groq/compound",
    "groq/compound-mini",
    "openai/gpt-oss-20b",
    "openai/gpt-oss-120b",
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

  @doc "Send a message and wait for response (sync)"
  def chat_sync(agent_id, message, timeout \\ 60_000) do
    GenServer.call(via_tuple(agent_id), {:chat_sync, message}, timeout)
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
  # GenServer Callbacks
  # ==========================================================================

  @impl true
  def init(args) do
    state = %__MODULE__{
      id: args.id,
      name: args[:name] || Lilbots.Names.generate(),
      model: args[:model] || "groq/compound-mini",
      system_prompt: args[:system_prompt] || "You are a helpful assistant.",
      temperature: args[:temperature] || 0.7,
      traits: args[:traits] || %{},
      connections: args[:connections] || [],
      created_at: DateTime.utc_now()
    }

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
    new_state = %{state |
      name: config[:name] || state.name,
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

  def handle_call({:chat_sync, message}, _from, state) do
    state = %{state | status: :thinking}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_status, state.id, :thinking})

    # Add user message to history
    messages = state.messages ++ [%{role: "user", content: message}]

    # Build full message list with system prompt
    full_messages = [
      %{role: "system", content: build_system_prompt(state)}
      | Enum.take(messages, -state.message_window)
    ]

    case LLM.chat(state.model, full_messages, temperature: state.temperature) do
      {:ok, response} ->
        new_messages = messages ++ [%{role: "assistant", content: response}]
        new_messages = Enum.take(new_messages, -state.message_window)

        new_state = %{state |
          messages: new_messages,
          status: :idle,
          last_response: response
        }

        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_responded, new_state})
        {:reply, {:ok, response}, new_state}

      {:error, reason} ->
        new_state = %{state | status: :error, messages: messages}
        Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_error, state.id, reason})
        {:reply, {:error, reason}, new_state}
    end
  end

  @impl true
  def handle_cast({:chat, message, reply_to}, state) do
    # Spawn task to handle async chat
    Task.start(fn ->
      result = chat_sync(state.id, message)
      send(reply_to, {:agent_response, state.id, result})
    end)

    {:noreply, %{state | status: :thinking}}
  end

  def handle_cast(:clear_history, state) do
    new_state = %{state | messages: [], last_response: nil}
    Phoenix.PubSub.broadcast(Lilbots.PubSub, "agents", {:agent_updated, new_state})
    {:noreply, new_state}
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

  defp build_system_prompt(state) do
    traits_text = if map_size(state.traits) > 0 do
      trait_list = Enum.map_join(state.traits, ", ", fn {k, v} -> "#{k}: #{v}" end)
      "\n\nYour traits: #{trait_list}"
    else
      ""
    end

    state.system_prompt <> traits_text
  end
end
