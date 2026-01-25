defmodule Lilbots.Tools.WordTracker do
  @moduledoc """
  Tool for word chain games that tracks used words and prevents duplicates.
  Supports checking if words follow chain rules (e.g., next word starts with last letter).
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_word_tracker

  @doc """
  Initialize the ETS table for word tracking.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Returns the track_word tool definition.
  Used by players to add a word to the chain.
  """
  def add_definition do
    Tool.new(%{
      id: :track_word,
      name: "Track Word",
      description: "Add a word to the word chain. Validates that the word hasn't been used and follows chain rules.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "word" => %{
            "type" => "string",
            "description" => "The word to add to the chain"
          }
        },
        "required" => ["word"]
      },
      execute: &execute_add/1
    })
  end

  @doc """
  Returns the list_used_words tool definition.
  Used by judges to see all words in the chain.
  """
  def list_definition do
    Tool.new(%{
      id: :list_used_words,
      name: "List Used Words",
      description: "Show all words used in the current word chain game.",
      parameters: %{
        "type" => "object",
        "properties" => %{},
        "required" => []
      },
      execute: &execute_list/1
    })
  end

  def execute_add(%{"word" => word} = args) when is_binary(word) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    player = Map.get(args, "_agent_id", "unknown")
    key = {session_id, :words}

    word_lower = String.downcase(String.trim(word))

    if word_lower == "" do
      {:error, "Word cannot be empty"}
    else
      case :ets.lookup(@table, key) do
        [{^key, words}] ->
          # Check if word already used
          used_words = Enum.map(words, fn {w, _, _} -> w end)

          if word_lower in used_words do
            {:error, "Word '#{word}' has already been used in this chain!"}
          else
            # Check chain rule: new word must start with last letter of previous word
            case List.last(words) do
              nil ->
                # First word, no rule check needed
                add_word_to_chain(key, words, word_lower, player)

              {last_word, _, _} ->
                last_letter = String.last(last_word)
                first_letter = String.first(word_lower)

                if last_letter == first_letter do
                  add_word_to_chain(key, words, word_lower, player)
                else
                  {:error, "Chain broken! '#{word}' must start with '#{last_letter}' (last letter of '#{last_word}')"}
                end
            end
          end

        [] ->
          # First word in chain
          add_word_to_chain(key, [], word_lower, player)
      end
    end
  end

  def execute_add(_), do: {:error, "Missing required parameter: word"}

  defp add_word_to_chain(key, words, word, player) do
    new_entry = {word, player, DateTime.utc_now()}
    :ets.insert(@table, {key, words ++ [new_entry]})

    chain_length = length(words) + 1
    {:ok, "Added '#{word}' to chain. Chain length: #{chain_length}"}
  end

  def execute_list(args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :words}

    case :ets.lookup(@table, key) do
      [{^key, words}] when words != [] ->
        chain =
          words
          |> Enum.with_index(1)
          |> Enum.map_join("\n", fn {{word, player, _time}, index} ->
            "#{index}. #{word} (#{player})"
          end)

        last_word = words |> List.last() |> elem(0)
        next_letter = String.last(last_word)

        {:ok, "Word Chain (#{length(words)} words):\n#{chain}\n\nNext word must start with: '#{next_letter}'"}

      _ ->
        {:ok, "No words in chain yet. Start the chain with any word!"}
    end
  end

  @doc """
  Get the last word in the chain for a session.
  """
  def get_last_word(session_id) do
    init()

    key = {session_id, :words}

    case :ets.lookup(@table, key) do
      [{^key, words}] when words != [] ->
        {word, _, _} = List.last(words)
        {:ok, word}

      _ ->
        {:error, :empty}
    end
  end

  @doc """
  Get the chain length for a session.
  """
  def chain_length(session_id) do
    init()

    key = {session_id, :words}

    case :ets.lookup(@table, key) do
      [{^key, words}] -> length(words)
      _ -> 0
    end
  end

  @doc """
  Clear words for a session.
  """
  def clear_session(session_id) do
    init()

    key = {session_id, :words}
    :ets.delete(@table, key)
    :ok
  end
end
