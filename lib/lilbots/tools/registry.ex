defmodule Lilbots.Tools.Registry do
  @moduledoc """
  Registry of available tools for agents.

  Tools are registered at compile time and can be looked up by ID.
  """

  require Logger

  alias Lilbots.Tools.Tool

  alias Lilbots.Tools.{
    Calculator,
    CodenamesBoard,
    Dice,
    ForbiddenWords,
    Memory,
    Random,
    Rhyme,
    Score,
    TicTacToeBoard,
    Timer,
    Vote,
    WebSearch,
    Whisper,
    WordTracker
  }

  @doc """
  Get all registered tools.
  """
  def all do
    [
      # Information tools
      WebSearch.definition(),
      Memory.save_definition(),
      Memory.recall_definition(),
      Calculator.definition(),
      # Randomness tools
      Dice.definition(),
      Random.coin_definition(),
      Random.shuffle_definition(),
      Random.draw_definition(),
      Random.pick_definition(),
      # Timing tools
      Timer.start_definition(),
      Timer.check_definition(),
      Timer.buzzer_definition(),
      # Scoring tools
      Score.add_definition(),
      Score.get_definition(),
      Score.leaderboard_definition(),
      # Communication tools
      Whisper.definition(),
      # Voting tools
      Vote.create_definition(),
      Vote.vote_definition(),
      Vote.results_definition(),
      # Word game tools
      ForbiddenWords.set_definition(),
      ForbiddenWords.check_definition(),
      WordTracker.add_definition(),
      WordTracker.list_definition(),
      Rhyme.check_definition(),
      CodenamesBoard.generate_definition(),
      CodenamesBoard.reveal_definition(),
      CodenamesBoard.view_definition(),
      # Tic-Tac-Toe tools
      TicTacToeBoard.generate_definition(),
      TicTacToeBoard.move_definition(),
      TicTacToeBoard.view_definition()
    ]
  end

  @doc """
  Get a tool by ID. Checks dynamically registered tools first, then built-in tools.
  """
  def get(tool_id) when is_atom(tool_id) do
    case get_dynamic(tool_id) do
      {:ok, _} = found ->
        found

      :miss ->
        case Enum.find(all(), &(&1.id == tool_id)) do
          nil -> {:error, :not_found}
          tool -> {:ok, tool}
        end
    end
  end

  def get(tool_id) when is_binary(tool_id) do
    get(String.to_existing_atom(tool_id))
  rescue
    ArgumentError -> {:error, :not_found}
  end

  @dynamic_table :lilbots_dynamic_tools

  @doc """
  Register a tool dynamically (useful for testing and plugins).
  """
  def register(%Tool{} = tool) do
    ensure_dynamic_table()
    :ets.insert(@dynamic_table, {tool.id, tool})
    :ok
  end

  @doc """
  Unregister a dynamically registered tool.
  """
  def unregister(tool_id) when is_atom(tool_id) do
    if :ets.whereis(@dynamic_table) != :undefined do
      :ets.delete(@dynamic_table, tool_id)
    end

    :ok
  end

  defp get_dynamic(tool_id) do
    if :ets.whereis(@dynamic_table) != :undefined do
      case :ets.lookup(@dynamic_table, tool_id) do
        [{_, tool}] -> {:ok, tool}
        [] -> :miss
      end
    else
      :miss
    end
  end

  defp ensure_dynamic_table do
    if :ets.whereis(@dynamic_table) == :undefined do
      :ets.new(@dynamic_table, [:named_table, :public, :set])
    end
  end

  @doc """
  Get multiple tools by their IDs.

  Logs a warning for any unrecognized tool IDs and silently drops them.
  """
  def get_many(tool_ids) when is_list(tool_ids) do
    results = Enum.map(tool_ids, fn id -> {id, get(id)} end)

    invalid = for {id, {:error, _}} <- results, do: id

    if invalid != [] do
      Logger.warning("Unknown tool IDs requested (ignored): #{inspect(invalid)}")
    end

    for {_id, {:ok, tool}} <- results, do: tool
  end

  @doc """
  Validate a list of tool IDs, returning `{valid_ids, invalid_ids}`.

  Useful for catching typos at agent spawn time.
  """
  def validate_tool_ids(tool_ids) when is_list(tool_ids) do
    known = MapSet.new(list_ids())

    Enum.split_with(tool_ids, fn id ->
      MapSet.member?(known, id)
    end)
  end

  @doc """
  Convert tools to OpenAI-compatible function definitions.
  """
  def to_function_defs(tools) when is_list(tools) do
    Enum.map(tools, &Tool.to_function_def/1)
  end

  @doc """
  List all tool IDs.
  """
  def list_ids do
    Enum.map(all(), & &1.id)
  end

  @doc """
  Default tools for new agents.
  """
  def default_tools do
    [:web_search]
  end
end
