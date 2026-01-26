defmodule Lilbots.Tools.Calculator do
  @moduledoc """
  Safe calculator tool for agents.

  Evaluates mathematical expressions without arbitrary code execution.
  Supports basic arithmetic, parentheses, and common math functions.
  """

  alias Lilbots.Tools.Tool

  @doc """
  Tool definition for calculator.
  """
  def definition do
    Tool.new(%{
      id: :calculator,
      name: "calculator",
      description: """
      Evaluate a mathematical expression. Supports:
      - Basic arithmetic: +, -, *, /, ^, %
      - Parentheses for grouping
      - Numbers (integers and decimals)
      Use this instead of trying to compute math in your head.
      """,
      parameters: %{
        "type" => "object",
        "properties" => %{
          "expression" => %{
            "type" => "string",
            "description" =>
              "Mathematical expression to evaluate (e.g., '2 + 3 * 4', '(10 - 2) / 4', '2^8')"
          }
        },
        "required" => ["expression"]
      },
      execute: &execute/1
    })
  end

  @doc """
  Execute the calculator tool - evaluate a math expression.
  """
  def execute(%{"expression" => expression}) when is_binary(expression) do
    case evaluate(expression) do
      {:ok, result} ->
        formatted = format_result(result)
        {:ok, "#{expression} = #{formatted}"}

      {:error, reason} ->
        {:error, "Cannot evaluate '#{expression}': #{reason}"}
    end
  end

  def execute(_args) do
    {:error, "Missing required parameter: expression"}
  end

  @doc """
  Safely evaluate a mathematical expression.

  Only allows:
  - Numbers (integers and floats)
  - Operators: + - * / ^ %
  - Parentheses
  - Whitespace
  """
  def evaluate(expression) when is_binary(expression) do
    # Sanitize: only allow safe characters
    # Allowed: digits, operators, parens, decimal, whitespace
    allowed_chars = ~r/[^0-9+\-*\/\^%\(\)\.\s]/
    sanitized = String.replace(expression, allowed_chars, "")

    if sanitized != expression do
      {:error, "expression contains invalid characters"}
    else
      # Convert ^ to ** for Elixir power operator
      expr = String.replace(sanitized, "^", "**")
      # Convert % to rem() for modulo
      expr = convert_modulo(expr)

      try do
        # Use Code.eval_string with an empty binding and no imports
        # This is safe because we've sanitized the input to only allow math
        {result, _binding} = Code.eval_string(expr, [], [])

        # Convert integer division results to float if needed
        result = ensure_numeric(result)
        {:ok, result}
      rescue
        e in ArithmeticError ->
          {:error, Exception.message(e)}

        e in CompileError ->
          {:error, "invalid expression: #{Exception.message(e)}"}

        _ ->
          {:error, "could not evaluate expression"}
      end
    end
  end

  # Convert modulo operator % to rem() function
  # Handles patterns like "17 % 5" -> "rem(17, 5)"
  defp convert_modulo(expr) do
    Regex.replace(~r/(\d+)\s*%\s*(\d+)/, expr, "rem(\\1, \\2)")
  end

  # Elixir integer division truncates - we need to detect and handle it
  # Actually, Elixir / always returns float, only div() truncates
  # So this should work fine
  defp ensure_numeric(result) when is_number(result), do: result
  defp ensure_numeric(_), do: raise("non-numeric result")

  defp format_result(result) when is_float(result) do
    # Check if it's effectively an integer
    if result == trunc(result) do
      Integer.to_string(trunc(result))
    else
      Float.to_string(Float.round(result, 10))
    end
  end

  defp format_result(result) when is_integer(result) do
    Integer.to_string(result)
  end

  defp format_result(result) do
    inspect(result)
  end
end
