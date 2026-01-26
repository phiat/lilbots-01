defmodule Lilbots.Platforms.Revolt.Listener do
  @moduledoc """
  Polls the Revolt #commands channel for new messages and dispatches
  them as commands to the Lilbots agent system.

  Uses periodic HTTP polling (every 3 seconds) rather than WebSocket
  to keep the implementation simple and dependency-free.

  ## Supported commands

  All commands are prefixed with `!`:

    - `!agents` - List all running agents
    - `!status` - Show bridge and system status
    - `!chat <agent_id> <message>` - Send a message to an agent and post the reply
    - `!enable` - Enable the Revolt bridge
    - `!disable` - Disable the Revolt bridge
    - `!help` - Show available commands

  Messages from the bot itself are ignored to prevent feedback loops.
  """

  use GenServer
  require Logger

  alias Lilbots.Platforms.Revolt.Bridge
  alias Lilbots.Platforms.Revolt.Client

  @poll_interval_ms 3_000

  # ---------------------------------------------------------------------------
  # Public API
  # ---------------------------------------------------------------------------

  @doc "Start the listener GenServer."
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  # ---------------------------------------------------------------------------
  # GenServer callbacks
  # ---------------------------------------------------------------------------

  @impl true
  def init(_opts) do
    config = Application.get_env(:lilbots, Lilbots.Platforms.Revolt, [])

    channels = Keyword.get(config, :channels, %{})
    commands_channel = Map.get(channels, :commands, "01KFVND7G3EPDZFMPZ7P1FEEZ0")
    bot_id = Keyword.get(config, :bot_id, "01KFVNDSF567D15NDT0PKH3TFF")

    state = %{
      commands_channel: commands_channel,
      bot_id: bot_id,
      last_message_id: nil,
      poll_count: 0
    }

    # Start polling after a short delay to let other services initialize
    Process.send_after(self(), :poll, 1_000)

    Logger.info("Revolt listener started, polling #commands every #{@poll_interval_ms}ms")
    {:ok, state}
  end

  @impl true
  def handle_info(:poll, state) do
    new_state = poll_and_dispatch(state)

    # Schedule next poll
    Process.send_after(self(), :poll, @poll_interval_ms)

    {:noreply, new_state}
  end

  def handle_info(_msg, state) do
    {:noreply, state}
  end

  # ---------------------------------------------------------------------------
  # Polling and dispatch
  # ---------------------------------------------------------------------------

  defp poll_and_dispatch(state) do
    fetch_opts =
      case state.last_message_id do
        nil -> [limit: 1]
        id -> [limit: 50, after: id]
      end

    case Client.fetch_messages(state.commands_channel, fetch_opts) do
      {:ok, messages} when is_list(messages) and messages != [] ->
        # Filter out bot's own messages to prevent loops
        user_messages =
          messages
          |> Enum.reject(&(get_in(&1, ["author"]) == state.bot_id))
          |> Enum.sort_by(& &1["_id"])

        # Dispatch each command
        Enum.each(user_messages, fn msg ->
          dispatch_command(msg, state)
        end)

        # Track the latest message ID (including bot messages, to avoid re-fetching)
        latest_id =
          messages
          |> Enum.map(& &1["_id"])
          |> Enum.max()

        %{state | last_message_id: latest_id, poll_count: state.poll_count + 1}

      {:ok, []} ->
        %{state | poll_count: state.poll_count + 1}

      {:ok, _other} ->
        %{state | poll_count: state.poll_count + 1}

      {:error, reason} ->
        if state.poll_count > 0 do
          Logger.warning("Revolt poll failed: #{inspect(reason)}")
        end

        %{state | poll_count: state.poll_count + 1}
    end
  end

  defp dispatch_command(%{"content" => content} = _msg, state) when is_binary(content) do
    content
    |> String.trim()
    |> parse_and_execute(state)
  end

  defp dispatch_command(_msg, _state), do: :ignore

  # ---------------------------------------------------------------------------
  # Command parsing and execution
  # ---------------------------------------------------------------------------

  defp parse_and_execute("!help", state) do
    help_text = """
    **Lilbots Revolt Commands**
    `!agents` - List running agents
    `!status` - Bridge and system status
    `!chat <agent_id> <message>` - Chat with an agent
    `!enable` - Enable the Revolt bridge
    `!disable` - Disable the Revolt bridge
    `!help` - Show this help
    """

    reply(state, help_text)
  end

  defp parse_and_execute("!agents", state) do
    agent_ids = Lilbots.AgentSupervisor.list_agents()

    if agent_ids == [] do
      reply(state, "No agents running.")
    else
      lines = Enum.map(agent_ids, &format_agent_line/1)
      reply(state, "**Running agents (#{length(agent_ids)}):**\n#{Enum.join(lines, "\n")}")
    end
  end

  defp parse_and_execute("!status", state) do
    bridge_status = Bridge.status()
    agent_count = length(Lilbots.AgentSupervisor.list_agents())

    text = """
    **System Status**
    Agents running: #{agent_count}
    Bridge enabled: #{bridge_status.enabled}
    Events forwarded: #{bridge_status.events_forwarded}
    Bridge uptime: since #{Calendar.strftime(bridge_status.started_at, "%Y-%m-%d %H:%M:%S UTC")}
    """

    reply(state, String.trim(text))
  end

  defp parse_and_execute("!enable", state) do
    Bridge.enable()
    reply(state, "Revolt bridge **enabled**.")
  end

  defp parse_and_execute("!disable", state) do
    Bridge.disable()
    reply(state, "Revolt bridge **disabled**.")
  end

  defp parse_and_execute("!chat " <> rest, state) do
    case String.split(rest, " ", parts: 2) do
      [agent_id, message] ->
        handle_chat_command(agent_id, message, state)

      [_agent_id] ->
        reply(state, "Usage: `!chat <agent_id> <message>`")

      _ ->
        reply(state, "Usage: `!chat <agent_id> <message>`")
    end
  end

  # Ignore messages that don't start with !
  defp parse_and_execute("!" <> unknown, state) do
    reply(state, "Unknown command: `!#{unknown}`. Try `!help`.")
  end

  defp parse_and_execute(_non_command, _state), do: :ignore

  # ---------------------------------------------------------------------------
  # Chat command handler
  # ---------------------------------------------------------------------------

  defp handle_chat_command(agent_id, message, state) do
    # Run the LLM call in a background task so we don't block polling
    commands_channel = state.commands_channel

    Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
      reply_to_channel(commands_channel, agent_id, message)
    end)
  end

  defp reply_to_channel(channel_id, agent_id, message) do
    case Lilbots.Agent.get_state(agent_id) do
      {:error, :not_found} ->
        Client.post_message(channel_id, "Agent `#{agent_id}` not found.")

      agent_state ->
        send_chat_response(channel_id, agent_id, message, agent_state)
    end
  end

  defp send_chat_response(channel_id, agent_id, message, agent_state) do
    Client.post_message(channel_id, "Thinking...", agent_state.name)

    case Lilbots.Agent.chat_sync(agent_id, message) do
      {:ok, response, _metrics} ->
        truncated = truncate_for_revolt(response)
        Client.post_message(channel_id, truncated, agent_state.name)

      {:error, reason} ->
        Client.post_message(channel_id, "Error: `#{inspect(reason)}`")
    end
  end

  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------

  defp reply(state, content) do
    Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
      Client.post_message(state.commands_channel, content)
    end)
  end

  defp format_agent_line(id) do
    case Lilbots.Agent.get_state(id) do
      %{name: name, model: model, status: status} ->
        "- **#{name}** (`#{id}`) -- #{model} [#{status}]"

      {:error, _} ->
        "- `#{id}` (unavailable)"
    end
  end

  defp truncate_for_revolt(text) when is_binary(text) do
    if String.length(text) > 1800 do
      String.slice(text, 0, 1800) <> "\n\n_...truncated_"
    else
      text
    end
  end
end
