defmodule Lilbots.Tools.Random do
  @moduledoc """
  Randomness tools for games: coin flips, shuffling, drawing cards.
  """

  alias Lilbots.Tools.Tool

  @doc """
  Returns the coin_flip tool definition.
  """
  def coin_definition do
    Tool.new(%{
      id: :coin_flip,
      name: "Coin Flip",
      description: "Flip a coin. Returns heads or tails.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "count" => %{
            "type" => "integer",
            "description" => "Number of coins to flip (default: 1, max: 10)"
          }
        },
        "required" => []
      },
      execute: &execute_coin/1
    })
  end

  @doc """
  Returns the shuffle tool definition.
  """
  def shuffle_definition do
    Tool.new(%{
      id: :shuffle,
      name: "Shuffle",
      description:
        "Randomly shuffle a list of items. Useful for randomizing turn order, dealing cards, etc.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "items" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "List of items to shuffle"
          }
        },
        "required" => ["items"]
      },
      execute: &execute_shuffle/1
    })
  end

  @doc """
  Returns the draw_card tool definition.
  """
  def draw_definition do
    Tool.new(%{
      id: :draw_card,
      name: "Draw Card",
      description:
        "Draw one or more random items from a list (without replacement). Great for card games or random selection.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "deck" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "List of items to draw from"
          },
          "count" => %{
            "type" => "integer",
            "description" => "Number of items to draw (default: 1)"
          }
        },
        "required" => ["deck"]
      },
      execute: &execute_draw/1
    })
  end

  @doc """
  Returns the pick_random tool definition.
  """
  def pick_definition do
    Tool.new(%{
      id: :pick_random,
      name: "Pick Random",
      description:
        "Pick a random item from a list. Unlike draw_card, this doesn't track what's been picked.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "options" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "List of options to pick from"
          }
        },
        "required" => ["options"]
      },
      execute: &execute_pick/1
    })
  end

  def execute_coin(args) do
    count = args |> Map.get("count", 1) |> ensure_integer()

    with :ok <- validate_coin_count(count) do
      flip_coins(count)
    end
  end

  defp ensure_integer(val) when is_binary(val), do: String.to_integer(val)
  defp ensure_integer(val), do: val

  defp validate_coin_count(count) when count < 1, do: {:error, "Must flip at least 1 coin"}

  defp validate_coin_count(count) when count > 10,
    do: {:error, "Cannot flip more than 10 coins at once"}

  defp validate_coin_count(_count), do: :ok

  defp flip_coins(1) do
    result = if :rand.uniform(2) == 1, do: "HEADS", else: "TAILS"
    {:ok, "Coin flip: #{result}"}
  end

  defp flip_coins(count) do
    results = for _ <- 1..count, do: if(:rand.uniform(2) == 1, do: "H", else: "T")
    heads = Enum.count(results, &(&1 == "H"))
    tails = count - heads
    {:ok, "Flipped #{count} coins: #{Enum.join(results, " ")} (#{heads} heads, #{tails} tails)"}
  end

  def execute_shuffle(%{"items" => items}) when is_list(items) do
    if items == [] do
      {:error, "Cannot shuffle empty list"}
    else
      shuffled = Enum.shuffle(items)
      {:ok, "Shuffled: #{Enum.join(shuffled, ", ")}"}
    end
  end

  def execute_shuffle(_), do: {:error, "Missing required parameter: items (array)"}

  def execute_draw(%{"deck" => deck} = args) when is_list(deck) do
    count = Map.get(args, "count", 1)

    count = if is_binary(count), do: String.to_integer(count), else: count

    cond do
      deck == [] ->
        {:error, "Cannot draw from empty deck"}

      count < 1 ->
        {:error, "Must draw at least 1 card"}

      count > length(deck) ->
        {:error, "Cannot draw #{count} cards from deck of #{length(deck)}"}

      true ->
        drawn =
          deck
          |> Enum.shuffle()
          |> Enum.take(count)

        if count == 1 do
          {:ok, "Drew: #{hd(drawn)}"}
        else
          {:ok, "Drew #{count} cards: #{Enum.join(drawn, ", ")}"}
        end
    end
  end

  def execute_draw(_), do: {:error, "Missing required parameter: deck (array)"}

  def execute_pick(%{"options" => options}) when is_list(options) do
    if options == [] do
      {:error, "Cannot pick from empty list"}
    else
      picked = Enum.random(options)
      {:ok, "Picked: #{picked}"}
    end
  end

  def execute_pick(_), do: {:error, "Missing required parameter: options (array)"}
end
