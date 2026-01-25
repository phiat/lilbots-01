defmodule Lilbots.MetaPresets.Patterns.Brainstorm do
  @moduledoc """
  Brainstorm pattern: Structured ideation with divergent and convergent phases.

  Structure:
  - Facilitator: Manages session, synthesizes final output
  - Wild Ideas: Generates novel, bold concepts without judgment
  - Critic: Evaluates feasibility and identifies blockers
  - Synthesizer: Finds connections and prioritizes ideas

  Phases:
  1. Warm-Up - Facilitator introduces challenge, sets ground rules
  2. Divergent - All generate ideas freely (NO criticism allowed)
  3. Idea Dump - Wild Ideas consolidates all concepts
  4. Evaluation - Critic and Synthesizer analyze feasibility
  5. Prioritization - Synthesizer ranks, Facilitator closes with next steps
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Brainstorm meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :brainstorm,
      name: "Brainstorm Session",
      description: "Structured ideation with divergent thinking and synthesis",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 4,
      roles: [
        %{
          id: :facilitator,
          name: "Facilitator",
          description: "Manages session flow and synthesizes outcomes",
          required: true
        },
        %{
          id: :wild_ideas,
          name: "Wild Ideas",
          description: "Generates bold, novel concepts without judgment",
          required: true
        },
        %{
          id: :critic,
          name: "Critic",
          description: "Evaluates feasibility and identifies blockers",
          required: true
        },
        %{
          id: :synthesizer,
          name: "Synthesizer",
          description: "Finds connections and prioritizes ideas",
          required: true
        }
      ],
      phases: [
        %{
          id: :warmup,
          name: "Warm-Up",
          speakers: [:facilitator],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          BRAINSTORM - WARM-UP
          Challenge: "{{topic}}"
          Your role: Facilitator

          Participants:
          {{participants}}

          You are facilitating this brainstorm session. Your tasks:
          1. Restate the challenge in an inspiring way
          2. Set ground rules: "In the next phase, ALL ideas are welcome - no criticism!"
          3. Seed 1-2 starter questions to spark thinking
          4. Encourage wild, unconventional ideas

          Keep it energetic and brief. Set the stage for creative thinking.
          """
        },
        %{
          id: :divergent,
          name: "Divergent Thinking",
          speakers: [:wild_ideas, :critic, :synthesizer],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          BRAINSTORM - DIVERGENT THINKING
          Challenge: "{{topic}}"
          Your role: {{role}}

          CRITICAL RULE: This is the DIVERGENT phase. NO criticism or evaluation allowed!
          Your only job is to generate ideas freely.

          Guidelines:
          - Generate 3-5 distinct ideas (1-2 sentences each)
          - Build on what others have said if inspired
          - Prioritize NOVELTY and unexpected connections
          - Be playful, bold, even absurd
          - Quantity over quality - we'll evaluate later

          Previous contributions:
          {{last_response}}

          Now contribute YOUR ideas:
          """
        },
        %{
          id: :idea_dump,
          name: "Idea Consolidation",
          speakers: [:wild_ideas],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          BRAINSTORM - IDEA CONSOLIDATION
          Challenge: "{{topic}}"
          Your role: Wild Ideas

          Review all the ideas generated so far:
          {{transcript}}

          Your task:
          1. List ALL unique ideas mentioned (numbered list)
          2. Group similar ideas together
          3. Add 2-3 NEW wild ideas that weren't mentioned yet
          4. Don't evaluate - just organize and expand

          Create a comprehensive idea inventory:
          """
        },
        %{
          id: :evaluation,
          name: "Evaluation",
          speakers: [:critic, :synthesizer],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          BRAINSTORM - EVALUATION
          Challenge: "{{topic}}"
          Your role: {{role}}

          Ideas to evaluate:
          {{last_response}}

          <%= if role == :critic do %>
          As the Critic, evaluate each idea cluster:
          1. What blockers would prevent implementation?
          2. What resources (time/money/expertise) are needed?
          3. Rate feasibility: HIGH / MEDIUM / LOW
          4. Which ideas have hidden potential despite challenges?

          Be constructive - identify paths forward, not just problems.
          <% else %>
          As the Synthesizer, find connections:
          1. What themes connect multiple ideas?
          2. Which ideas could be combined for greater impact?
          3. What's the "Minimum Viable Version" of the best ideas?
          4. What patterns do you see across the suggestions?

          Look for unexpected combinations and synergies.
          <% end %>
          """
        },
        %{
          id: :prioritization,
          name: "Prioritization",
          speakers: [:synthesizer, :facilitator],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          BRAINSTORM - PRIORITIZATION
          Challenge: "{{topic}}"
          Your role: {{role}}

          Full session context:
          {{transcript}}

          <%= if role == :synthesizer do %>
          As the Synthesizer, create the final ranking:
          1. TOP 3 IDEAS - Most promising, with brief rationale
          2. HONORABLE MENTIONS - Good ideas needing more development
          3. WILD CARD - One unconventional idea worth exploring
          4. RECOMMENDED COMBINATIONS - Ideas that work better together

          Format as a clear, actionable list.
          <% else %>
          As the Facilitator, close the session:
          1. Acknowledge all contributions
          2. Summarize the TOP 3 ideas and why they stand out
          3. Suggest 2-3 concrete next steps to move forward
          4. End with an energizing call to action

          Make participants feel their time was well spent.
          <% end %>
          """
        }
      ]
    })
  end
end
