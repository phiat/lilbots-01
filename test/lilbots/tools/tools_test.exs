defmodule Lilbots.Tools.ToolsTest do
  use ExUnit.Case, async: true

  alias Lilbots.Tools.{
    Calculator,
    Dice,
    Executor,
    Memory,
    Random,
    Registry,
    Score,
    Timer,
    Tool,
    Vote,
    WebSearch,
    Whisper
  }

  describe "Tool struct" do
    test "creates tool definition" do
      tool =
        Tool.new(%{
          id: :test_tool,
          name: "Test Tool",
          description: "A test tool",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _args -> {:ok, "result"} end
        })

      assert tool.id == :test_tool
      assert tool.name == "Test Tool"
    end

    test "converts to OpenAI function format" do
      tool =
        Tool.new(%{
          id: :test_tool,
          name: "Test Tool",
          description: "A test tool",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _args -> {:ok, "result"} end
        })

      func_def = Tool.to_function_def(tool)

      assert func_def["type"] == "function"
      assert func_def["function"]["name"] == "test_tool"
      assert func_def["function"]["description"] == "A test tool"
    end
  end

  describe "Registry" do
    test "returns all registered tools" do
      tools = Registry.all()
      assert length(tools) >= 4

      tool_ids = Enum.map(tools, & &1.id)
      assert :web_search in tool_ids
      assert :memory_save in tool_ids
      assert :memory_recall in tool_ids
      assert :dice in tool_ids
    end

    test "gets tool by atom id" do
      assert {:ok, tool} = Registry.get(:web_search)
      assert tool.id == :web_search
    end

    test "gets tool by string id" do
      assert {:ok, tool} = Registry.get("dice")
      assert tool.id == :dice
    end

    test "returns error for unknown tool" do
      assert {:error, :not_found} = Registry.get(:nonexistent)
    end

    test "gets multiple tools" do
      tools = Registry.get_many([:dice, :web_search])
      assert length(tools) == 2
    end

    test "converts tools to function definitions" do
      tools = Registry.get_many([:dice])
      defs = Registry.to_function_defs(tools)

      assert length(defs) == 1
      assert hd(defs)["function"]["name"] == "dice"
    end
  end

  describe "Dice tool" do
    test "rolls single die" do
      {:ok, result} = Dice.execute(%{"notation" => "d6"})
      assert String.starts_with?(result, "Rolled d6:")
    end

    test "rolls multiple dice" do
      {:ok, result} = Dice.execute(%{"notation" => "2d10"})
      assert String.contains?(result, "2d10")
      assert String.contains?(result, "[")
    end

    test "handles modifier" do
      {:ok, result} = Dice.execute(%{"notation" => "1d6+5"})
      assert String.contains?(result, "+5")
    end

    test "rejects invalid notation" do
      {:error, _} = Dice.execute(%{"notation" => "invalid"})
    end

    test "rejects missing notation" do
      {:error, _} = Dice.execute(%{})
    end
  end

  describe "Memory tool" do
    setup do
      Memory.init()
      agent_id = "test_agent_#{:rand.uniform(10000)}"
      Memory.clear(agent_id)
      {:ok, agent_id: agent_id}
    end

    test "saves and recalls memory", %{agent_id: agent_id} do
      # Save
      {:ok, save_result} =
        Memory.execute_save(%{
          "key" => "test_key",
          "value" => "test_value",
          "_agent_id" => agent_id
        })

      assert String.contains?(save_result, "Saved")

      # Recall
      {:ok, recall_result} =
        Memory.execute_recall(%{
          "key" => "test_key",
          "_agent_id" => agent_id
        })

      assert String.contains?(recall_result, "test_value")
    end

    test "lists all memories", %{agent_id: agent_id} do
      Memory.execute_save(%{"key" => "key1", "value" => "value1", "_agent_id" => agent_id})
      Memory.execute_save(%{"key" => "key2", "value" => "value2", "_agent_id" => agent_id})

      {:ok, result} = Memory.execute_recall(%{"_agent_id" => agent_id})

      assert String.contains?(result, "key1")
      assert String.contains?(result, "key2")
    end

    test "returns message when key not found", %{agent_id: agent_id} do
      {:ok, result} =
        Memory.execute_recall(%{
          "key" => "nonexistent",
          "_agent_id" => agent_id
        })

      assert String.contains?(result, "No memory found")
    end
  end

  describe "Executor" do
    test "executes tool call" do
      call = %{
        "id" => "call_123",
        "function" => %{
          "name" => "dice",
          "arguments" => ~s({"notation": "d20"})
        }
      }

      [result] = Executor.execute_tool_calls([call])

      assert result.role == "tool"
      assert result.tool_call_id == "call_123"
      assert result.name == "dice"
      assert String.contains?(result.content, "Rolled")
    end

    test "handles unknown tool" do
      call = %{
        "id" => "call_456",
        "function" => %{
          "name" => "nonexistent_tool",
          "arguments" => "{}"
        }
      }

      [result] = Executor.execute_tool_calls([call])

      assert String.contains?(result.content, "Error")
      assert String.contains?(result.content, "Unknown tool")
    end

    test "handles invalid JSON arguments" do
      call = %{
        "id" => "call_789",
        "function" => %{
          "name" => "dice",
          "arguments" => "not valid json"
        }
      }

      [result] = Executor.execute_tool_calls([call])

      assert String.contains?(result.content, "Error")
    end

    @tag capture_log: true
    test "returns timeout error for slow tools" do
      # Register a slow tool
      slow_tool =
        Tool.new(%{
          id: :slow_test_tool,
          name: "Slow Tool",
          description: "Sleeps forever",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _args -> Process.sleep(:infinity) end
        })

      Registry.register(slow_tool)

      # Set short timeout for test
      Application.put_env(:lilbots, :tool_timeout_ms, 100)

      call = %{
        "id" => "call_timeout",
        "function" => %{
          "name" => "slow_test_tool",
          "arguments" => "{}"
        }
      }

      [result] = Executor.execute_tool_calls([call])

      assert result.content =~ "Error"
      assert result.content =~ "timed out"
      assert result.name == "slow_test_tool"
    after
      Application.delete_env(:lilbots, :tool_timeout_ms)
      Registry.unregister(:slow_test_tool)
    end

    @tag capture_log: true
    test "returns crash error for tools that raise" do
      crashing_tool =
        Tool.new(%{
          id: :crashing_test_tool,
          name: "Crashing Tool",
          description: "Always crashes",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _args -> raise "boom" end
        })

      Registry.register(crashing_tool)

      call = %{
        "id" => "call_crash",
        "function" => %{
          "name" => "crashing_test_tool",
          "arguments" => "{}"
        }
      }

      [result] = Executor.execute_tool_calls([call])

      assert result.content =~ "Error"
      assert result.content =~ "crashed"
      assert result.name == "crashing_test_tool"
    after
      Registry.unregister(:crashing_test_tool)
    end
  end

  describe "Random tools" do
    test "coin flip returns heads or tails" do
      {:ok, result} = Random.execute_coin(%{})
      assert String.contains?(result, "HEADS") or String.contains?(result, "TAILS")
    end

    test "multiple coin flips" do
      {:ok, result} = Random.execute_coin(%{"count" => 5})
      assert String.contains?(result, "Flipped 5 coins")
    end

    test "shuffle randomizes list" do
      {:ok, result} = Random.execute_shuffle(%{"items" => ["a", "b", "c"]})
      assert String.contains?(result, "Shuffled:")
    end

    test "draw card from deck" do
      {:ok, result} = Random.execute_draw(%{"deck" => ["ace", "king", "queen"]})
      assert String.contains?(result, "Drew:")
    end

    test "pick random from options" do
      {:ok, result} = Random.execute_pick(%{"options" => ["red", "blue", "green"]})
      assert String.contains?(result, "Picked:")
    end
  end

  describe "Timer tools" do
    setup do
      Timer.init()
      agent_id = "timer_test_#{:rand.uniform(10000)}"
      {:ok, agent_id: agent_id}
    end

    test "starts and checks timer", %{agent_id: agent_id} do
      {:ok, start_result} =
        Timer.execute_start(%{"seconds" => 60, "_agent_id" => agent_id})

      assert String.contains?(start_result, "started")

      {:ok, check_result} =
        Timer.execute_check(%{"_agent_id" => agent_id})

      assert String.contains?(check_result, "remaining")
    end

    test "rejects invalid timer duration" do
      {:error, _} = Timer.execute_start(%{"seconds" => 0})
      {:error, _} = Timer.execute_start(%{"seconds" => 5000})
    end

    test "buzzer records first buzz" do
      Timer.init()
      game_id = "buzz_test_#{:rand.uniform(10000)}"

      {:ok, result} =
        Timer.execute_buzzer(%{"_agent_id" => "agent1", "game_id" => game_id})

      assert String.contains?(result, "BUZZ!")

      # Second buzz should be too slow
      {:ok, result2} =
        Timer.execute_buzzer(%{"_agent_id" => "agent2", "game_id" => game_id})

      assert String.contains?(result2, "Too slow")
    end
  end

  describe "Score tools" do
    setup do
      game_id = "score_test_#{:rand.uniform(10000)}"
      {:ok, game_id: game_id}
    end

    test "adds and gets score", %{game_id: game_id} do
      {:ok, add_result} =
        Score.execute_add(%{"player" => "Alice", "points" => 100, "game_id" => game_id})

      assert String.contains?(add_result, "100")
      assert String.contains?(add_result, "Alice")

      {:ok, get_result} =
        Score.execute_get(%{"player" => "Alice", "game_id" => game_id})

      assert String.contains?(get_result, "100")
    end

    test "shows leaderboard", %{game_id: game_id} do
      Score.execute_add(%{"player" => "Alice", "points" => 100, "game_id" => game_id})
      Score.execute_add(%{"player" => "Bob", "points" => 200, "game_id" => game_id})

      {:ok, result} = Score.execute_leaderboard(%{"game_id" => game_id})

      assert String.contains?(result, "Bob")
      assert String.contains?(result, "Alice")
      # Bob should be ranked higher
      bob_pos = :binary.match(result, "Bob") |> elem(0)
      alice_pos = :binary.match(result, "Alice") |> elem(0)
      assert bob_pos < alice_pos
    end

    test "handles negative points", %{game_id: game_id} do
      Score.execute_add(%{"player" => "Cheater", "points" => 50, "game_id" => game_id})

      {:ok, result} =
        Score.execute_add(%{"player" => "Cheater", "points" => -30, "game_id" => game_id})

      assert String.contains?(result, "deducted")
      assert String.contains?(result, "20")
    end
  end

  describe "Calculator tool" do
    test "evaluates simple addition" do
      {:ok, result} = Calculator.execute(%{"expression" => "2 + 3"})
      assert result == "2 + 3 = 5"
    end

    test "evaluates multiplication" do
      {:ok, result} = Calculator.execute(%{"expression" => "7 * 8"})
      assert result == "7 * 8 = 56"
    end

    test "evaluates order of operations" do
      {:ok, result} = Calculator.execute(%{"expression" => "2 + 3 * 4"})
      assert result == "2 + 3 * 4 = 14"
    end

    test "evaluates parentheses" do
      {:ok, result} = Calculator.execute(%{"expression" => "(2 + 3) * 4"})
      assert result == "(2 + 3) * 4 = 20"
    end

    test "evaluates power operator" do
      {:ok, result} = Calculator.execute(%{"expression" => "2^8"})
      assert result == "2^8 = 256"
    end

    test "evaluates division" do
      {:ok, result} = Calculator.execute(%{"expression" => "10 / 4"})
      assert result == "10 / 4 = 2.5"
    end

    test "evaluates modulo" do
      {:ok, result} = Calculator.execute(%{"expression" => "17 % 5"})
      assert result == "17 % 5 = 2"
    end

    test "rejects invalid characters" do
      {:error, msg} = Calculator.execute(%{"expression" => "system.exit()"})
      assert String.contains?(msg, "invalid characters")
    end

    test "rejects missing expression" do
      {:error, _} = Calculator.execute(%{})
    end
  end

  describe "Vote tools" do
    setup do
      session_id = "vote_test_#{:rand.uniform(10000)}"
      {:ok, session_id: session_id}
    end

    test "creates poll and casts vote", %{session_id: session_id} do
      {:ok, result} =
        Vote.execute_create(%{
          "question" => "Best color?",
          "options" => ["Red", "Blue", "Green"],
          "_session_id" => session_id
        })

      assert String.contains?(result, "Poll created")
      assert String.contains?(result, "Best color?")

      # Extract poll_id from result
      [_, poll_id] = Regex.run(~r/Poll created: (\w+)/, result)

      # Cast a vote
      {:ok, vote_result} =
        Vote.execute_vote(%{
          "poll_id" => poll_id,
          "choice" => "Blue",
          "_session_id" => session_id,
          "_agent_id" => "agent1"
        })

      assert String.contains?(vote_result, "Vote recorded")
      assert String.contains?(vote_result, "Blue")
    end

    test "prevents duplicate votes", %{session_id: session_id} do
      {:ok, result} =
        Vote.execute_create(%{
          "question" => "Test poll",
          "options" => ["A", "B"],
          "_session_id" => session_id
        })

      [_, poll_id] = Regex.run(~r/Poll created: (\w+)/, result)

      {:ok, _} =
        Vote.execute_vote(%{
          "poll_id" => poll_id,
          "choice" => "A",
          "_session_id" => session_id,
          "_agent_id" => "voter1"
        })

      {:error, msg} =
        Vote.execute_vote(%{
          "poll_id" => poll_id,
          "choice" => "B",
          "_session_id" => session_id,
          "_agent_id" => "voter1"
        })

      assert String.contains?(msg, "already voted")
    end

    test "shows poll results", %{session_id: session_id} do
      {:ok, result} =
        Vote.execute_create(%{
          "question" => "Favorite number?",
          "options" => ["1", "2", "3"],
          "_session_id" => session_id
        })

      [_, poll_id] = Regex.run(~r/Poll created: (\w+)/, result)

      # Cast some votes
      Vote.execute_vote(%{
        "poll_id" => poll_id,
        "choice" => "2",
        "_session_id" => session_id,
        "_agent_id" => "a1"
      })

      Vote.execute_vote(%{
        "poll_id" => poll_id,
        "choice" => "2",
        "_session_id" => session_id,
        "_agent_id" => "a2"
      })

      Vote.execute_vote(%{
        "poll_id" => poll_id,
        "choice" => "1",
        "_session_id" => session_id,
        "_agent_id" => "a3"
      })

      {:ok, results} =
        Vote.execute_results(%{
          "poll_id" => poll_id,
          "_session_id" => session_id
        })

      assert String.contains?(results, "Favorite number?")
      assert String.contains?(results, "Total votes: 3")
      assert String.contains?(results, "Winner: 2")
    end

    test "rejects invalid choice", %{session_id: session_id} do
      {:ok, result} =
        Vote.execute_create(%{
          "question" => "Pick one",
          "options" => ["X", "Y"],
          "_session_id" => session_id
        })

      [_, poll_id] = Regex.run(~r/Poll created: (\w+)/, result)

      {:error, msg} =
        Vote.execute_vote(%{
          "poll_id" => poll_id,
          "choice" => "Z",
          "_session_id" => session_id,
          "_agent_id" => "agent"
        })

      assert String.contains?(msg, "Invalid choice")
    end

    test "requires at least 2 options" do
      {:error, msg} =
        Vote.execute_create(%{
          "question" => "Single option",
          "options" => ["Only one"]
        })

      assert String.contains?(msg, "at least 2 options")
    end
  end

  describe "Registry with all tools" do
    test "has all expected tools" do
      tool_ids = Registry.list_ids()

      # Information tools
      assert :web_search in tool_ids
      assert :memory_save in tool_ids
      assert :memory_recall in tool_ids
      assert :calculator in tool_ids

      # Randomness tools
      assert :dice in tool_ids
      assert :coin_flip in tool_ids
      assert :shuffle in tool_ids
      assert :draw_card in tool_ids
      assert :pick_random in tool_ids

      # Timing tools
      assert :timer_start in tool_ids
      assert :timer_check in tool_ids
      assert :buzzer in tool_ids

      # Scoring tools
      assert :add_score in tool_ids
      assert :get_score in tool_ids
      assert :leaderboard in tool_ids

      # Communication tools
      assert :whisper in tool_ids

      # Voting tools
      assert :create_poll in tool_ids
      assert :cast_vote in tool_ids
      assert :poll_results in tool_ids
    end

    test "total tool count is 30" do
      # 19 original + 8 word game tools + 3 tic-tac-toe tools
      assert length(Registry.all()) == 30
    end
  end

  describe "WebSearch tool" do
    test "definition returns valid tool struct" do
      tool = WebSearch.definition()
      assert tool.id == :web_search
      assert tool.name == "Web Search"
      assert tool.parameters["required"] == ["query"]
    end

    test "rejects missing query parameter" do
      {:error, msg} = WebSearch.execute(%{})
      assert msg =~ "Missing required parameter: query"
    end

    test "rejects empty args map" do
      {:error, msg} = WebSearch.execute(%{"other" => "stuff"})
      assert msg =~ "Missing required parameter: query"
    end

    test "returns error when API key not set" do
      original = System.get_env("BRAVE_SEARCH_API_KEY")
      System.delete_env("BRAVE_SEARCH_API_KEY")

      try do
        {:error, msg} = WebSearch.execute(%{"query" => "test"})
        assert msg =~ "BRAVE_SEARCH_API_KEY not set"
      after
        if original, do: System.put_env("BRAVE_SEARCH_API_KEY", original)
      end
    end
  end

  describe "Whisper tool" do
    setup do
      Whisper.init()
      session_id = "whisper_test_#{:rand.uniform(100_000)}"
      {:ok, session_id: session_id}
    end

    test "definition returns valid tool struct" do
      tool = Whisper.definition()
      assert tool.id == :whisper
      assert tool.parameters["required"] == ["to_role", "message"]
    end

    test "sends whisper and returns confirmation", %{session_id: session_id} do
      {:ok, result} =
        Whisper.execute(%{
          "to_role" => "detective",
          "message" => "The butler did it",
          "_session_id" => session_id,
          "_role_id" => "informant"
        })

      assert result =~ "Whisper sent to detective"
    end

    test "retrieves whispers for recipient role", %{session_id: session_id} do
      Whisper.execute(%{
        "to_role" => "moderator",
        "message" => "Secret info",
        "_session_id" => session_id,
        "_role_id" => "player1"
      })

      whispers = Whisper.get_whispers(session_id, "moderator")
      assert length(whispers) == 1
      assert hd(whispers).message == "Secret info"
      assert hd(whispers).from_role == "player1"
    end

    test "returns empty list for role with no whispers", %{session_id: session_id} do
      assert Whisper.get_whispers(session_id, "nobody") == []
    end

    test "multiple whispers from different senders", %{session_id: session_id} do
      Whisper.execute(%{
        "to_role" => "judge",
        "message" => "First secret",
        "_session_id" => session_id,
        "_role_id" => "player1"
      })

      Whisper.execute(%{
        "to_role" => "judge",
        "message" => "Second secret",
        "_session_id" => session_id,
        "_role_id" => "player2"
      })

      whispers = Whisper.get_whispers(session_id, "judge")
      assert length(whispers) == 2
      messages = Enum.map(whispers, & &1.message)
      assert "First secret" in messages
      assert "Second secret" in messages
    end

    test "whispers are isolated per role", %{session_id: session_id} do
      Whisper.execute(%{
        "to_role" => "alice",
        "message" => "For Alice only",
        "_session_id" => session_id,
        "_role_id" => "sender"
      })

      Whisper.execute(%{
        "to_role" => "bob",
        "message" => "For Bob only",
        "_session_id" => session_id,
        "_role_id" => "sender"
      })

      alice_whispers = Whisper.get_whispers(session_id, "alice")
      bob_whispers = Whisper.get_whispers(session_id, "bob")

      assert length(alice_whispers) == 1
      assert hd(alice_whispers).message == "For Alice only"
      assert length(bob_whispers) == 1
      assert hd(bob_whispers).message == "For Bob only"
    end

    test "formats whispers for context injection", %{session_id: session_id} do
      Whisper.execute(%{
        "to_role" => "detective",
        "message" => "Check the garden",
        "_session_id" => session_id,
        "_role_id" => "witness"
      })

      context = Whisper.format_whispers_for_context(session_id, "detective")

      assert context =~ "PRIVATE MESSAGES"
      assert context =~ "[SECRET from WITNESS]"
      assert context =~ "Check the garden"
    end

    test "returns nil context when no whispers", %{session_id: session_id} do
      assert Whisper.format_whispers_for_context(session_id, "nobody") == nil
    end

    test "clears session whispers", %{session_id: session_id} do
      Whisper.execute(%{
        "to_role" => "target",
        "message" => "Will be cleared",
        "_session_id" => session_id,
        "_role_id" => "sender"
      })

      assert length(Whisper.get_whispers(session_id, "target")) == 1

      Whisper.clear_session(session_id)

      assert Whisper.get_whispers(session_id, "target") == []
    end

    test "clear_all removes all whispers" do
      # Use unique sessions to avoid test interference
      s1 = "clear_all_test_1_#{:rand.uniform(100_000)}"
      s2 = "clear_all_test_2_#{:rand.uniform(100_000)}"

      Whisper.execute(%{
        "to_role" => "a",
        "message" => "msg1",
        "_session_id" => s1,
        "_role_id" => "x"
      })

      Whisper.execute(%{
        "to_role" => "b",
        "message" => "msg2",
        "_session_id" => s2,
        "_role_id" => "y"
      })

      Whisper.clear_all()

      assert Whisper.get_whispers(s1, "a") == []
      assert Whisper.get_whispers(s2, "b") == []
    end

    test "rejects missing parameters" do
      {:error, msg} = Whisper.execute(%{"to_role" => "someone"})
      assert msg =~ "Missing required parameters"
    end

    test "defaults to unknown role when _role_id missing", %{session_id: session_id} do
      {:ok, _} =
        Whisper.execute(%{
          "to_role" => "target",
          "message" => "Anonymous tip",
          "_session_id" => session_id
        })

      whispers = Whisper.get_whispers(session_id, "target")
      assert hd(whispers).from_role == "unknown"
    end
  end
end
