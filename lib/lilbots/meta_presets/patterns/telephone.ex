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

  Roles:
  - Supports 3-10 agents via node_1 through node_10 roles
  - Assign agents to sequential roles (node_1, node_2, etc.)
  - Unassigned roles are automatically skipped
  """

  alias Lilbots.MetaPresets.MetaPreset

  # Generate role atoms for the chain
  @max_nodes 10
  @node_roles for i <- 1..@max_nodes, do: :"node_#{i}"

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
      max_agents: @max_nodes,
      roles: build_roles(),
      phases: [
        %{
          id: :start,
          name: "Start",
          speakers: [:node_1],
          turns: 1,
          turn_order: :sequential,
          prompt_template: """
          You are playing a game of Telephone. You are the FIRST player.

          The starting message/topic is:
          "{{topic}}"

          Your task: Rephrase or retell this in your own words and style.
          You are setting the chain in motion - the next player will only
          see YOUR version.

          Respond with ONLY the message to pass on (no meta-commentary).
          """
        },
        %{
          id: :transmission,
          name: "Transmission",
          speakers: Enum.drop(@node_roles, 1),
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

  defp build_roles do
    for i <- 1..@max_nodes do
      %{
        id: :"node_#{i}",
        name: "Node #{i}",
        description: "Chain position #{i} - receives and passes the message",
        # First 3 nodes are required for min_agents
        required: i <= 3
      }
    end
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
      max_agents: @max_nodes,
      roles: build_roles_with_name("Summarizer"),
      phases: [
        %{
          id: :transmission,
          name: "Transmission",
          speakers: @node_roles,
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
      max_agents: @max_nodes,
      roles: build_roles_with_name("Storyteller"),
      phases: [
        %{
          id: :transmission,
          name: "Transmission",
          speakers: @node_roles,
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

  defp build_roles_with_name(role_name) do
    for i <- 1..@max_nodes do
      %{
        id: :"node_#{i}",
        name: "#{role_name} #{i}",
        description: "Chain position #{i}",
        required: i <= 3
      }
    end
  end
end
