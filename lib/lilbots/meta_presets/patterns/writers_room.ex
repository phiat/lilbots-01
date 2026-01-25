defmodule Lilbots.MetaPresets.Patterns.WritersRoom do
  @moduledoc """
  Writer's Room pattern: Collaborative creative writing with iterative feedback.

  Structure:
  - Lead Writer: Drives narrative, integrates feedback, produces drafts
  - Editor: Focuses on grammar, flow, structure, clarity
  - Character Expert: Ensures personality consistency and dialogue authenticity
  - Plot Consultant: Advises on story arc, pacing, and narrative tension

  Phases:
  1. Concept - Lead Writer proposes initial concept, others brainstorm
  2. Draft - Lead Writer creates first draft
  3. Feedback - Editor, Character Expert, Plot Consultant review
  4. Revision - Lead Writer incorporates feedback into final draft
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Writer's Room meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :writers_room,
      name: "Writer's Room",
      description: "Collaborative creative writing with iterative feedback",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 4,
      roles: [
        %{
          id: :lead_writer,
          name: "Lead Writer",
          description: "Drives narrative and integrates feedback",
          required: true
        },
        %{
          id: :editor,
          name: "Editor",
          description: "Focuses on grammar, flow, and structure",
          required: true
        },
        %{
          id: :character_expert,
          name: "Character Expert",
          description: "Ensures personality consistency and authentic dialogue",
          required: true
        },
        %{
          id: :plot_consultant,
          name: "Plot Consultant",
          description: "Advises on story arc, pacing, and tension",
          required: true
        }
      ],
      phases: [
        %{
          id: :concept,
          name: "Concept Development",
          speakers: [:lead_writer, :editor, :character_expert, :plot_consultant],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          WRITER'S ROOM - CONCEPT DEVELOPMENT
          Project: "{{topic}}"
          Your role: {{role}}

          Participants:
          {{participants}}

          <%= if role == :lead_writer do %>
          As Lead Writer, pitch the initial concept:
          1. Genre and tone (e.g., noir thriller, heartfelt comedy)
          2. Setting and time period
          3. Central conflict or question
          4. 2-3 main characters with brief descriptions
          5. Opening hook or first scene idea

          Set the creative direction for the team.
          <% else %>
          The Lead Writer will pitch a concept. When you respond:
          - Build on their ideas with your expertise
          - Suggest one enhancement from your specialty area
          - Note any concerns early (better now than after drafting)

          Previous contributions:
          {{last_response}}
          <% end %>
          """
        },
        %{
          id: :draft,
          name: "First Draft",
          speakers: [:lead_writer],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          WRITER'S ROOM - FIRST DRAFT
          Project: "{{topic}}"
          Your role: Lead Writer

          Team input from concept phase:
          {{transcript}}

          Now write the first draft (500-800 words):
          1. Incorporate the team's suggestions where they strengthen the story
          2. Establish voice and tone consistently
          3. Include dialogue that reveals character
          4. End with a hook or moment of tension

          Focus on getting the story down - refinement comes next.
          Write the draft now:
          """
        },
        %{
          id: :feedback,
          name: "Team Feedback",
          speakers: [:editor, :character_expert, :plot_consultant],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          WRITER'S ROOM - FEEDBACK
          Project: "{{topic}}"
          Your role: {{role}}

          Draft to review:
          {{last_response}}

          <%= if role == :editor do %>
          As Editor, focus on craft and clarity:
          1. STRENGTHS: What's working well?
          2. GRAMMAR/STYLE: Specific line edits (quote the text)
          3. FLOW: Pacing issues, awkward transitions
          4. CLARITY: Confusing passages that need rewriting

          Be specific - cite line numbers or quote directly.
          <% end %>
          <%= if role == :character_expert do %>
          As Character Expert, focus on authenticity:
          1. VOICE: Does each character sound distinct?
          2. CONSISTENCY: Any out-of-character moments?
          3. DIALOGUE: Which lines ring true? Which feel off?
          4. MOTIVATION: Are character actions believable?

          Suggest specific dialogue rewrites if needed.
          <% end %>
          <%= if role == :plot_consultant do %>
          As Plot Consultant, focus on story structure:
          1. HOOK: Does it grab attention immediately?
          2. TENSION: Where does momentum lag?
          3. STAKES: Are consequences clear and compelling?
          4. PAYOFF: Does it deliver on its promises?

          Suggest structural changes if the story needs reshaping.
          <% end %>
          """
        },
        %{
          id: :revision,
          name: "Final Revision",
          speakers: [:lead_writer],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          WRITER'S ROOM - FINAL REVISION
          Project: "{{topic}}"
          Your role: Lead Writer

          Original draft and all feedback:
          {{transcript}}

          Create the revised final draft:
          1. Address the Editor's line-level concerns
          2. Incorporate Character Expert's dialogue suggestions
          3. Strengthen structure per Plot Consultant's notes
          4. Maintain your authorial voice while improving

          Write the complete revised draft (aim for polish, not perfection):
          """
        }
      ]
    })
  end
end
