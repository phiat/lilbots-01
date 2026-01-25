defmodule Lilbots.Tools.Executor do
  @moduledoc """
  Executes tool calls returned by the LLM.

  Handles the full tool execution loop:
  1. LLM returns tool_calls
  2. Execute each tool
  3. Format results for LLM
  4. Return to LLM for final response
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
    agent_id = Keyword.get(opts, :agent_id)

    tool_calls
    |> Enum.map(fn call ->
      execute_single(call, agent_id)
    end)
  end

  @doc """
  Execute a single tool call.
  """
  def execute_single(call, agent_id \\ nil) do
    tool_id = get_in(call, ["function", "name"])
    arguments_json = get_in(call, ["function", "arguments"]) || "{}"
    call_id = Map.get(call, "id", "unknown")

    Logger.info("Executing tool: #{tool_id}")

    # Parse arguments
    case Jason.decode(arguments_json) do
      {:ok, arguments} ->
        # Inject agent_id for tools that need it
        arguments =
          if agent_id do
            Map.put(arguments, "_agent_id", agent_id)
          else
            arguments
          end

        # Get and execute tool
        case Registry.get(tool_id) do
          {:ok, tool} ->
            result =
              try do
                tool.execute.(arguments)
              rescue
                e ->
                  Logger.error("Tool #{tool_id} crashed: #{inspect(e)}")
                  {:error, "Tool execution failed: #{Exception.message(e)}"}
              end

            format_result(call_id, tool_id, result)

          {:error, :not_found} ->
            format_result(call_id, tool_id, {:error, "Unknown tool: #{tool_id}"})
        end

      {:error, _} ->
        format_result(call_id, tool_id, {:error, "Invalid arguments JSON"})
    end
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
end
