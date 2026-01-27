defmodule Lilbots.LLM.SSEParserGeminiTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.SSEParserGemini

  describe "parse/2 — text events" do
    test "parses a text delta event" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hello\"}],\"role\":\"model\"}}]}\n\n"

      {events, _buf} = SSEParserGemini.parse(chunk)
      assert [{:text, "Hello"}] = events
    end

    test "parses multiple text deltas in one chunk" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hi\"}],\"role\":\"model\"}}]}\n\n" <>
          "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\" there\"}],\"role\":\"model\"}}]}\n\n"

      {events, buf} = SSEParserGemini.parse(chunk)
      assert [{:text, "Hi"}, {:text, " there"}] = events
      assert buf == ""
    end
  end

  describe "parse/2 — usage and finish events" do
    test "parses usage metadata" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"!\"}],\"role\":\"model\"},\"finishReason\":\"STOP\"}],\"usageMetadata\":{\"promptTokenCount\":10,\"candidatesTokenCount\":5,\"totalTokenCount\":15}}\n\n"

      {events, _buf} = SSEParserGemini.parse(chunk)
      assert {:text, "!"} in events
      assert {:usage, 10, 5} in events
      assert :done in events
    end

    test "parses finishReason STOP as :done" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"\"}],\"role\":\"model\"},\"finishReason\":\"STOP\"}]}\n\n"

      {events, _buf} = SSEParserGemini.parse(chunk)
      assert :done in events
    end

    test "parses finishReason MAX_TOKENS as :done" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"end\"}],\"role\":\"model\"},\"finishReason\":\"MAX_TOKENS\"}]}\n\n"

      {events, _buf} = SSEParserGemini.parse(chunk)
      assert :done in events
    end
  end

  describe "parse/2 — function call events" do
    test "parses a function call response" do
      chunk =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"functionCall\":{\"name\":\"calculator\",\"args\":{\"expression\":\"2+2\"}}}],\"role\":\"model\"},\"finishReason\":\"STOP\"}]}\n\n"

      {events, _buf} = SSEParserGemini.parse(chunk)
      assert {:function_call, "calculator", %{"expression" => "2+2"}} in events
      assert :done in events
    end
  end

  describe "parse/2 — buffer handling" do
    test "carries partial data forward" do
      partial = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":"
      {events, buf} = SSEParserGemini.parse(partial)
      assert events == []
      assert buf == partial
    end

    test "completes a partial buffer with next chunk" do
      partial = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":"
      rest = "\"world\"}],\"role\":\"model\"}}]}\n\n"

      {events, buf} = SSEParserGemini.parse(rest, partial)
      assert [{:text, "world"}] = events
      assert buf == ""
    end

    test "accumulates across three chunks" do
      c1 = "data: {\"candidates\":"
      c2 = "[{\"content\":{\"parts\":[{\"text\":"
      c3 = "\"split\"}],\"role\":\"model\"}}]}\n\n"

      {e1, b1} = SSEParserGemini.parse(c1)
      assert e1 == []

      {e2, b2} = SSEParserGemini.parse(c2, b1)
      assert e2 == []

      {e3, b3} = SSEParserGemini.parse(c3, b2)
      assert [{:text, "split"}] = e3
      assert b3 == ""
    end

    test "skips empty segments" do
      chunk = "\n\n"
      {events, _buf} = SSEParserGemini.parse(chunk)
      assert events == []
    end
  end

  describe "parse/2 — full stream simulation" do
    test "parses a realistic stream sequence" do
      stream =
        "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hello\"}],\"role\":\"model\"}}]}\n\n" <>
          "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\" world\"}],\"role\":\"model\"}}]}\n\n" <>
          "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"!\"}],\"role\":\"model\"},\"finishReason\":\"STOP\"}],\"usageMetadata\":{\"promptTokenCount\":8,\"candidatesTokenCount\":3,\"totalTokenCount\":11}}\n\n"

      {events, buf} = SSEParserGemini.parse(stream)
      assert buf == ""

      text_events = Enum.filter(events, &match?({:text, _}, &1))
      assert length(text_events) == 3
      assert {:text, "Hello"} in events
      assert {:text, " world"} in events
      assert {:text, "!"} in events
      assert {:usage, 8, 3} in events
      assert :done in events
    end
  end
end
