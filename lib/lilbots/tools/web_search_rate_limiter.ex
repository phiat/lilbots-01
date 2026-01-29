defmodule Lilbots.Tools.WebSearchRateLimiter do
  @moduledoc """
  Rate limiter for the Brave Search API.

  Serializes all web search HTTP requests through a single GenServer process,
  enforcing a minimum 1-second interval between requests. Concurrent callers
  block via `GenServer.call/3` until their search completes — the GenServer
  mailbox naturally queues them in FIFO order.

  Free-tier limit: 1 request/second, 2000 queries/month.

  Also tracks the total number of web searches performed this session.
  """

  use GenServer

  require Logger

  @brave_url "https://api.search.brave.com/res/v1/web/search"
  @result_count 5
  @min_interval_ms 1_000
  @call_timeout 30_000
  @stats_table :lilbots_web_search_stats

  # --- Public API ---

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Execute a rate-limited web search against the Brave Search API.

  Blocks the caller until the search completes (up to #{@call_timeout}ms).
  """
  def search(query, api_key) do
    GenServer.call(__MODULE__, {:search, query, api_key}, @call_timeout)
  end

  @doc """
  Returns the total number of web searches performed this session.
  """
  def get_search_count do
    case :ets.lookup(@stats_table, :count) do
      [{:count, count}] -> count
      [] -> 0
    end
  end

  @doc """
  Resets the web search counter to zero.
  """
  def reset_count do
    :ets.insert(@stats_table, {:count, 0})
    :ok
  end

  # --- GenServer callbacks ---

  @impl true
  def init(_opts) do
    {:ok, %{last_request_at: 0}}
  end

  @impl true
  def handle_call({:search, query, api_key}, _from, state) do
    now = System.monotonic_time(:millisecond)
    wait = max(0, @min_interval_ms - (now - state.last_request_at))

    if wait > 0 do
      Logger.debug("WebSearchRateLimiter: waiting #{wait}ms before next request")
      Process.sleep(wait)
    end

    result = do_search(query, api_key)

    # Increment search counter on successful searches
    case result do
      {:ok, _} -> :ets.update_counter(@stats_table, :count, 1)
      _ -> :ok
    end

    {:reply, result, %{state | last_request_at: System.monotonic_time(:millisecond)}}
  end

  # --- Private helpers ---

  defp do_search(query, key) do
    headers = [
      {"accept", "application/json"},
      {"x-subscription-token", key}
    ]

    params = [q: query, count: @result_count]

    case Req.get(@brave_url, headers: headers, params: params, receive_timeout: 10_000) do
      {:ok, %{status: 200, body: body}} ->
        parsed = if is_binary(body), do: Jason.decode!(body), else: body
        {:ok, format_brave_response(parsed)}

      {:ok, %{status: 429}} ->
        {:error, "Search rate limited (1 req/sec). Try again shortly."}

      {:ok, %{status: status, body: body}} ->
        {:error, format_api_error(status, body)}

      {:error, reason} ->
        {:error, "Search failed: #{inspect(reason)}"}
    end
  end

  defp format_api_error(status, body) do
    detail = if is_map(body), do: Map.get(body, "message", ""), else: ""
    "Search API returned status #{status}#{if detail != "", do: ": #{detail}"}"
  end

  defp format_brave_response(body) do
    results = get_in(body, ["web", "results"]) || []

    if results == [] do
      "No web results found for this query."
    else
      results
      |> Enum.take(@result_count)
      |> Enum.with_index(1)
      |> Enum.map_join("\n\n", &format_search_result/1)
    end
  end

  defp format_search_result({result, i}) do
    title = Map.get(result, "title", "")
    url = Map.get(result, "url", "")
    desc = Map.get(result, "description", "")
    age = Map.get(result, "page_age", "")

    age_str = if age != "", do: " (#{age})", else: ""
    "#{i}. #{title}#{age_str}\n   #{url}\n   #{desc}"
  end
end
