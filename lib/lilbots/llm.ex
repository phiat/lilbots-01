defmodule Lilbots.LLM do
  @moduledoc """
  LLM client for Groq API.
  Handles chat completions for all supported models.

  Supports function calling (tool use) with automatic execution loop.

  In test environment, the LLM module can be replaced by setting:

      config :lilbots, :llm_module, Lilbots.MockLLM
  """

  @behaviour Lilbots.LLM.Behaviour

  require Logger

  alias Lilbots.Tools.{Executor, Registry}

  @groq_api_url "https://api.groq.com/openai/v1/chat/completions"
  @provider "groq"
  @max_tool_rounds 5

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
    - `:tools` - List of tool IDs to enable (e.g., [:web_search, :memory_save])
    - `:agent_id` - Agent ID for tool execution context

  ## Returns
    - `{:ok, response, metrics}` on success, where metrics contains timing and token info
    - `{:error, reason}` on failure
  """
  @impl true
  def chat(model, messages, opts \\ []) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)
    tool_ids = Keyword.get(opts, :tools, [])
    agent_id = Keyword.get(opts, :agent_id)
    session_id = Keyword.get(opts, :session_id)
    role_id = Keyword.get(opts, :role_id)

    # Build tool execution context
    tool_context = [agent_id: agent_id, session_id: session_id, role_id: role_id]

    # Build base request body
    body = %{
      model: model,
      messages: messages,
      temperature: temperature,
      max_completion_tokens: max_tokens
    }

    # Add tools if specified
    body =
      if tool_ids != [] do
        tools = Registry.get_many(tool_ids)
        function_defs = Registry.to_function_defs(tools)

        Logger.debug("Sending #{length(function_defs)} tools to API")

        body
        |> Map.put(:tools, function_defs)
        |> Map.put(:tool_choice, "auto")
      else
        body
      end

    # Execute with tool calling loop if tools enabled
    if tool_ids != [] do
      chat_with_tools(body, messages, 0, tool_context)
    else
      execute_chat(body)
    end
  end

  # Execute chat with tool calling loop
  defp chat_with_tools(body, messages, round, tool_context) when round < @max_tool_rounds do
    headers = [
      {"authorization", "Bearer #{api_key()}"},
      {"content-type", "application/json"}
    ]

    # Log request details for debugging
    Logger.info("=== Tool call request ===")
    Logger.info("Model: #{body.model}, Round: #{round}")
    Logger.info("Tool count: #{length(body[:tools] || [])}")

    # Log tool definitions on first round
    if round == 0 do
      body[:tools]
      |> Enum.each(fn tool ->
        name = get_in(tool, ["function", "name"])
        Logger.debug("Tool defined: #{name}")
      end)
    end

    start_time = System.monotonic_time(:millisecond)

    case Req.post(@groq_api_url, json: body, headers: headers, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: response_body}} ->
        if Executor.has_tool_calls?(response_body) do
          # Get tool calls and assistant message
          tool_calls = Executor.get_tool_calls(response_body)
          assistant_msg = Executor.get_assistant_message(response_body)

          Logger.info("Tool calls requested: #{length(tool_calls)}")

          # Execute tools
          tool_results = Executor.execute_tool_calls(tool_calls, tool_context)

          # Build updated messages with assistant message + tool results
          new_messages = messages ++ [assistant_msg] ++ tool_results

          # Continue loop with tool results
          new_body = Map.put(body, :messages, new_messages)
          chat_with_tools(new_body, new_messages, round + 1, tool_context)
        else
          # No API tool calls - check for text-based function calls
          response = get_in(response_body, ["choices", Access.at(0), "message", "content"]) || ""

          case parse_text_function_calls(response) do
            {:ok, parsed_calls} when parsed_calls != [] ->
              # Model output function calls as text - execute them
              Logger.info("Detected #{length(parsed_calls)} text-based function calls, executing...")

              tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

              # Build assistant message with original content
              assistant_msg = %{"role" => "assistant", "content" => response}
              new_messages = messages ++ [assistant_msg] ++ tool_results

              # Continue loop with tool results
              new_body = Map.put(body, :messages, new_messages)
              chat_with_tools(new_body, new_messages, round + 1, tool_context)

            _ ->
              # No tool calls at all, return final response
              end_time = System.monotonic_time(:millisecond)
              duration_ms = end_time - start_time

              usage = Map.get(response_body, "usage", %{})

              metrics = %{
                provider: @provider,
                model: body.model,
                duration_ms: duration_ms,
                prompt_tokens: Map.get(usage, "prompt_tokens", 0),
                completion_tokens: Map.get(usage, "completion_tokens", 0),
                total_tokens: Map.get(usage, "total_tokens", 0),
                tokens_per_second: calculate_tokens_per_second(usage, duration_ms),
                tool_rounds: round
              }

              {:ok, response, metrics}
          end
        end

      {:ok, %{status: status, body: response_body}} ->
        error_msg = get_in(response_body, ["error", "message"]) || "Unknown error"
        failed_gen = get_in(response_body, ["error", "failed_generation"])
        error_type = get_in(response_body, ["error", "type"])
        error_code = get_in(response_body, ["error", "code"])

        Logger.warning("Groq API tool call error (#{status}): #{error_code}")

        # Attempt recovery from tool_use_failed by parsing text-based function calls
        if error_code == "tool_use_failed" and failed_gen do
          Logger.info("Attempting recovery from failed generation...")

          case parse_text_function_calls(failed_gen) do
            {:ok, parsed_calls} when parsed_calls != [] ->
              Logger.info("Recovered #{length(parsed_calls)} tool calls from failed generation")

              # Execute the recovered tools
              tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

              # Build assistant message with the failed generation as content
              assistant_msg = %{"role" => "assistant", "content" => failed_gen}
              new_messages = messages ++ [assistant_msg] ++ tool_results

              # Continue loop with tool results
              new_body = Map.put(body, :messages, new_messages)
              chat_with_tools(new_body, new_messages, round + 1, tool_context)

            _ ->
              Logger.error("Could not parse failed generation: #{failed_gen}")
              {:error, "API error: #{error_msg}"}
          end
        else
          Logger.error("Unrecoverable error - Type: #{error_type}, Message: #{error_msg}")
          if failed_gen, do: Logger.error("Failed generation: #{failed_gen}")
          {:error, "API error: #{error_msg}"}
        end

      {:error, %{reason: reason}} ->
        Logger.error("Groq API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp chat_with_tools(_body, _messages, round, _tool_context) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  # Simple chat without tools
  defp execute_chat(body) do
    headers = [
      {"authorization", "Bearer #{api_key()}"},
      {"content-type", "application/json"}
    ]

    start_time = System.monotonic_time(:millisecond)

    case Req.post(@groq_api_url, json: body, headers: headers, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: response_body}} ->
        end_time = System.monotonic_time(:millisecond)
        duration_ms = end_time - start_time

        response = get_in(response_body, ["choices", Access.at(0), "message", "content"])
        usage = Map.get(response_body, "usage", %{})

        metrics = %{
          provider: @provider,
          model: body.model,
          duration_ms: duration_ms,
          prompt_tokens: Map.get(usage, "prompt_tokens", 0),
          completion_tokens: Map.get(usage, "completion_tokens", 0),
          total_tokens: Map.get(usage, "total_tokens", 0),
          tokens_per_second: calculate_tokens_per_second(usage, duration_ms)
        }

        {:ok, response, metrics}

      {:ok, %{status: status, body: response_body}} ->
        error_msg = get_in(response_body, ["error", "message"]) || "Unknown error"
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

  # Parse text-based function calls that models sometimes output
  # Handles multiple formats:
  #   - <function(name){"arg": "value"}</function>
  #   - <function=name {"arg": "value"}</function>
  #   - <function=name{"arg": "value"}</function>
  #   - <function=name>{"arg": "value"}</function>
  #   - <function=name [{"arg": "value"}] </function>
  defp parse_text_function_calls(nil), do: {:ok, []}
  defp parse_text_function_calls(""), do: {:ok, []}

  defp parse_text_function_calls(text) when is_binary(text) do
    Logger.debug("Parsing text function calls from: #{String.slice(text, 0, 200)}")

    # Try multiple patterns - order matters, more specific first
    # Note: Using \{.*?\} to match empty args {} as well as {key: value}
    patterns = [
      # Pattern 1: <function(name){"key": "value"}</function> or <function(name){}</function>
      ~r/<function\(([^)]+)\)\s*(\{.*?\})\s*<\/function>/,
      # Pattern 2: <function=name>{"key": "value"}</function> (with closing >)
      ~r/<function=([a-z_]+)>\s*(\{.*?\})\s*<\/function>/,
      # Pattern 3: <function=name {"key": "value"}</function> or <function=name{}</function>
      ~r/<function=([a-z_]+)\s*(\{.*?\})\s*<\/function>/,
      # Pattern 4: <function=name [{"key": "value"}] </function> (array-wrapped)
      ~r/<function=([a-z_]+)\s*\[(\{.*?\})\]\s*<\/function>/
    ]

    calls =
      patterns
      |> Enum.flat_map(fn regex ->
        Regex.scan(regex, text)
      end)
      |> Enum.map(fn [_full, name, args_json] ->
        call_id = "text_call_#{:rand.uniform(100_000)}"

        %{
          "id" => call_id,
          "function" => %{
            "name" => String.trim(name),
            "arguments" => args_json
          }
        }
      end)

    {:ok, calls}
  rescue
    _ -> {:ok, []}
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
