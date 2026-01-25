defmodule Lilbots.MetaPresets.Patterns.Taboo do
  @moduledoc """
  Taboo Game pattern: Describe words without using forbidden words.

  Structure:
  - Host: Sets up rounds with target and forbidden words, awards points
  - Describer: Gives clues without using forbidden words
  - Guesser: Tries to guess the target word
  - Judge: Validates clues for rule violations

  Phases per round:
  1. Setup - Host sets target word and forbidden words
  2. Clue - Describer gives clue
  3. Guess - Guesser attempts to guess
  4. Ruling - Judge validates and Host awards points

  Tools used:
  - set_forbidden_words: Host sets up the round
  - check_forbidden_words: Judge validates clues
  - add_score: Host awards points
  - leaderboard: Display standings
  """

  alias Lilbots.MetaPresets.MetaPreset

  @rounds 5
  @points_correct 100
  @points_violation -50

  @doc """
  Returns the Taboo meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :taboo,
      name: "Taboo",
      description: "Word guessing game where clue-givers must avoid forbidden words",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 5,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    [
      %{
        id: :host,
        name: "Host",
        description: "Game master - sets up rounds with forbidden words and awards points",
        required: true,
        tools: [:set_forbidden_words, :add_score, :leaderboard]
      },
      %{
        id: :describer,
        name: "Describer",
        description: "Gives clues without using forbidden words",
        required: true,
        tools: []
      },
      %{
        id: :guesser,
        name: "Guesser",
        description: "Tries to guess the target word from clues",
        required: true,
        tools: []
      },
      %{
        id: :judge,
        name: "Judge",
        description: "Validates clues for forbidden word violations",
        required: true,
        tools: [:check_forbidden_words]
      }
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
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO GAME - INTRODUCTION
      Topic: "{{topic}}"
      Your role: Host

      Players:
      {{participants}}

      Welcome to Taboo! You are the host.

      Rules to explain:
      - Each round, the Describer must get the Guesser to say the TARGET word
      - The Describer CANNOT use any of the FORBIDDEN words in their clues
      - The Judge will check for violations
      - #{@points_correct} points for correct guess, #{@points_violation} penalty for violations
      - #{@rounds} rounds total

      Today's theme is "{{topic}}" - all target words will relate to this!

      Introduce the players by name and get everyone excited!
      """
    }
  end

  defp round_phases(round_num) do
    [
      setup_phase(round_num),
      clue_phase(round_num),
      guess_phase(round_num),
      ruling_phase(round_num)
    ]
  end

  defp setup_phase(round_num) do
    %{
      id: :"setup_#{round_num}",
      name: "Round #{round_num} - Setup",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO - ROUND #{round_num} SETUP
      Your role: Host
      Topic: "{{topic}}"

      Use the `set_forbidden_words` tool to set up this round.

      Choose a target word related to "{{topic}}" and 4-5 forbidden words that:
      - Are closely related to the target
      - Would be the most obvious clues
      - Make the game challenging but fair

      After setting up, announce to the players (especially the Describer) that the round is ready.
      DO NOT reveal the target word or forbidden words aloud!
      Just say something like "Round #{round_num} is set! Describer, you may begin giving clues."
      """
    }
  end

  defp clue_phase(round_num) do
    %{
      id: :"clue_#{round_num}",
      name: "Round #{round_num} - Clue",
      speakers: [:describer],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO - ROUND #{round_num} CLUE
      Your role: Describer

      The host has set up a target word for you to describe.
      You need to get the Guesser to say the target word.

      IMPORTANT RULES:
      - You CANNOT use the target word itself
      - You CANNOT use any of the forbidden words
      - You can give multiple clues, descriptions, or hints
      - Be creative! Use synonyms, categories, examples, or wordplay

      Give your best clues now. The Judge will check for violations.
      """
    }
  end

  defp guess_phase(round_num) do
    %{
      id: :"guess_#{round_num}",
      name: "Round #{round_num} - Guess",
      speakers: [:guesser],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO - ROUND #{round_num} GUESS
      Your role: Guesser

      The Describer just gave you clues:
      {{last_response}}

      Based on these clues, make your guess!
      - State your guess clearly as a single word
      - You can explain your reasoning briefly
      - Be confident!
      """
    }
  end

  defp ruling_phase(round_num) do
    %{
      id: :"ruling_#{round_num}",
      name: "Round #{round_num} - Ruling",
      speakers: [:judge, :host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO - ROUND #{round_num} RULING
      Your role: {{role}}

      Review the round:
      {{transcript}}

      If you are the JUDGE:
      1. Use `check_forbidden_words` with the Describer's clue to check for violations
      2. Announce if the clue was VALID or had VIOLATIONS
      3. State whether the guess matches the target (based on context)

      If you are the HOST:
      1. Wait for the Judge's ruling
      2. Use `add_score` to award points:
         - Correct guess with valid clue: #{@points_correct} points to Describer
         - Violation detected: #{@points_violation} points to Describer
      3. Reveal the target word and forbidden words for this round
      4. Use `leaderboard` to show current standings
      """
    }
  end

  defp finale_phase do
    %{
      id: :finale,
      name: "Final Results",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TABOO - FINALE
      Your role: Host

      The game is complete! Review:
      {{transcript}}

      Your tasks:
      1. Use `leaderboard` to display final standings
      2. Announce the WINNER with fanfare!
      3. Highlight memorable moments (great clues, close calls, funny violations)
      4. Thank everyone for playing
      """
    }
  end
end
