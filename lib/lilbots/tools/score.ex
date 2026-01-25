defmodule Lilbots.Tools.Score do
  @moduledoc """
  Scoring tool for competitive games.
  Tracks points per agent per game session.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_scores

  @doc """
  Initialize the scores ETS table.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Returns the add_score tool definition.
  """
  def add_definition do
    Tool.new(%{
      id: :add_score,
      name: "Add Score",
      description: "Award points to a player/agent. Use positive values to add points, negative to subtract.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "player" => %{
            "type" => "string",
            "description" => "Player name or agent ID to award points to"
          },
          "points" => %{
            "type" => "integer",
            "description" => "Number of points to add (can be negative)"
          },
          "game_id" => %{
            "type" => "string",
            "description" => "Game session identifier (default: 'default')"
          }
        },
        "required" => ["player", "points"]
      },
      execute: &execute_add/1
    })
  end

  @doc """
  Returns the get_score tool definition.
  """
  def get_definition do
    Tool.new(%{
      id: :get_score,
      name: "Get Score",
      description: "Check a player's current score.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "player" => %{
            "type" => "string",
            "description" => "Player name or agent ID to check"
          },
          "game_id" => %{
            "type" => "string",
            "description" => "Game session identifier (default: 'default')"
          }
        },
        "required" => ["player"]
      },
      execute: &execute_get/1
    })
  end

  @doc """
  Returns the leaderboard tool definition.
  """
  def leaderboard_definition do
    Tool.new(%{
      id: :leaderboard,
      name: "Leaderboard",
      description: "Show the current rankings and scores for all players in a game.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "game_id" => %{
            "type" => "string",
            "description" => "Game session identifier (default: 'default')"
          }
        },
        "required" => []
      },
      execute: &execute_leaderboard/1
    })
  end

  def execute_add(%{"player" => player, "points" => points} = args)
      when is_binary(player) and is_integer(points) do
    init()

    game_id = Map.get(args, "game_id", "default")
    key = {game_id, player}

    new_score =
      case :ets.lookup(@table, key) do
        [{^key, current}] -> current + points
        [] -> points
      end

    :ets.insert(@table, {key, new_score})

    action = if points >= 0, do: "awarded", else: "deducted"
    {:ok, "#{abs(points)} points #{action} to #{player}. New score: #{new_score}"}
  end

  def execute_add(%{"player" => player, "points" => points} = args) when is_binary(points) do
    case Integer.parse(points) do
      {n, ""} -> execute_add(Map.put(args, "points", n))
      _ -> {:error, "Invalid points value"}
    end
  end

  def execute_add(_), do: {:error, "Missing required parameters: player, points"}

  def execute_get(%{"player" => player} = args) when is_binary(player) do
    init()

    game_id = Map.get(args, "game_id", "default")
    key = {game_id, player}

    case :ets.lookup(@table, key) do
      [{^key, score}] -> {:ok, "#{player}'s score: #{score} points"}
      [] -> {:ok, "#{player} has no score yet (0 points)"}
    end
  end

  def execute_get(_), do: {:error, "Missing required parameter: player"}

  def execute_leaderboard(args) do
    init()

    game_id = Map.get(args, "game_id", "default")

    # Get all scores for this game
    scores =
      :ets.tab2list(@table)
      |> Enum.filter(fn {{gid, _player}, _score} -> gid == game_id end)
      |> Enum.map(fn {{_gid, player}, score} -> {player, score} end)
      |> Enum.sort_by(fn {_player, score} -> -score end)

    if scores == [] do
      {:ok, "No scores recorded yet for game '#{game_id}'"}
    else
      board =
        scores
        |> Enum.with_index(1)
        |> Enum.map(fn {{player, score}, rank} ->
          medal =
            case rank do
              1 -> "🥇"
              2 -> "🥈"
              3 -> "🥉"
              _ -> "  "
            end

          "#{medal} #{rank}. #{player}: #{score} pts"
        end)
        |> Enum.join("\n")

      {:ok, "Leaderboard for '#{game_id}':\n#{board}"}
    end
  end

  @doc """
  Reset all scores for a game.
  """
  def reset_game(game_id \\ "default") do
    init()

    :ets.tab2list(@table)
    |> Enum.filter(fn {{gid, _}, _} -> gid == game_id end)
    |> Enum.each(fn {key, _} -> :ets.delete(@table, key) end)

    :ok
  end

  @doc """
  Clear all scores.
  """
  def clear_all do
    init()
    :ets.delete_all_objects(@table)
    :ok
  end
end
