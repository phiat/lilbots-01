defmodule Lilbots.LLM.Anthropic do
  @moduledoc """
  Anthropic Messages API provider.

  Self-contained module for chat completions via the Anthropic API.
  Handles system message extraction, tool format translation, alternating
  message enforcement, and streaming via Anthropic SSE.

  Used by `Lilbots.LLM` when the model starts with `"anthropic/"`.
  """

  require Logger

  alias Lilbots.LLM.SSEParserAnthropic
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

    init_sse_state()

    callback = build_stream_callback(receiver_pid, ref, model, start_time)

    result =
      Req.post(@api_url,
        json: body,
        headers: headers(),
        receive_timeout: 120_000,
        into: callback
      )

    sse_state = collect_sse_state()
    duration_ms = System.monotonic_time(:millisecond) - start_time

    handle_stream_result(result, sse_state, model, duration_ms, receiver_pid, ref)
  end

  defp init_sse_state do
    Process.put(:sse_buffer, "")
    Process.put(:sse_text, "")
    Process.put(:sse_count, 0)
    Process.put(:sse_done, false)
    Process.put(:sse_input_tokens, 0)
    Process.put(:sse_output_tokens, 0)
  end

  defp collect_sse_state do
    %{
      full_text: Process.delete(:sse_text) || "",
      token_count: Process.delete(:sse_count) || 0,
      done?: Process.delete(:sse_done) || false,
      input_tokens: Process.delete(:sse_input_tokens) || 0,
      output_tokens: Process.delete(:sse_output_tokens) || 0,
      buffer: Process.delete(:sse_buffer)
    }
  end

  defp build_stream_callback(receiver_pid, ref, model, start_time) do
    fn {:data, chunk}, {req, resp} ->
      sse_buffer = Process.get(:sse_buffer, "")
      {events, new_buffer} = SSEParserAnthropic.parse(chunk, sse_buffer)
      Process.put(:sse_buffer, new_buffer)

      Enum.each(events, &handle_sse_event(&1, receiver_pid, ref, model, start_time))

      {:cont, {req, resp}}
    end
  end

  defp handle_sse_event({:text, text}, receiver_pid, ref, _model, _start_time) do
    send(receiver_pid, {:llm_token, ref, text})
    Process.put(:sse_text, Process.get(:sse_text, "") <> text)
    Process.put(:sse_count, Process.get(:sse_count, 0) + 1)
  end

  defp handle_sse_event({:input_tokens, n}, _receiver_pid, _ref, _model, _start_time) do
    Process.put(:sse_input_tokens, n)
  end

  defp handle_sse_event({:output_tokens, n}, _receiver_pid, _ref, _model, _start_time) do
    Process.put(:sse_output_tokens, n)
  end

  defp handle_sse_event(:done, receiver_pid, ref, model, start_time) do
    Process.put(:sse_done, true)
    dur = System.monotonic_time(:millisecond) - start_time
    input_t = Process.get(:sse_input_tokens, 0)
    output_t = Process.get(:sse_output_tokens, 0)

    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: dur,
      prompt_tokens: input_t,
      completion_tokens: output_t,
      total_tokens: input_t + output_t,
      tokens_per_second: tps(output_t, dur)
    }

    send(receiver_pid, {:llm_done, ref, Process.get(:sse_text, ""), metrics})
  end

  defp handle_sse_event(_other, _receiver_pid, _ref, _model, _start_time), do: :ok

  defp handle_stream_result({:ok, %{status: 200}}, sse_state, model, duration_ms, receiver_pid, ref) do
    maybe_send_final_done(sse_state, model, duration_ms, receiver_pid, ref)
    :ok
  end

  defp handle_stream_result({:ok, %{status: status, body: resp_body}}, _sse_state, _model, _dur, receiver_pid, ref) do
    error_msg = extract_error(resp_body, status)
    send(receiver_pid, {:llm_error, ref, "API error: #{error_msg}"})
    :ok
  end

  defp handle_stream_result({:error, %{reason: reason}}, _sse_state, _model, _dur, receiver_pid, ref) do
    send(receiver_pid, {:llm_error, ref, "Request failed: #{inspect(reason)}"})
    :ok
  end

  defp maybe_send_final_done(%{done?: true}, _model, _duration_ms, _receiver_pid, _ref), do: :ok
  defp maybe_send_final_done(%{full_text: ""}, _model, _duration_ms, _receiver_pid, _ref), do: :ok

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

    send(receiver_pid, {:llm_done, ref, sse_state.full_text, metrics})
  end

  # ── Tool calling loop ──────────────────────────────────────────────────

  defp chat_with_tools(body, model, round, tool_context, tools_used)
       when round < @max_tool_rounds do
    # Filter web_search from tools if usage limit reached
    ws_max = Keyword.get(tool_context, :web_search_max_uses, 0)
    ws_used = Enum.count(tools_used, &(&1 == "web_search"))

    body =
      if ws_max > 0 and ws_used >= ws_max do
        filter_web_search_anthropic(body)
      else
        body
      end

    start_time = System.monotonic_time(:millisecond)

    Logger.info("=== Anthropic tool call request ===")
    Logger.info("Model: #{model}, Round: #{round}")

    case Req.post(@api_url, json: body, headers: headers(), receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        handle_tool_response(response_body, body, model, start_time, round, tool_context, tools_used)

      {:ok, %{status: status, body: response_body}} ->
        error_msg = extract_error(response_body, status)
        Logger.error("Anthropic API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Anthropic API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp chat_with_tools(_body, _model, round, _tool_context, _tools_used) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  defp handle_tool_response(response_body, body, model, start_time, round, tool_context, tools_used) do
    content = Map.get(response_body, "content", [])
    tool_use_blocks = Enum.filter(content, &(&1["type"] == "tool_use"))

    if tool_use_blocks != [] do
      execute_anthropic_tools(tool_use_blocks, content, body, model, round, tool_context, tools_used)
    else
      build_final_response(response_body, content, model, start_time, round, tools_used)
    end
  end

  defp execute_anthropic_tools(tool_use_blocks, content, body, model, round, tool_context, tools_used) do
    Logger.info("Anthropic tool calls requested: #{length(tool_use_blocks)}")

    called = Enum.map(tool_use_blocks, & &1["name"])
    openai_calls = Enum.map(tool_use_blocks, &tool_use_to_openai_call/1)
    tool_results = Executor.execute_tool_calls(openai_calls, tool_context)

    tool_result_blocks =
      Enum.zip(tool_use_blocks, tool_results)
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
    chat_with_tools(new_body, model, round + 1, tool_context, tools_used ++ called)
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
    {system_msgs, other_msgs} =
      Enum.split_with(messages, fn msg ->
        role(msg) == "system"
      end)

    system =
      case system_msgs do
        [] -> nil
        msgs -> Enum.map_join(msgs, "\n\n", &content/1)
      end

    api_messages =
      other_msgs
      |> Enum.map(fn msg ->
        r = role(msg)

        # Map "tool" role to "user" with tool_result content (for Groq-format tool messages)
        if r == "tool" do
          %{
            "role" => "user",
            "content" => [
              %{
                "type" => "tool_result",
                "tool_use_id" => msg[:tool_call_id] || msg["tool_call_id"] || "unknown",
                "content" => content(msg)
              }
            ]
          }
        else
          %{"role" => r, "content" => content(msg)}
        end
      end)
      |> enforce_alternating()

    {system, api_messages}
  end

  # Merge consecutive messages with the same role to satisfy Anthropic's
  # alternating user/assistant requirement.
  defp enforce_alternating(messages) do
    messages
    |> Enum.chunk_while(
      nil,
      fn msg, acc ->
        cond do
          acc == nil ->
            {:cont, msg}

          acc["role"] == msg["role"] ->
            {:cont, merge_messages(acc, msg)}

          true ->
            {:cont, acc, msg}
        end
      end,
      fn
        nil -> {:cont, []}
        acc -> {:cont, acc, nil}
      end
    )
  end

  defp merge_messages(a, b) do
    %{"role" => a["role"], "content" => merge_content(a["content"], b["content"])}
  end

  defp merge_content(c1, c2) when is_binary(c1) and is_binary(c2), do: c1 <> "\n\n" <> c2
  defp merge_content(c1, c2) when is_list(c1) and is_list(c2), do: c1 ++ c2
  defp merge_content(c1, c2) when is_binary(c1) and is_list(c2), do: [%{"type" => "text", "text" => c1} | c2]
  defp merge_content(c1, c2) when is_list(c1) and is_binary(c2), do: c1 ++ [%{"type" => "text", "text" => c2}]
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

  # Access role from either atom-keyed or string-keyed maps
  defp role(%{role: r}), do: to_string(r)
  defp role(%{"role" => r}), do: to_string(r)
  defp role(_), do: "user"

  # Access content from either atom-keyed or string-keyed maps
  defp content(%{content: c}), do: c
  defp content(%{"content" => c}), do: c
  defp content(_), do: ""

  # Remove web_search from Anthropic tool declarations
  defp filter_web_search_anthropic(body) do
    case body[:tools] do
      tools when is_list(tools) ->
        filtered = Enum.reject(tools, fn t -> t["name"] == "web_search" end)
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
