defmodule Lilbots.LLM.Anthropic do
  @moduledoc """
  Anthropic Messages API provider.

  Self-contained module for chat completions via the Anthropic API.
  Handles system message extraction, tool format translation, alternating
  message enforcement, and streaming via Anthropic SSE.

  Used by `Lilbots.LLM` when the model starts with `"anthropic/"`.
  """

  require Logger

  alias Lilbots.LLM.{MessagePreparation, SSEParserAnthropic}
  alias Lilbots.Tools.{Executor, Registry}

  @api_url "https://api.anthropic.com/v1/messages"
  @api_version "2023-06-01"
  @provider "anthropic"
  @max_tool_rounds Application.compile_env(:lilbots, :max_tool_rounds, 10)

  # Per-model max output token limits (API-enforced)
  @max_output_tokens %{
    "claude-3-haiku-20240307" => 4096,
    "claude-3-5-haiku-20241022" => 8192
  }
  @default_max_output 8192

  # ── Public API ──────────────────────────────────────────────────────────

  @doc """
  Synchronous chat completion with optional tool calling loop.

  Accepts the same opts as `Lilbots.LLM.chat/3`. Returns
  `{:ok, text, metrics}` or `{:error, reason}`.
  """
  def chat(model, messages, opts \\ []) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)
    tool_ids = Keyword.get(opts, :tools, [])
    agent_id = Keyword.get(opts, :agent_id)
    session_id = Keyword.get(opts, :session_id)
    role_id = Keyword.get(opts, :role_id)

    web_search_max_uses = Keyword.get(opts, :web_search_max_uses, 0)

    tool_context = [
      agent_id: agent_id,
      session_id: session_id,
      role_id: role_id,
      web_search_max_uses: web_search_max_uses
    ]

    # Extract system message and prepare Anthropic-format messages
    {system, api_messages} = prepare_messages(messages)

    # Strip provider prefix for API call
    api_model = strip_prefix(model)
    max_tokens = clamp_max_tokens(api_model, max_tokens)

    body = %{
      model: api_model,
      max_tokens: max_tokens,
      temperature: temperature,
      messages: api_messages
    }

    body = if system, do: Map.put(body, :system, system), else: body

    # Add tools if specified
    body =
      if tool_ids != [] do
        tools = Registry.get_many(tool_ids)
        tool_defs = to_anthropic_tools(tools)
        Logger.debug("Sending #{length(tool_defs)} tools to Anthropic API")
        Map.put(body, :tools, tool_defs)
      else
        body
      end

    if tool_ids != [] do
      chat_with_tools(body, model, 0, tool_context, [])
    else
      execute_chat(body, model)
    end
  end

  @doc """
  Stream a chat completion, sending tokens to `receiver_pid` as messages.

  If tools are configured, falls back to synchronous `chat/3` and sends the
  result as a single `:llm_done` message.
  """
  def chat_stream(model, messages, opts, receiver_pid) do
    ref = make_ref()
    tool_ids = Keyword.get(opts, :tools, [])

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

  # ── Streaming ───────────────────────────────────────────────────────────

  defp stream_without_tools(model, messages, opts, receiver_pid, ref) do
    temperature = Keyword.get(opts, :temperature, 0.7)
    max_tokens = Keyword.get(opts, :max_tokens, 8192)

    {system, api_messages} = prepare_messages(messages)
    api_model = strip_prefix(model)
    max_tokens = clamp_max_tokens(api_model, max_tokens)

    body = %{
      model: api_model,
      max_tokens: max_tokens,
      temperature: temperature,
      messages: api_messages,
      stream: true
    }

    body = if system, do: Map.put(body, :system, system), else: body

    send(receiver_pid, {:llm_stream_start, ref})
    start_time = System.monotonic_time(:millisecond)

    callback = build_stream_callback(receiver_pid, ref, model, start_time)

    result =
      Req.post(@api_url,
        json: body,
        headers: headers(),
        receive_timeout: 120_000,
        into: callback
      )

    sse_state = extract_sse_state(result)
    duration_ms = System.monotonic_time(:millisecond) - start_time

    handle_stream_result(result, sse_state, model, duration_ms, receiver_pid, ref)
  end

  @initial_sse_state %{
    buffer: "",
    text: "",
    count: 0,
    done: false,
    input_tokens: 0,
    output_tokens: 0
  }

  defp extract_sse_state({:ok, %{private: %{sse_state: state}}}), do: state
  defp extract_sse_state(_), do: @initial_sse_state

  defp build_stream_callback(receiver_pid, ref, model, start_time) do
    fn {:data, chunk}, {req, resp} ->
      state = Req.Response.get_private(resp, :sse_state, @initial_sse_state)
      {events, new_buffer} = SSEParserAnthropic.parse(chunk, state.buffer)

      new_state =
        Enum.reduce(events, %{state | buffer: new_buffer}, fn event, acc ->
          handle_sse_event(event, acc, receiver_pid, ref, model, start_time)
        end)

      {:cont, {req, Req.Response.put_private(resp, :sse_state, new_state)}}
    end
  end

  defp handle_sse_event({:text, text}, state, receiver_pid, ref, _model, _start_time) do
    send(receiver_pid, {:llm_token, ref, text})
    %{state | text: state.text <> text, count: state.count + 1}
  end

  defp handle_sse_event({:input_tokens, n}, state, _receiver_pid, _ref, _model, _start_time) do
    %{state | input_tokens: n}
  end

  defp handle_sse_event({:output_tokens, n}, state, _receiver_pid, _ref, _model, _start_time) do
    %{state | output_tokens: n}
  end

  defp handle_sse_event(:done, state, receiver_pid, ref, model, start_time) do
    new_state = %{state | done: true}
    dur = System.monotonic_time(:millisecond) - start_time

    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: dur,
      prompt_tokens: new_state.input_tokens,
      completion_tokens: new_state.output_tokens,
      total_tokens: new_state.input_tokens + new_state.output_tokens,
      tokens_per_second: tps(new_state.output_tokens, dur)
    }

    send(receiver_pid, {:llm_done, ref, new_state.text, metrics})
    new_state
  end

  defp handle_sse_event(_other, state, _receiver_pid, _ref, _model, _start_time), do: state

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
         _sse_state,
         _model,
         _dur,
         receiver_pid,
         ref
       ) do
    error_msg = extract_error(resp_body, status)
    send(receiver_pid, {:llm_error, ref, "API error: #{error_msg}"})
    :ok
  end

  defp handle_stream_result(
         {:error, %{reason: reason}},
         _sse_state,
         _model,
         _dur,
         receiver_pid,
         ref
       ) do
    send(receiver_pid, {:llm_error, ref, "Request failed: #{inspect(reason)}"})
    :ok
  end

  defp maybe_send_final_done(%{done: true}, _model, _duration_ms, _receiver_pid, _ref), do: :ok
  defp maybe_send_final_done(%{text: ""}, _model, _duration_ms, _receiver_pid, _ref), do: :ok

  defp maybe_send_final_done(sse_state, model, duration_ms, receiver_pid, ref) do
    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: duration_ms,
      prompt_tokens: sse_state.input_tokens,
      completion_tokens: sse_state.output_tokens,
      total_tokens: sse_state.input_tokens + sse_state.output_tokens,
      tokens_per_second: tps(sse_state.output_tokens, duration_ms)
    }

    send(receiver_pid, {:llm_done, ref, sse_state.text, metrics})
  end

  # ── Tool calling loop ──────────────────────────────────────────────────

  # Entry point - start with empty tool_results history
  defp chat_with_tools(body, model, round, tool_context, tools_used)
       when round < @max_tool_rounds do
    do_chat_with_tools(body, model, round, tool_context, tools_used, [])
  end

  defp chat_with_tools(_body, _model, round, _tool_context, _tools_used) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  # Internal function with tool_results tracking for consecutive failure detection
  defp do_chat_with_tools(body, model, round, tool_context, tools_used, tool_results)
       when round < @max_tool_rounds do
    # Filter web_search from tools if usage limit reached
    body =
      if Lilbots.LLM.Behaviour.web_search_limit_reached?(tool_context, tools_used),
        do: filter_web_search_anthropic(body),
        else: body

    # Filter out tools that have failed consecutively
    tools_to_disable = Lilbots.LLM.Behaviour.tools_to_disable(tool_results)

    body =
      if tools_to_disable != [] do
        Logger.warning(
          "Disabling tools due to consecutive failures: #{inspect(tools_to_disable)}"
        )

        filter_tools_anthropic(body, tools_to_disable)
      else
        body
      end

    start_time = System.monotonic_time(:millisecond)

    Logger.info("=== Anthropic tool call request ===")
    Logger.info("Model: #{model}, Round: #{round}")

    case Req.post(@api_url, json: body, headers: headers(), receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        handle_tool_response(
          response_body,
          body,
          model,
          start_time,
          round,
          tool_context,
          tools_used,
          tool_results
        )

      {:ok, %{status: status, body: response_body}} ->
        error_msg = extract_error(response_body, status)
        Logger.error("Anthropic API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Anthropic API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp do_chat_with_tools(_body, _model, round, _tool_context, _tools_used, _results) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  defp handle_tool_response(
         response_body,
         body,
         model,
         start_time,
         round,
         tool_context,
         tools_used,
         tool_results
       ) do
    content = Map.get(response_body, "content", [])
    tool_use_blocks = Enum.filter(content, &(&1["type"] == "tool_use"))

    if tool_use_blocks != [] do
      execute_anthropic_tools(
        tool_use_blocks,
        content,
        body,
        model,
        round,
        tool_context,
        tools_used,
        tool_results
      )
    else
      build_final_response(response_body, content, model, start_time, round, tools_used)
    end
  end

  defp execute_anthropic_tools(
         tool_use_blocks,
         content,
         body,
         model,
         round,
         tool_context,
         tools_used,
         prev_tool_results
       ) do
    Logger.info("Anthropic tool calls requested: #{length(tool_use_blocks)}")

    called = Enum.map(tool_use_blocks, & &1["name"])
    openai_calls = Enum.map(tool_use_blocks, &tool_use_to_openai_call/1)
    exec_results = Executor.execute_tool_calls(openai_calls, tool_context)

    # Track tool success/failure for consecutive failure detection
    new_statuses = Lilbots.LLM.Behaviour.extract_tool_statuses(called, exec_results)
    all_tool_results = prev_tool_results ++ new_statuses

    tool_result_blocks =
      Enum.zip(tool_use_blocks, exec_results)
      |> Enum.map(fn {tool_use, result} ->
        %{
          "type" => "tool_result",
          "tool_use_id" => tool_use["id"],
          "content" => result[:content] || result["content"] || ""
        }
      end)

    new_messages =
      body.messages ++
        [%{"role" => "assistant", "content" => content}] ++
        [%{"role" => "user", "content" => tool_result_blocks}]

    new_body = Map.put(body, :messages, new_messages)

    do_chat_with_tools(
      new_body,
      model,
      round + 1,
      tool_context,
      tools_used ++ called,
      all_tool_results
    )
  end

  defp build_final_response(response_body, content, model, start_time, round, tools_used) do
    duration_ms = System.monotonic_time(:millisecond) - start_time
    response = extract_text(content)
    usage = Map.get(response_body, "usage", %{})

    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: duration_ms,
      prompt_tokens: Map.get(usage, "input_tokens", 0),
      completion_tokens: Map.get(usage, "output_tokens", 0),
      total_tokens: Map.get(usage, "input_tokens", 0) + Map.get(usage, "output_tokens", 0),
      tokens_per_second: tps(Map.get(usage, "output_tokens", 0), duration_ms),
      tool_rounds: round,
      tools_used: Enum.frequencies(tools_used)
    }

    {:ok, response, metrics}
  end

  # Simple chat without tools
  defp execute_chat(body, model) do
    start_time = System.monotonic_time(:millisecond)

    case Req.post(@api_url, json: body, headers: headers(), receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        end_time = System.monotonic_time(:millisecond)
        duration_ms = end_time - start_time

        content = Map.get(response_body, "content", [])
        response = extract_text(content)
        usage = Map.get(response_body, "usage", %{})

        metrics = %{
          provider: @provider,
          model: model,
          duration_ms: duration_ms,
          prompt_tokens: Map.get(usage, "input_tokens", 0),
          completion_tokens: Map.get(usage, "output_tokens", 0),
          total_tokens: Map.get(usage, "input_tokens", 0) + Map.get(usage, "output_tokens", 0),
          tokens_per_second: tps(Map.get(usage, "output_tokens", 0), duration_ms)
        }

        {:ok, response, metrics}

      {:ok, %{status: status, body: response_body}} ->
        error_msg = extract_error(response_body, status)
        Logger.error("Anthropic API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Anthropic API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  # ── Message preparation ────────────────────────────────────────────────

  @doc false
  # Extract system message from messages list (Anthropic requires it as top-level field),
  # convert to Anthropic message format, and enforce alternating user/assistant roles.
  def prepare_messages(messages) do
    {system, other_msgs} = MessagePreparation.extract_system(messages)

    api_messages =
      other_msgs
      |> Enum.map(&to_anthropic_message/1)
      |> MessagePreparation.enforce_alternating(&merge_messages/2)

    {system, api_messages}
  end

  # Map a generic message to Anthropic API format.
  # "tool" role becomes "user" with a tool_result content block.
  defp to_anthropic_message(msg) do
    r = MessagePreparation.role(msg)

    if r == "tool" do
      %{
        "role" => "user",
        "content" => [
          %{
            "type" => "tool_result",
            "tool_use_id" => msg[:tool_call_id] || msg["tool_call_id"] || "unknown",
            "content" => MessagePreparation.content(msg)
          }
        ]
      }
    else
      %{"role" => r, "content" => MessagePreparation.content(msg)}
    end
  end

  # Merge two consecutive same-role messages into one.
  # Handles Anthropic's mixed content types (binary strings and content block lists).
  defp merge_messages(a, b) do
    %{"role" => a["role"], "content" => merge_content(a["content"], b["content"])}
  end

  defp merge_content(c1, c2) when is_binary(c1) and is_binary(c2), do: c1 <> "\n\n" <> c2
  defp merge_content(c1, c2) when is_list(c1) and is_list(c2), do: c1 ++ c2

  defp merge_content(c1, c2) when is_binary(c1) and is_list(c2),
    do: [%{"type" => "text", "text" => c1} | c2]

  defp merge_content(c1, c2) when is_list(c1) and is_binary(c2),
    do: c1 ++ [%{"type" => "text", "text" => c2}]

  defp merge_content(c1, _c2), do: c1

  # ── Tool format translation ────────────────────────────────────────────

  @doc false
  # Convert internal Tool structs to Anthropic tool definitions.
  # Anthropic uses `input_schema` instead of `parameters`.
  def to_anthropic_tools(tools) do
    Enum.map(tools, fn tool ->
      %{
        "name" => to_string(tool.id),
        "description" => tool.description,
        "input_schema" => tool.parameters
      }
    end)
  end

  @doc false
  # Convert an Anthropic tool_use block to OpenAI-format call for the executor.
  def tool_use_to_openai_call(block) do
    %{
      "id" => block["id"],
      "function" => %{
        "name" => block["name"],
        "arguments" => Jason.encode!(block["input"] || %{})
      }
    }
  end

  # ── Helpers ─────────────────────────────────────────────────────────────

  defp strip_prefix("anthropic/" <> model), do: model
  defp strip_prefix(model), do: model

  # Clamp max_tokens to the model's API-enforced limit
  defp clamp_max_tokens(api_model, requested) do
    limit = Map.get(@max_output_tokens, api_model, @default_max_output)
    min(requested, limit)
  end

  # Extract text from Anthropic content blocks
  defp extract_text(content) when is_list(content) do
    content
    |> Enum.filter(&(&1["type"] == "text"))
    |> Enum.map_join("", & &1["text"])
  end

  defp extract_text(_), do: ""

  defp extract_error(resp_body, status) when is_map(resp_body) do
    get_in(resp_body, ["error", "message"]) || "HTTP #{status}"
  end

  defp extract_error(_, status), do: "HTTP #{status}"

  # Remove web_search from Anthropic tool declarations
  defp filter_web_search_anthropic(body) do
    filter_tools_anthropic(body, ["web_search"])
  end

  # Remove specified tools from Anthropic tool declarations
  defp filter_tools_anthropic(body, tools_to_remove) when is_list(tools_to_remove) do
    case body[:tools] do
      tools when is_list(tools) ->
        filtered = Enum.reject(tools, fn t -> t["name"] in tools_to_remove end)
        if filtered == [], do: Map.delete(body, :tools), else: Map.put(body, :tools, filtered)

      _ ->
        body
    end
  end

  defp headers do
    [
      {"x-api-key", api_key()},
      {"anthropic-version", @api_version},
      {"content-type", "application/json"}
    ]
  end

  defp api_key do
    System.get_env("ANTHROPIC_API_KEY") ||
      raise "ANTHROPIC_API_KEY environment variable not set"
  end

  defp tps(tokens, duration_ms) when duration_ms > 0 do
    Float.round(tokens / (duration_ms / 1000), 1)
  end

  defp tps(_, _), do: 0.0
end
