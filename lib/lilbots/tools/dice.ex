defmodule Lilbots.Tools.Dice do
  @moduledoc """
  Dice rolling tool for games.
  """

  alias Lilbots.Tools.Tool

  @doc """
  Returns the dice tool definition.
  """
  def definition do
    Tool.new(%{
      id: :dice,
      name: "Roll Dice",
      description:
        "Roll one or more dice. Use standard dice notation like '2d6' (two six-sided dice) or 'd20' (one twenty-sided die).",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "notation" => %{
            "type" => "string",
            "description" => "Dice notation (e.g., 'd6', '2d10', '3d6+5')"
          }
        },
        "required" => ["notation"]
      },
      execute: &execute/1
    })
  end

  @doc """
  Execute a dice roll.
  """
  def execute(%{"notation" => notation}) do
    case parse_notation(notation) do
      {:ok, count, sides, modifier} ->
        rolls = for _ <- 1..count, do: :rand.uniform(sides)
        total = Enum.sum(rolls) + modifier

        result =
          if count == 1 and modifier == 0 do
            "Rolled #{notation}: #{total}"
          else
            rolls_str = Enum.join(rolls, ", ")

            if modifier != 0 do
              sign = if modifier > 0, do: "+", else: ""
              "Rolled #{notation}: [#{rolls_str}] #{sign}#{modifier} = #{total}"
            else
              "Rolled #{notation}: [#{rolls_str}] = #{total}"
            end
          end

        {:ok, result}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def execute(_), do: {:error, "Missing required parameter: notation"}

  defp parse_notation(notation) do
    # Match patterns like "d6", "2d10", "3d6+5", "d20-2"
    regex = ~r/^(\d*)d(\d+)([+-]\d+)?$/i

    case Regex.run(regex, String.downcase(notation)) do
      [_, count_str, sides_str, modifier_str] ->
        count = if count_str == "", do: 1, else: String.to_integer(count_str)
        sides = String.to_integer(sides_str)
        modifier = parse_modifier(modifier_str)

        cond do
          count < 1 or count > 100 ->
            {:error, "Dice count must be between 1 and 100"}

          sides < 2 or sides > 1000 ->
            {:error, "Dice sides must be between 2 and 1000"}

          true ->
            {:ok, count, sides, modifier}
        end

      [_, count_str, sides_str] ->
        count = if count_str == "", do: 1, else: String.to_integer(count_str)
        sides = String.to_integer(sides_str)
        {:ok, count, sides, 0}

      _ ->
        {:error, "Invalid dice notation. Use format like 'd6', '2d10', or '3d6+5'"}
    end
  end

  defp parse_modifier(nil), do: 0
  defp parse_modifier(""), do: 0
  defp parse_modifier(str), do: String.to_integer(str)
end
