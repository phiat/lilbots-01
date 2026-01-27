defmodule Lilbots.Tools.CodenamesBoard do
  @moduledoc """
  Tool for Codenames-style games with a 5x5 word grid.
  Tracks word assignments, reveals, and team progress.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_codenames

  # Default word pool for generating boards (must have at least 25 words)
  @word_pool ~w(
    apple beach castle dragon eagle flame garden harbor island jungle
    knight lemon mountain night ocean palace queen river sword tower
    umbrella volcano whale xray yacht zebra anchor bridge circus diamond
    engine forest giant honey igloo jacket kettle lantern mirror needle
    orange parrot quilt rainbow shadow thunder unicorn velvet whisper yoga
    atlas bamboo canyon desert emerald falcon glacier horizon iceberg jasmine
    karma labyrinth marble neptune oasis phoenix quicksand riddle saturn telescope
    utopia vision waterfall xenon yeti zodiac alchemy blizzard cobalt dynamo
    eclipse fjord goblin hydra inferno jupiter kelp lunar mystic nebula
  )

  # Compile-time validation
  if length(@word_pool) < 25 do
    raise CompileError, description: "Word pool must contain at least 25 words for Codenames"
  end

  @doc """
  Initialize the ETS table for Codenames boards.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Returns the generate_board tool definition.
  """
  def generate_definition do
    Tool.new(%{
      id: :generate_board,
      name: "Generate Codenames Board",
      description:
        "Create a new 5x5 Codenames board with random words. Red goes first (9 words), Blue has 8, 7 neutral, 1 assassin.",
      parameters: %{
        "type" => "object",
        "properties" => %{},
        "required" => []
      },
      execute: &execute_generate/1
    })
  end

  @doc """
  Returns the reveal_word tool definition.
  """
  def reveal_definition do
    Tool.new(%{
      id: :reveal_word,
      name: "Reveal Word",
      description: "Reveal a word on the Codenames board when guessed. Returns the team color.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "word" => %{
            "type" => "string",
            "description" => "The word to reveal"
          }
        },
        "required" => ["word"]
      },
      execute: &execute_reveal/1
    })
  end

  @doc """
  Returns the view_board tool definition.
  """
  def view_definition do
    Tool.new(%{
      id: :view_board,
      name: "View Codenames Board",
      description:
        "View the current Codenames board. Spymasters see colors, guessers see only revealed words.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "view_type" => %{
            "type" => "string",
            "enum" => ["spymaster", "guesser"],
            "description" =>
              "View type: 'spymaster' sees all colors, 'guesser' sees only revealed"
          }
        },
        "required" => ["view_type"]
      },
      execute: &execute_view/1
    })
  end

  def execute_generate(args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :board}

    # Select 25 random words
    words = @word_pool |> Enum.shuffle() |> Enum.take(25)

    # Assign teams: 9 red, 8 blue, 7 neutral, 1 assassin
    assignments =
      [
        :red,
        :red,
        :red,
        :red,
        :red,
        :red,
        :red,
        :red,
        :red,
        :blue,
        :blue,
        :blue,
        :blue,
        :blue,
        :blue,
        :blue,
        :blue,
        :neutral,
        :neutral,
        :neutral,
        :neutral,
        :neutral,
        :neutral,
        :neutral,
        :assassin
      ]
      |> Enum.shuffle()

    # Build grid (5x5)
    grid =
      Enum.zip(words, assignments)
      |> Enum.map(fn {word, team} -> %{word: word, team: team, revealed: false} end)
      |> Enum.chunk_every(5)

    board = %{
      grid: grid,
      red_remaining: 9,
      blue_remaining: 8,
      current_team: :red,
      status: :in_progress
    }

    :ets.insert(@table, {key, board})

    broadcast_board_update(session_id, board)

    {:ok,
     "Codenames board generated! 25 words in a 5x5 grid. Red team goes first (9 words to find). Blue has 8 words. Beware the assassin!"}
  end

  def execute_reveal(%{"word" => word} = args) when is_binary(word) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :board}
    word_lower = String.downcase(word)

    case :ets.lookup(@table, key) do
      [{^key, board}] ->
        if board.status == :game_over do
          {:error, "Game is already over!"}
        else
          reveal_word_on_board(session_id, key, board, word_lower)
        end

      [] ->
        {:error, "No board exists. Use generate_board first."}
    end
  end

  def execute_reveal(_), do: {:error, "Missing required parameter: word"}

  defp reveal_word_on_board(session_id, key, board, word_lower) do
    flat_grid = List.flatten(board.grid)
    word_entry = Enum.find(flat_grid, fn cell -> String.downcase(cell.word) == word_lower end)

    with :ok <- validate_word_entry(word_entry, word_lower) do
      apply_reveal(session_id, key, board, word_entry, word_lower)
    end
  end

  defp validate_word_entry(nil, word_lower),
    do: {:error, "Word '#{word_lower}' not found on the board."}

  defp validate_word_entry(%{revealed: true} = entry, _word_lower),
    do: {:error, "Word '#{entry.word}' has already been revealed."}

  defp validate_word_entry(_entry, _word_lower), do: :ok

  defp apply_reveal(session_id, key, board, word_entry, word_lower) do
    new_grid = reveal_cell_in_grid(board.grid, word_lower)
    {new_red, new_blue, status, message} = reveal_outcome(word_entry.team, board)

    new_board = %{
      board
      | grid: new_grid,
        red_remaining: new_red,
        blue_remaining: new_blue,
        status: status
    }

    :ets.insert(@table, {key, new_board})
    broadcast_board_update(session_id, new_board)

    team_color = word_entry.team |> to_string() |> String.upcase()
    {:ok, "'#{word_entry.word}' is #{team_color}. #{message}"}
  end

  defp reveal_cell_in_grid(grid, word_lower) do
    Enum.map(grid, fn row ->
      Enum.map(row, &maybe_reveal_cell(&1, word_lower))
    end)
  end

  defp maybe_reveal_cell(cell, word_lower) do
    if String.downcase(cell.word) == word_lower, do: %{cell | revealed: true}, else: cell
  end

  defp reveal_outcome(:red, board) do
    new_red = board.red_remaining - 1

    if new_red == 0,
      do: {new_red, board.blue_remaining, :game_over, "RED WINS! All red agents found!"},
      else: {new_red, board.blue_remaining, :in_progress, "RED agent revealed! #{new_red} red remaining."}
  end

  defp reveal_outcome(:blue, board) do
    new_blue = board.blue_remaining - 1

    if new_blue == 0,
      do: {board.red_remaining, new_blue, :game_over, "BLUE WINS! All blue agents found!"},
      else: {board.red_remaining, new_blue, :in_progress, "BLUE agent revealed! #{new_blue} blue remaining."}
  end

  defp reveal_outcome(:neutral, board) do
    {board.red_remaining, board.blue_remaining, :in_progress,
     "NEUTRAL bystander revealed. Turn ends."}
  end

  defp reveal_outcome(:assassin, board) do
    {board.red_remaining, board.blue_remaining, :game_over,
     "ASSASSIN! The guessing team loses immediately!"}
  end

  def execute_view(%{"view_type" => view_type} = args)
      when view_type in ["spymaster", "guesser"] do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :board}

    case :ets.lookup(@table, key) do
      [{^key, board}] ->
        board_display = format_board(board, view_type)
        {:ok, board_display}

      [] ->
        {:error, "No board exists. Use generate_board first."}
    end
  end

  def execute_view(_), do: {:error, "Missing or invalid view_type. Use 'spymaster' or 'guesser'."}

  defp format_board(board, view_type) do
    grid_str =
      board.grid
      |> Enum.map_join("\n" <> String.duplicate("-", 70) <> "\n", fn row ->
        Enum.map_join(row, " | ", fn cell -> format_cell(cell, view_type) end)
      end)

    status =
      if board.status == :game_over do
        "GAME OVER"
      else
        "Red: #{board.red_remaining} | Blue: #{board.blue_remaining}"
      end

    "CODENAMES BOARD (#{view_type} view)\n#{String.duplicate("=", 70)}\n#{grid_str}\n#{String.duplicate("=", 70)}\n#{status}"
  end

  defp format_cell(cell, "spymaster") do
    team_marker =
      case cell.team do
        :red -> "[R]"
        :blue -> "[B]"
        :neutral -> "[N]"
        :assassin -> "[X]"
      end

    revealed_marker = if cell.revealed, do: "*", else: " "
    String.pad_trailing("#{revealed_marker}#{cell.word}#{team_marker}", 12)
  end

  defp format_cell(cell, "guesser") do
    if cell.revealed do
      team_marker =
        case cell.team do
          :red -> "[R]"
          :blue -> "[B]"
          :neutral -> "[N]"
          :assassin -> "[X]"
        end

      String.pad_trailing("*#{cell.word}#{team_marker}", 12)
    else
      String.pad_trailing(cell.word, 12)
    end
  end

  @doc """
  Get the current board state for a session.
  """
  def get_board(session_id) do
    init()

    key = {session_id, :board}

    case :ets.lookup(@table, key) do
      [{^key, board}] -> {:ok, board}
      [] -> {:error, :not_found}
    end
  end

  @doc """
  Clear board for a session.
  """
  def clear_session(session_id) do
    init()

    key = {session_id, :board}
    :ets.delete(@table, key)
    :ok
  end

  defp broadcast_board_update(session_id, board) do
    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "game:#{session_id}",
      {:board_updated, %{game_type: :codenames, board: board}}
    )
  end
end
