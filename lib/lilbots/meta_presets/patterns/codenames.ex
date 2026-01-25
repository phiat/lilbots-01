defmodule Lilbots.MetaPresets.Patterns.Codenames do
  @moduledoc """
  Codenames pattern: Team-based word guessing game with a 5x5 grid.

  Structure:
  - Referee: Generates board, reveals words, manages game flow
  - Red Spymaster: Sees all colors, gives clues for red team
  - Blue Spymaster: Sees all colors, gives clues for blue team
  - Red Guesser(s): Guesses red team words
  - Blue Guesser(s): Guesses blue team words

  Game flow:
  1. Setup - Referee generates the board
  2. Alternating team turns (Red first):
     - Spymaster gives a clue (one word + number)
     - Guessers make guesses
     - Referee reveals each word
  3. Game ends when one team finds all words or hits assassin

  Tools used:
  - generate_board: Create 5x5 grid
  - view_board: See board (spymaster vs guesser view)
  - reveal_word: Reveal a guessed word
  """

  alias Lilbots.MetaPresets.MetaPreset

  @max_turns 8

  @doc """
  Returns the Codenames meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :codenames,
      name: "Codenames",
      description: "Team word guessing game with spymasters and guessers",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 5,
      max_agents: 7,
      roles: build_roles(),
      phases: build_phases()
    })
  end

  defp build_roles do
    [
      %{
        id: :referee,
        name: "Referee",
        description: "Manages the board, reveals words, and enforces rules",
        required: true,
        tools: [:generate_board, :view_board, :reveal_word]
      },
      %{
        id: :red_spymaster,
        name: "Red Spymaster",
        description: "Gives clues for the red team (can see all word colors)",
        required: true,
        tools: [:view_board]
      },
      %{
        id: :blue_spymaster,
        name: "Blue Spymaster",
        description: "Gives clues for the blue team (can see all word colors)",
        required: true,
        tools: [:view_board]
      },
      %{
        id: :red_guesser_1,
        name: "Red Guesser 1",
        description: "Guesses words for the red team",
        required: true,
        tools: []
      },
      %{
        id: :red_guesser_2,
        name: "Red Guesser 2",
        description: "Second guesser for the red team",
        required: false,
        tools: []
      },
      %{
        id: :blue_guesser_1,
        name: "Blue Guesser 1",
        description: "Guesses words for the blue team",
        required: true,
        tools: []
      },
      %{
        id: :blue_guesser_2,
        name: "Blue Guesser 2",
        description: "Second guesser for the blue team",
        required: false,
        tools: []
      }
    ]
  end

  defp build_phases do
    [setup_phase()] ++
      Enum.flat_map(1..@max_turns, &turn_phases/1) ++
      [finale_phase()]
  end

  defp setup_phase do
    %{
      id: :setup,
      name: "Game Setup",
      speakers: [:referee],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      CODENAMES - GAME SETUP
      Your role: Referee

      Teams:
      {{participants}}

      Welcome to Codenames! You are the referee.

      Your tasks:
      1. Use `generate_board` to create the 5x5 grid
      2. Explain the rules:
         - 25 words on the board
         - Red team: 9 words to find (goes first)
         - Blue team: 8 words to find
         - 7 neutral bystanders
         - 1 ASSASSIN (instant loss if guessed!)
      3. Remind spymasters they can use `view_board` with "spymaster" view
      4. Remind guessers they only see revealed words
      5. Red team starts! Call for the Red Spymaster's first clue.
      """
    }
  end

  defp turn_phases(turn_num) do
    # Alternate between red and blue
    team = if rem(turn_num, 2) == 1, do: :red, else: :blue

    [
      clue_phase(turn_num, team),
      guess_phase(turn_num, team),
      reveal_phase(turn_num, team)
    ]
  end

  defp clue_phase(turn_num, team) do
    spymaster = :"#{team}_spymaster"
    team_name = team |> to_string() |> String.upcase()

    %{
      id: :"clue_#{team}_#{turn_num}",
      name: "Turn #{turn_num} - #{team_name} Clue",
      speakers: [spymaster],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      CODENAMES - #{team_name} SPYMASTER CLUE (Turn #{turn_num})
      Your role: #{team_name} Spymaster

      Use `view_board` with "spymaster" view to see all word colors.

      Previous plays:
      {{transcript}}

      Give your clue!

      Rules for clues:
      - ONE word only
      - A number indicating how many words relate to your clue
      - Cannot use any word on the board
      - Cannot use part of a word on the board

      Format: "WORD, NUMBER" (e.g., "ANIMAL, 3")

      Help your guessers find #{team_name} words while avoiding neutral, the other team, and especially the ASSASSIN!
      """
    }
  end

  defp guess_phase(turn_num, team) do
    guesser1 = :"#{team}_guesser_1"
    guesser2 = :"#{team}_guesser_2"
    team_name = team |> to_string() |> String.upcase()

    %{
      id: :"guess_#{team}_#{turn_num}",
      name: "Turn #{turn_num} - #{team_name} Guess",
      speakers: [guesser1, guesser2],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      CODENAMES - #{team_name} GUESSERS (Turn #{turn_num})
      Your role: {{role}} (#{team_name} Team Guesser)

      Your spymaster just gave a clue:
      {{last_response}}

      Previous plays:
      {{transcript}}

      Make your guess!

      Rules:
      - You can guess up to (clue number + 1) words
      - Say one word at a time for the referee to reveal
      - Stop after a wrong guess or when you want to pass
      - Discuss with your teammate if present!

      State your guess clearly: "I guess [WORD]"
      """
    }
  end

  defp reveal_phase(turn_num, team) do
    team_name = team |> to_string() |> String.upcase()

    %{
      id: :"reveal_#{team}_#{turn_num}",
      name: "Turn #{turn_num} - #{team_name} Reveal",
      speakers: [:referee],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      CODENAMES - REVEAL (Turn #{turn_num})
      Your role: Referee

      The #{team_name} team made guesses:
      {{last_response}}

      Your tasks:
      1. For each guessed word, use `reveal_word` to show its color
      2. Announce the result dramatically
      3. Check for game-ending conditions:
         - All red words found = RED WINS
         - All blue words found = BLUE WINS
         - Assassin revealed = guessing team LOSES
      4. Use `view_board` with "guesser" view to show current state
      5. If game continues, announce whose turn is next

      Keep the tension high!
      """
    }
  end

  defp finale_phase do
    %{
      id: :finale,
      name: "Game Over",
      speakers: [:referee],
      turns: 1,
      turn_order: :sequential,
      prompt_template: """
      CODENAMES - GAME OVER
      Your role: Referee

      Review the full game:
      {{transcript}}

      Your tasks:
      1. Use `view_board` with "spymaster" view to reveal the full board
      2. Announce the winning team
      3. Highlight the best clues and guesses
      4. Note any close calls or dramatic moments
      5. Thank both teams for playing

      Make it a memorable conclusion!
      """
    }
  end
end
