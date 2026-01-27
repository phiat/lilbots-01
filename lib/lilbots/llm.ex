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

  alias Lilbots.LLM.{Anthropic, Gemini, SSEParser}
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
        Anthropic.chat(model, messages, opts)

      String.starts_with?(model, "gemini/") ->
        Gemini.chat(model, messages, opts)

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
        Anthropic.chat_stream(model, messages, opts, receiver_pid)

      String.starts_with?(model, "gemini/") ->
        Gemini.chat_stream(model, messages, opts, receiver_pid)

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

    callback = build_sse_callback(model, receiver_pid, ref, start_time)

    result =
      Req.post(@groq_api_url,
        json: body,
        headers: headers,
        receive_timeout: 60_000,
        into: callback
      )

    sse_state = extract_sse_state(result)
    duration_ms = System.monotonic_time(:millisecond) - start_time

    handle_stream_result(result, sse_state, model, duration_ms, receiver_pid, ref)
  end

  @initial_sse_state %{buffer: "", text: "", count: 0, done: false}

  defp extract_sse_state({:ok, %{private: %{sse_state: state}}}), do: state
  defp extract_sse_state(_), do: @initial_sse_state

  defp build_sse_callback(model, receiver_pid, ref, start_time) do
    fn {:data, chunk}, {req, resp} ->
      state = Req.Response.get_private(resp, :sse_state, @initial_sse_state)
      {events, new_buffer} = SSEParser.parse(chunk, state.buffer)

      new_state =
        Enum.reduce(events, %{state | buffer: new_buffer}, fn event, acc ->
          handle_sse_event(event, acc, model, receiver_pid, ref, start_time)
        end)

      {:cont, {req, Req.Response.put_private(resp, :sse_state, new_state)}}
    end
  end

  defp handle_sse_event({:text, text}, state, _model, receiver_pid, ref, _start_time) do
    send(receiver_pid, {:llm_token, ref, text})
    %{state | text: state.text <> text, count: state.count + 1}
  end

  defp handle_sse_event(:done, state, model, receiver_pid, ref, start_time) do
    new_state = %{state | done: true}
    dur = System.monotonic_time(:millisecond) - start_time

    metrics = build_stream_metrics(model, dur, new_state.count)
    send(receiver_pid, {:llm_done, ref, new_state.text, metrics})
    new_state
  end

  defp handle_sse_event(:skip, state, _model, _receiver_pid, _ref, _start_time), do: state

  defp handle_stream_result(
         {:ok, %{status: 200}},
         sse_state,
         model,
         duration_ms,
         receiver_pid,
         ref
       ) do
    maybe_send_final_done(sse_state, model, duration_ms, receiver_pid, ref)
    :ok
  end

  defp handle_stream_result(
         {:ok, %{status: status, body: resp_body}},
         _sse,
         _model,
         _dur,
         receiver_pid,
         ref
       ) do
    error_msg = extract_stream_error(status, resp_body)
    send(receiver_pid, {:llm_error, ref, "API error: #{error_msg}"})
    :ok
  end

  defp handle_stream_result({:error, %{reason: reason}}, _sse, _model, _dur, receiver_pid, ref) do
    send(receiver_pid, {:llm_error, ref, "Request failed: #{inspect(reason)}"})
    :ok
  end

  defp maybe_send_final_done(%{done: true}, _model, _duration_ms, _receiver_pid, _ref), do: :ok
  defp maybe_send_final_done(%{text: ""}, _model, _duration_ms, _receiver_pid, _ref), do: :ok

  defp maybe_send_final_done(sse_state, model, duration_ms, receiver_pid, ref) do
    metrics = build_stream_metrics(model, duration_ms, sse_state.count)
    send(receiver_pid, {:llm_done, ref, sse_state.text, metrics})
  end

  defp build_stream_metrics(model, duration_ms, token_count) do
    %{
      provider: @provider,
      model: model,
      duration_ms: duration_ms,
      prompt_tokens: 0,
      completion_tokens: token_count,
      total_tokens: token_count,
      tokens_per_second: calculate_tokens_per_second_from_count(token_count, duration_ms)
    }
  end

  defp extract_stream_error(status, resp_body) do
    if is_map(resp_body) and is_map(resp_body["error"]) do
      resp_body["error"]["message"] || "Unknown error"
    else
      "HTTP #{status}"
    end
  end

  defp calculate_tokens_per_second_from_count(count, duration_ms) when duration_ms > 0 do
    Float.round(count / (duration_ms / 1000), 1)
  end

  defp calculate_tokens_per_second_from_count(_, _), do: 0.0

  # Execute chat with tool calling loop
  defp chat_with_tools(body, messages, round, tool_context, tools_used)
       when round < @max_tool_rounds do
    body = maybe_filter_web_search(body, tool_context, tools_used)
    log_tool_request(body, round)

    headers = [
      {"authorization", "Bearer #{api_key()}"},
      {"content-type", "application/json"}
    ]

    start_time = System.monotonic_time(:millisecond)

    case Req.post(@groq_api_url, json: body, headers: headers, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: response_body}} ->
        handle_tool_success(
          response_body,
          body,
          messages,
          round,
          start_time,
          tool_context,
          tools_used
        )

      {:ok, %{status: status, body: response_body}} ->
        handle_tool_error(status, response_body, body, messages, round, tool_context, tools_used)

      {:error, %{reason: reason}} ->
        Logger.error("Groq API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp chat_with_tools(_body, _messages, round, _tool_context, _tools_used) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  defp maybe_filter_web_search(body, tool_context, tools_used) do
    if Lilbots.LLM.Behaviour.web_search_limit_reached?(tool_context, tools_used),
      do: filter_web_search_groq(body),
      else: body
  end

  defp log_tool_request(body, round) do
    Logger.info("=== Tool call request ===")
    Logger.info("Model: #{body.model}, Round: #{round}")
    Logger.info("Tool count: #{length(body[:tools] || [])}")

    if round == 0 do
      Enum.each(body[:tools] || [], fn tool ->
        Logger.debug("Tool defined: #{get_in(tool, ["function", "name"])}")
      end)
    end
  end

  # Handle successful 200 response in tool loop
  defp handle_tool_success(
         response_body,
         body,
         messages,
         round,
         start_time,
         tool_context,
         tools_used
       ) do
    if Executor.has_tool_calls?(response_body) do
      process_api_tool_calls(response_body, body, messages, round, tool_context, tools_used)
    else
      process_text_tool_calls(
        response_body,
        body,
        messages,
        round,
        start_time,
        tool_context,
        tools_used
      )
    end
  end

  defp process_api_tool_calls(response_body, body, messages, round, tool_context, tools_used) do
    tool_calls = Executor.get_tool_calls(response_body)
    assistant_msg = Executor.get_assistant_message(response_body)
    Logger.info("Tool calls requested: #{length(tool_calls)}")

    called = Enum.map(tool_calls, fn c -> get_in(c, ["function", "name"]) end)
    tool_results = Executor.execute_tool_calls(tool_calls, tool_context)

    new_messages = messages ++ [assistant_msg] ++ tool_results
    new_body = Map.put(body, :messages, new_messages)
    chat_with_tools(new_body, new_messages, round + 1, tool_context, tools_used ++ called)
  end

  defp process_text_tool_calls(
         response_body,
         body,
         messages,
         round,
         start_time,
         tool_context,
         tools_used
       ) do
    response = get_in(response_body, ["choices", Access.at(0), "message", "content"]) || ""

    case parse_text_function_calls(response) do
      {:ok, parsed_calls} when parsed_calls != [] ->
        execute_parsed_text_calls(
          parsed_calls,
          response,
          body,
          messages,
          round,
          tool_context,
          tools_used
        )

      _ ->
        build_final_response(response, response_body, body, start_time, round, tools_used)
    end
  end

  defp execute_parsed_text_calls(
         parsed_calls,
         response,
         body,
         messages,
         round,
         tool_context,
         tools_used
       ) do
    Logger.info("Detected #{length(parsed_calls)} text-based function calls, executing...")

    called = Enum.map(parsed_calls, fn c -> get_in(c, ["function", "name"]) end)
    tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

    assistant_msg = %{"role" => "assistant", "content" => response}
    new_messages = messages ++ [assistant_msg] ++ tool_results
    new_body = Map.put(body, :messages, new_messages)

    chat_with_tools(new_body, new_messages, round + 1, tool_context, tools_used ++ called)
  end

  defp build_final_response(response, response_body, body, start_time, round, tools_used) do
    duration_ms = System.monotonic_time(:millisecond) - start_time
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

  # Handle API error responses in tool loop
  defp handle_tool_error(status, response_body, body, messages, round, tool_context, tools_used) do
    error_msg = get_in(response_body, ["error", "message"]) || "Unknown error"
    error_code = get_in(response_body, ["error", "code"])
    failed_gen = get_in(response_body, ["error", "failed_generation"])

    Logger.warning("Groq API tool call error (#{status}): #{error_code}")

    cond do
      error_code == "tool_use_failed" and failed_gen != nil ->
        recover_tool_use_failed(
          body,
          messages,
          round,
          tool_context,
          tools_used,
          error_msg,
          failed_gen
        )

      String.contains?(error_msg, "validation failed") ->
        recover_validation_failed(body, error_msg)

      true ->
        error_type = get_in(response_body, ["error", "type"])
        Logger.error("Unrecoverable error - Type: #{error_type}, Message: #{error_msg}")
        if failed_gen, do: Logger.error("Failed generation: #{failed_gen}")
        {:error, "API error: #{error_msg}"}
    end
  end

  defp recover_tool_use_failed(
         body,
         _messages,
         _round,
         _tool_context,
         _tools_used,
         error_msg,
         _failed_gen
       )
       when not is_map_key(body, :tools) do
    Logger.error("tool_use_failed persists after removing tools")
    {:error, "API error: #{error_msg}"}
  end

  defp recover_tool_use_failed(
         body,
         messages,
         round,
         tool_context,
         tools_used,
         _error_msg,
         failed_gen
       ) do
    Logger.info("Attempting recovery from failed generation...")

    case parse_text_function_calls(failed_gen) do
      {:ok, parsed_calls} when parsed_calls != [] ->
        Logger.info("Recovered #{length(parsed_calls)} tool calls from failed generation")

        execute_recovered_calls(
          parsed_calls,
          failed_gen,
          body,
          messages,
          round,
          tool_context,
          tools_used
        )

      _ ->
        fallback_from_failed_gen(failed_gen, body)
    end
  end

  defp execute_recovered_calls(
         parsed_calls,
         failed_gen,
         body,
         messages,
         round,
         tool_context,
         tools_used
       ) do
    called = Enum.map(parsed_calls, fn c -> get_in(c, ["function", "name"]) end)
    tool_results = Executor.execute_tool_calls(parsed_calls, tool_context)

    assistant_msg = %{"role" => "assistant", "content" => failed_gen}
    new_messages = messages ++ [assistant_msg] ++ tool_results
    new_body = Map.put(body, :messages, new_messages)

    chat_with_tools(new_body, new_messages, round + 1, tool_context, tools_used ++ called)
  end

  defp fallback_from_failed_gen(failed_gen, body) do
    case extract_text_from_failed_gen(failed_gen) do
      {:ok, text} ->
        Logger.info("Extracted text from failed generation (#{byte_size(text)} bytes)")

        {:ok, text,
         %{
           provider: @provider,
           model: body.model,
           duration_ms: 0,
           prompt_tokens: 0,
           completion_tokens: 0,
           total_tokens: 0,
           tokens_per_second: 0.0
         }}

      :no_content ->
        Logger.warning(
          "No usable text in failed generation, falling back to plain chat: #{String.slice(failed_gen, 0, 200)}"
        )

        execute_chat(Map.drop(body, [:tools, :tool_choice]))
    end
  end

  defp recover_validation_failed(body, error_msg) do
    if Map.has_key?(body, :tools) do
      Logger.warning("Tool call validation failed, falling back to plain chat")
      execute_chat(Map.drop(body, [:tools, :tool_choice]))
    else
      Logger.error("Validation error persists after removing tools")
      {:error, "API error: #{error_msg}"}
    end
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

        if filtered == [],
          do: Map.drop(body, [:tools, :tool_choice]),
          else: Map.put(body, :tools, filtered)

      _ ->
        body
    end
  end

  defp api_key do
    System.get_env("GROQ_API_KEY") ||
      raise "GROQ_API_KEY environment variable not set"
  end
end
