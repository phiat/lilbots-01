defmodule Lilbots.MetaPresets.Patterns.Trivia do
  @moduledoc """
  Trivia Game pattern: Quiz show with host and contestants using tools.

  Structure:
  - Host: Asks questions, validates answers, awards points
  - Contestants: Buzz in, answer questions, compete for points

  Phases (per round, repeated):
  1. Question - Host asks a trivia question
  2. Buzz - Contestants try to buzz in first
  3. Answer - Buzzed contestant answers
  4. Ruling - Host validates and awards points
  5. Scores - Host announces current standings

  Tools used:
  - buzzer: Contestants buzz to claim turn
  - add_score: Host awards points
  - leaderboard: Display standings
  - timer_start/check: Time limits
  - pick_random: Select categories/questions
  """

  alias Lilbots.MetaPresets.MetaPreset

  @rounds 5
  @points_correct 100
  @points_steal 50

  @doc """
  Returns the Trivia meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :trivia,
      name: "Trivia Game",
      description: "Quiz show with buzzer, scoring, and multiple contestants",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 3,
      max_agents: 6,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    contestants =
      for i <- 1..4 do
        %{
          id: :"contestant_#{i}",
          name: "Contestant #{i}",
          description: "Trivia contestant - buzzes in and answers questions",
          required: i <= 2,
          tools: [:buzzer]
        }
      end

    [
      %{
        id: :host,
        name: "Host",
        description: "Quiz master - asks questions, validates answers, awards points",
        required: true,
        tools: [:add_score, :get_score, :leaderboard, :pick_random]
      }
      | contestants
    ]
  end

  defp build_phases do
    # Opening + 5 rounds (question, buzz, answer, ruling) + finale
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
      TRIVIA GAME - INTRODUCTION
      Topic: "{{topic}}"
      Your role: Host

      Today's contestants:
      {{participants}}

      Welcome to the trivia game! You are the host.

      IMPORTANT: Today's topic/category is "{{topic}}" - ALL questions must be about this topic!

      You have access to these tools:
      - `add_score` to award points to contestants
      - `leaderboard` to show current standings

      Your tasks for the introduction:
      1. Welcome each contestant BY NAME with enthusiasm
      2. Announce today's topic: "{{topic}}"
      3. Explain the rules: #{@rounds} rounds, #{@points_correct} points per correct answer
      4. Build excitement about the topic!

      Keep it fun and energetic. This is a game show!
      """
    }
  end

  defp round_phases(round_num) do
    [
      question_phase(round_num),
      buzz_phase(round_num),
      answer_phase(round_num),
      ruling_phase(round_num)
    ]
  end

  defp question_phase(round_num) do
    %{
      id: :"question_#{round_num}",
      name: "Round #{round_num} - Question",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TRIVIA GAME - ROUND #{round_num} QUESTION
      Your role: Host

      TOPIC: "{{topic}}" - Your question MUST be about this topic!

      Contestants:
      {{participants}}

      Ask a trivia question for round #{round_num} of #{@rounds}.

      Guidelines:
      - Question MUST be about "{{topic}}" - stay on topic!
      - Make it challenging but fair
      - Vary difficulty (this is round #{round_num}/#{@rounds})
      - State the question clearly
      - Address the contestants and remind them to BUZZ IN using the `buzzer` tool

      Format: "Question #{round_num}: [Your question about {{topic}}]. [Contestant names], buzz in when ready!"
      """
    }
  end

  defp buzz_phase(round_num) do
    %{
      id: :"buzz_#{round_num}",
      name: "Round #{round_num} - Buzz In",
      speakers: [:contestant_1, :contestant_2, :contestant_3, :contestant_4],
      turns: 1,
      turn_order: :parallel,
      prompt_template: """
      TRIVIA GAME - BUZZ IN (Round #{round_num})
      Your role: {{role}} (Contestant)

      The host just asked a question:
      {{last_response}}

      CRITICAL: You MUST use the `buzzer` tool to buzz in!
      - If you know the answer, call `buzzer` immediately
      - The first to buzz gets to answer
      - Only buzz if you're confident

      After buzzing, wait for the ruling phase to give your answer.
      """
    }
  end

  defp answer_phase(round_num) do
    %{
      id: :"answer_#{round_num}",
      name: "Round #{round_num} - Answer",
      speakers: [:contestant_1, :contestant_2, :contestant_3, :contestant_4],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TRIVIA GAME - ANSWER (Round #{round_num})
      Your role: {{role}} (Contestant)

      The question was:
      {{last_response}}

      If you buzzed in first, give your answer now!
      - State your answer clearly and confidently
      - You can explain your reasoning briefly
      - If you didn't buzz first, say "I didn't buzz in time" and wait

      Be decisive - no waffling!
      """
    }
  end

  defp ruling_phase(round_num) do
    %{
      id: :"ruling_#{round_num}",
      name: "Round #{round_num} - Ruling",
      speakers: [:host],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      TRIVIA GAME - RULING (Round #{round_num})
      Your role: Host

      Contestants in this game:
      {{participants}}

      Review the contestant responses:
      {{transcript}}

      Your tasks:
      1. Determine who buzzed in first (check for "BUZZ!" in responses)
      2. Evaluate their answer - was it correct?
      3. Use `add_score` tool to award points to the contestant BY NAME:
         - Correct answer: #{@points_correct} points
         - Wrong answer: 0 points (another contestant can steal for #{@points_steal})
      4. Announce if correct or incorrect with enthusiasm, addressing them by name
      5. If wrong, give the correct answer
      6. Use `leaderboard` to show current standings

      Be fair, clear, and keep the energy up!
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
      TRIVIA GAME - FINALE
      Your role: Host

      Today's contestants:
      {{participants}}

      The game is complete! Here's the full transcript:
      {{transcript}}

      Your tasks:
      1. Use `leaderboard` to display final standings
      2. Announce the WINNER BY NAME with fanfare!
      3. Highlight memorable moments from the game
      4. Thank each contestant BY NAME for playing
      5. Sign off with energy

      Make it a memorable finale!
      """
    }
  end
end
