defmodule Lilbots.Names do
  @moduledoc """
  Generates cool agent names from samurai, birds, wines, colors, states, and tribes.
  Examples: musashi-wren, magenta-pinot, crimson-falcon, texas-hawk, seminole-raven
  """

  # MapSet opaqueness through recursive calls — known Dialyzer limitation
  @dialyzer {:no_opaque, generate_unique: 2, generate_unique: 3}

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

  # Single-word US state names
  @states [
    "texas",
    "ohio",
    "utah",
    "iowa",
    "maine",
    "alaska",
    "hawaii",
    "idaho",
    "indiana",
    "kansas",
    "montana",
    "nevada",
    "oregon",
    "vermont",
    "wyoming",
    "arizona",
    "florida",
    "georgia",
    "alabama",
    "colorado",
    "delaware",
    "kentucky",
    "maryland",
    "michigan",
    "missouri",
    "nebraska",
    "oklahoma",
    "tennessee",
    "virginia",
    "wisconsin"
  ]

  # North American indigenous tribe names
  @tribes [
    "apache",
    "navajo",
    "cherokee",
    "sioux",
    "iroquois",
    "mohawk",
    "seminole",
    "choctaw",
    "blackfoot",
    "comanche",
    "shawnee",
    "pawnee",
    "cheyenne",
    "arapaho",
    "hopi",
    "zuni",
    "havasupai",
    "mojave",
    "pima",
    "yaqui",
    "cree",
    "ojibwe",
    "lakota",
    "dakota",
    "crow",
    "nezperce",
    "yakama",
    "salish",
    "chinook",
    "tlingit"
  ]

  @doc """
  Generate a random agent name.
  Randomly picks a pattern from various combinations.
  """
  def generate do
    pattern =
      Enum.random([
        :samurai_bird,
        :color_wine,
        :samurai_wine,
        :color_bird,
        :state_bird,
        :state_wine,
        :tribe_bird,
        :tribe_wine,
        :tribe_color
      ])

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

  def generate(:state_bird) do
    "#{Enum.random(@states)}-#{Enum.random(@birds)}"
  end

  def generate(:state_wine) do
    "#{Enum.random(@states)}-#{Enum.random(@wines)}"
  end

  def generate(:tribe_bird) do
    "#{Enum.random(@tribes)}-#{Enum.random(@birds)}"
  end

  def generate(:tribe_wine) do
    "#{Enum.random(@tribes)}-#{Enum.random(@wines)}"
  end

  def generate(:tribe_color) do
    "#{Enum.random(@tribes)}-#{Enum.random(@colors)}"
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
    raise RuntimeError,
          "Unable to generate unique name after #{@max_attempts} attempts. Name space exhausted."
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
      colors: @colors,
      states: @states,
      tribes: @tribes
    }
  end
end
