defmodule Lilbots.MetaPresets.Patterns.TicTacToe do
  @moduledoc """
  Tic-Tac-Toe pattern: Classic 3x3 grid game between two agents.

  Structure:
  - Referee: Creates board, monitors game, announces results
  - Player X: Makes moves for X (goes first)
  - Player O: Makes moves for O

  Game flow:
  1. Setup - Referee creates the board
  2. Alternating turns (up to 9 total):
     - Player X makes a move
     - Player O makes a move
  3. Finale - Referee announces the winner

  Tools used:
  - generate_ttt_board: Create 3x3 grid
  - ttt_move: Place mark at position
  - view_ttt_board: View current board
  """

  alias Lilbots.MetaPresets.MetaPreset

  @max_rounds 5

  def definition do
    MetaPreset.new!(%{
      id: :tic_tac_toe,
      name: "Tic-Tac-Toe",
      description: "Classic 3x3 grid game between two agents",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 3,
      max_agents: 3,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    [
      %{
        id: :referee,
        name: "Referee",
        description: "Creates the board, monitors game state, and announces results",
        required: true,
        tools: [:generate_ttt_board, :view_ttt_board]
      },
      %{
        id: :player_x,
        name: "Player X",
        description: "Plays as X (goes first)",
        required: true,
        tools: [:ttt_move, :view_ttt_board]
      },
      %{
        id: :player_o,
        name: "Player O",
        description: "Plays as O",
        required: true,
        tools: [:ttt_move, :view_ttt_board]
      }
    ]
  end

  defp build_phases do
    [setup_phase()] ++
      Enum.flat_map(1..@max_rounds, &round_phases/1) ++
      [finale_phase()]
  end

  defp setup_phase do
    %{
      id: :setup,
      name: "Game Setup",
      speakers: [:referee],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TIC-TAC-TOE - GAME SETUP
      Your role: Referee

      Players:
      {{participants}}

      Welcome to Tic-Tac-Toe!

      Your tasks:
      1. Use `generate_ttt_board` to create the 3x3 grid
      2. Explain the rules:
         - Players take turns placing X and O
         - X goes first
         - Positions are numbered 1-9 (left to right, top to bottom)
         - First to get 3 in a row (horizontal, vertical, or diagonal) wins
         - If all 9 spaces are filled with no winner, it's a draw
      3. Call Player X to make the first move!
      """
    }
  end

  defp round_phases(round_num) do
    phases = [x_move_phase(round_num)]

    # Round 5 only has X's move (move 9), no O move needed
    if round_num < @max_rounds do
      phases ++ [o_move_phase(round_num)]
    else
      phases
    end
  end

  defp x_move_phase(round_num) do
    %{
      id: :"x_move_#{round_num}",
      name: "Round #{round_num} - X's Move",
      speakers: [:player_x],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TIC-TAC-TOE - YOUR MOVE (Round #{round_num})
      Your role: Player X

      Game state so far:
      {{transcript}}

      It's your turn! You are X.

      Use `ttt_move` with a position number (1-9) to place your mark.
      Positions: 1=top-left, 2=top-center, 3=top-right, 4=mid-left, 5=center, 6=mid-right, 7=bottom-left, 8=bottom-center, 9=bottom-right.

      Think strategically! Consider:
      - Can you win this turn?
      - Do you need to block your opponent?
      - Control the center and corners for advantage
      """
    }
  end

  defp o_move_phase(round_num) do
    %{
      id: :"o_move_#{round_num}",
      name: "Round #{round_num} - O's Move",
      speakers: [:player_o],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TIC-TAC-TOE - YOUR MOVE (Round #{round_num})
      Your role: Player O

      Game state so far:
      {{transcript}}

      It's your turn! You are O.

      Use `ttt_move` with a position number (1-9) to place your mark.
      Positions: 1=top-left, 2=top-center, 3=top-right, 4=mid-left, 5=center, 6=mid-right, 7=bottom-left, 8=bottom-center, 9=bottom-right.

      Think strategically! Consider:
      - Can you win this turn?
      - Do you need to block your opponent?
      - Control the center and corners for advantage
      """
    }
  end

  defp finale_phase do
    %{
      id: :finale,
      name: "Game Over",
      speakers: [:referee],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TIC-TAC-TOE - GAME OVER
      Your role: Referee

      Full game transcript:
      {{transcript}}

      Your tasks:
      1. Use `view_ttt_board` to show the final board state
      2. Announce the result (who won or if it's a draw)
      3. Comment on the game - highlight clever moves or missed opportunities
      4. Thank both players for a good game!
      """
    }
  end
end
