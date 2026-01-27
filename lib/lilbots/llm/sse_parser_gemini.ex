defmodule Lilbots.LLM.SSEParserGemini do
  @moduledoc """
  Pure functional parser for Google Gemini Server-Sent Events (SSE).

  Gemini uses `data: {json}` blocks separated by double newlines when streaming
  with `?alt=sse`. Each JSON payload is a complete `GenerateContentResponse`.

  ## Event types emitted

    - `{:text, token}` — text content delta
    - `{:function_call, name, args}` — model requesting a function call
    - `{:usage, prompt_tokens, candidates_tokens}` — token counts (final chunk)
    - `:done` — stream complete (`finishReason: "STOP"`)
    - `:skip` — no actionable content
  """

  @type event ::
          {:text, String.t()}
          | {:function_call, String.t(), map()}
          | {:usage, non_neg_integer(), non_neg_integer()}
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

    segments = String.split(combined, ~r/\n\n/)
    {complete_segments, [remainder]} = Enum.split(segments, -1)

    events =
      complete_segments
      |> Enum.flat_map(&parse_event/1)
      |> Enum.reject(&(&1 == :skip))

    {events, remainder}
  end

  # Parse a single SSE event block
  defp parse_event(segment) do
    segment = String.trim(segment)

    cond do
      segment == "" ->
        [:skip]

      String.starts_with?(segment, "data:") ->
        json_str =
          segment
          |> String.replace_prefix("data: ", "")
          |> String.replace_prefix("data:", "")
          |> String.trim()

        parse_json_payload(json_str)

      true ->
        [:skip]
    end
  end

  defp parse_json_payload(""), do: [:skip]

  defp parse_json_payload(json_str) do
    case Jason.decode(json_str) do
      {:ok, payload} ->
        extract_events(payload)

      {:error, _} ->
        [:skip]
    end
  end

  defp extract_events(payload) do
    events = []

    # Extract text and function calls from candidates
    parts = get_in(payload, ["candidates", Access.at(0), "content", "parts"]) || []

    events =
      Enum.reduce(parts, events, fn part, acc ->
        cond do
          is_binary(part["text"]) and part["text"] != "" ->
            [{:text, part["text"]} | acc]

          is_map(part["functionCall"]) ->
            name = part["functionCall"]["name"]
            args = part["functionCall"]["args"] || %{}
            [{:function_call, name, args} | acc]

          true ->
            acc
        end
      end)

    # Extract usage metadata (typically only in final chunk)
    events =
      case payload["usageMetadata"] do
        %{"promptTokenCount" => p, "candidatesTokenCount" => c} ->
          [{:usage, p, c} | events]

        _ ->
          events
      end

    # Check for finish reason
    finish = get_in(payload, ["candidates", Access.at(0), "finishReason"])

    events =
      if finish in ["STOP", "MAX_TOKENS"] do
        [:done | events]
      else
        events
      end

    if events == [], do: [:skip], else: Enum.reverse(events)
  end
end
