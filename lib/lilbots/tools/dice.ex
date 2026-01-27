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
        {:ok, format_roll(notation, rolls, total, count, modifier)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def execute(_), do: {:error, "Missing required parameter: notation"}

  defp format_roll(notation, _rolls, total, 1, 0), do: "Rolled #{notation}: #{total}"

  defp format_roll(notation, rolls, total, _count, modifier) do
    rolls_str = Enum.join(rolls, ", ")
    modifier_str = format_modifier(modifier)
    "Rolled #{notation}: [#{rolls_str}]#{modifier_str} = #{total}"
  end

  defp format_modifier(0), do: ""
  defp format_modifier(m) when m > 0, do: " +#{m}"
  defp format_modifier(m), do: " #{m}"

  defp parse_notation(notation) do
    # Match patterns like "d6", "2d10", "3d6+5", "d20-2"
    regex = ~r/^(\d*)d(\d+)([+-]\d+)?$/i

    case Regex.run(regex, String.downcase(notation)) do
      [_, count_str, sides_str, modifier_str] ->
        parse_dice_values(count_str, sides_str, parse_modifier_str(modifier_str))

      [_, count_str, sides_str] ->
        parse_dice_values(count_str, sides_str, 0)

      _ ->
        {:error, "Invalid dice notation. Use format like 'd6', '2d10', or '3d6+5'"}
    end
  end

  defp parse_dice_values(count_str, sides_str, modifier) do
    count = if count_str == "", do: 1, else: String.to_integer(count_str)
    sides = String.to_integer(sides_str)
    validate_dice(count, sides, modifier)
  end

  defp validate_dice(count, _sides, _modifier) when count < 1 or count > 100,
    do: {:error, "Dice count must be between 1 and 100"}

  defp validate_dice(_count, sides, _modifier) when sides < 2 or sides > 1000,
    do: {:error, "Dice sides must be between 2 and 1000"}

  defp validate_dice(count, sides, modifier), do: {:ok, count, sides, modifier}

  defp parse_modifier_str(nil), do: 0
  defp parse_modifier_str(""), do: 0
  defp parse_modifier_str(str), do: String.to_integer(str)
end
