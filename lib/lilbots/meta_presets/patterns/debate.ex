defmodule Lilbots.MetaPresets.Patterns.Debate do
  @moduledoc """
  Debate pattern: Structured argument between opposing sides with moderation and adjudication.

  Structure:
  - Pro: Argues in favor of the proposition
  - Con: Argues against the proposition
  - Moderator: Introduces topic, manages flow, enforces rules
  - Adjudicator(s): Evaluates arguments, scores, declares winner

  Phases:
  1. Introduction - Moderator sets the stage
  2. Opening - Each side presents their position
  3. Rebuttal - Sides respond to each other's arguments
  4. Cross-examination - Direct questioning
  5. Closing - Final statements
  6. Verdict - Adjudicator(s) score and declare winner

  Supports adjudicator panels of 1-7 judges for varied perspectives.
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Debate meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :debate,
      name: "Debate",
      description: "Structured argument with moderator and adjudicator",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 10,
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
          description: "Introduces topic, manages flow, enforces rules",
          required: true
        },
        %{
          id: :adjudicator,
          name: "Adjudicator",
          description: "Evaluates arguments, scores both sides, declares winner",
          required: true,
          min_agents: 1,
          max_agents: 7,
          share_context: true
        }
      ],
      phases: [
        %{
          id: :introduction,
          name: "Introduction",
          speakers: [:moderator],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          DEBATE - INTRODUCTION
          Topic: "{{topic}}"
          Your role: Moderator

          Participants:
          {{participants}}

          You are the moderator of this formal debate. Your tasks:
          1. Welcome the audience
          2. State the proposition being debated: "{{topic}}"
          3. Explain the format: Opening statements, Rebuttals, Cross-examination, Closing statements, then Verdict
          4. Introduce the debaters by name:
             - PRO (arguing in favor): {{pro_name}}
             - CON (arguing against): {{con_name}}
          5. Remind everyone of debate etiquette

          Keep it professional and concise. Set the stage for a rigorous intellectual exchange.
          """
        },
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
          Be clear, logical, and persuasive. Use evidence and reasoning.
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
          {{opponent_response}}

          Counter their arguments and reinforce YOUR assigned position.
          Address their strongest points directly. Don't strawman.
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

          Your opponent's last statement:
          {{opponent_response}}

          Ask 2-3 pointed questions to expose weaknesses in your opponent's arguments.
          Your questions should support YOUR position by challenging theirs.
          Be incisive but fair.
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

          Your opponent's final cross-examination:
          {{opponent_response}}

          This is your final statement.
          - If "pro": Summarize why the proposition is TRUE and should be ACCEPTED
          - If "con": Summarize why the proposition is FALSE and should be REJECTED

          Highlight your strongest arguments, address the best counterpoints raised,
          and make your most compelling final appeal for YOUR assigned position.
          """
        },
        %{
          id: :verdict,
          name: "Verdict",
          speakers: [:adjudicator],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          DEBATE - ADJUDICATOR VERDICT
          Topic: "{{topic}}"
          Your role: Adjudicator

          Here is the complete debate transcript:

          {{transcript}}

          ---

          Now deliver your verdict. Score BOTH sides on a scale of 1-10 for each criterion:
          1. LOGIC: Strength of reasoning, internal consistency
          2. EVIDENCE: Quality of facts, examples, data cited
          3. PERSUASION: Rhetorical effectiveness, audience appeal
          4. REBUTTAL: How well they addressed opponent's arguments

          Format your verdict as:

          ## Scores
          | Criterion   | Pro | Con |
          |-------------|-----|-----|
          | Logic       |  X  |  X  |
          | Evidence    |  X  |  X  |
          | Persuasion  |  X  |  X  |
          | Rebuttal    |  X  |  X  |
          | **TOTAL**   |  X  |  X  |

          ## Winner: [PRO/CON]

          ## Reasoning
          Explain your decision in 2-3 paragraphs. Be specific about what swayed your judgment.
          """
        }
      ]
    })
  end
end
