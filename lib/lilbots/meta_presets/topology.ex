defmodule Lilbots.MetaPresets.Topology do
  @moduledoc """
  Handles message routing based on topology type.

  Topologies determine which agents can see which messages:
  - :broadcast - All agents see all messages
  - :chain - Each agent only sees previous agent's output (A→B→C)
  - :ring - Chain that wraps around (A→B→C→A)
  - :star - Central hub routes to all spokes
  - :tree - Hierarchical parent-child routing
  """

  @doc """
  Returns the list of agents that should receive a message from the sender.

  ## Parameters
  - topology: The topology type
  - sender_role: The role ID of the sending agent
  - role_assignments: Map of role_id => agent_id
  - opts: Additional options (e.g., :order for chain position)
  """
  def recipients(:broadcast, _sender_role, role_assignments, _opts) do
    # Everyone sees everything
    role_assignments
    |> Map.values()
    |> List.flatten()
  end

  def recipients(:chain, sender_role, role_assignments, opts) do
    order = Keyword.fetch!(opts, :order)
    sender_index = Enum.find_index(order, &(&1 == sender_role))

    case Enum.at(order, sender_index + 1) do
      nil -> []
      next_role -> get_role_agents(role_assignments, next_role)
    end
  end

  def recipients(:ring, sender_role, role_assignments, opts) do
    order = Keyword.fetch!(opts, :order)
    sender_index = Enum.find_index(order, &(&1 == sender_role))
    next_index = rem(sender_index + 1, length(order))
    next_role = Enum.at(order, next_index)
    get_role_agents(role_assignments, next_role)
  end

  def recipients(:star, sender_role, role_assignments, opts) do
    hub_role = Keyword.fetch!(opts, :hub)

    if sender_role == hub_role do
      # Hub sends to all spokes
      role_assignments
      |> Enum.reject(fn {role, _} -> role == hub_role end)
      |> Enum.flat_map(fn {_, agent_ids} -> List.wrap(agent_ids) end)
    else
      # Spokes send only to hub
      get_role_agents(role_assignments, hub_role)
    end
  end

  def recipients(:tree, sender_role, role_assignments, opts) do
    children = Keyword.get(opts, :children, %{})

    case Map.get(children, sender_role, []) do
      [] ->
        []

      child_roles ->
        child_roles
        |> Enum.flat_map(&get_role_agents(role_assignments, &1))
    end
  end

  @doc """
  Builds context for an agent based on topology.

  Returns only the messages this agent should be able to see.
  """
  def build_context(:broadcast, _role, messages, _opts) do
    # Broadcast: agent sees all messages
    messages
  end

  def build_context(:chain, role, messages, opts) do
    order = Keyword.fetch!(opts, :order)
    role_index = Enum.find_index(order, &(&1 == role))

    if role_index == 0 or role_index == nil do
      # First in chain sees nothing
      []
    else
      # Get the immediate predecessor's most recent message
      # Walk backwards through the chain to find the nearest predecessor with a message
      predecessor_roles = Enum.take(order, role_index) |> Enum.reverse()

      # Find the first predecessor that has messages, and get only their most recent one
      Enum.find_value(predecessor_roles, [], fn pred_role ->
        pred_messages =
          messages
          |> Enum.filter(&(&1.role_id == pred_role))
          |> Enum.take(-1)

        if pred_messages != [], do: pred_messages, else: nil
      end)
    end
  end

  def build_context(:ring, role, messages, opts) do
    # Same as chain for context purposes
    build_context(:chain, role, messages, opts)
  end

  def build_context(:star, role, messages, opts) do
    hub_role = Keyword.fetch!(opts, :hub)

    if role == hub_role do
      # Hub sees all messages
      messages
    else
      # Spokes only see hub messages
      Enum.filter(messages, &(&1.role_id == hub_role))
    end
  end

  def build_context(:tree, role, messages, opts) do
    parent = Keyword.get(opts, :parent, %{})

    case Map.get(parent, role) do
      nil -> []
      parent_role -> Enum.filter(messages, &(&1.role_id == parent_role))
    end
  end

  @doc """
  Returns the execution order for a given topology and role list.
  """
  def execution_order(:broadcast, roles, _opts), do: roles
  def execution_order(:chain, roles, _opts), do: roles
  def execution_order(:ring, roles, _opts), do: roles

  def execution_order(:star, roles, opts) do
    hub_role = Keyword.fetch!(opts, :hub)
    # Hub goes first, then spokes
    [hub_role | Enum.reject(roles, &(&1 == hub_role))]
  end

  def execution_order(:tree, roles, opts) do
    # BFS order from root
    root = Keyword.fetch!(opts, :root)
    children = Keyword.get(opts, :children, %{})

    bfs_order([root], children, [])
    |> Enum.filter(&(&1 in roles))
  end

  defp bfs_order([], _children, acc), do: Enum.reverse(acc)

  defp bfs_order([current | rest], children, acc) do
    child_roles = Map.get(children, current, [])
    bfs_order(rest ++ child_roles, children, [current | acc])
  end

  # Get agent IDs for a role, normalizing both list and single-value formats
  defp get_role_agents(role_assignments, role_id) do
    case Map.get(role_assignments, role_id) do
      nil -> []
      ids when is_list(ids) -> ids
      id -> [id]
    end
  end
end
