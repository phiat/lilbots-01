defmodule Lilbots.LLM.SSEParserTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.SSEParser

  describe "parse/2" do
    test "parses a complete text event" do
      chunk = ~s(data: {"choices":[{"delta":{"content":"hello"}}]}\n\n)
      assert {[{:text, "hello"}], ""} = SSEParser.parse(chunk)
    end

    test "parses the [DONE] marker" do
      chunk = "data: [DONE]\n\n"
      assert {[:done], ""} = SSEParser.parse(chunk)
    end

    test "handles partial buffer carry-forward" do
      partial = ~s(data: {"choices":[{"del)
      assert {[], ^partial} = SSEParser.parse(partial)
    end

    test "completes a partial buffer with next chunk" do
      partial = ~s(data: {"choices":[{"delta":{"con)
      rest = ~s(tent":"world"}}]}\n\n)

      {events, buffer} = SSEParser.parse(rest, partial)
      assert [{:text, "world"}] = events
      assert buffer == ""
    end

    test "parses multiple events in a single chunk" do
      chunk =
        ~s(data: {"choices":[{"delta":{"content":"a"}}]}\n\n) <>
          ~s(data: {"choices":[{"delta":{"content":"b"}}]}\n\n)

      assert {[{:text, "a"}, {:text, "b"}], ""} = SSEParser.parse(chunk)
    end

    test "parses multiple events with DONE at end" do
      chunk =
        ~s(data: {"choices":[{"delta":{"content":"x"}}]}\n\n) <>
          "data: [DONE]\n\n"

      assert {[{:text, "x"}, :done], ""} = SSEParser.parse(chunk)
    end

    test "skips empty delta content" do
      chunk = ~s(data: {"choices":[{"delta":{}}]}\n\n)
      assert {[], ""} = SSEParser.parse(chunk)
    end

    test "skips empty string content" do
      chunk = ~s(data: {"choices":[{"delta":{"content":""}}]}\n\n)
      assert {[], ""} = SSEParser.parse(chunk)
    end

    test "skips malformed JSON" do
      chunk = "data: {not valid json}\n\n"
      assert {[], ""} = SSEParser.parse(chunk)
    end

    test "skips empty segments" do
      chunk = "\n\n"
      assert {[], ""} = SSEParser.parse(chunk)
    end

    test "handles data: without space" do
      chunk = ~s(data:{"choices":[{"delta":{"content":"tight"}}]}\n\n)
      assert {[{:text, "tight"}], ""} = SSEParser.parse(chunk)
    end

    test "handles trailing partial after complete events" do
      chunk =
        ~s(data: {"choices":[{"delta":{"content":"done"}}]}\n\n) <>
          ~s(data: {"choices":[{"del)

      {events, buffer} = SSEParser.parse(chunk)
      assert [{:text, "done"}] = events
      assert buffer =~ "data:"
    end

    test "accumulates across three chunks" do
      chunk1 = ~s(data: {"cho)
      chunk2 = ~s(ices":[{"delta":{"co)
      chunk3 = ~s(ntent":"split"}}]}\n\n)

      {events1, buf1} = SSEParser.parse(chunk1)
      assert events1 == []

      {events2, buf2} = SSEParser.parse(chunk2, buf1)
      assert events2 == []

      {events3, buf3} = SSEParser.parse(chunk3, buf2)
      assert [{:text, "split"}] = events3
      assert buf3 == ""
    end
  end

  describe "extract_content/1" do
    test "extracts content from valid payload" do
      payload = %{"choices" => [%{"delta" => %{"content" => "hello"}}]}
      assert "hello" = SSEParser.extract_content(payload)
    end

    test "returns nil for empty delta" do
      payload = %{"choices" => [%{"delta" => %{}}]}
      assert nil == SSEParser.extract_content(payload)
    end
  end

  describe "extract_usage/1" do
    test "extracts usage when present" do
      payload = %{"usage" => %{"prompt_tokens" => 10, "completion_tokens" => 20}}

      assert %{"prompt_tokens" => 10, "completion_tokens" => 20} =
               SSEParser.extract_usage(payload)
    end

    test "returns nil when usage not present" do
      payload = %{"choices" => []}
      assert nil == SSEParser.extract_usage(payload)
    end
  end
end
