defmodule Lilbots.LLM.SSEParserAnthropic do
  @moduledoc """
  Pure functional parser for Anthropic Server-Sent Events (SSE).

  Anthropic uses `event: type\\ndata: json` pairs (differs from OpenAI's `data:` only format).
  Handles TCP fragmentation via buffer carry-forward.

  ## Event types handled

    - `message_start` -> `{:input_tokens, n}`
    - `content_block_delta` with `text_delta` -> `{:text, token}`
    - `content_block_delta` with `input_json_delta` -> `{:tool_json, partial}`
    - `content_block_start` with `tool_use` -> `{:tool_use_start, id, name}`
    - `content_block_stop` -> `:block_stop`
    - `message_delta` -> `{:output_tokens, n}` and/or `{:stop_reason, reason}`
    - `message_stop` -> `:done`
  """

  @type event ::
          {:text, String.t()}
          | {:input_tokens, non_neg_integer()}
          | {:output_tokens, non_neg_integer()}
          | {:stop_reason, String.t()}
          | {:tool_use_start, String.t(), String.t()}
          | {:tool_json, String.t()}
          | :block_stop
          | :done
          | :skip

  @doc """
  Parse an SSE chunk, returning `{events, remaining_buffer}`.

  Concatenates `chunk` onto `buffer`, splits on double-newlines to find
  complete SSE event blocks, and returns any trailing incomplete data as
  the new buffer.
  """
  @spec parse(binary(), binary()) :: {[event()], binary()}
  def parse(chunk, buffer \\ "") do
    combined = buffer <> chunk

    # SSE events are separated by double newlines
    segments = String.split(combined, ~r/\n\n/)

    {complete_segments, [remainder]} = Enum.split(segments, -1)

    events =
      complete_segments
      |> Enum.flat_map(&parse_event_block/1)
      |> Enum.reject(&(&1 == :skip))

    {events, remainder}
  end

  # Parse a single SSE event block which contains "event: type\ndata: json"
  defp parse_event_block(segment) do
    segment = String.trim(segment)

    if segment == "" do
      [:skip]
    else
      lines = String.split(segment, "\n")
      event_type = extract_field(lines, "event")
      data_str = extract_field(lines, "data")

      parse_typed_event(event_type, data_str)
    end
  end

  # Extract a field value from SSE lines (e.g., "event: message_start" -> "message_start")
  defp extract_field(lines, field) do
    prefix = "#{field}:"

    Enum.find_value(lines, fn line ->
      trimmed = String.trim(line)

      cond do
        String.starts_with?(trimmed, "#{prefix} ") ->
          String.trim_leading(trimmed, "#{prefix} ")

        String.starts_with?(trimmed, prefix) ->
          String.trim_leading(trimmed, prefix)

        true ->
          nil
      end
    end)
  end

  defp parse_typed_event(nil, nil), do: [:skip]
  defp parse_typed_event("ping", _), do: [:skip]

  defp parse_typed_event("message_start", data_str) do
    case Jason.decode(data_str || "") do
      {:ok, %{"message" => %{"usage" => %{"input_tokens" => n}}}} ->
        [{:input_tokens, n}]

      _ ->
        [:skip]
    end
  end

  defp parse_typed_event("content_block_start", data_str) do
    case Jason.decode(data_str || "") do
      {:ok, %{"content_block" => %{"type" => "tool_use", "id" => id, "name" => name}}} ->
        [{:tool_use_start, id, name}]

      _ ->
        [:skip]
    end
  end

  defp parse_typed_event("content_block_delta", data_str) do
    case Jason.decode(data_str || "") do
      {:ok, %{"delta" => %{"type" => "text_delta", "text" => text}}} ->
        [{:text, text}]

      {:ok, %{"delta" => %{"type" => "input_json_delta", "partial_json" => json}}} ->
        [{:tool_json, json}]

      _ ->
        [:skip]
    end
  end

  defp parse_typed_event("content_block_stop", _data_str) do
    [:block_stop]
  end

  defp parse_typed_event("message_delta", data_str) do
    case Jason.decode(data_str || "") do
      {:ok, payload} ->
        events = []

        events =
          case get_in(payload, ["usage", "output_tokens"]) do
            nil -> events
            n -> [{:output_tokens, n} | events]
          end

        events =
          case get_in(payload, ["delta", "stop_reason"]) do
            nil -> events
            reason -> [{:stop_reason, reason} | events]
          end

        if events == [], do: [:skip], else: events

      _ ->
        [:skip]
    end
  end

  defp parse_typed_event("message_stop", _data_str) do
    [:done]
  end

  defp parse_typed_event(_unknown, _data_str) do
    [:skip]
  end
end
