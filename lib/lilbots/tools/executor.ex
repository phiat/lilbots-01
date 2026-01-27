defmodule Lilbots.Tools.Executor do
  @moduledoc """
  Executes tool calls returned by the LLM.

  Handles the full tool execution loop:
  1. LLM returns tool_calls
  2. Execute each tool
  3. Format results for LLM
  4. Return to LLM for final response

  ## Injected Context Keys

  Before executing a tool, the following keys are merged into the parsed
  arguments map. They are prefixed with `_` to distinguish them from
  user-supplied parameters. Keys with `nil` values are omitted.

  | Key            | Source              | Description                          |
  |----------------|---------------------|--------------------------------------|
  | `_agent_id`    | `opts[:agent_id]`   | ID of the agent making the call      |
  | `_session_id`  | `opts[:session_id]` | Current meta-preset session ID       |
  | `_role_id`     | `opts[:role_id]`    | Role assigned to the agent in session |

  Tool implementations access these via `Map.get(args, "_agent_id", default)`.
  They should never be listed in a tool's JSON Schema parameters -- the LLM
  does not know about them.
  """

  alias Lilbots.Tools.Registry
  require Logger

  @doc """
  Execute a list of tool calls and return formatted results.

  Each tool call should have:
  - id: Unique call ID (from LLM)
  - function.name: Tool name
  - function.arguments: JSON string of arguments
  """
  def execute_tool_calls(tool_calls, opts \\ []) do
    context = %{
      agent_id: Keyword.get(opts, :agent_id),
      session_id: Keyword.get(opts, :session_id),
      role_id: Keyword.get(opts, :role_id)
    }

    tool_calls
    |> Enum.map(fn call ->
      execute_single(call, context)
    end)
  end

  @doc """
  Execute a single tool call.
  """
  def execute_single(call, context \\ %{})

  # Support old API with just agent_id string
  def execute_single(call, agent_id) when is_binary(agent_id) do
    execute_single(call, %{agent_id: agent_id})
  end

  def execute_single(call, nil), do: execute_single(call, %{})

  def execute_single(call, context) when is_map(context) do
    tool_id = get_in(call, ["function", "name"])
    arguments_json = get_in(call, ["function", "arguments"]) || "{}"
    call_id = Map.get(call, "id", "unknown")

    Logger.info("Executing tool: #{tool_id}")

    # Parse arguments
    case Jason.decode(arguments_json) do
      {:ok, arguments} ->
        # Inject context for tools that need it
        arguments =
          arguments
          |> maybe_put("_agent_id", context[:agent_id])
          |> maybe_put("_session_id", context[:session_id])
          |> maybe_put("_role_id", context[:role_id])

        # Get and execute tool
        result = run_tool(tool_id, arguments)
        format_result(call_id, tool_id, result)

      {:error, _} ->
        format_result(call_id, tool_id, {:error, "Invalid arguments JSON"})
    end
  end

  # Look up and execute a tool, returning {:ok, _} or {:error, _}
  defp run_tool(tool_id, arguments) do
    case Registry.get(tool_id) do
      {:ok, tool} ->
        result = safe_execute(tool, tool_id, arguments)
        log_tool_result(tool_id, result)
        result

      {:error, :not_found} ->
        {:error, "Unknown tool: #{tool_id}"}
    end
  end

  @default_tool_timeout_ms 15_000

  defp tool_timeout_ms,
    do: Application.get_env(:lilbots, :tool_timeout_ms, @default_tool_timeout_ms)

  defp safe_execute(tool, tool_id, arguments) do
    timeout = tool_timeout_ms()

    task =
      Task.Supervisor.async_nolink(Lilbots.TaskSupervisor, fn ->
        tool.execute.(arguments)
      end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} ->
        result

      nil ->
        Logger.error("Tool #{tool_id} timed out after #{timeout}ms")
        {:error, "Tool execution timed out"}

      {:exit, reason} ->
        Logger.error("Tool #{tool_id} crashed: #{inspect(reason)}")
        {:error, "Tool execution crashed: #{inspect(reason)}"}
    end
  rescue
    e ->
      Logger.error("Tool #{tool_id} failed: #{inspect(e)}")
      {:error, "Tool execution failed: #{Exception.message(e)}"}
  end

  defp log_tool_result(tool_id, {:ok, content}) do
    truncated = String.slice(to_string(content), 0, 200)
    Logger.info("Tool result [#{tool_id}]: #{truncated}")
  end

  defp log_tool_result(tool_id, {:error, reason}) do
    Logger.warning("Tool error [#{tool_id}]: #{reason}")
  end

  @doc """
  Format tool result for LLM message.
  """
  def format_result(call_id, tool_id, {:ok, content}) do
    %{
      role: "tool",
      tool_call_id: call_id,
      name: to_string(tool_id),
      content: to_string(content)
    }
  end

  def format_result(call_id, tool_id, {:error, reason}) do
    %{
      role: "tool",
      tool_call_id: call_id,
      name: to_string(tool_id),
      content: "Error: #{reason}"
    }
  end

  @doc """
  Check if a response contains tool calls.
  """
  def has_tool_calls?(response_body) do
    case get_in(response_body, ["choices", Access.at(0), "message", "tool_calls"]) do
      nil -> false
      [] -> false
      _ -> true
    end
  end

  @doc """
  Extract tool calls from response.
  """
  def get_tool_calls(response_body) do
    get_in(response_body, ["choices", Access.at(0), "message", "tool_calls"]) || []
  end

  @doc """
  Extract assistant message (with tool_calls) for conversation history.
  """
  def get_assistant_message(response_body) do
    get_in(response_body, ["choices", Access.at(0), "message"])
  end

  # Helper to conditionally put a value in a map
  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
