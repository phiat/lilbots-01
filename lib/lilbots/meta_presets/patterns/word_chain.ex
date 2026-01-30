defmodule Lilbots.MetaPresets.Patterns.WordChain do
  @moduledoc """
  Word Chain pattern: Players take turns adding words where each word
  must start with the last letter of the previous word.

  Structure:
  - Judge: Monitors chain validity, tracks words, awards points
  - Players (3-8): Take turns adding words to the chain

  Rules:
  - Each word must start with the last letter of the previous word
  - No repeated words
  - Judge validates and tracks all words
  - Points for successful additions, game ends on failed chain

  Tools used:
  - track_word: Players add words to the chain
  - list_used_words: Judge views all words
  - add_score: Judge awards points
  """

  alias Lilbots.MetaPresets.MetaPreset

  @max_players 8
  @rounds 10
  @points_per_word 10

  @doc """
  Returns the Word Chain meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :word_chain,
      name: "Word Chain",
      description:
        "Players build a chain where each word starts with the last letter of the previous",
      topology: :ring,
      turn_order: :round_robin,
      min_agents: 4,
      max_agents: @max_players + 1,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    players =
      for i <- 1..@max_players do
        %{
          id: :"player_#{i}",
          name: "Player #{i}",
          description: "Chain player - adds words to the chain following the rules",
          required: i <= 3,
          tools: [:track_word]
        }
      end

    [
      %{
        id: :judge,
        name: "Judge",
        description: "Monitors the chain, validates words, and tracks scores",
        required: true,
        tools: [:list_used_words, :add_score, :leaderboard]
      }
      | players
    ]
  end

  defp build_phases do
    [intro_phase()] ++
      Enum.flat_map(1..@rounds, &round_phases/1) ++
      [finale_phase()]
  end

  defp intro_phase do
    %{
      id: :intro,
      name: "Introduction",
      speakers: [:judge],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      WORD CHAIN - INTRODUCTION
      Topic: "{{topic}}"
      Your role: Judge

      Players:
      {{participants}}

      Welcome to Word Chain! You are the judge.

      Rules to explain:
      - Players take turns adding words to a chain
      - Each word must START with the LAST LETTER of the previous word
      - Example: "apple" -> "elephant" -> "tiger" -> "rainbow"
      - No repeated words allowed!
      - Today's theme is "{{topic}}" - words should relate when possible
      - #{@points_per_word} points per successful word
      - #{@rounds} rounds of play

      Introduce the players and pick someone to start with ANY word!
      """
    }
  end

  defp round_phases(round_num) do
    # Players go in round-robin order through all player slots.
    # The engine skips phases where requires_role has no assigned agents,
    # so both the player turn and the paired judge review are skipped
    # for unassigned player slots.
    player_index = rem(round_num - 1, @max_players) + 1
    player_id = :"player_#{player_index}"

    [
      player_turn_phase(round_num, player_id),
      judge_review_phase(round_num, player_id)
    ]
  end

  defp player_turn_phase(round_num, player_id) do
    %{
      id: :"turn_#{round_num}",
      name: "Round #{round_num} - Player Turn",
      speakers: [player_id],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      WORD CHAIN - ROUND #{round_num}
      Your role: {{role}}
      Topic: "{{topic}}"

      Previous turns:
      {{transcript}}

      It's your turn! Add a word to the chain.

      Rules:
      - Your word MUST start with the last letter of the previous word
      - It cannot be a word already used
      - Try to relate it to "{{topic}}" if possible
      - Use the `track_word` tool to add your word

      Think carefully and add your word!
      """
    }
  end

  defp judge_review_phase(round_num, player_id) do
    %{
      id: :"review_#{round_num}",
      name: "Round #{round_num} - Judge Review",
      requires_role: player_id,
      speakers: [:judge],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      WORD CHAIN - JUDGE REVIEW (Round #{round_num})
      Your role: Judge

      Review the player's move:
      {{last_response}}

      Full transcript:
      {{transcript}}

      Your tasks:
      1. Check if the word was successfully added (the track_word tool validates automatically)
      2. If successful, use `add_score` to award #{@points_per_word} points to the player
      3. If failed (chain broken or duplicate), announce the reason
      4. Use `list_used_words` to show the current chain
      5. Announce who goes next

      Keep the game moving with energy!
      """
    }
  end

  defp finale_phase do
    %{
      id: :finale,
      name: "Final Results",
      speakers: [:judge],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      WORD CHAIN - FINALE
      Your role: Judge

      The game is complete!

      Your tasks:
      1. Use `list_used_words` to show the final chain
      2. Use `leaderboard` to display final scores
      3. Announce the WINNER - the player with the most points!
      4. Celebrate the longest chain achieved
      5. Thank everyone for playing

      Make it memorable!
      """
    }
  end
end
