defmodule Lilbots.Tools.Tool do
  @moduledoc """
  Struct representing a tool that agents can use.

  Tools are defined with:
  - id: Unique identifier (atom)
  - name: Human-readable name
  - description: What the tool does (used by LLM)
  - parameters: JSON Schema for function parameters
  - execute: Function to execute the tool

  The parameters follow OpenAI function calling JSON schema format.

  ## Injected Context

  At execution time, `Lilbots.Tools.Executor` merges internal context keys
  (`_agent_id`, `_session_id`, `_role_id`) into the arguments map before
  calling `execute`. These keys are not part of the JSON Schema and are
  invisible to the LLM. See `Executor` moduledoc for the full list.
  """

  @enforce_keys [:id, :name, :description, :parameters, :execute]
  defstruct [:id, :name, :description, :parameters, :execute]

  @type t :: %__MODULE__{
          id: atom(),
          name: String.t(),
          description: String.t(),
          parameters: map(),
          execute: (map() -> {:ok, term()} | {:error, term()})
        }

  @doc """
  Create a new tool definition.
  """
  def new(attrs) when is_map(attrs) do
    struct!(__MODULE__, attrs)
  end

  @doc """
  Convert tool to OpenAI-compatible function definition format.
  """
  def to_function_def(%__MODULE__{} = tool) do
    %{
      "type" => "function",
      "function" => %{
        "name" => to_string(tool.id),
        "description" => tool.description,
        "parameters" => tool.parameters
      }
    }
  end
end
