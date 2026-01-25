defmodule Lilbots.LLM.SSEParser do
  @moduledoc """
  Pure functional parser for Server-Sent Events (SSE) from OpenAI-compatible streaming APIs.

  Handles TCP fragmentation via buffer carry-forward. Each call to `parse/2`
  returns completed events and any remaining partial data to carry into the next call.

  ## SSE Format

  Groq/OpenAI streaming format:
      data: {"choices":[{"delta":{"content":"token"}}]}\n\n
      data: [DONE]\n\n

  Events are separated by double newlines. A single chunk from TCP may contain
  partial lines, complete lines, or multiple events.
  """

  @type event :: {:text, String.t()} | :done | :skip

  @doc """
  Parse an SSE chunk, returning `{events, remaining_buffer}`.

  Concatenates `chunk` onto `buffer`, splits on double-newlines to find complete
  SSE events, and returns any trailing incomplete data as the new buffer.

  ## Examples

      iex> SSEParser.parse("data: {\\"choices\\":[{\\"delta\\":{\\"content\\":\\"hi\\"}}]}\\n\\n")
      {[{:text, "hi"}], ""}

      iex> SSEParser.parse("data: [DONE]\\n\\n")
      {[:done], ""}

      iex> SSEParser.parse("data: {\\"choi")
      {[], "data: {\\"choi"}
  """
  @spec parse(binary(), binary()) :: {[event()], binary()}
  def parse(chunk, buffer \\ "") do
    combined = buffer <> chunk

    # Split on double newlines (event boundaries in SSE)
    # The last segment may be incomplete
    segments = String.split(combined, ~r/\n\n/)

    {complete_segments, [remainder]} = Enum.split(segments, -1)

    events =
      complete_segments
      |> Enum.map(&parse_event/1)
      |> Enum.reject(&(&1 == :skip))

    {events, remainder}
  end

  @doc """
  Extract the content text from a parsed SSE JSON payload.
  Returns nil if no content delta is present.
  """
  @spec extract_content(map()) :: String.t() | nil
  def extract_content(payload) do
    get_in(payload, ["choices", Access.at(0), "delta", "content"])
  end

  @doc """
  Extract usage info from the final chunk (some APIs include it).
  """
  @spec extract_usage(map()) :: map() | nil
  def extract_usage(payload) do
    Map.get(payload, "usage")
  end

  # Parse a single SSE event block (may contain multiple "data:" lines)
  defp parse_event(segment) do
    segment = String.trim(segment)

    cond do
      segment == "" ->
        :skip

      String.starts_with?(segment, "data: [DONE]") ->
        :done

      String.starts_with?(segment, "data:") ->
        # Extract JSON after "data: " or "data:"
        json_str =
          segment
          |> String.replace_prefix("data: ", "")
          |> String.replace_prefix("data:", "")
          |> String.trim()

        case Jason.decode(json_str) do
          {:ok, payload} ->
            case extract_content(payload) do
              nil -> :skip
              "" -> :skip
              text -> {:text, text}
            end

          {:error, _} ->
            :skip
        end

      true ->
        # Ignore non-data lines (comments, event types, etc.)
        :skip
    end
  end
end
