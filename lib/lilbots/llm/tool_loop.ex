defmodule Lilbots.LLM.ToolLoop do
  @moduledoc """
  Shared tool-calling loop for all LLM providers.

  Orchestrates the execute-tools-then-recurse pattern that is common
  across Groq, Anthropic, and Gemini. Each provider implements a small
  set of callback functions for provider-specific concerns (API call,
  message format, tool detection, etc.).

  ## Required callbacks

  The provider module passed to `run/3` must implement:

  - `make_api_call(body, ctx)` - Make the HTTP request.
    Returns `{:ok, status, response_body}` or `{:error, reason}`.

  - `detect_tool_calls(response_body)` - Inspect the API response.
    Returns `{:tool_calls, tool_data}` or `{:no_tools, response_body}`.

  - `extract_tool_calls(tool_data)` - Convert provider tool format to
    `{called_names, openai_format_calls}` for the executor.

  - `build_tool_messages(tool_data, exec_results, body)` - Append the
    assistant + tool result messages in the provider's format.
    Returns the updated body map.

  - `build_final_response(response_body, ctx)` - Build the
    `{:ok, text, metrics}` tuple from a non-tool response.

  - `filter_tools(body, tools_to_remove)` - Remove named tools from
    the request body. Returns updated body.

  - `handle_api_error(status, response_body, body, ctx)` - Handle
    non-200 API responses. Returns `{:ok, text, metrics}` or
    `{:error, reason}`.
  """

  require Logger

  alias Lilbots.LLM.Behaviour
  alias Lilbots.Tools.Executor

  @max_tool_rounds Application.compile_env(:lilbots, :max_tool_rounds, 10)

  @doc """
  Run the tool-calling loop.

  ## Context map

  The `ctx` map carries state across loop iterations:

      %{
        tool_context: keyword(),     # agent_id, session_id, role_id, web_search_max_uses
        tools_used: [String.t()],    # accumulated tool names
        tool_results: [{name, :ok | :error}],  # for consecutive failure detection
        start_time: integer(),       # System.monotonic_time(:millisecond)
        # ... plus any provider-specific fields
      }
  """
  def run(provider_mod, body, ctx) do
    do_loop(provider_mod, body, 0, ctx)
  end

  defp do_loop(_mod, _body, round, _ctx) when round >= @max_tool_rounds do
    Logger.warning("Max tool rounds (#{round}) reached")
    {:error, "Max tool calling rounds exceeded"}
  end

  defp do_loop(mod, body, round, ctx) do
    # Filter web_search if limit reached
    body =
      if Behaviour.web_search_limit_reached?(ctx.tool_context, ctx.tools_used),
        do: mod.filter_tools(body, ["web_search"]),
        else: body

    # Filter tools that have failed consecutively
    tools_to_disable = Behaviour.tools_to_disable(ctx.tool_results)

    body =
      if tools_to_disable != [] do
        Logger.warning(
          "Disabling tools due to consecutive failures: #{inspect(tools_to_disable)}"
        )

        mod.filter_tools(body, tools_to_disable)
      else
        body
      end

    log_request(body, round, ctx)

    case mod.make_api_call(body, ctx) do
      {:ok, 200, response_body} ->
        handle_success(mod, response_body, body, round, ctx)

      {:ok, status, response_body} ->
        mod.handle_api_error(status, response_body, body, ctx)

      {:error, reason} ->
        Logger.error("API request failed: #{inspect(reason)}")
        {:error, "Request failed: #{inspect(reason)}"}
    end
  end

  defp handle_success(mod, response_body, body, round, ctx) do
    case mod.detect_tool_calls(response_body) do
      {:tool_calls, tool_data} ->
        execute_and_loop(mod, tool_data, body, round, ctx)

      {:no_tools, _response_body} ->
        mod.build_final_response(response_body, ctx)
    end
  end

  defp execute_and_loop(mod, tool_data, body, round, ctx) do
    {called, openai_calls} = mod.extract_tool_calls(tool_data)
    Logger.info("Tool calls requested: #{length(called)}")

    exec_results = Executor.execute_tool_calls(openai_calls, ctx.tool_context)

    # Track tool success/failure for consecutive failure detection
    new_statuses = Behaviour.extract_tool_statuses(called, exec_results)

    new_body = mod.build_tool_messages(tool_data, exec_results, body)

    new_ctx = %{
      ctx
      | tools_used: ctx.tools_used ++ called,
        tool_results: ctx.tool_results ++ new_statuses
    }

    do_loop(mod, new_body, round + 1, new_ctx)
  end

  defp log_request(_body, round, ctx) do
    model = ctx[:model] || "unknown"
    Logger.info("=== Tool call request ===")
    Logger.info("Model: #{model}, Round: #{round}")
  end
end
