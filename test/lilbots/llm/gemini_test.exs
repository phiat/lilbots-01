defmodule Lilbots.LLM.GeminiTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.Gemini
  alias Lilbots.Tools.Tool

  # ── prepare_messages/1 ──────────────────────────────────────────────────

  describe "prepare_messages/1" do
    test "extracts system message as top-level field" do
      messages = [
        %{role: "system", content: "You are helpful."},
        %{role: "user", content: "Hello"}
      ]

      {system, api_contents} = Gemini.prepare_messages(messages)
      assert system == "You are helpful."
      assert length(api_contents) == 1
      assert hd(api_contents)["role"] == "user"
      assert hd(api_contents)["parts"] == [%{"text" => "Hello"}]
    end

    test "concatenates multiple system messages" do
      messages = [
        %{role: "system", content: "Be concise."},
        %{role: "system", content: "Be creative."},
        %{role: "user", content: "Hi"}
      ]

      {system, api_contents} = Gemini.prepare_messages(messages)
      assert system == "Be concise.\n\nBe creative."
      assert length(api_contents) == 1
    end

    test "returns nil system when no system messages" do
      messages = [%{role: "user", content: "Hello"}]
      {system, _api_contents} = Gemini.prepare_messages(messages)
      assert system == nil
    end

    test "maps assistant role to model" do
      messages = [
        %{role: "user", content: "Hi"},
        %{role: "assistant", content: "Hello!"},
        %{role: "user", content: "Bye"}
      ]

      {_system, api_contents} = Gemini.prepare_messages(messages)
      assert Enum.at(api_contents, 0)["role"] == "user"
      assert Enum.at(api_contents, 1)["role"] == "model"
      assert Enum.at(api_contents, 2)["role"] == "user"
    end

    test "handles string-keyed message maps" do
      messages = [
        %{"role" => "system", "content" => "System prompt"},
        %{"role" => "user", "content" => "Hello"}
      ]

      {system, api_contents} = Gemini.prepare_messages(messages)
      assert system == "System prompt"
      assert length(api_contents) == 1
    end

    test "merges consecutive same-role messages" do
      messages = [
        %{role: "user", content: "Hi"},
        %{role: "user", content: "How are you?"},
        %{role: "assistant", content: "Good"},
        %{role: "assistant", content: "Thanks"}
      ]

      {_system, api_contents} = Gemini.prepare_messages(messages)
      assert length(api_contents) == 2
      assert Enum.at(api_contents, 0)["role"] == "user"
      # Merged messages should have combined parts
      assert length(Enum.at(api_contents, 0)["parts"]) == 2
      assert Enum.at(api_contents, 1)["role"] == "model"
    end

    test "converts tool role to user with functionResponse" do
      messages = [
        %{role: "user", content: "Calculate 2+2"},
        %{role: "assistant", content: "Let me calculate that."},
        %{role: "tool", tool_call_id: "calculator", content: "4"}
      ]

      {_system, api_contents} = Gemini.prepare_messages(messages)

      tool_msg = List.last(api_contents)
      assert tool_msg["role"] == "user"
      assert is_list(tool_msg["parts"])

      [part] = tool_msg["parts"]
      assert part["functionResponse"]["name"] == "calculator"
      assert part["functionResponse"]["response"]["result"] == "4"
    end
  end

  # ── to_gemini_tools/1 ────────────────────────────────────────────────

  describe "to_gemini_tools/1" do
    test "converts Tool structs to Gemini function declarations" do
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

      [tool_def] = Gemini.to_gemini_tools(tools)

      assert tool_def.name == "calculator"
      assert tool_def.description == "Perform math calculations"
      assert tool_def.parameters["type"] == "object"
      assert tool_def.parameters["properties"]["expression"]["type"] == "string"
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

      defs = Gemini.to_gemini_tools(tools)
      assert length(defs) == 2
      assert Enum.at(defs, 0).name == "tool_a"
      assert Enum.at(defs, 1).name == "tool_b"
    end
  end

  # ── function_call_to_openai/1 ──────────────────────────────────────────

  describe "function_call_to_openai/1" do
    test "converts Gemini function call to OpenAI executor format" do
      part = %{
        "functionCall" => %{
          "name" => "web_search",
          "args" => %{"query" => "elixir"}
        }
      }

      call = Gemini.function_call_to_openai(part)

      assert is_binary(call["id"])
      assert call["function"]["name"] == "web_search"
      assert {:ok, decoded} = Jason.decode(call["function"]["arguments"])
      assert decoded["query"] == "elixir"
    end

    test "handles empty args" do
      part = %{
        "functionCall" => %{
          "name" => "dice",
          "args" => %{}
        }
      }

      call = Gemini.function_call_to_openai(part)
      assert call["function"]["arguments"] == "{}"
    end

    test "handles nil args" do
      part = %{
        "functionCall" => %{
          "name" => "coin_flip",
          "args" => nil
        }
      }

      call = Gemini.function_call_to_openai(part)
      assert call["function"]["arguments"] == "{}"
    end
  end
end
