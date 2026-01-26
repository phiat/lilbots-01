defmodule Lilbots.Tools.TicTacToeBoard do
  @moduledoc """
  Tool for Tic-Tac-Toe games with a 3x3 grid.
  Tracks moves, validates legality, and detects wins/draws.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_ttt

  # All winning lines (indices into flat 0-8 grid)
  @win_lines [
    # Rows
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    # Columns
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    # Diagonals
    [0, 4, 8],
    [2, 4, 6]
  ]

  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  def generate_definition do
    Tool.new(%{
      id: :generate_ttt_board,
      name: "Generate Tic-Tac-Toe Board",
      description: "Create a new 3x3 Tic-Tac-Toe board. X goes first.",
      parameters: %{
        "type" => "object",
        "properties" => %{},
        "required" => []
      },
      execute: &execute_generate/1
    })
  end

  def move_definition do
    Tool.new(%{
      id: :ttt_move,
      name: "Make Tic-Tac-Toe Move",
      description:
        "Place your mark (X or O) at a position (1-9). Positions are numbered left-to-right, top-to-bottom: 1=top-left, 5=center, 9=bottom-right.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "position" => %{
            "type" => "integer",
            "description" =>
              "Board position 1-9 (1=top-left, 2=top-center, 3=top-right, 4=mid-left, 5=center, 6=mid-right, 7=bottom-left, 8=bottom-center, 9=bottom-right)"
          }
        },
        "required" => ["position"]
      },
      execute: &execute_move/1
    })
  end

  def view_definition do
    Tool.new(%{
      id: :view_ttt_board,
      name: "View Tic-Tac-Toe Board",
      description: "View the current Tic-Tac-Toe board state.",
      parameters: %{
        "type" => "object",
        "properties" => %{},
        "required" => []
      },
      execute: &execute_view/1
    })
  end

  def execute_generate(args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :ttt}

    board = %{
      grid: List.duplicate(nil, 9),
      current_turn: :x,
      status: :in_progress,
      move_count: 0
    }

    :ets.insert(@table, {key, board})

    broadcast_board_update(session_id, board)

    {:ok, "Tic-Tac-Toe board created! X goes first.\n#{format_board(board)}"}
  end

  def execute_move(%{"position" => pos} = args) when is_integer(pos) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :ttt}

    case :ets.lookup(@table, key) do
      [{^key, board}] ->
        make_move(session_id, key, board, pos)

      [] ->
        {:error, "No board exists. Use generate_ttt_board first."}
    end
  end

  def execute_move(%{"position" => pos} = args) when is_binary(pos) do
    case Integer.parse(pos) do
      {n, ""} -> execute_move(%{args | "position" => n})
      _ -> {:error, "Position must be a number 1-9."}
    end
  end

  def execute_move(_), do: {:error, "Missing required parameter: position (1-9)"}

  def execute_view(args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :ttt}

    case :ets.lookup(@table, key) do
      [{^key, board}] ->
        {:ok, format_board(board)}

      [] ->
        {:error, "No board exists. Use generate_ttt_board first."}
    end
  end

  defp make_move(session_id, key, board, pos) do
    idx = pos - 1

    cond do
      board.status != :in_progress ->
        {:error, "Game is already over! #{status_message(board.status)}"}

      pos < 1 or pos > 9 ->
        {:error, "Invalid position. Must be 1-9."}

      Enum.at(board.grid, idx) != nil ->
        {:error, "Position #{pos} is already taken!"}

      true ->
        mark = board.current_turn
        new_grid = List.replace_at(board.grid, idx, mark)
        new_count = board.move_count + 1
        new_status = check_status(new_grid, mark, new_count)

        next_turn =
          case new_status do
            :in_progress -> if(mark == :x, do: :o, else: :x)
            _ -> mark
          end

        new_board = %{
          grid: new_grid,
          current_turn: next_turn,
          status: new_status,
          move_count: new_count
        }

        :ets.insert(@table, {key, new_board})

        broadcast_board_update(session_id, new_board)

        mark_str = mark |> to_string() |> String.upcase()
        result = "#{mark_str} placed at position #{pos}."

        result =
          case new_status do
            :in_progress ->
              next = next_turn |> to_string() |> String.upcase()
              "#{result} #{next}'s turn.\n#{format_board(new_board)}"

            :x_wins ->
              "#{result} X WINS!\n#{format_board(new_board)}"

            :o_wins ->
              "#{result} O WINS!\n#{format_board(new_board)}"

            :draw ->
              "#{result} It's a DRAW!\n#{format_board(new_board)}"
          end

        {:ok, result}
    end
  end

  defp check_status(grid, mark, move_count) do
    won =
      Enum.any?(@win_lines, fn [a, b, c] ->
        Enum.at(grid, a) == mark and
          Enum.at(grid, b) == mark and
          Enum.at(grid, c) == mark
      end)

    cond do
      won and mark == :x -> :x_wins
      won and mark == :o -> :o_wins
      move_count == 9 -> :draw
      true -> :in_progress
    end
  end

  defp format_board(board) do
    rows =
      board.grid
      |> Enum.with_index()
      |> Enum.chunk_every(3)
      |> Enum.map(fn row ->
        row
        |> Enum.map(fn {cell, idx} ->
          case cell do
            :x -> "X"
            :o -> "O"
            nil -> to_string(idx + 1)
          end
        end)
        |> Enum.join(" | ")
      end)
      |> Enum.join("\n---------\n")

    status =
      case board.status do
        :in_progress ->
          turn = board.current_turn |> to_string() |> String.upcase()
          "#{turn}'s turn"

        other ->
          status_message(other)
      end

    "TIC-TAC-TOE\n#{rows}\n#{status}"
  end

  defp status_message(:x_wins), do: "X WINS!"
  defp status_message(:o_wins), do: "O WINS!"
  defp status_message(:draw), do: "DRAW!"
  defp status_message(_), do: ""

  def get_board(session_id) do
    init()

    key = {session_id, :ttt}

    case :ets.lookup(@table, key) do
      [{^key, board}] -> {:ok, board}
      [] -> {:error, :not_found}
    end
  end

  def clear_session(session_id) do
    init()

    key = {session_id, :ttt}
    :ets.delete(@table, key)
    :ok
  end

  defp broadcast_board_update(session_id, board) do
    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "game:#{session_id}",
      {:board_updated, %{game_type: :tic_tac_toe, board: board}}
    )
  end
end
