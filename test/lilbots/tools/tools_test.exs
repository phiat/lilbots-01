defmodule Lilbots.Tools.ToolsTest do
  use ExUnit.Case, async: true

  alias Lilbots.Tools.{Tool, Registry, Executor, WebSearch, Memory, Dice}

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
  end
end
