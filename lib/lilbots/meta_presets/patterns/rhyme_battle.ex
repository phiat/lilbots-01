defmodule Lilbots.MetaPresets.Patterns.RhymeBattle do
  @moduledoc """
  Rhyme Battle pattern: Poetry competition where poets write verses
  that rhyme and compete for the best work.

  Structure:
  - Host: Announces themes and awards points
  - Poets (2-4): Write verses on each theme
  - Judge: Validates rhymes and quality

  Phases per round:
  1. Theme - Host announces the theme/prompt
  2. Compose - Poets write their verses (parallel)
  3. Validate - Judge checks rhymes and rates quality
  4. Score - Host awards points

  Tools used:
  - rhyme_check: Judge validates rhyme quality
  - add_score: Host awards points
  - leaderboard: Display standings
  """

  alias Lilbots.MetaPresets.MetaPreset

  @rounds 3
  @points_first 100
  @points_second 60
  @points_third 30

  @doc """
  Returns the Rhyme Battle meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :rhyme_battle,
      name: "Rhyme Battle",
      description: "Poetry competition with rhyme validation and scoring",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 6,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    poets =
      for i <- 1..4 do
        %{
          id: :"poet_#{i}",
          name: "Poet #{i}",
          description: "Wordsmith competing to create the best rhymes",
          required: i <= 2,
          tools: []
        }
      end

    [
      %{
        id: :host,
        name: "Host",
        description: "Announces themes and awards points based on judge's evaluation",
        required: true,
        tools: [:add_score, :leaderboard]
      },
      %{
        id: :judge,
        name: "Judge",
        description: "Validates rhymes and evaluates verse quality",
        required: true,
        tools: [:rhyme_check]
      }
      | poets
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
      RHYME BATTLE - INTRODUCTION
      Topic: "{{topic}}"
      Your role: Host

      Poets competing today:
      {{participants}}

      Welcome to the Rhyme Battle! You are the host.

      Rules to explain:
      - #{@rounds} themed rounds of poetic combat
      - Each round, poets write verses on an announced theme
      - Verses should RHYME and be creative!
      - The Judge will validate rhymes and rate quality
      - Scoring: 1st place = #{@points_first}, 2nd = #{@points_second}, 3rd = #{@points_third}
      - Today's overall theme is "{{topic}}"

      Hype up the poets and build anticipation!
      """
    }
  end

  defp round_phases(round_num) do
    [
      theme_phase(round_num),
      compose_phase(round_num),
      validate_phase(round_num),
      score_phase(round_num)
    ]
  end

  defp theme_phase(round_num) do
    %{
      id: :"theme_#{round_num}",
      name: "Round #{round_num} - Theme",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      RHYME BATTLE - ROUND #{round_num} THEME
      Your role: Host
      Overall topic: "{{topic}}"

      Announce a specific theme for this round!

      Guidelines:
      - Theme should relate to "{{topic}}"
      - Make it inspiring but challenging
      - Give poets something concrete to work with
      - Build excitement with your announcement

      Example themes: "first love", "midnight adventures", "digital dreams"

      Announce the theme dramatically and tell the poets to BEGIN!
      """
    }
  end

  defp compose_phase(round_num) do
    %{
      id: :"compose_#{round_num}",
      name: "Round #{round_num} - Compose",
      speakers: [:poet_1, :poet_2, :poet_3, :poet_4],
      turns: 1,
      turn_order: :parallel,
      prompt_template: """
      RHYME BATTLE - ROUND #{round_num} COMPOSE
      Your role: {{role}} (Poet)

      The theme was just announced:
      {{last_response}}

      Write your verse now!

      Guidelines:
      - Write 4-8 lines of poetry
      - MUST include rhymes (at least 2 rhyming pairs)
      - Be creative, evocative, and on-theme
      - Show off your wordsmith skills!

      Write your poem now. Make every word count!
      """
    }
  end

  defp validate_phase(round_num) do
    %{
      id: :"validate_#{round_num}",
      name: "Round #{round_num} - Validate",
      speakers: [:judge],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      RHYME BATTLE - ROUND #{round_num} VALIDATION
      Your role: Judge

      Review all the verses:
      {{transcript}}

      Your tasks:
      1. For each poet's verse, use `rhyme_check` to verify their rhymes
         - Pick key rhyming word pairs and check them
      2. Rate each verse on:
         - Rhyme quality (are the rhymes solid?)
         - Creativity and imagery
         - How well it fits the theme
      3. RANK the poets: 1st, 2nd, 3rd, etc.
      4. Provide brief feedback for each poet

      Be fair, constructive, and celebrate great wordplay!
      """
    }
  end

  defp score_phase(round_num) do
    %{
      id: :"score_#{round_num}",
      name: "Round #{round_num} - Score",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      RHYME BATTLE - ROUND #{round_num} SCORING
      Your role: Host

      The Judge has given their evaluation:
      {{last_response}}

      Your tasks:
      1. Based on the Judge's ranking, use `add_score`:
         - 1st place: #{@points_first} points
         - 2nd place: #{@points_second} points
         - 3rd place: #{@points_third} points
      2. Announce the scores dramatically
      3. Use `leaderboard` to show current standings
      4. Tease the next round (if not the last)

      Keep the energy high!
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
      RHYME BATTLE - FINALE
      Your role: Host

      The battle is complete!
      {{transcript}}

      Your tasks:
      1. Use `leaderboard` for final standings
      2. Crown the CHAMPION poet with fanfare!
      3. Quote memorable lines from the competition
      4. Thank all the poets for their creativity
      5. Close out the show in style

      Make this finale unforgettable!
      """
    }
  end
end
