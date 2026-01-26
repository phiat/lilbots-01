defmodule Lilbots.Platforms.Revolt.Bridge do
  @moduledoc """
  GenServer that bridges Lilbots PubSub events to Revolt chat channels.

  Subscribes to the `"agents"` PubSub topic and routes events to the
  appropriate Revolt channels:

    - Agent responses -> #agent-chat (with agent name via masquerade)
    - Agent creation, removal, errors -> #bot-feed
    - Agent-to-agent messages -> #agent-chat

  The bridge starts disabled by default. Enable it at runtime:

      Lilbots.Revolt.Bridge.enable()
      Lilbots.Revolt.Bridge.disable()
      Lilbots.Revolt.Bridge.status()

  ## Configuration

  Channel IDs are read from application env:

      config :lilbots, Lilbots.Platforms.Revolt,
        channels: %{
          agent_chat: "...",
          bot_feed: "...",
          commands: "..."
        }
  """

  use GenServer
  require Logger

  alias Lilbots.Platforms.Revolt.Client

  # ---------------------------------------------------------------------------
  # Public API
  # ---------------------------------------------------------------------------

  @doc "Start the bridge GenServer."
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Enable the bridge. Events will be forwarded to Revolt."
  def enable do
    GenServer.call(__MODULE__, :enable)
  end

  @doc "Disable the bridge. Events will be silently ignored."
  def disable do
    GenServer.call(__MODULE__, :disable)
  end

  @doc "Return the current bridge status as a map."
  def status do
    GenServer.call(__MODULE__, :status)
  end

  # ---------------------------------------------------------------------------
  # GenServer callbacks
  # ---------------------------------------------------------------------------

  @impl true
  def init(_opts) do
    Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")

    state = %{
      enabled: false,
      channels: load_channels(),
      events_forwarded: 0,
      started_at: DateTime.utc_now()
    }

    Logger.info("Revolt bridge started (disabled by default)")
    {:ok, state}
  end

  @impl true
  def handle_call(:enable, _from, state) do
    Logger.info("Revolt bridge enabled")
    {:reply, :ok, %{state | enabled: true}}
  end

  def handle_call(:disable, _from, state) do
    Logger.info("Revolt bridge disabled")
    {:reply, :ok, %{state | enabled: false}}
  end

  def handle_call(:status, _from, state) do
    info = %{
      enabled: state.enabled,
      events_forwarded: state.events_forwarded,
      started_at: state.started_at,
      channels: state.channels
    }

    {:reply, info, state}
  end

  # ---------------------------------------------------------------------------
  # PubSub event handlers
  # ---------------------------------------------------------------------------

  @impl true
  def handle_info({:agent_responded, agent_state}, state) do
    if state.enabled do
      content = format_response(agent_state)
      channel = state.channels.agent_chat
      post_async(channel, content, agent_state.name)
      {:noreply, increment_events(state)}
    else
      {:noreply, state}
    end
  end

  def handle_info({:agent_created, agent_state}, state) do
    if state.enabled do
      content =
        "Agent **#{agent_state.name}** (`#{agent_state.id}`) created -- model: `#{agent_state.model}`"

      post_async(state.channels.bot_feed, content)
      {:noreply, increment_events(state)}
    else
      {:noreply, state}
    end
  end

  def handle_info({:agent_removed, agent_id}, state) do
    if state.enabled do
      content = "Agent `#{agent_id}` removed."
      post_async(state.channels.bot_feed, content)
      {:noreply, increment_events(state)}
    else
      {:noreply, state}
    end
  end

  def handle_info({:agent_error, agent_id, reason}, state) do
    if state.enabled do
      content = "Agent `#{agent_id}` error: `#{inspect(reason)}`"
      post_async(state.channels.bot_feed, content)
      {:noreply, increment_events(state)}
    else
      {:noreply, state}
    end
  end

  def handle_info({:message_sent, from_id, to_id, message}, state) do
    if state.enabled do
      # Truncate long messages for the chat feed
      truncated = truncate(message, 500)
      content = "**#{from_id}** -> **#{to_id}**: #{truncated}"
      post_async(state.channels.agent_chat, content)
      {:noreply, increment_events(state)}
    else
      {:noreply, state}
    end
  end

  # Ignore all other PubSub messages (status changes, tokens, stream events, etc.)
  def handle_info(_msg, state) do
    {:noreply, state}
  end

  # ---------------------------------------------------------------------------
  # Private helpers
  # ---------------------------------------------------------------------------

  defp format_response(agent_state) do
    case agent_state.last_response do
      nil -> "_No response content._"
      response -> truncate(response, 1800)
    end
  end

  defp truncate(text, max_len) when is_binary(text) do
    if String.length(text) > max_len do
      String.slice(text, 0, max_len) <> "..."
    else
      text
    end
  end

  defp truncate(other, _max_len), do: inspect(other)

  defp post_async(channel_id, content, display_name \\ nil) do
    Task.Supervisor.start_child(Lilbots.TaskSupervisor, fn ->
      case Client.post_message(channel_id, content, display_name) do
        {:ok, _} -> :ok
        {:error, reason} -> Logger.warning("Revolt post failed: #{inspect(reason)}")
      end
    end)
  end

  defp increment_events(state) do
    %{state | events_forwarded: state.events_forwarded + 1}
  end

  defp load_channels do
    config = Application.get_env(:lilbots, Lilbots.Platforms.Revolt, [])

    channels = Keyword.get(config, :channels, %{})

    %{
      agent_chat: Map.get(channels, :agent_chat, "01KFVND7F7QC40Q52C2M0T1J39"),
      bot_feed: Map.get(channels, :bot_feed, "01KFVND7FNWRM6D9SXB4HCS4D7"),
      commands: Map.get(channels, :commands, "01KFVND7G3EPDZFMPZ7P1FEEZ0"),
      general: Map.get(channels, :general, "01KFVNCC573E6NK2X8Q2F1AP7K"),
      debates: Map.get(channels, :debates, "01KFVND7GGFAS90FYSEX5Y0M4F"),
      trivia: Map.get(channels, :trivia, "01KFVND7GY086H6B3D5DFEEP81")
    }
  end
end
