defmodule Lilbots.LLM.AnthropicTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.Anthropic
  alias Lilbots.Tools.Tool

  # ── prepare_messages/1 ──────────────────────────────────────────────────

  describe "prepare_messages/1" do
    test "extracts system message as top-level field" do
      messages = [
        %{role: "system", content: "You are helpful."},
        %{role: "user", content: "Hello"}
      ]

      {system, api_msgs} = Anthropic.prepare_messages(messages)
      assert system == "You are helpful."
      assert length(api_msgs) == 1
      assert hd(api_msgs)["role"] == "user"
      assert hd(api_msgs)["content"] == "Hello"
    end

    test "concatenates multiple system messages" do
      messages = [
        %{role: "system", content: "Be concise."},
        %{role: "system", content: "Be creative."},
        %{role: "user", content: "Hi"}
      ]

      {system, api_msgs} = Anthropic.prepare_messages(messages)
      assert system == "Be concise.\n\nBe creative."
      assert length(api_msgs) == 1
    end

    test "returns nil system when no system messages" do
      messages = [
        %{role: "user", content: "Hello"}
      ]

      {system, _api_msgs} = Anthropic.prepare_messages(messages)
      assert system == nil
    end

    test "handles string-keyed message maps" do
      messages = [
        %{"role" => "system", "content" => "System prompt"},
        %{"role" => "user", "content" => "Hello"}
      ]

      {system, api_msgs} = Anthropic.prepare_messages(messages)
      assert system == "System prompt"
      assert length(api_msgs) == 1
    end

    test "merges consecutive same-role messages" do
      messages = [
        %{role: "user", content: "Hi"},
        %{role: "user", content: "How are you?"},
        %{role: "assistant", content: "Good"},
        %{role: "assistant", content: "Thanks for asking"}
      ]

      {_system, api_msgs} = Anthropic.prepare_messages(messages)
      assert length(api_msgs) == 2
      assert Enum.at(api_msgs, 0)["role"] == "user"
      assert Enum.at(api_msgs, 0)["content"] == "Hi\n\nHow are you?"
      assert Enum.at(api_msgs, 1)["role"] == "assistant"
      assert Enum.at(api_msgs, 1)["content"] == "Good\n\nThanks for asking"
    end

    test "preserves alternating messages as-is" do
      messages = [
        %{role: "user", content: "Hi"},
        %{role: "assistant", content: "Hello"},
        %{role: "user", content: "Bye"}
      ]

      {_system, api_msgs} = Anthropic.prepare_messages(messages)
      assert length(api_msgs) == 3
      assert Enum.at(api_msgs, 0)["content"] == "Hi"
      assert Enum.at(api_msgs, 1)["content"] == "Hello"
      assert Enum.at(api_msgs, 2)["content"] == "Bye"
    end

    test "converts tool role to user with tool_result content block" do
      messages = [
        %{role: "user", content: "Calculate 2+2"},
        %{role: "assistant", content: "Let me calculate that."},
        %{role: "tool", tool_call_id: "call_123", content: "4"}
      ]

      {_system, api_msgs} = Anthropic.prepare_messages(messages)

      tool_msg = List.last(api_msgs)
      assert tool_msg["role"] == "user"
      assert is_list(tool_msg["content"])

      [block] = tool_msg["content"]
      assert block["type"] == "tool_result"
      assert block["tool_use_id"] == "call_123"
      assert block["content"] == "4"
    end

    test "handles string-keyed tool messages" do
      messages = [
        %{"role" => "user", "content" => "Query"},
        %{"role" => "assistant", "content" => "Searching..."},
        %{"role" => "tool", "tool_call_id" => "call_456", "content" => "Found it"}
      ]

      {_system, api_msgs} = Anthropic.prepare_messages(messages)

      tool_msg = List.last(api_msgs)
      assert tool_msg["role"] == "user"
      [block] = tool_msg["content"]
      assert block["tool_use_id"] == "call_456"
      assert block["content"] == "Found it"
    end
  end

  # ── to_anthropic_tools/1 ──────────────────────────────────────────────

  describe "to_anthropic_tools/1" do
    test "converts Tool structs to Anthropic format" do
      tools = [
        %Tool{
          id: :calculator,
          name: "Calculator",
          description: "Perform math calculations",
          parameters: %{
            "type" => "object",
            "properties" => %{
              "expression" => %{"type" => "string", "description" => "Math expression"}
            },
            "required" => ["expression"]
          },
          execute: fn _args -> {:ok, "42"} end
        }
      ]

      [tool_def] = Anthropic.to_anthropic_tools(tools)

      assert tool_def["name"] == "calculator"
      assert tool_def["description"] == "Perform math calculations"
      assert tool_def["input_schema"]["type"] == "object"
      assert tool_def["input_schema"]["properties"]["expression"]["type"] == "string"

      # Must NOT have OpenAI-style wrapping
      refute Map.has_key?(tool_def, "type")
      refute Map.has_key?(tool_def, "function")
    end

    test "converts multiple tools" do
      tools = [
        %Tool{
          id: :tool_a,
          name: "A",
          description: "Tool A",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _ -> {:ok, ""} end
        },
        %Tool{
          id: :tool_b,
          name: "B",
          description: "Tool B",
          parameters: %{"type" => "object", "properties" => %{}},
          execute: fn _ -> {:ok, ""} end
        }
      ]

      defs = Anthropic.to_anthropic_tools(tools)
      assert length(defs) == 2
      assert Enum.at(defs, 0)["name"] == "tool_a"
      assert Enum.at(defs, 1)["name"] == "tool_b"
    end
  end

  # ── tool_use_to_openai_call/1 ──────────────────────────────────────────

  describe "tool_use_to_openai_call/1" do
    test "converts Anthropic tool_use block to OpenAI executor format" do
      block = %{
        "type" => "tool_use",
        "id" => "toolu_abc123",
        "name" => "web_search",
        "input" => %{"query" => "elixir"}
      }

      call = Anthropic.tool_use_to_openai_call(block)

      assert call["id"] == "toolu_abc123"
      assert call["function"]["name"] == "web_search"
      # arguments is JSON-encoded
      assert {:ok, decoded} = Jason.decode(call["function"]["arguments"])
      assert decoded["query"] == "elixir"
    end

    test "handles empty input" do
      block = %{
        "type" => "tool_use",
        "id" => "toolu_xyz",
        "name" => "dice",
        "input" => %{}
      }

      call = Anthropic.tool_use_to_openai_call(block)
      assert call["function"]["arguments"] == "{}"
    end

    test "handles nil input" do
      block = %{
        "type" => "tool_use",
        "id" => "toolu_nil",
        "name" => "dice",
        "input" => nil
      }

      call = Anthropic.tool_use_to_openai_call(block)
      assert call["function"]["arguments"] == "{}"
    end
  end
end
