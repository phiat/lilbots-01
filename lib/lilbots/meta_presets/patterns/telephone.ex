defmodule Lilbots.MetaPresets.Patterns.Telephone do
  @moduledoc """
  Telephone pattern: Message passes through a chain of agents.

  Structure:
  - Linear chain: A → B → C → D
  - Each agent only sees the previous agent's output
  - Message transforms/degrades as it passes through

  Use cases:
  - Information degradation studies
  - Translation chains
  - Summarization pipelines
  - Classic "telephone game"
  """

  alias Lilbots.MetaPresets.MetaPreset

  @doc """
  Returns the Telephone meta preset definition.
  """
  def definition do
    MetaPreset.new!(%{
      id: :telephone,
      name: "Telephone",
      description: "Message transforms as it passes through a chain of agents",
      topology: :chain,
      turn_order: :round_robin,
      min_agents: 3,
      max_agents: 10,
      roles: [
        %{
          id: :node,
          name: "Node",
          description: "Receives and passes along the message",
          required: true
        }
      ],
      phases: [
        %{
          id: :transmission,
          name: "Transmission",
          speakers: [:node],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          You are playing a game of Telephone.

          You received this message from the previous player:
          "{{last_response}}"

          Your task: Rephrase or retell this message in your own words,
          then pass it to the next player. Try to preserve the core meaning,
          but use your own style and interpretation.

          Respond with ONLY the message to pass on (no meta-commentary).
          """
        }
      ]
    })
  end

  @doc """
  Returns a variant that intentionally degrades/summarizes.
  """
  def lossy_variant do
    MetaPreset.new!(%{
      id: :telephone_lossy,
      name: "Telephone (Lossy)",
      description: "Each agent summarizes, causing intentional information loss",
      topology: :chain,
      turn_order: :round_robin,
      min_agents: 3,
      max_agents: 10,
      roles: [
        %{
          id: :node,
          name: "Summarizer",
          description: "Summarizes and passes the message",
          required: true
        }
      ],
      phases: [
        %{
          id: :transmission,
          name: "Transmission",
          speakers: [:node],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          You received this message:
          "{{last_response}}"

          Summarize it in HALF the words or less, keeping only the most
          important information. Then pass your summary to the next person.
          """
        }
      ]
    })
  end

  @doc """
  Returns a creative/embellishment variant.
  """
  def creative_variant do
    MetaPreset.new!(%{
      id: :telephone_creative,
      name: "Telephone (Creative)",
      description: "Each agent embellishes and adds creative details",
      topology: :chain,
      turn_order: :round_robin,
      min_agents: 3,
      max_agents: 10,
      roles: [
        %{
          id: :node,
          name: "Storyteller",
          description: "Embellishes and passes the story",
          required: true
        }
      ],
      phases: [
        %{
          id: :transmission,
          name: "Transmission",
          speakers: [:node],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          The previous storyteller told you:
          "{{last_response}}"

          Add ONE interesting detail or embellishment to make the story
          more vivid, then pass it on. Keep the core story intact but
          make it more engaging.
          """
        }
      ]
    })
  end
end
