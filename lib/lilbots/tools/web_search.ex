defmodule Lilbots.Tools.WebSearch do
  @moduledoc """
  Web search tool using Brave Search API.
  Provides real web search capabilities for agents.

  Requires BRAVE_SEARCH_API_KEY environment variable.
  Free tier: 1 request/second, 2000 queries/month.
  """

  alias Lilbots.Tools.Tool
  require Logger

  @brave_url "https://api.search.brave.com/res/v1/web/search"
  @result_count 5

  @doc """
  Returns the web search tool definition.
  """
  def definition do
    Tool.new(%{
      id: :web_search,
      name: "Web Search",
      description:
        "Search the web for current information. Use this when you need up-to-date facts, news, or information not in your training data.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "query" => %{
            "type" => "string",
            "description" => "The search query"
          }
        },
        "required" => ["query"]
      },
      execute: &execute/1
    })
  end

  @doc """
  Execute a web search via Brave Search API.
  """
  def execute(%{"query" => query}) do
    Logger.info("Web search: #{query}")

    case api_key() do
      nil -> {:error, "BRAVE_SEARCH_API_KEY not set"}
      key -> do_search(query, key)
    end
  end

  def execute(_), do: {:error, "Missing required parameter: query"}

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

  defp api_key, do: System.get_env("BRAVE_SEARCH_API_KEY")
end
