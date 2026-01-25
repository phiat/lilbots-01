defmodule Lilbots.Tools.ForbiddenWords do
  @moduledoc """
  Tool for Taboo-style games where clue-givers must avoid forbidden words.
  Tracks target word and forbidden words per session.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_forbidden_words

  @doc """
  Initialize the ETS table for forbidden words.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Returns the set_forbidden_words tool definition.
  Used by the host to set up a round with target and forbidden words.
  """
  def set_definition do
    Tool.new(%{
      id: :set_forbidden_words,
      name: "Set Forbidden Words",
      description: "Set the target word and forbidden words for a Taboo round. Only the host should use this.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "target_word" => %{
            "type" => "string",
            "description" => "The word the describer must get others to guess"
          },
          "forbidden_words" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "Words the describer cannot use in their clue (typically 3-5 words)"
          }
        },
        "required" => ["target_word", "forbidden_words"]
      },
      execute: &execute_set/1
    })
  end

  @doc """
  Returns the check_forbidden_words tool definition.
  Used by the judge to validate clues.
  """
  def check_definition do
    Tool.new(%{
      id: :check_forbidden_words,
      name: "Check Forbidden Words",
      description: "Check if a clue contains any forbidden words. Returns violations if any found.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "clue" => %{
            "type" => "string",
            "description" => "The clue text to check for forbidden words"
          }
        },
        "required" => ["clue"]
      },
      execute: &execute_check/1
    })
  end

  def execute_set(%{"target_word" => target, "forbidden_words" => forbidden} = args)
      when is_binary(target) and is_list(forbidden) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :forbidden}

    # Normalize to lowercase for comparison
    target_lower = String.downcase(target)
    forbidden_lower = Enum.map(forbidden, &String.downcase/1)

    :ets.insert(@table, {key, %{target: target_lower, forbidden: forbidden_lower, original_target: target}})

    forbidden_list = Enum.join(forbidden, ", ")
    {:ok, "Round set! Target: '#{target}'. Forbidden words: #{forbidden_list}"}
  end

  def execute_set(_), do: {:error, "Missing required parameters: target_word, forbidden_words"}

  def execute_check(%{"clue" => clue} = args) when is_binary(clue) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    key = {session_id, :forbidden}

    case :ets.lookup(@table, key) do
      [{^key, %{target: target, forbidden: forbidden, original_target: original}}] ->
        clue_lower = String.downcase(clue)
        clue_words = extract_words(clue_lower)

        # Check for target word in clue (not allowed!)
        target_violation = Enum.any?(clue_words, fn word ->
          String.contains?(word, target) or String.contains?(target, word)
        end)

        # Check for forbidden words
        violations =
          Enum.filter(forbidden, fn word ->
            Enum.any?(clue_words, fn clue_word ->
              String.contains?(clue_word, word) or String.contains?(word, clue_word)
            end)
          end)

        cond do
          target_violation ->
            {:ok, "VIOLATION: Clue contains the target word '#{original}'! Invalid clue."}

          violations != [] ->
            {:ok, "VIOLATION: Clue contains forbidden words: #{Enum.join(violations, ", ")}"}

          true ->
            {:ok, "VALID: Clue is clean - no forbidden words detected."}
        end

      [] ->
        {:error, "No forbidden words set for this session. Host must call set_forbidden_words first."}
    end
  end

  def execute_check(_), do: {:error, "Missing required parameter: clue"}

  @doc """
  Get the current target word for a session.
  """
  def get_target(session_id) do
    init()

    key = {session_id, :forbidden}

    case :ets.lookup(@table, key) do
      [{^key, %{original_target: target}}] -> {:ok, target}
      [] -> {:error, :not_set}
    end
  end

  @doc """
  Clear forbidden words for a session.
  """
  def clear_session(session_id) do
    init()

    key = {session_id, :forbidden}
    :ets.delete(@table, key)
    :ok
  end

  # Extract words from text, removing punctuation
  defp extract_words(text) do
    text
    |> String.replace(~r/[^\w\s]/, " ")
    |> String.split(~r/\s+/, trim: true)
  end
end
