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

  alias Lilbots.LLM.SSEParser
  alias Lilbots.Tools.{Executor, Registry}

  @groq_api_url "https://api.groq.com/openai/v1/chat/completions"
  @provider "groq"
  @max_tool_rounds Application.compile_env(:lilbots, :max_tool_rounds, 10)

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
    cond do
      String.starts_with?(model, "anthropic/") ->
        Lilbots.LLM.Anthropic.chat(model, messages, opts)

      String.starts_with?(model, "gemini/") ->
        Lilbots.LLM.Gemini.chat(model, messages, opts)

      true ->
        chat_groq(model, messages, opts)
    end
  end

  defp chat_groq(model, messages, opts) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)
    tool_ids = Keyword.get(opts, :tools, [])
    agent_id = Keyword.get(opts, :agent_id)
    session_id = Keyword.get(opts, :session_id)
    role_id = Keyword.get(opts, :role_id)

    web_search_max_uses = Keyword.get(opts, :web_search_max_uses, 0)

    # Build tool execution context
    tool_context = [
      agent_id: agent_id,
      session_id: session_id,
      role_id: role_id,
      web_search_max_uses: web_search_max_uses
    ]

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
      chat_with_tools(body, messages, 0, tool_context, [])
    else
      execute_chat(body)
    end
  end

  @doc """
  Stream a chat completion, sending tokens to `receiver_pid` as messages.

  If tools are configured in opts, falls back to synchronous `chat/3` and
  sends the result as a single `:llm_done` message (tool loop streaming is
  not supported in v1).

  ## Messages sent to receiver_pid

    - `{:llm_stream_start, ref}` — stream is beginning
    - `{:llm_token, ref, text}` — a content token
    - `{:llm_done, ref, full_text, metrics}` — stream complete
    - `{:llm_error, ref, reason}` — stream failed
  """
  @impl true
  def chat_stream(model, messages, opts, receiver_pid) do
    cond do
      String.starts_with?(model, "anthropic/") ->
        Lilbots.LLM.Anthropic.chat_stream(model, messages, opts, receiver_pid)

      String.starts_with?(model, "gemini/") ->
        Lilbots.LLM.Gemini.chat_stream(model, messages, opts, receiver_pid)

      true ->
        chat_stream_groq(model, messages, opts, receiver_pid)
    end
  end

  defp chat_stream_groq(model, messages, opts, receiver_pid) do
    ref = make_ref()
    tool_ids = Keyword.get(opts, :tools, [])

    # If tools are needed, fall back to sync path
    if tool_ids != [] do
      send(receiver_pid, {:llm_stream_start, ref})

      case chat(model, messages, opts) do
        {:ok, response, metrics} ->
          send(receiver_pid, {:llm_token, ref, response})
          send(receiver_pid, {:llm_done, ref, response, metrics})

        {:error, reason} ->
          send(receiver_pid, {:llm_error, ref, reason})
      end

      :ok
    else
      stream_without_tools(model, messages, opts, receiver_pid, ref)
    end
  end

  defp stream_without_tools(model, messages, opts, receiver_pid, ref) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)

    body = %{
      model: model,
      messages: messages,
      temperature: temperature,
      max_completion_tokens: max_tokens,
      stream: true
    }

    headers = [
      {"authorization", "Bearer #{api_key()}"},
      {"content-type", "application/json"}
    ]

    send(receiver_pid, {:llm_stream_start, ref})
    start_time = System.monotonic_time(:millisecond)

    # Use process dictionary for SSE state since Req's into: callback
    # requires {req, resp} as the accumulator
    Process.put(:sse_buffer, "")
    Process.put(:sse_text, "")
    Process.put(:sse_count, 0)
    Process.put(:sse_done, false)

    callback = fn {:data, chunk}, {req, resp} ->
      sse_buffer = Process.get(:sse_buffer, "")
      {events, new_buffer} = SSEParser.parse(chunk, sse_buffer)
      Process.put(:sse_buffer, new_buffer)

      for event <- events do
        case event do
          {:text, text} ->
            send(receiver_pid, {:llm_token, ref, text})
            Process.put(:sse_text, Process.get(:sse_text, "") <> text)
            Process.put(:sse_count, Process.get(:sse_count, 0) + 1)

          :done ->
            Process.put(:sse_done, true)
            end_time = System.monotonic_time(:millisecond)
            dur = end_time - start_time
            ct = Process.get(:sse_count, 0)

            metrics = %{
              provider: @provider,
              model: model,
              duration_ms: dur,
              prompt_tokens: 0,
              completion_tokens: ct,
              total_tokens: ct,
              tokens_per_second: calculate_tokens_per_second_from_count(ct, dur)
            }

            send(receiver_pid, {:llm_done, ref, Process.get(:sse_text, ""), metrics})

          :skip ->
            :ok
        end
      end

      {:cont, {req, resp}}
    end

    result =
      Req.post(@groq_api_url,
        json: body,
        headers: headers,
        receive_timeout: 60_000,
        into: callback
      )

    # Collect final state and clean up process dictionary
    full_text = Process.delete(:sse_text) || ""
    token_count = Process.delete(:sse_count) || 0
    done? = Process.delete(:sse_done) || false
    Process.delete(:sse_buffer)

    end_time = System.monotonic_time(:millisecond)
    duration_ms = end_time - start_time

    case result do
      {:ok, %{status: 200}} ->
        # Send done if SSE [DONE] marker wasn't seen but request completed
        unless done? do
          if full_text != "" do
            metrics = %{
              provider: @provider,
              model: model,
              duration_ms: duration_ms,
              prompt_tokens: 0,
              completion_tokens: token_count,
              total_tokens: token_count,
              tokens_per_second: calculate_tokens_per_second_from_count(token_count, duration_ms)
            }

            send(receiver_pid, {:llm_done, ref, full_text, metrics})
          end
        end

        :ok

      {:ok, %{status: status, body: resp_body}} ->
        error_msg =
          cond do
            is_map(resp_body) and is_map(resp_body["error"]) ->
              resp_body["error"]["message"] || "Unknown error"

            true ->
              "HTTP #{status}"
          end

        send(receiver_pid, {:llm_error, ref, "API error: #{error_msg}"})
        :ok

      {:error, %{reason: reason}} ->
        send(receiver_pid, {:llm_error, ref, "Request failed: #{inspect(reason)}"})
        :ok
    end
  end

  defp calculate_tokens_per_second_from_count(count, duration_ms) when duration_ms > 0 do
    Float.round(count / (duration_ms / 1000), 1)
  end

  defp calculate_tokens_per_second_from_count(_, _), do: 0.0

  # Execute chat with tool calling loop
  defp chat_with_tools(body, messages, round, tool_context, tools_used)
       when round < @max_tool_rounds do
    # Filter web_search from tools if usage limit reached
    ws_max = Keyword.get(tool_context, :web_search_max_uses, 0)
    ws_used = Enum.count(tools_used, &(&1 == "web_search"))

    body =
      if ws_max > 0 and ws_used >= ws_max do
        filter_web_search_groq(body)
      else
        body
      end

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

          # Track tool names
          called = Enum.map(tool_calls, fn c -> get_in(c, ["function", "name"]) end)

          # Execute tools
          tool_results = Executor.execute_tool_calls(tool_calls, tool_context)

          # Build updated messages with assistant message + tool results
          new_messages = messages ++ [assistant_msg] ++ tool_results

          # Continue loop with tool results
          new_body = Map.put(body, :messages, new_messages)
          chat_with_tools(new_body, new_messages, round + 1, tool_context, tools_used ++ called)
        else
          # No API tool calls - check for text-based function calls
          response = get_in(response_body, ["choices", Access.at(0), "message", "content"]) || ""

          case parse_text_function_calls(response) do
            {:ok, parsed_calls} when parsed_calls != [] ->
              # Model output function calls as text - execute them
              Logger.info(
                "Detected #{length(parsed_calls)} text-based function calls, executing..."
              )

              called = Enum.map(parsed_calls, fn c -> get_in(c, ["function", "name"]) end)
              tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

              # Build assistant message with original content
              assistant_msg = %{"role" => "assistant", "content" => response}
              new_messages = messages ++ [assistant_msg] ++ tool_results

              # Continue loop with tool results
              new_body = Map.put(body, :messages, new_messages)

              chat_with_tools(
                new_body,
                new_messages,
                round + 1,
                tool_context,
                tools_used ++ called
              )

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
                tool_rounds: round,
                tools_used: Enum.frequencies(tools_used)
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

        cond do
          # Recovery from tool_use_failed by parsing text-based function calls
          error_code == "tool_use_failed" and failed_gen != nil ->
            # If tools already stripped and still failing, bail out (prevents infinite loop)
            if not Map.has_key?(body, :tools) do
              Logger.error("tool_use_failed persists after removing tools: #{String.slice(failed_gen, 0, 200)}")
              {:error, "API error: #{error_msg}"}
            else
              Logger.info("Attempting recovery from failed generation...")

              case parse_text_function_calls(failed_gen) do
                {:ok, parsed_calls} when parsed_calls != [] ->
                  Logger.info("Recovered #{length(parsed_calls)} tool calls from failed generation")

                  called = Enum.map(parsed_calls, fn c -> get_in(c, ["function", "name"]) end)

                  # Execute the recovered tools
                  tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

                  # Build assistant message with the failed generation as content
                  assistant_msg = %{"role" => "assistant", "content" => failed_gen}
                  new_messages = messages ++ [assistant_msg] ++ tool_results

                  # Continue loop with tool results
                  new_body = Map.put(body, :messages, new_messages)

                  chat_with_tools(
                    new_body,
                    new_messages,
                    round + 1,
                    tool_context,
                    tools_used ++ called
                  )

                _ ->
                  # Option B: try to extract usable text from failed generation
                  case extract_text_from_failed_gen(failed_gen) do
                    {:ok, text} ->
                      Logger.info("Extracted text from failed generation (#{byte_size(text)} bytes)")
                      {:ok, text, %{provider: @provider, model: body.model, duration_ms: 0,
                        prompt_tokens: 0, completion_tokens: 0, total_tokens: 0, tokens_per_second: 0.0}}

                    :no_content ->
                      # Option A: fall back to execute_chat (bypasses tool-call parser entirely)
                      Logger.warning(
                        "No usable text in failed generation, falling back to plain chat: #{String.slice(failed_gen, 0, 200)}"
                      )
                      execute_chat(Map.drop(body, [:tools, :tool_choice]))
                  end
              end
            end

          # Model generated malformed tool calls — retry without tools
          String.contains?(error_msg, "validation failed") ->
            if not Map.has_key?(body, :tools) do
              Logger.error("Validation error persists after removing tools")
              {:error, "API error: #{error_msg}"}
            else
              Logger.warning("Tool call validation failed, falling back to plain chat")
              execute_chat(Map.drop(body, [:tools, :tool_choice]))
            end

          true ->
            Logger.error("Unrecoverable error - Type: #{error_type}, Message: #{error_msg}")
            if failed_gen, do: Logger.error("Failed generation: #{failed_gen}")
            {:error, "API error: #{error_msg}"}
        end

      {:error, %{reason: reason}} ->
        Logger.error("Groq API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp chat_with_tools(_body, _messages, round, _tool_context, _tools_used) do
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
      ~r/<function=([a-z_]+)\s*\[(\{.*?\})\]\s*<\/function>/,
      # Pattern 5: <function=name({"key": "value"})</function> (parenthesized args)
      ~r/<function=([a-z_]+)\((\{.*?\})\)\s*<\/function>/,
      # Pattern 6: <function=name>{"key": "value"} without closing tag (Groq failed_generation)
      ~r/<function=([a-z_]+)>\s*(\{[^}]*\})/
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
      |> Enum.uniq_by(fn call -> {call["function"]["name"], call["function"]["arguments"]} end)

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

  # Extract usable text from a failed_generation, stripping tool-call artifacts.
  # Returns {:ok, text} if meaningful content remains, or :no_content.
  defp extract_text_from_failed_gen(text) when is_binary(text) do
    cleaned =
      text
      # Strip JSON tool call objects: {"name": "...", "arguments": {...}}
      |> String.replace(~r/\{"name"\s*:\s*"[^"]*"\s*,\s*"arguments"\s*:\s*\{[^}]*\}\s*\}/, "")
      # Strip XML-style function tags and their contents
      |> String.replace(~r/<function[^>]*>.*?<\/function>/s, "")
      |> String.replace(~r/<function[^>]*>\{[^}]*\}/, "")
      |> String.trim()

    if byte_size(cleaned) > 10 do
      {:ok, cleaned}
    else
      :no_content
    end
  end

  defp extract_text_from_failed_gen(_), do: :no_content

  # Remove web_search from Groq tool declarations
  defp filter_web_search_groq(body) do
    case body[:tools] do
      tools when is_list(tools) ->
        filtered = Enum.reject(tools, fn t -> get_in(t, ["function", "name"]) == "web_search" end)
        if filtered == [], do: Map.drop(body, [:tools, :tool_choice]), else: Map.put(body, :tools, filtered)

      _ ->
        body
    end
  end

  defp api_key do
    System.get_env("GROQ_API_KEY") ||
      raise "GROQ_API_KEY environment variable not set"
  end
end
