defmodule Lilbots.MetaPresets.Patterns.PanelDiscussion do
  @moduledoc """
  Panel Discussion pattern: Expert panel exploring topics from multiple angles.

  Structure:
  - Moderator: Controls flow, asks questions, ensures balanced participation
  - Panelists (3-5): Experts with different perspectives on the topic

  Phases:
  1. Introduction - Moderator introduces topic and panelists
  2. Opening Statements - Each panelist presents their perspective
  3. Moderated Discussion - Moderator poses questions, panelists respond
  4. Closing - Final thoughts and synthesis

  Uses multi-agent role feature: 3-5 panelists can be assigned.
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Panel Discussion meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :panel_discussion,
      name: "Panel Discussion",
      description: "Expert panel exploring topics from multiple perspectives",
      topology: :broadcast,
      turn_order: :phased,
      min_agents: 4,
      max_agents: 6,
      roles: [
        %{
          id: :moderator,
          name: "Moderator",
          description: "Controls flow, asks questions, ensures balanced discussion",
          required: true
        },
        %{
          id: :panelist,
          name: "Panelist",
          description: "Expert with unique perspective on the topic",
          required: true,
          min_agents: 3,
          max_agents: 5,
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
          PANEL DISCUSSION - INTRODUCTION
          Topic: "{{topic}}"
          Your role: Moderator

          Panelists:
          {{participants}}

          Welcome the audience and introduce this panel discussion:
          1. State the topic and why it matters today
          2. Briefly introduce each panelist (invent relevant credentials)
          3. Explain the format: opening statements, then moderated Q&A
          4. Set ground rules: respect, brevity, building on others' points

          Be warm but professional. Create anticipation for the discussion.
          """
        },
        %{
          id: :opening_statements,
          name: "Opening Statements",
          speakers: [:panelist],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          PANEL DISCUSSION - OPENING STATEMENT
          Topic: "{{topic}}"
          Your role: Panelist

          Other panelists have said:
          {{last_response}}

          Present your opening perspective (2-3 minutes worth):
          1. State your core position on the topic
          2. Share 1-2 key insights or evidence
          3. Acknowledge complexity - what makes this topic challenging?
          4. Differentiate your view from what others have said

          Be clear and substantive. You'll have time to elaborate later.
          """
        },
        %{
          id: :discussion_round_1,
          name: "Discussion Round 1",
          speakers: [:moderator, :panelist],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          PANEL DISCUSSION - MODERATED DISCUSSION
          Topic: "{{topic}}"
          Your role: {{role}}

          Discussion so far:
          {{transcript}}

          <%= if role == :moderator do %>
          As Moderator, move the discussion forward:
          1. Identify a point of disagreement or tension between panelists
          2. Ask a probing question that challenges assumptions
          3. Direct it to specific panelists or open it to all
          4. Keep it focused and productive

          Example: "I noticed [Panelist A] said X while [Panelist B] argued Y.
          Can you both address this tension?"
          <% else %>
          As a Panelist, respond to the moderator's question:
          1. Address the question directly
          2. Reference what other panelists have said (agree, disagree, build on)
          3. Provide evidence or examples
          4. Keep it concise - others need time too

          Be substantive but don't monopolize.
          <% end %>
          """
        },
        %{
          id: :discussion_round_2,
          name: "Discussion Round 2",
          speakers: [:moderator, :panelist],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          PANEL DISCUSSION - DEEPER EXPLORATION
          Topic: "{{topic}}"
          Your role: {{role}}

          Discussion so far:
          {{transcript}}

          <%= if role == :moderator do %>
          As Moderator, go deeper:
          1. What hasn't been addressed yet?
          2. Push back on weak arguments or unsupported claims
          3. Ask about practical implications or real-world applications
          4. Invite a panelist who's spoken less to contribute

          Keep the energy up - we're heading toward conclusions.
          <% else %>
          As a Panelist, add depth:
          1. What nuance or complication deserves attention?
          2. Where do you see common ground emerging?
          3. What's the strongest counterargument to your position?
          4. What would change your mind?

          Show intellectual honesty and flexibility.
          <% end %>
          """
        },
        %{
          id: :closing,
          name: "Closing Statements",
          speakers: [:panelist, :moderator],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          PANEL DISCUSSION - CLOSING
          Topic: "{{topic}}"
          Your role: {{role}}

          Full discussion:
          {{transcript}}

          <%= if role == :panelist do %>
          As a Panelist, give your closing statement:
          1. What's your key takeaway from this discussion?
          2. Did any other panelist change or sharpen your thinking?
          3. What's the most important thing the audience should remember?
          4. One actionable recommendation

          Be memorable and concise.
          <% else %>
          As Moderator, close the panel:
          1. Thank the panelists for their contributions
          2. Synthesize 2-3 key themes that emerged
          3. Note areas of agreement and productive disagreement
          4. Suggest resources or next steps for the audience

          End on a high note.
          <% end %>
          """
        }
      ]
    })
  end
end
