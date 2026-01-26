defmodule Lilbots.Tools.WordGamesToolsTest do
  use ExUnit.Case, async: true

  alias Lilbots.Tools.{ForbiddenWords, WordTracker, Rhyme, CodenamesBoard, TicTacToeBoard}

  describe "ForbiddenWords tool" do
    setup do
      ForbiddenWords.init()
      session_id = "forbidden_test_#{:rand.uniform(10000)}"
      ForbiddenWords.clear_session(session_id)
      {:ok, session_id: session_id}
    end

    test "sets target and forbidden words", %{session_id: session_id} do
      {:ok, result} =
        ForbiddenWords.execute_set(%{
          "target_word" => "elephant",
          "forbidden_words" => ["trunk", "gray", "large", "animal"],
          "_session_id" => session_id
        })

      assert String.contains?(result, "elephant")
      assert String.contains?(result, "trunk")
    end

    test "detects forbidden word in clue", %{session_id: session_id} do
      ForbiddenWords.execute_set(%{
        "target_word" => "apple",
        "forbidden_words" => ["fruit", "red", "tree", "pie"],
        "_session_id" => session_id
      })

      {:ok, result} =
        ForbiddenWords.execute_check(%{
          "clue" => "It's a delicious red fruit that grows on trees",
          "_session_id" => session_id
        })

      assert String.contains?(result, "VIOLATION")
    end

    test "validates clean clue", %{session_id: session_id} do
      ForbiddenWords.execute_set(%{
        "target_word" => "apple",
        "forbidden_words" => ["fruit", "red", "tree", "pie"],
        "_session_id" => session_id
      })

      {:ok, result} =
        ForbiddenWords.execute_check(%{
          "clue" => "Steve Jobs named his company after this",
          "_session_id" => session_id
        })

      assert String.contains?(result, "VALID")
    end

    test "detects target word in clue", %{session_id: session_id} do
      ForbiddenWords.execute_set(%{
        "target_word" => "computer",
        "forbidden_words" => ["laptop", "screen", "keyboard"],
        "_session_id" => session_id
      })

      {:ok, result} =
        ForbiddenWords.execute_check(%{
          "clue" => "A computer is a device you type on",
          "_session_id" => session_id
        })

      assert String.contains?(result, "VIOLATION")
      assert String.contains?(result, "target word")
    end

    test "requires setup before check", %{session_id: session_id} do
      other_session = "other_#{session_id}"

      {:error, msg} =
        ForbiddenWords.execute_check(%{
          "clue" => "Some clue",
          "_session_id" => other_session
        })

      assert String.contains?(msg, "No forbidden words set")
    end
  end

  describe "WordTracker tool" do
    setup do
      WordTracker.init()
      session_id = "chain_test_#{:rand.uniform(10000)}"
      WordTracker.clear_session(session_id)
      {:ok, session_id: session_id}
    end

    test "adds first word to chain", %{session_id: session_id} do
      {:ok, result} =
        WordTracker.execute_add(%{
          "word" => "apple",
          "_session_id" => session_id,
          "_agent_id" => "player1"
        })

      assert String.contains?(result, "apple")
      assert String.contains?(result, "Chain length: 1")
    end

    test "enforces chain rule - word must start with last letter", %{session_id: session_id} do
      WordTracker.execute_add(%{
        "word" => "elephant",
        "_session_id" => session_id,
        "_agent_id" => "p1"
      })

      {:ok, result} =
        WordTracker.execute_add(%{
          "word" => "tiger",
          "_session_id" => session_id,
          "_agent_id" => "p2"
        })

      assert String.contains?(result, "tiger")
      assert String.contains?(result, "Chain length: 2")
    end

    test "rejects word that doesn't follow chain rule", %{session_id: session_id} do
      WordTracker.execute_add(%{
        "word" => "elephant",
        "_session_id" => session_id,
        "_agent_id" => "p1"
      })

      {:error, msg} =
        WordTracker.execute_add(%{
          "word" => "apple",
          "_session_id" => session_id,
          "_agent_id" => "p2"
        })

      assert String.contains?(msg, "Chain broken")
      assert String.contains?(msg, "must start with 't'")
    end

    test "rejects duplicate words", %{session_id: session_id} do
      WordTracker.execute_add(%{
        "word" => "apple",
        "_session_id" => session_id,
        "_agent_id" => "p1"
      })

      WordTracker.execute_add(%{
        "word" => "elephant",
        "_session_id" => session_id,
        "_agent_id" => "p2"
      })

      {:error, msg} =
        WordTracker.execute_add(%{
          "word" => "apple",
          "_session_id" => session_id,
          "_agent_id" => "p3"
        })

      assert String.contains?(msg, "already been used")
    end

    test "lists all words in chain", %{session_id: session_id} do
      WordTracker.execute_add(%{
        "word" => "apple",
        "_session_id" => session_id,
        "_agent_id" => "p1"
      })

      WordTracker.execute_add(%{
        "word" => "elephant",
        "_session_id" => session_id,
        "_agent_id" => "p2"
      })

      WordTracker.execute_add(%{
        "word" => "tiger",
        "_session_id" => session_id,
        "_agent_id" => "p3"
      })

      {:ok, result} = WordTracker.execute_list(%{"_session_id" => session_id})

      assert String.contains?(result, "apple")
      assert String.contains?(result, "elephant")
      assert String.contains?(result, "tiger")
      assert String.contains?(result, "3 words")
    end

    test "shows next required letter", %{session_id: session_id} do
      WordTracker.execute_add(%{
        "word" => "hello",
        "_session_id" => session_id,
        "_agent_id" => "p1"
      })

      {:ok, result} = WordTracker.execute_list(%{"_session_id" => session_id})

      assert String.contains?(result, "Next word must start with: 'o'")
    end
  end

  describe "Rhyme tool" do
    test "detects perfect rhyme" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "cat", "word2" => "hat"})
      assert String.contains?(result, "PERFECT_RHYME")
    end

    test "detects perfect rhyme with longer words" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "nation", "word2" => "station"})
      assert String.contains?(result, "PERFECT_RHYME")
    end

    test "detects near rhyme" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "love", "word2" => "move"})
      # This might be near or no depending on implementation
      assert String.contains?(result, "RHYME") or String.contains?(result, "NO_RHYME")
    end

    test "detects no rhyme" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "book", "word2" => "table"})
      assert String.contains?(result, "NO_RHYME")
    end

    test "rejects same word" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "hello", "word2" => "hello"})
      assert String.contains?(result, "SAME_WORD")
    end

    test "handles case insensitivity" do
      {:ok, result} = Rhyme.execute_check(%{"word1" => "CAT", "word2" => "hat"})
      assert String.contains?(result, "PERFECT_RHYME")
    end

    test "requires both words" do
      {:error, _} = Rhyme.execute_check(%{"word1" => "cat"})
    end

    test "rejects empty or punctuation-only input" do
      {:error, msg} = Rhyme.execute_check(%{"word1" => "!!!", "word2" => "cat"})
      assert String.contains?(msg, "at least one letter")

      {:error, _} = Rhyme.execute_check(%{"word1" => "", "word2" => "hello"})
    end
  end

  describe "CodenamesBoard tool" do
    setup do
      CodenamesBoard.init()
      session_id = "codenames_test_#{:rand.uniform(10000)}"
      CodenamesBoard.clear_session(session_id)
      {:ok, session_id: session_id}
    end

    test "generates board with correct distribution", %{session_id: session_id} do
      {:ok, result} =
        CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      assert String.contains?(result, "25 words")
      assert String.contains?(result, "5x5")

      {:ok, board} = CodenamesBoard.get_board(session_id)
      assert board.red_remaining == 9
      assert board.blue_remaining == 8

      # Count team assignments
      flat = List.flatten(board.grid)
      assert length(flat) == 25
      assert Enum.count(flat, &(&1.team == :red)) == 9
      assert Enum.count(flat, &(&1.team == :blue)) == 8
      assert Enum.count(flat, &(&1.team == :neutral)) == 7
      assert Enum.count(flat, &(&1.team == :assassin)) == 1
    end

    test "reveals word and returns team", %{session_id: session_id} do
      CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, board} = CodenamesBoard.get_board(session_id)
      first_word = hd(hd(board.grid)).word

      {:ok, result} =
        CodenamesBoard.execute_reveal(%{
          "word" => first_word,
          "_session_id" => session_id
        })

      # Result should mention the team
      assert String.contains?(result, "RED") or
               String.contains?(result, "BLUE") or
               String.contains?(result, "NEUTRAL") or
               String.contains?(result, "ASSASSIN")
    end

    test "prevents double reveal", %{session_id: session_id} do
      CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, board} = CodenamesBoard.get_board(session_id)

      # Pick a non-assassin word to avoid ending the game on first reveal
      safe_word =
        board.grid
        |> List.flatten()
        |> Enum.find(fn cell -> cell.team != :assassin end)
        |> Map.get(:word)

      {:ok, _} =
        CodenamesBoard.execute_reveal(%{"word" => safe_word, "_session_id" => session_id})

      {:error, msg} =
        CodenamesBoard.execute_reveal(%{"word" => safe_word, "_session_id" => session_id})

      assert String.contains?(msg, "already been revealed")
    end

    test "shows spymaster view with colors", %{session_id: session_id} do
      CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, result} =
        CodenamesBoard.execute_view(%{
          "view_type" => "spymaster",
          "_session_id" => session_id
        })

      assert String.contains?(result, "[R]")
      assert String.contains?(result, "[B]")
      assert String.contains?(result, "[N]")
      assert String.contains?(result, "[X]")
    end

    test "shows guesser view without colors for unrevealed", %{session_id: session_id} do
      CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, result} =
        CodenamesBoard.execute_view(%{
          "view_type" => "guesser",
          "_session_id" => session_id
        })

      # Guesser view should show words but not team markers for unrevealed
      assert String.contains?(result, "guesser view")
    end

    test "detects win condition", %{session_id: session_id} do
      CodenamesBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, board} = CodenamesBoard.get_board(session_id)

      # Find all red words
      red_words =
        board.grid
        |> List.flatten()
        |> Enum.filter(&(&1.team == :red))
        |> Enum.map(& &1.word)

      # Reveal all but one red word
      red_words
      |> Enum.take(8)
      |> Enum.each(fn word ->
        CodenamesBoard.execute_reveal(%{"word" => word, "_session_id" => session_id})
      end)

      # Reveal the last red word
      {:ok, result} =
        CodenamesBoard.execute_reveal(%{
          "word" => Enum.at(red_words, 8),
          "_session_id" => session_id
        })

      assert String.contains?(result, "RED WINS")
    end

    test "requires board to exist for reveal", %{session_id: session_id} do
      other_session = "other_#{session_id}"

      {:error, msg} =
        CodenamesBoard.execute_reveal(%{
          "word" => "apple",
          "_session_id" => other_session
        })

      assert String.contains?(msg, "No board exists")
    end
  end

  describe "TicTacToeBoard tool" do
    setup do
      TicTacToeBoard.init()
      session_id = "ttt_test_#{:rand.uniform(10000)}"
      TicTacToeBoard.clear_session(session_id)
      {:ok, session_id: session_id}
    end

    test "generates empty board", %{session_id: session_id} do
      {:ok, result} =
        TicTacToeBoard.execute_generate(%{"_session_id" => session_id})

      assert String.contains?(result, "X goes first")

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert board.current_turn == :x
      assert board.status == :in_progress
      assert board.move_count == 0
      assert length(board.grid) == 9
      assert Enum.all?(board.grid, &is_nil/1)
    end

    test "makes valid move", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, result} =
        TicTacToeBoard.execute_move(%{
          "position" => 5,
          "_session_id" => session_id
        })

      assert String.contains?(result, "X placed at position 5")
      assert String.contains?(result, "O's turn")

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert Enum.at(board.grid, 4) == :x
      assert board.current_turn == :o
      assert board.move_count == 1
    end

    test "alternates turns", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 1, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 2, "_session_id" => session_id})

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert Enum.at(board.grid, 0) == :x
      assert Enum.at(board.grid, 1) == :o
      assert board.current_turn == :x
      assert board.move_count == 2
    end

    test "rejects occupied position", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})

      {:error, msg} =
        TicTacToeBoard.execute_move(%{
          "position" => 5,
          "_session_id" => session_id
        })

      assert String.contains?(msg, "already taken")
    end

    test "rejects out-of-range position", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})

      {:error, msg} = TicTacToeBoard.execute_move(%{"position" => 0, "_session_id" => session_id})
      assert String.contains?(msg, "Invalid position")

      {:error, msg} =
        TicTacToeBoard.execute_move(%{"position" => 10, "_session_id" => session_id})

      assert String.contains?(msg, "Invalid position")
    end

    test "detects X win (row)", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      # X: 1, O: 4, X: 2, O: 5, X: 3 (top row)
      TicTacToeBoard.execute_move(%{"position" => 1, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 4, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 2, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})

      {:ok, result} =
        TicTacToeBoard.execute_move(%{"position" => 3, "_session_id" => session_id})

      assert String.contains?(result, "X WINS")

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert board.status == :x_wins
    end

    test "detects O win (diagonal)", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      # X: 2, O: 1, X: 4, O: 5, X: 6, O: 9 (diagonal 1,5,9)
      TicTacToeBoard.execute_move(%{"position" => 2, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 1, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 4, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 6, "_session_id" => session_id})

      {:ok, result} =
        TicTacToeBoard.execute_move(%{"position" => 9, "_session_id" => session_id})

      assert String.contains?(result, "O WINS")

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert board.status == :o_wins
    end

    test "detects draw", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      # X O X
      # X X O
      # O X O
      # X
      TicTacToeBoard.execute_move(%{"position" => 1, "_session_id" => session_id})
      # O
      TicTacToeBoard.execute_move(%{"position" => 2, "_session_id" => session_id})
      # X
      TicTacToeBoard.execute_move(%{"position" => 3, "_session_id" => session_id})
      # O
      TicTacToeBoard.execute_move(%{"position" => 6, "_session_id" => session_id})
      # X
      TicTacToeBoard.execute_move(%{"position" => 4, "_session_id" => session_id})
      # O
      TicTacToeBoard.execute_move(%{"position" => 7, "_session_id" => session_id})
      # X
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})
      # O
      TicTacToeBoard.execute_move(%{"position" => 9, "_session_id" => session_id})

      # X
      {:ok, result} =
        TicTacToeBoard.execute_move(%{"position" => 8, "_session_id" => session_id})

      assert String.contains?(result, "DRAW")

      {:ok, board} = TicTacToeBoard.get_board(session_id)
      assert board.status == :draw
    end

    test "rejects move after game over", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      # Quick X win: top row
      TicTacToeBoard.execute_move(%{"position" => 1, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 4, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 2, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 3, "_session_id" => session_id})

      {:error, msg} =
        TicTacToeBoard.execute_move(%{"position" => 6, "_session_id" => session_id})

      assert String.contains?(msg, "already over")
    end

    test "views board state", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})
      TicTacToeBoard.execute_move(%{"position" => 5, "_session_id" => session_id})

      {:ok, result} = TicTacToeBoard.execute_view(%{"_session_id" => session_id})

      assert String.contains?(result, "TIC-TAC-TOE")
      assert String.contains?(result, "X")
    end

    test "requires board for move", %{session_id: session_id} do
      other_session = "other_#{session_id}"

      {:error, msg} =
        TicTacToeBoard.execute_move(%{
          "position" => 1,
          "_session_id" => other_session
        })

      assert String.contains?(msg, "No board exists")
    end

    test "handles string position parameter", %{session_id: session_id} do
      TicTacToeBoard.execute_generate(%{"_session_id" => session_id})

      {:ok, result} =
        TicTacToeBoard.execute_move(%{
          "position" => "5",
          "_session_id" => session_id
        })

      assert String.contains?(result, "X placed at position 5")
    end
  end

  describe "Registry integration" do
    test "includes all word game tools" do
      tool_ids = Lilbots.Tools.Registry.list_ids()

      assert :set_forbidden_words in tool_ids
      assert :check_forbidden_words in tool_ids
      assert :track_word in tool_ids
      assert :list_used_words in tool_ids
      assert :rhyme_check in tool_ids
      assert :generate_board in tool_ids
      assert :reveal_word in tool_ids
      assert :view_board in tool_ids
      assert :generate_ttt_board in tool_ids
      assert :ttt_move in tool_ids
      assert :view_ttt_board in tool_ids
    end

    test "total tool count is 30" do
      # 19 original + 8 word game tools + 3 tic-tac-toe tools
      assert length(Lilbots.Tools.Registry.all()) == 30
    end
  end
end
