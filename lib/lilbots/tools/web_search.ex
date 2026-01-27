defmodule Lilbots.Tools.WebSearch do
  @moduledoc """
  Web search tool using Brave Search API.
  Provides real web search capabilities for agents.

  Requires BRAVE_SEARCH_API_KEY environment variable.
  Free tier: 1 request/second, 2000 queries/month.

  All HTTP requests are routed through `WebSearchRateLimiter` to enforce
  the 1 req/sec rate limit across concurrent agents.
  """

  alias Lilbots.Tools.{Tool, WebSearchRateLimiter}
  require Logger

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

  The actual HTTP call is serialized through `WebSearchRateLimiter` to respect
  the free-tier rate limit of 1 request per second.
  """
  def execute(%{"query" => query}) do
    Logger.info("Web search: #{query}")

    case api_key() do
      nil -> {:error, "BRAVE_SEARCH_API_KEY not set"}
      key -> WebSearchRateLimiter.search(query, key)
    end
  end

  def execute(_), do: {:error, "Missing required parameter: query"}

  defp api_key, do: System.get_env("BRAVE_SEARCH_API_KEY")
end
