defmodule Lilbots.LLM.Gemini do
  @moduledoc """
  Google Gemini API provider.

  Self-contained module for chat completions via the Gemini REST API.
  Handles system instruction extraction, tool format translation,
  message role mapping (`assistant` → `model`), and streaming via SSE.

  Used by `Lilbots.LLM` when the model starts with `"gemini/"`.
  """

  require Logger

  alias Lilbots.LLM.{MessagePreparation, SSEParserGemini}
  alias Lilbots.Tools.{Executor, Registry}

  @api_base "https://generativelanguage.googleapis.com/v1beta/models"
  @provider "gemini"
  @max_tool_rounds Application.compile_env(:lilbots, :max_tool_rounds, 10)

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

    {system, api_contents} = prepare_messages(messages)
    api_model = strip_prefix(model)

    body = %{
      contents: api_contents,
      generationConfig: %{
        temperature: temperature,
        maxOutputTokens: max_tokens
      }
    }

    body =
      if system, do: Map.put(body, :systemInstruction, %{parts: [%{text: system}]}), else: body

    body =
      if tool_ids != [] do
        tools = Registry.get_many(tool_ids)
        tool_defs = to_gemini_tools(tools)
        Logger.debug("Sending #{length(tool_defs)} tools to Gemini API")
        Map.put(body, :tools, [%{functionDeclarations: tool_defs}])
      else
        body
      end

    if tool_ids != [] do
      chat_with_tools(body, model, api_model, 0, tool_context, [])
    else
      execute_chat(body, model, api_model)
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

    {system, api_contents} = prepare_messages(messages)
    api_model = strip_prefix(model)

    body = %{
      contents: api_contents,
      generationConfig: %{
        temperature: temperature,
        maxOutputTokens: max_tokens
      }
    }

    body =
      if system, do: Map.put(body, :systemInstruction, %{parts: [%{text: system}]}), else: body

    send(receiver_pid, {:llm_stream_start, ref})
    start_time = System.monotonic_time(:millisecond)

    callback = build_stream_callback(receiver_pid, ref, model, start_time)

    url = "#{@api_base}/#{api_model}:streamGenerateContent?alt=sse"

    result =
      Req.post(url,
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
    prompt_tokens: 0,
    output_tokens: 0
  }

  defp extract_sse_state({:ok, %{private: %{sse_state: state}}}), do: state
  defp extract_sse_state(_), do: @initial_sse_state

  defp build_stream_callback(receiver_pid, ref, model, start_time) do
    fn {:data, chunk}, {req, resp} ->
      state = Req.Response.get_private(resp, :sse_state, @initial_sse_state)
      {events, new_buffer} = SSEParserGemini.parse(chunk, state.buffer)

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

  defp handle_sse_event(
         {:usage, prompt_t, output_t},
         state,
         _receiver_pid,
         _ref,
         _model,
         _start_time
       ) do
    %{state | prompt_tokens: prompt_t, output_tokens: output_t}
  end

  defp handle_sse_event(:done, state, receiver_pid, ref, model, start_time) do
    new_state = %{state | done: true}
    dur = System.monotonic_time(:millisecond) - start_time

    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: dur,
      prompt_tokens: new_state.prompt_tokens,
      completion_tokens: new_state.output_tokens,
      total_tokens: new_state.prompt_tokens + new_state.output_tokens,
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
         _sse,
         _model,
         _dur,
         receiver_pid,
         ref
       ) do
    error_msg = extract_error(resp_body, status)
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
    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: duration_ms,
      prompt_tokens: sse_state.prompt_tokens,
      completion_tokens: sse_state.output_tokens,
      total_tokens: sse_state.prompt_tokens + sse_state.output_tokens,
      tokens_per_second: tps(sse_state.output_tokens, duration_ms)
    }

    send(receiver_pid, {:llm_done, ref, sse_state.text, metrics})
  end

  # ── Tool calling loop ──────────────────────────────────────────────────

  # Entry point - start with empty tool_results history
  defp chat_with_tools(body, model, api_model, round, tool_context, tools_used)
       when round < @max_tool_rounds do
    ctx = %{
      model: model,
      api_model: api_model,
      tool_context: tool_context,
      tools_used: tools_used,
      tool_results: []
    }

    do_chat_with_tools(body, round, ctx)
  end

  defp chat_with_tools(_body, _model, _api_model, round, _tool_context, _tools_used) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  # Internal function with tool_results tracking for consecutive failure detection
  defp do_chat_with_tools(body, round, ctx) when round < @max_tool_rounds do
    # Filter web_search from tools if usage limit reached
    body =
      if Lilbots.LLM.Behaviour.web_search_limit_reached?(ctx.tool_context, ctx.tools_used),
        do: filter_web_search_gemini(body),
        else: body

    # Filter out tools that have failed consecutively
    tools_to_disable = Lilbots.LLM.Behaviour.tools_to_disable(ctx.tool_results)

    body =
      if tools_to_disable != [] do
        Logger.warning(
          "Disabling tools due to consecutive failures: #{inspect(tools_to_disable)}"
        )

        filter_tools_gemini(body, tools_to_disable)
      else
        body
      end

    start_time = System.monotonic_time(:millisecond)

    Logger.info("=== Gemini tool call request ===")
    Logger.info("Model: #{ctx.model}, Round: #{round}")

    url = "#{@api_base}/#{ctx.api_model}:generateContent"

    case Req.post(url, json: body, headers: headers(), receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        handle_tool_response(response_body, body, start_time, round, ctx)

      {:ok, %{status: status, body: response_body}} ->
        error_msg = extract_error(response_body, status)
        Logger.error("Gemini API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Gemini API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp do_chat_with_tools(_body, round, _ctx) do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  defp handle_tool_response(response_body, body, start_time, round, ctx) do
    parts = get_in(response_body, ["candidates", Access.at(0), "content", "parts"]) || []
    fn_calls = Enum.filter(parts, &is_map(&1["functionCall"]))

    if fn_calls != [] do
      execute_gemini_tools(fn_calls, parts, body, round, ctx)
    else
      build_final_response(response_body, parts, ctx.model, start_time, round, ctx.tools_used)
    end
  end

  defp execute_gemini_tools(fn_calls, parts, body, round, ctx) do
    Logger.info("Gemini function calls requested: #{length(fn_calls)}")

    called = Enum.map(fn_calls, & &1["functionCall"]["name"])
    openai_calls = Enum.map(fn_calls, &function_call_to_openai/1)
    exec_results = Executor.execute_tool_calls(openai_calls, ctx.tool_context)

    # Track tool success/failure for consecutive failure detection
    new_statuses = Lilbots.LLM.Behaviour.extract_tool_statuses(called, exec_results)

    fn_response_parts =
      Enum.zip(fn_calls, exec_results)
      |> Enum.map(fn {fc, result} ->
        content_str = result[:content] || result["content"] || ""

        %{
          "functionResponse" => %{
            "name" => fc["functionCall"]["name"],
            "response" => %{"result" => content_str}
          }
        }
      end)

    new_contents =
      body.contents ++
        [%{"role" => "model", "parts" => parts}] ++
        [%{"role" => "user", "parts" => fn_response_parts}]

    new_body = Map.put(body, :contents, new_contents)

    new_ctx = %{
      ctx
      | tools_used: ctx.tools_used ++ called,
        tool_results: ctx.tool_results ++ new_statuses
    }

    do_chat_with_tools(new_body, round + 1, new_ctx)
  end

  defp build_final_response(response_body, parts, model, start_time, round, tools_used) do
    duration_ms = System.monotonic_time(:millisecond) - start_time
    response = extract_text(parts)
    usage = Map.get(response_body, "usageMetadata", %{})

    prompt_t = Map.get(usage, "promptTokenCount", 0)
    output_t = Map.get(usage, "candidatesTokenCount", 0)

    metrics = %{
      provider: @provider,
      model: model,
      duration_ms: duration_ms,
      prompt_tokens: prompt_t,
      completion_tokens: output_t,
      total_tokens: prompt_t + output_t,
      tokens_per_second: tps(output_t, duration_ms),
      tool_rounds: round,
      tools_used: Enum.frequencies(tools_used)
    }

    {:ok, response, metrics}
  end

  # Simple chat without tools
  defp execute_chat(body, model, api_model) do
    start_time = System.monotonic_time(:millisecond)
    url = "#{@api_base}/#{api_model}:generateContent"

    case Req.post(url, json: body, headers: headers(), receive_timeout: 120_000) do
      {:ok, %{status: 200, body: response_body}} ->
        end_time = System.monotonic_time(:millisecond)
        duration_ms = end_time - start_time

        parts = get_in(response_body, ["candidates", Access.at(0), "content", "parts"]) || []
        response = extract_text(parts)
        usage = Map.get(response_body, "usageMetadata", %{})

        prompt_t = Map.get(usage, "promptTokenCount", 0)
        output_t = Map.get(usage, "candidatesTokenCount", 0)

        metrics = %{
          provider: @provider,
          model: model,
          duration_ms: duration_ms,
          prompt_tokens: prompt_t,
          completion_tokens: output_t,
          total_tokens: prompt_t + output_t,
          tokens_per_second: tps(output_t, duration_ms)
        }

        {:ok, response, metrics}

      {:ok, %{status: status, body: response_body}} ->
        error_msg = extract_error(response_body, status)
        Logger.error("Gemini API error (#{status}): #{error_msg}")
        {:error, "API error: #{error_msg}"}

      {:error, %{reason: reason}} ->
        Logger.error("Gemini API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  # ── Message preparation ────────────────────────────────────────────────

  @doc false
  # Extract system message from messages list (Gemini requires it as top-level
  # `systemInstruction` field), convert to Gemini content format with `parts`,
  # and map roles (`assistant` -> `model`).
  def prepare_messages(messages) do
    {system, other_msgs} = MessagePreparation.extract_system(messages)

    api_contents =
      other_msgs
      |> Enum.map(&to_gemini_content/1)
      |> MessagePreparation.enforce_alternating(&merge_contents/2)

    {system, api_contents}
  end

  # Map a generic message to Gemini content format.
  # "tool" role becomes "user" with a functionResponse part.
  # "assistant" role maps to "model".
  defp to_gemini_content(msg) do
    r = MessagePreparation.role(msg)
    c = MessagePreparation.content(msg)

    if r == "tool" do
      tool_call_id = msg[:tool_call_id] || msg["tool_call_id"] || "unknown"

      %{
        "role" => "user",
        "parts" => [
          %{
            "functionResponse" => %{
              "name" => tool_call_id,
              "response" => %{"result" => c}
            }
          }
        ]
      }
    else
      %{"role" => map_role(r), "parts" => [%{"text" => to_string(c)}]}
    end
  end

  # Merge two consecutive same-role Gemini content objects by concatenating parts.
  defp merge_contents(a, b) do
    %{"role" => a["role"], "parts" => (a["parts"] || []) ++ (b["parts"] || [])}
  end

  # ── Tool format translation ────────────────────────────────────────────

  @doc false
  # Convert internal Tool structs to Gemini function declarations.
  # Gemini uses `functionDeclarations` inside a `tools` array.
  def to_gemini_tools(tools) do
    Enum.map(tools, fn tool ->
      %{
        name: to_string(tool.id),
        description: tool.description,
        parameters: tool.parameters
      }
    end)
  end

  @doc false
  # Convert a Gemini functionCall part to OpenAI-format call for the executor.
  def function_call_to_openai(part) do
    fc = part["functionCall"]

    %{
      "id" => "gemini_call_#{:rand.uniform(100_000)}",
      "function" => %{
        "name" => fc["name"],
        "arguments" => Jason.encode!(fc["args"] || %{})
      }
    }
  end

  # ── Helpers ─────────────────────────────────────────────────────────────

  defp strip_prefix("gemini/" <> model), do: model
  defp strip_prefix(model), do: model

  # Map standard roles to Gemini roles
  defp map_role("assistant"), do: "model"
  defp map_role(role), do: role

  # Extract text from Gemini content parts
  defp extract_text(parts) when is_list(parts) do
    parts
    |> Enum.filter(&is_binary(&1["text"]))
    |> Enum.map_join("", & &1["text"])
  end

  defp extract_text(_), do: ""

  defp extract_error(resp_body, status) when is_map(resp_body) do
    get_in(resp_body, ["error", "message"]) || "HTTP #{status}"
  end

  defp extract_error(_, status), do: "HTTP #{status}"

  # Remove web_search from Gemini function declarations
  defp filter_web_search_gemini(body) do
    filter_tools_gemini(body, ["web_search"])
  end

  # Remove specified tools from Gemini function declarations
  defp filter_tools_gemini(body, tools_to_remove) when is_list(tools_to_remove) do
    case body[:tools] do
      tool_groups when is_list(tool_groups) ->
        filtered_groups =
          tool_groups
          |> Enum.map(&filter_tool_group(&1, tools_to_remove))
          |> Enum.reject(&is_nil/1)

        if filtered_groups == [],
          do: Map.delete(body, :tools),
          else: Map.put(body, :tools, filtered_groups)

      _ ->
        body
    end
  end

  defp filter_tool_group(%{functionDeclarations: decls} = group, tools_to_remove)
       when is_list(decls) do
    filtered =
      Enum.reject(decls, fn d ->
        name = d[:name] || d["name"]
        name in tools_to_remove
      end)

    if filtered == [], do: nil, else: %{group | functionDeclarations: filtered}
  end

  defp filter_tool_group(other, _tools_to_remove), do: other

  defp headers do
    [
      {"x-goog-api-key", api_key()},
      {"content-type", "application/json"}
    ]
  end

  defp api_key do
    System.get_env("GEMINI_API_KEY") ||
      raise "GEMINI_API_KEY environment variable not set"
  end

  defp tps(tokens, duration_ms) when duration_ms > 0 do
    Float.round(tokens / (duration_ms / 1000), 1)
  end

  defp tps(_, _), do: 0.0
end
