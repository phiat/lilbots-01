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
          DEBATE - OPENING STATEMENTS
          Topic: "{{topic}}"
          Your assigned position: {{role}}

          IMPORTANT: You MUST argue the position assigned to you:
          - If your position is "pro": Argue IN FAVOR - the proposition is TRUE and beneficial
          - If your position is "con": Argue AGAINST - the proposition is FALSE or harmful

          Present your opening argument. Make your strongest case for your assigned position.
          """
        },
        %{
          id: :rebuttal,
          name: "Rebuttals",
          speakers: [:con, :pro],
          turns: 2,
          turn_order: :sequential,
          prompt_template: """
          DEBATE - REBUTTAL PHASE
          Topic: "{{topic}}"
          Your assigned position: {{role}}

          Remember your position:
          - "pro" = Argue IN FAVOR (proposition is true/good)
          - "con" = Argue AGAINST (proposition is false/harmful)

          Your opponent said:
          {{last_response}}

          Counter their arguments and reinforce YOUR assigned position.
          """
        },
        %{
          id: :cross,
          name: "Cross-Examination",
          speakers: [:pro, :con],
          turns: 3,
          turn_order: :sequential,
          prompt_template: """
          DEBATE - CROSS-EXAMINATION
          Topic: "{{topic}}"
          Your assigned position: {{role}}

          Remember: "pro" argues FOR, "con" argues AGAINST.

          Ask 2-3 pointed questions to expose weaknesses in your opponent's arguments.
          Your questions should support YOUR position by challenging theirs.
          """
        },
        %{
          id: :closing,
          name: "Closing Statements",
          speakers: [:pro, :con],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          DEBATE - CLOSING STATEMENT
          Topic: "{{topic}}"
          Your assigned position: {{role}}

          This is your final statement.
          - If "pro": Summarize why the proposition is TRUE and should be ACCEPTED
          - If "con": Summarize why the proposition is FALSE and should be REJECTED

          Make your most compelling final appeal for YOUR assigned position.
          """
        }
      ]
    })
  end
end
