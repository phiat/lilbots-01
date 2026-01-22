defmodule Lilbots.LLM do
  @moduledoc """
  LLM client for Groq API.
  Handles chat completions for all supported models.
  """
  require Logger

  @groq_api_url "https://api.groq.com/openai/v1/chat/completions"

  @doc """
  Send a chat completion request.

  ## Options
    - `:temperature` - Sampling temperature (0.0-2.0, default 0.7)
    - `:max_tokens` - Maximum tokens to generate (default 4096)
  """
  def chat(model, messages, opts \\ []) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 4096)

    body = %{
      model: model,
      messages: messages,
      temperature: temperature,
      max_completion_tokens: max_tokens
    }

    headers = [
      {"authorization", "Bearer #{api_key()}"},
      {"content-type", "application/json"}
    ]

    case Req.post(@groq_api_url, json: body, headers: headers, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: body}} ->
        response = get_in(body, ["choices", Access.at(0), "message", "content"])
        {:ok, response}

      {:ok, %{status: status, body: body}} ->
        error_msg = get_in(body, ["error", "message"]) || "Unknown error"
        Logger.error("Groq API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Groq API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  @doc """
  List available models.
  """
  def models do
    Lilbots.Agent.models()
  end

  @doc """
  Test the API connection.
  """
  def test_connection do
    messages = [%{role: "user", content: "Say 'Hello' in one word."}]
    chat("groq/compound-mini", messages, max_tokens: 10)
  end

  defp api_key do
    System.get_env("GROQ_API_KEY") ||
      raise "GROQ_API_KEY environment variable not set"
  end
end
