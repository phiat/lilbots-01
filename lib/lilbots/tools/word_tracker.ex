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
      description:
        "Add a word to the word chain. Validates that the word hasn't been used and follows chain rules.",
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
      do_add_word(key, word, word_lower, player)
    end
  end

  def execute_add(_), do: {:error, "Missing required parameter: word"}

  defp do_add_word(key, original_word, word_lower, player) do
    case :ets.lookup(@table, key) do
      [{^key, %{words: words, used: used}}] ->
        validate_and_add(key, words, used, original_word, word_lower, player)

      [] ->
        add_word_to_chain(key, [], MapSet.new(), word_lower, player)
    end
  end

  defp validate_and_add(key, words, used, original_word, word_lower, player) do
    cond do
      MapSet.member?(used, word_lower) ->
        {:error, "Word '#{original_word}' has already been used in this chain!"}

      words == [] ->
        add_word_to_chain(key, words, used, word_lower, player)

      true ->
        validate_chain_rule(key, words, used, original_word, word_lower, player)
    end
  end

  defp validate_chain_rule(key, [{last_word, _, _} | _] = words, used, original_word, word_lower, player) do
    last_letter = String.last(last_word)
    first_letter = String.first(word_lower)

    if last_letter == first_letter do
      add_word_to_chain(key, words, used, word_lower, player)
    else
      {:error,
       "Chain broken! '#{original_word}' must start with '#{last_letter}' (last letter of '#{last_word}')"}
    end
  end

  # Prepend for O(1) insertion, reverse when displaying
  defp add_word_to_chain(key, words, used, word, player) do
    new_entry = {word, player, DateTime.utc_now()}
    new_words = [new_entry | words]
    new_used = MapSet.put(used, word)
    :ets.insert(@table, {key, %{words: new_words, used: new_used}})

    chain_length = length(new_words)
    {:ok, "Added '#{word}' to chain. Chain length: #{chain_length}"}
  end

  def execute_list(args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :words}

    case :ets.lookup(@table, key) do
      [{^key, %{words: words}}] when words != [] ->
        # Reverse to get chronological order (we prepend for O(1) insert)
        ordered = Enum.reverse(words)

        chain =
          ordered
          |> Enum.with_index(1)
          |> Enum.map_join("\n", fn {{word, player, _time}, index} ->
            "#{index}. #{word} (#{player})"
          end)

        # First element in reversed list is the last word added
        {last_word, _, _} = hd(words)
        next_letter = String.last(last_word)

        {:ok,
         "Word Chain (#{length(words)} words):\n#{chain}\n\nNext word must start with: '#{next_letter}'"}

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
      [{^key, %{words: [head | _]}}] ->
        {word, _, _} = head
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
      [{^key, %{words: words}}] -> length(words)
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
