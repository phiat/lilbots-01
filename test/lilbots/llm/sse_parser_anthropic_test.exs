defmodule Lilbots.LLM.SSEParserAnthropicTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.SSEParserAnthropic

  describe "parse/2 — text events" do
    test "parses a text delta event" do
      chunk = """
      event: content_block_delta\r
      data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}\n
      """

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [{:text, "Hello"}] = events
    end

    test "parses multiple text deltas in one chunk" do
      chunk =
        "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"Hi\"}}\n\n" <>
          "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\" there\"}}\n\n"

      {events, buf} = SSEParserAnthropic.parse(chunk)
      assert [{:text, "Hi"}, {:text, " there"}] = events
      assert buf == ""
    end
  end

  describe "parse/2 — token count events" do
    test "parses message_start with input_tokens" do
      chunk =
        "event: message_start\ndata: {\"type\":\"message_start\",\"message\":{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"content\":[],\"usage\":{\"input_tokens\":25,\"output_tokens\":1}}}\n\n"

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [{:input_tokens, 25}] = events
    end

    test "parses message_delta with output_tokens and stop_reason" do
      chunk =
        "event: message_delta\ndata: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\"},\"usage\":{\"output_tokens\":42}}\n\n"

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert {:output_tokens, 42} in events
      assert {:stop_reason, "end_turn"} in events
    end
  end

  describe "parse/2 — lifecycle events" do
    test "parses message_stop as :done" do
      chunk = "event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n"
      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [:done] = events
    end

    test "skips ping events" do
      chunk = "event: ping\ndata: {\"type\":\"ping\"}\n\n"
      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert events == []
    end

    test "parses content_block_stop as :block_stop" do
      chunk = "event: content_block_stop\ndata: {\"type\":\"content_block_stop\",\"index\":0}\n\n"
      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [:block_stop] = events
    end
  end

  describe "parse/2 — tool use events" do
    test "parses content_block_start with tool_use" do
      chunk =
        "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":1,\"content_block\":{\"type\":\"tool_use\",\"id\":\"toolu_123\",\"name\":\"calculator\",\"input\":{}}}\n\n"

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [{:tool_use_start, "toolu_123", "calculator"}] = events
    end

    test "parses input_json_delta" do
      chunk =
        "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":1,\"delta\":{\"type\":\"input_json_delta\",\"partial_json\":\"{\\\"expr\"}}\n\n"

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert [{:tool_json, "{\"expr"}] = events
    end

    test "skips content_block_start for text blocks" do
      chunk =
        "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n"

      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert events == []
    end
  end

  describe "parse/2 — buffer handling" do
    test "carries partial data forward" do
      partial = "event: content_block_delta\ndata: {\"type\":\"content_block_del"
      {events, buf} = SSEParserAnthropic.parse(partial)
      assert events == []
      assert buf == partial
    end

    test "completes a partial buffer with next chunk" do
      partial = "event: content_block_delta\ndata: {\"type\":\"content_block_delt"

      rest =
        "a\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"world\"}}\n\n"

      {events, buf} = SSEParserAnthropic.parse(rest, partial)
      assert [{:text, "world"}] = events
      assert buf == ""
    end

    test "accumulates across three chunks" do
      c1 = "event: content_block_delta\n"
      c2 = "data: {\"type\":\"content_block_delta\",\"index\":0,"
      c3 = "\"delta\":{\"type\":\"text_delta\",\"text\":\"split\"}}\n\n"

      {e1, b1} = SSEParserAnthropic.parse(c1)
      assert e1 == []

      {e2, b2} = SSEParserAnthropic.parse(c2, b1)
      assert e2 == []

      {e3, b3} = SSEParserAnthropic.parse(c3, b2)
      assert [{:text, "split"}] = e3
      assert b3 == ""
    end

    test "skips empty segments" do
      chunk = "\n\n"
      {events, _buf} = SSEParserAnthropic.parse(chunk)
      assert events == []
    end
  end

  describe "parse/2 — full stream simulation" do
    test "parses a realistic stream sequence" do
      stream =
        "event: message_start\ndata: {\"type\":\"message_start\",\"message\":{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"content\":[],\"usage\":{\"input_tokens\":10,\"output_tokens\":1}}}\n\n" <>
          "event: content_block_start\ndata: {\"type\":\"content_block_start\",\"index\":0,\"content_block\":{\"type\":\"text\",\"text\":\"\"}}\n\n" <>
          "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"Hi\"}}\n\n" <>
          "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"!\"}}\n\n" <>
          "event: content_block_stop\ndata: {\"type\":\"content_block_stop\",\"index\":0}\n\n" <>
          "event: message_delta\ndata: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\"},\"usage\":{\"output_tokens\":5}}\n\n" <>
          "event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n"

      {events, buf} = SSEParserAnthropic.parse(stream)
      assert buf == ""

      assert [{:input_tokens, 10}, {:text, "Hi"}, {:text, "!"}, :block_stop | rest] = events
      assert {:output_tokens, 5} in rest
      assert {:stop_reason, "end_turn"} in rest
      assert :done in rest
    end
  end
end
