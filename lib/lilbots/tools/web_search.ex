defmodule Lilbots.Tools.WebSearch do
  @moduledoc """
  Web search tool using DuckDuckGo Instant Answer API.
  Provides search capabilities for agents.
  """

  alias Lilbots.Tools.Tool
  require Logger

  @ddg_api_url "https://api.duckduckgo.com/"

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
  Execute a web search.
  """
  def execute(%{"query" => query}) do
    Logger.info("Web search: #{query}")

    params = [
      q: query,
      format: "json",
      no_redirect: 1,
      skip_disambig: 1
    ]

    # Note: decode_json: false because DDG returns plain JSON that Req may not auto-decode
    case Req.get(@ddg_api_url, params: params, receive_timeout: 10_000) do
      {:ok, %{status: 200, body: body}} ->
        # Ensure body is a map (parse if it's a string)
        body = if is_binary(body), do: Jason.decode!(body), else: body
        result = format_ddg_response(body)
        {:ok, result}

      {:ok, %{status: status}} ->
        {:error, "Search API returned status #{status}"}

      {:error, reason} ->
        {:error, "Search failed: #{inspect(reason)}"}
    end
  end

  def execute(_), do: {:error, "Missing required parameter: query"}

  defp format_ddg_response(body) do
    # Extract useful information from DuckDuckGo response
    abstract = Map.get(body, "AbstractText", "")
    answer = Map.get(body, "Answer", "")
    definition = Map.get(body, "Definition", "")

    # Get related topics for broader context
    related =
      body
      |> Map.get("RelatedTopics", [])
      |> Enum.take(5)
      |> Enum.map(fn topic ->
        case topic do
          %{"Text" => text} -> text
          _ -> nil
        end
      end)
      |> Enum.reject(&is_nil/1)
      |> Enum.join("\n- ")

    # Build formatted result
    parts = []

    parts =
      if answer != "" do
        parts ++ ["Answer: #{answer}"]
      else
        parts
      end

    parts =
      if abstract != "" do
        parts ++ ["Summary: #{abstract}"]
      else
        parts
      end

    parts =
      if definition != "" do
        parts ++ ["Definition: #{definition}"]
      else
        parts
      end

    parts =
      if related != "" do
        parts ++ ["Related:\n- #{related}"]
      else
        parts
      end

    if parts == [] do
      "No direct results found for this query. The search may require more specific terms."
    else
      Enum.join(parts, "\n\n")
    end
  end
end
