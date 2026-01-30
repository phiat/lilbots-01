defmodule Lilbots.LLM.Behaviour do
  @moduledoc """
  Behaviour definition for LLM clients.

  This allows for easy mocking in tests while keeping the real implementation
  in production.
  """

  @type model :: String.t()
  @type message :: %{role: String.t(), content: String.t()}
  @type metrics :: %{
          provider: String.t(),
          model: String.t(),
          duration_ms: non_neg_integer(),
          prompt_tokens: non_neg_integer(),
          completion_tokens: non_neg_integer(),
          total_tokens: non_neg_integer(),
          tokens_per_second: float()
        }

  @callback chat(model(), [message()], keyword()) ::
              {:ok, String.t(), metrics()} | {:error, term()}

  @doc """
  Stream a chat completion, sending tokens to the receiver pid as messages.

  Messages sent to receiver_pid:
    - `{:llm_stream_start, ref}` — stream is beginning
    - `{:llm_token, ref, text}` — a content token
    - `{:llm_done, ref, full_text, metrics}` — stream complete
    - `{:llm_error, ref, reason}` — stream failed

  Returns `:ok` immediately (non-blocking). The ref correlates messages to the request.
  """
  @callback chat_stream(model(), [message()], keyword(), pid()) ::
              :ok | {:error, term()}

  @doc """
  Checks whether the web_search tool usage limit has been reached.

  Used by all LLM providers to decide whether to filter out the web_search
  tool from the request body before making API calls.
  """
  @spec web_search_limit_reached?(keyword(), [String.t()]) :: boolean()
  def web_search_limit_reached?(tool_context, tools_used) do
    ws_max = Keyword.get(tool_context, :web_search_max_uses, 0)
    ws_used = Enum.count(tools_used, &(&1 == "web_search"))
    ws_max > 0 and ws_used >= ws_max
  end

  @max_consecutive_failures 2

  @doc """
  Check if a tool should be disabled due to consecutive failures.

  Analyzes tool results to find tools that have failed consecutively
  (at least #{@max_consecutive_failures} times in a row at the end of
  the results list). Returns a list of tool names to disable.

  This prevents agents from getting stuck in loops retrying failing tools.
  """
  @spec tools_to_disable([{String.t(), :ok | :error}]) :: [String.t()]
  def tools_to_disable(tool_results) do
    # Group consecutive failures per tool from the end of the results list
    # We track the most recent consecutive failures for each tool
    tool_results
    |> Enum.reverse()
    |> count_consecutive_failures()
    |> Enum.filter(fn {_tool, count} -> count >= @max_consecutive_failures end)
    |> Enum.map(fn {tool, _count} -> tool end)
  end

  defp count_consecutive_failures(reversed_results) do
    # Track consecutive failures per tool
    # Once we see a success for a tool, stop counting failures for it
    {counts, _seen_success} =
      Enum.reduce(reversed_results, {%{}, MapSet.new()}, fn {tool, status}, {counts, seen_ok} ->
        cond do
          MapSet.member?(seen_ok, tool) ->
            # Already saw a success for this tool, don't count more failures
            {counts, seen_ok}

          status == :ok ->
            # Success breaks the consecutive failure streak
            {counts, MapSet.put(seen_ok, tool)}

          status == :error ->
            # Count consecutive failure
            {Map.update(counts, tool, 1, &(&1 + 1)), seen_ok}
        end
      end)

    Map.to_list(counts)
  end

  @doc """
  Extract success/failure status from tool results.

  Tool results containing "Error:" prefix are considered failures.
  Returns list of {tool_name, :ok | :error} tuples.
  """
  @spec extract_tool_statuses([String.t()], [map()]) :: [{String.t(), :ok | :error}]
  def extract_tool_statuses(tool_names, tool_results) do
    Enum.zip(tool_names, tool_results)
    |> Enum.map(fn {name, result} ->
      content = result[:content] || result["content"] || ""

      status =
        if String.starts_with?(content, "Error:") do
          :error
        else
          :ok
        end

      {name, status}
    end)
  end
end
