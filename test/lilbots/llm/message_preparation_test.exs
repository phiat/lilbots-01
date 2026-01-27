defmodule Lilbots.LLM.MessagePreparationTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.MessagePreparation

  # ── role/1 ──────────────────────────────────────────────────────────────

  describe "role/1" do
    test "extracts role from atom-keyed map" do
      assert MessagePreparation.role(%{role: "user"}) == "user"
    end

    test "extracts role from string-keyed map" do
      assert MessagePreparation.role(%{"role" => "assistant"}) == "assistant"
    end

    test "converts atom role to string" do
      assert MessagePreparation.role(%{role: :system}) == "system"
    end

    test "defaults to user for unknown map" do
      assert MessagePreparation.role(%{}) == "user"
      assert MessagePreparation.role(%{foo: "bar"}) == "user"
    end
  end

  # ── content/1 ───────────────────────────────────────────────────────────

  describe "content/1" do
    test "extracts content from atom-keyed map" do
      assert MessagePreparation.content(%{content: "hello"}) == "hello"
    end

    test "extracts content from string-keyed map" do
      assert MessagePreparation.content(%{"content" => "world"}) == "world"
    end

    test "returns non-string content as-is" do
      list_content = [%{"type" => "text", "text" => "hi"}]
      assert MessagePreparation.content(%{content: list_content}) == list_content
    end

    test "defaults to empty string for unknown map" do
      assert MessagePreparation.content(%{}) == ""
      assert MessagePreparation.content(%{foo: "bar"}) == ""
    end
  end

  # ── extract_system/1 ────────────────────────────────────────────────────

  describe "extract_system/1" do
    test "extracts single system message" do
      messages = [
        %{role: "system", content: "Be helpful."},
        %{role: "user", content: "Hi"}
      ]

      {system, others} = MessagePreparation.extract_system(messages)
      assert system == "Be helpful."
      assert length(others) == 1
      assert hd(others).role == "user"
    end

    test "concatenates multiple system messages with double newline" do
      messages = [
        %{role: "system", content: "Be concise."},
        %{role: "system", content: "Be creative."},
        %{role: "user", content: "Hi"}
      ]

      {system, others} = MessagePreparation.extract_system(messages)
      assert system == "Be concise.\n\nBe creative."
      assert length(others) == 1
    end

    test "returns nil when no system messages" do
      messages = [%{role: "user", content: "Hello"}]
      {system, others} = MessagePreparation.extract_system(messages)
      assert system == nil
      assert length(others) == 1
    end

    test "handles string-keyed maps" do
      messages = [
        %{"role" => "system", "content" => "System prompt"},
        %{"role" => "user", "content" => "Hello"}
      ]

      {system, others} = MessagePreparation.extract_system(messages)
      assert system == "System prompt"
      assert length(others) == 1
    end

    test "handles empty message list" do
      {system, others} = MessagePreparation.extract_system([])
      assert system == nil
      assert others == []
    end

    test "extracts system messages scattered among other messages" do
      messages = [
        %{role: "system", content: "First rule."},
        %{role: "user", content: "Hi"},
        %{role: "system", content: "Second rule."},
        %{role: "assistant", content: "Hello"}
      ]

      {system, others} = MessagePreparation.extract_system(messages)
      assert system == "First rule.\n\nSecond rule."
      assert length(others) == 2
      assert Enum.map(others, &MessagePreparation.role/1) == ["user", "assistant"]
    end
  end

  # ── enforce_alternating/2 ───────────────────────────────────────────────

  describe "enforce_alternating/2" do
    # Simple merge that joins string content with " | "
    defp simple_merge(a, b) do
      %{"role" => a["role"], "content" => a["content"] <> " | " <> b["content"]}
    end

    test "returns empty list for empty input" do
      assert MessagePreparation.enforce_alternating([], &simple_merge/2) == []
    end

    test "preserves single message" do
      msgs = [%{"role" => "user", "content" => "hi"}]
      assert MessagePreparation.enforce_alternating(msgs, &simple_merge/2) == msgs
    end

    test "preserves already-alternating messages" do
      msgs = [
        %{"role" => "user", "content" => "Hi"},
        %{"role" => "assistant", "content" => "Hello"},
        %{"role" => "user", "content" => "Bye"}
      ]

      result = MessagePreparation.enforce_alternating(msgs, &simple_merge/2)
      assert result == msgs
    end

    test "merges consecutive same-role messages" do
      msgs = [
        %{"role" => "user", "content" => "a"},
        %{"role" => "user", "content" => "b"},
        %{"role" => "assistant", "content" => "c"}
      ]

      result = MessagePreparation.enforce_alternating(msgs, &simple_merge/2)
      assert length(result) == 2
      assert hd(result) == %{"role" => "user", "content" => "a | b"}
      assert List.last(result) == %{"role" => "assistant", "content" => "c"}
    end

    test "merges three consecutive same-role messages" do
      msgs = [
        %{"role" => "user", "content" => "a"},
        %{"role" => "user", "content" => "b"},
        %{"role" => "user", "content" => "c"}
      ]

      result = MessagePreparation.enforce_alternating(msgs, &simple_merge/2)
      assert length(result) == 1
      assert hd(result) == %{"role" => "user", "content" => "a | b | c"}
    end

    test "merges multiple groups of consecutive same-role messages" do
      msgs = [
        %{"role" => "user", "content" => "u1"},
        %{"role" => "user", "content" => "u2"},
        %{"role" => "assistant", "content" => "a1"},
        %{"role" => "assistant", "content" => "a2"},
        %{"role" => "user", "content" => "u3"}
      ]

      result = MessagePreparation.enforce_alternating(msgs, &simple_merge/2)
      assert length(result) == 3
      assert Enum.at(result, 0)["content"] == "u1 | u2"
      assert Enum.at(result, 1)["content"] == "a1 | a2"
      assert Enum.at(result, 2)["content"] == "u3"
    end

    test "uses provider-specific merge function" do
      # Simulate Gemini-style parts merging
      gemini_merge = fn a, b ->
        %{"role" => a["role"], "parts" => (a["parts"] || []) ++ (b["parts"] || [])}
      end

      msgs = [
        %{"role" => "user", "parts" => [%{"text" => "hi"}]},
        %{"role" => "user", "parts" => [%{"text" => "there"}]}
      ]

      [merged] = MessagePreparation.enforce_alternating(msgs, gemini_merge)
      assert merged["role"] == "user"
      assert merged["parts"] == [%{"text" => "hi"}, %{"text" => "there"}]
    end
  end
end
