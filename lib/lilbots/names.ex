defmodule Lilbots.Names do
  @moduledoc """
  Generates cool agent names from samurai, birds, wines, and colors.
  Examples: musashi-wren, magenta-pinot, crimson-falcon, miyamoto-merlot
  """

  @samurai [
    "musashi",
    "miyamoto",
    "kojiro",
    "sasaki",
    "jubei",
    "yagyu",
    "masamune",
    "date",
    "nobunaga",
    "oda",
    "ieyasu",
    "tokugawa",
    "shingen",
    "takeda",
    "kenshin",
    "uesugi",
    "hanzo",
    "hattori",
    "goemon",
    "ishikawa",
    "munenori",
    "sekishu",
    "bokuden",
    "tsukahara"
  ]

  @birds [
    "wren",
    "falcon",
    "hawk",
    "raven",
    "crow",
    "sparrow",
    "finch",
    "swift",
    "heron",
    "crane",
    "owl",
    "eagle",
    "kite",
    "osprey",
    "merlin",
    "kestrel",
    "jay",
    "magpie",
    "thrush",
    "lark",
    "dove",
    "swallow",
    "starling",
    "robin"
  ]

  @wines [
    "pinot",
    "merlot",
    "shiraz",
    "cabernet",
    "malbec",
    "zinfandel",
    "riesling",
    "chardonnay",
    "sauvignon",
    "tempranillo",
    "nebbiolo",
    "sangiovese",
    "grenache",
    "mourvedre",
    "viognier",
    "gewurtz",
    "barbera",
    "dolcetto",
    "carmenere",
    "tannat",
    "primitivo",
    "aglianico",
    "montepulciano",
    "corvina"
  ]

  @colors [
    "crimson",
    "azure",
    "cobalt",
    "amber",
    "jade",
    "obsidian",
    "ivory",
    "scarlet",
    "indigo",
    "magenta",
    "vermillion",
    "cerulean",
    "ochre",
    "sienna",
    "umber",
    "viridian",
    "saffron",
    "carmine",
    "burgundy",
    "teal",
    "coral",
    "slate",
    "onyx",
    "pearl"
  ]

  @doc """
  Generate a random agent name.
  Randomly picks a pattern: samurai-bird, color-wine, samurai-wine, color-bird
  """
  def generate do
    pattern = Enum.random([:samurai_bird, :color_wine, :samurai_wine, :color_bird])
    generate(pattern)
  end

  def generate(:samurai_bird) do
    "#{Enum.random(@samurai)}-#{Enum.random(@birds)}"
  end

  def generate(:color_wine) do
    "#{Enum.random(@colors)}-#{Enum.random(@wines)}"
  end

  def generate(:samurai_wine) do
    "#{Enum.random(@samurai)}-#{Enum.random(@wines)}"
  end

  def generate(:color_bird) do
    "#{Enum.random(@colors)}-#{Enum.random(@birds)}"
  end

  @max_names 100

  @doc """
  Generate multiple unique names.
  Limited to #{@max_names} names maximum.
  """
  def generate_many(count) when count > 0 and count <= @max_names do
    generate_unique(count, MapSet.new())
  end

  def generate_many(count) when count > @max_names do
    {:error, "Cannot generate more than #{@max_names} names at once"}
  end

  @max_attempts 1000

  defp generate_unique(0, _seen), do: []

  defp generate_unique(remaining, seen) do
    generate_unique(remaining, seen, 0)
  end

  defp generate_unique(_remaining, _seen, attempts) when attempts >= @max_attempts do
    raise RuntimeError, "Unable to generate unique name after #{@max_attempts} attempts. Name space exhausted."
  end

  defp generate_unique(remaining, seen, attempts) do
    name = generate()

    if MapSet.member?(seen, name) do
      generate_unique(remaining, seen, attempts + 1)
    else
      [name | generate_unique(remaining - 1, MapSet.put(seen, name), 0)]
    end
  end

  @doc """
  List all available name components.
  """
  def components do
    %{
      samurai: @samurai,
      birds: @birds,
      wines: @wines,
      colors: @colors
    }
  end
end
