defmodule Lilbots.Tools.Rhyme do
  @moduledoc """
  Tool for checking if words rhyme using suffix matching.
  Supports perfect rhymes, near rhymes, and no rhyme detection.
  """

  alias Lilbots.Tools.Tool

  @doc """
  Returns the rhyme_check tool definition.
  """
  def check_definition do
    Tool.new(%{
      id: :rhyme_check,
      name: "Check Rhyme",
      description: "Check if two words rhyme. Returns PERFECT_RHYME, NEAR_RHYME, or NO_RHYME.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "word1" => %{
            "type" => "string",
            "description" => "First word to compare"
          },
          "word2" => %{
            "type" => "string",
            "description" => "Second word to compare"
          }
        },
        "required" => ["word1", "word2"]
      },
      execute: &execute_check/1
    })
  end

  def execute_check(%{"word1" => word1, "word2" => word2})
      when is_binary(word1) and is_binary(word2) do
    w1 = normalize(word1)
    w2 = normalize(word2)

    cond do
      w1 == "" or w2 == "" ->
        {:error, "Both words must contain at least one letter."}

      w1 == w2 ->
        {:ok, "SAME_WORD: '#{word1}' and '#{word2}' are the same word - not a valid rhyme."}

      perfect_rhyme?(w1, w2) ->
        {:ok, "PERFECT_RHYME: '#{word1}' and '#{word2}' rhyme perfectly!"}

      near_rhyme?(w1, w2) ->
        {:ok, "NEAR_RHYME: '#{word1}' and '#{word2}' have a near/slant rhyme."}

      true ->
        {:ok, "NO_RHYME: '#{word1}' and '#{word2}' do not rhyme."}
    end
  end

  def execute_check(_), do: {:error, "Missing required parameters: word1, word2"}

  # Normalize word for comparison
  defp normalize(word) do
    word
    |> String.downcase()
    |> String.trim()
    |> String.replace(~r/[^\w]/, "")
  end

  # Perfect rhyme: last 2-3 characters match
  defp perfect_rhyme?(w1, w2) do
    len1 = String.length(w1)
    len2 = String.length(w2)

    cond do
      len1 < 2 or len2 < 2 ->
        false

      len1 >= 3 and len2 >= 3 ->
        # Check last 3 characters first
        suffix1 = String.slice(w1, -3, 3)
        suffix2 = String.slice(w2, -3, 3)

        if suffix1 == suffix2 do
          true
        else
          # Fall back to last 2
          String.slice(w1, -2, 2) == String.slice(w2, -2, 2)
        end

      true ->
        # For short words, check last 2 characters
        String.slice(w1, -2, 2) == String.slice(w2, -2, 2)
    end
  end

  # Near rhyme: similar vowel sounds in last syllable or assonance
  defp near_rhyme?(w1, w2) do
    # Check if last vowel + consonant pattern is similar
    v1 = extract_ending_pattern(w1)
    v2 = extract_ending_pattern(w2)

    v1 != "" and v2 != "" and (v1 == v2 or vowel_match?(v1, v2))
  end

  # Extract the last vowel + ending consonants pattern
  defp extract_ending_pattern(word) do
    # Match last vowel and everything after it
    case Regex.run(~r/[aeiou][^aeiou]*$/, word) do
      [pattern] -> pattern
      nil -> ""
    end
  end

  # Check if the vowel sounds match (simplified vowel matching)
  defp vowel_match?(p1, p2) do
    v1 = extract_vowels(p1)
    v2 = extract_vowels(p2)

    v1 == v2 and v1 != ""
  end

  defp extract_vowels(str) do
    String.replace(str, ~r/[^aeiou]/, "")
  end
end
