defmodule Lilbots.MetaPresets.Patterns.Debate do
  @moduledoc """
  Debate pattern: Two opposing sides argue a topic with optional moderator.

  Structure:
  - Pro agent argues in favor
  - Con agent argues against
  - Optional moderator introduces topic and manages flow

  Phases:
  1. Opening - Each side presents their position
  2. Rebuttal - Sides respond to each other's arguments
  3. Cross-examination - Direct questioning
  4. Closing - Final statements
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Debate meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :debate,
      name: "Debate",
      description: "Two sides argue opposing positions on a topic",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 2,
      max_agents: 3,
      roles: [
        %{
          id: :pro,
          name: "Pro",
          description: "Argues in favor of the proposition",
          required: true
        },
        %{
          id: :con,
          name: "Con",
          description: "Argues against the proposition",
          required: true
        },
        %{
          id: :moderator,
          name: "Moderator",
          description: "Introduces topic, enforces rules, summarizes",
          required: false
        }
      ],
      phases: [
        %{
          id: :opening,
          name: "Opening Statements",
          speakers: [:pro, :con],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          This is the OPENING STATEMENTS phase of the debate.
          Topic: {{topic}}

          Present your opening argument clearly and concisely.
          You have one turn to make your initial case.
          """
        },
        %{
          id: :rebuttal,
          name: "Rebuttals",
          speakers: [:con, :pro],
          turns: 2,
          turn_order: :sequential,
          prompt_template: """
          This is the REBUTTAL phase.
          Respond to your opponent's arguments.
          Address their key points and reinforce your position.

          Previous argument:
          {{last_response}}
          """
        },
        %{
          id: :cross,
          name: "Cross-Examination",
          speakers: [:pro, :con],
          turns: 3,
          turn_order: :sequential,
          prompt_template: """
          This is CROSS-EXAMINATION.
          Ask pointed questions to expose weaknesses in your opponent's argument.
          Keep questions focused and direct.
          """
        },
        %{
          id: :closing,
          name: "Closing Statements",
          speakers: [:pro, :con],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          This is your CLOSING STATEMENT.
          Summarize your strongest arguments.
          Address key rebuttals.
          Make your final appeal.
          """
        }
      ]
    })
  end
end
