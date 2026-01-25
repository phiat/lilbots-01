defmodule Lilbots.LLM do
  @moduledoc """
  LLM client for Groq API.
  Handles chat completions for all supported models.

  In test environment, the LLM module can be replaced by setting:

      config :lilbots, :llm_module, Lilbots.MockLLM
  """

  @behaviour Lilbots.LLM.Behaviour

  require Logger

  @groq_api_url "https://api.groq.com/openai/v1/chat/completions"
  @provider "groq"

  @doc """
  Returns the configured LLM module (allows mocking in tests).
  """
  def impl do
    Application.get_env(:lilbots, :llm_module, __MODULE__)
  end

  @doc """
  Send a chat completion request.

  ## Options
    - `:temperature` - Sampling temperature (0.0-2.0, default 0.7)
    - `:max_tokens` - Maximum tokens to generate (default 4096)

  ## Returns
    - `{:ok, response, metrics}` on success, where metrics contains timing and token info
    - `{:error, reason}` on failure
  """
  @impl true
  def chat(model, messages, opts \\ []) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)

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

    start_time = System.monotonic_time(:millisecond)

    case Req.post(@groq_api_url, json: body, headers: headers, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: body}} ->
        end_time = System.monotonic_time(:millisecond)
        duration_ms = end_time - start_time

        response = get_in(body, ["choices", Access.at(0), "message", "content"])
        usage = Map.get(body, "usage", %{})

        metrics = %{
          provider: @provider,
          model: model,
          duration_ms: duration_ms,
          prompt_tokens: Map.get(usage, "prompt_tokens", 0),
          completion_tokens: Map.get(usage, "completion_tokens", 0),
          total_tokens: Map.get(usage, "total_tokens", 0),
          tokens_per_second: calculate_tokens_per_second(usage, duration_ms)
        }

        {:ok, response, metrics}

      {:ok, %{status: status, body: body}} ->
        error_msg = get_in(body, ["error", "message"]) || "Unknown error"
        Logger.error("Groq API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Groq API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp calculate_tokens_per_second(usage, duration_ms) when duration_ms > 0 do
    completion_tokens = Map.get(usage, "completion_tokens", 0)
    Float.round(completion_tokens / (duration_ms / 1000), 1)
  end

  defp calculate_tokens_per_second(_, _), do: 0.0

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
