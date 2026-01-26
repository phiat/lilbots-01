defmodule Lilbots.Tools.Timer do
  @moduledoc """
  Timer tool for turn-based games and timed challenges.
  Uses ETS for persistent timer state across tool calls.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_timers

  @doc """
  Initialize the timers ETS table.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Returns the timer_start tool definition.
  """
  def start_definition do
    Tool.new(%{
      id: :timer_start,
      name: "Start Timer",
      description:
        "Start a countdown timer for a specified number of seconds. Use for timed challenges, turn limits, or buzzer games.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "seconds" => %{
            "type" => "integer",
            "description" => "Number of seconds for the countdown (1-3600)"
          },
          "label" => %{
            "type" => "string",
            "description" => "Optional label for this timer (e.g., 'turn', 'round')"
          }
        },
        "required" => ["seconds"]
      },
      execute: &execute_start/1
    })
  end

  @doc """
  Returns the timer_check tool definition.
  """
  def check_definition do
    Tool.new(%{
      id: :timer_check,
      name: "Check Timer",
      description:
        "Check how much time is remaining on a timer. Returns time left or indicates if timer has expired.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "label" => %{
            "type" => "string",
            "description" => "Label of the timer to check (default: 'default')"
          }
        },
        "required" => []
      },
      execute: &execute_check/1
    })
  end

  @doc """
  Returns the buzzer tool definition.
  """
  def buzzer_definition do
    Tool.new(%{
      id: :buzzer,
      name: "Buzzer",
      description:
        "Buzz in to claim a turn or answer. Records the timestamp. Use in quiz/trivia games to determine who answered first.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "game_id" => %{
            "type" => "string",
            "description" => "Game identifier for the buzzer round"
          }
        },
        "required" => []
      },
      execute: &execute_buzzer/1
    })
  end

  def execute_start(%{"seconds" => seconds} = args) when is_integer(seconds) do
    init()

    cond do
      seconds < 1 ->
        {:error, "Timer must be at least 1 second"}

      seconds > 3600 ->
        {:error, "Timer cannot exceed 3600 seconds (1 hour)"}

      true ->
        agent_id = Map.get(args, "_agent_id", "global")
        label = Map.get(args, "label", "default")
        key = {agent_id, label}

        end_time = System.monotonic_time(:second) + seconds
        :ets.insert(@table, {key, end_time, seconds})

        {:ok, "Timer '#{label}' started: #{seconds} seconds"}
    end
  end

  def execute_start(%{"seconds" => seconds}) when is_binary(seconds) do
    case Integer.parse(seconds) do
      {n, ""} -> execute_start(%{"seconds" => n})
      _ -> {:error, "Invalid seconds value"}
    end
  end

  def execute_start(_), do: {:error, "Missing required parameter: seconds"}

  def execute_check(args) do
    init()

    agent_id = Map.get(args, "_agent_id", "global")
    label = Map.get(args, "label", "default")
    key = {agent_id, label}

    case :ets.lookup(@table, key) do
      [{^key, end_time, original}] ->
        now = System.monotonic_time(:second)
        remaining = end_time - now

        if remaining > 0 do
          {:ok, "Timer '#{label}': #{remaining} seconds remaining (of #{original})"}
        else
          :ets.delete(@table, key)
          {:ok, "Timer '#{label}' has EXPIRED! (was #{original} seconds)"}
        end

      [] ->
        {:ok, "No timer '#{label}' is running"}
    end
  end

  def execute_buzzer(args) do
    init()

    agent_id = Map.get(args, "_agent_id", "unknown")
    # Use session_id as game_id when available (from meta preset sessions)
    game_id = Map.get(args, "_session_id") || Map.get(args, "game_id", "default")
    key = {:buzzer, game_id}

    timestamp = System.monotonic_time(:microsecond)

    case :ets.lookup(@table, key) do
      [{^key, first_agent, first_time}] ->
        if agent_id == first_agent do
          {:ok, "You already buzzed in first for this round!"}
        else
          diff = timestamp - first_time
          {:ok, "Too slow! #{first_agent} buzzed in #{diff} microseconds before you."}
        end

      [] ->
        :ets.insert(@table, {key, agent_id, timestamp})
        {:ok, "BUZZ! #{agent_id} buzzed in first!"}
    end
  end

  @doc """
  Reset buzzer for a new round.
  """
  def reset_buzzer(game_id \\ "default") do
    init()
    :ets.delete(@table, {:buzzer, game_id})
    :ok
  end

  @doc """
  Clear all timers for an agent.
  """
  def clear(agent_id) do
    init()

    :ets.match_delete(@table, {{agent_id, :_}, :_, :_})
    :ok
  end
end
