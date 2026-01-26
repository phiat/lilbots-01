defmodule Lilbots.MetaPresets.MetaPreset do
  @moduledoc """
  Defines a structured multi-agent interaction pattern.

  A MetaPreset specifies:
  - Topology: How agents are connected (broadcast, chain, ring, star, tree)
  - Roles: Named positions agents fill (pro, con, moderator, etc.)
  - Phases: Sequential stages of the interaction
  - Turn order: How speaking turns are managed
  """

  @type role :: %{
          id: atom(),
          name: String.t(),
          description: String.t(),
          required: boolean(),
          # Optional fields with defaults
          min_agents: pos_integer() | nil,
          max_agents: pos_integer() | nil,
          share_context: boolean() | nil
        }

  @type phase :: %{
          id: atom(),
          name: String.t(),
          speakers: [atom()],
          turns: pos_integer(),
          turn_order: :sequential | :simultaneous,
          prompt_template: String.t() | nil
        }

  @type topology :: :broadcast | :chain | :ring | :star | :tree

  @type turn_order :: :simultaneous | :round_robin | :moderated | :phased

  @type t :: %__MODULE__{
          id: atom(),
          name: String.t(),
          description: String.t(),
          topology: topology(),
          roles: [role()],
          turn_order: turn_order(),
          phases: [phase()],
          min_agents: pos_integer(),
          max_agents: pos_integer() | :unlimited
        }

  @enforce_keys [:id, :name, :topology, :roles, :phases, :min_agents]
  defstruct [
    :id,
    :name,
    :description,
    :topology,
    :roles,
    :turn_order,
    :phases,
    :min_agents,
    max_agents: :unlimited
  ]

  @valid_topologies [:broadcast, :chain, :ring, :star, :tree]
  @valid_turn_orders [:simultaneous, :round_robin, :moderated, :phased]

  @doc """
  Creates a new MetaPreset with validation.
  """
  def new(attrs) when is_map(attrs) do
    with {:ok, preset} <- build_struct(attrs),
         :ok <- validate(preset) do
      {:ok, preset}
    end
  end

  def new!(attrs) do
    case new(attrs) do
      {:ok, preset} -> preset
      {:error, reason} -> raise ArgumentError, "Invalid MetaPreset: #{reason}"
    end
  end

  defp build_struct(attrs) do
    {:ok, struct!(__MODULE__, attrs)}
  rescue
    e in ArgumentError -> {:error, e.message}
  end

  @doc """
  Validates a MetaPreset struct.
  """
  def validate(%__MODULE__{} = preset) do
    with :ok <- validate_topology(preset.topology),
         :ok <- validate_turn_order(preset.turn_order),
         :ok <- validate_roles(preset.roles),
         :ok <- validate_phases(preset.phases, preset.roles) do
      validate_agent_counts(preset)
    end
  end

  defp validate_topology(topology) when topology in @valid_topologies, do: :ok
  defp validate_topology(topology), do: {:error, "invalid topology: #{inspect(topology)}"}

  defp validate_turn_order(nil), do: :ok
  defp validate_turn_order(order) when order in @valid_turn_orders, do: :ok
  defp validate_turn_order(order), do: {:error, "invalid turn_order: #{inspect(order)}"}

  defp validate_roles([]), do: {:error, "at least one role required"}

  defp validate_roles(roles) when is_list(roles) do
    Enum.reduce_while(roles, :ok, fn role, :ok ->
      case validate_role(role) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp validate_role(%{id: id, name: name}) when is_atom(id) and is_binary(name), do: :ok
  defp validate_role(role), do: {:error, "invalid role: #{inspect(role)}"}

  defp validate_phases([], _roles), do: {:error, "at least one phase required"}

  defp validate_phases(phases, roles) when is_list(phases) do
    role_ids = MapSet.new(roles, & &1.id)

    Enum.reduce_while(phases, :ok, fn phase, :ok ->
      case validate_phase(phase, role_ids) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp validate_phase(%{id: id, name: name, speakers: speakers, turns: turns}, role_ids)
       when is_atom(id) and is_binary(name) and is_list(speakers) and is_integer(turns) and
              turns > 0 do
    invalid_speakers = Enum.reject(speakers, &MapSet.member?(role_ids, &1))

    if invalid_speakers == [] do
      :ok
    else
      {:error, "phase #{id} references unknown roles: #{inspect(invalid_speakers)}"}
    end
  end

  defp validate_phase(phase, _role_ids), do: {:error, "invalid phase: #{inspect(phase)}"}

  defp validate_agent_counts(%{min_agents: min, max_agents: :unlimited}) when min > 0, do: :ok

  defp validate_agent_counts(%{min_agents: min, max_agents: max}) when min > 0 and max >= min,
    do: :ok

  defp validate_agent_counts(_), do: {:error, "invalid min/max agent counts"}

  @doc """
  Returns the required role count for this preset.
  """
  def required_role_count(%__MODULE__{roles: roles}) do
    Enum.count(roles, & &1[:required])
  end

  @doc """
  Returns all role IDs.
  """
  def role_ids(%__MODULE__{roles: roles}) do
    Enum.map(roles, & &1.id)
  end

  @doc """
  Returns the min_agents for a role (default: 1).
  """
  def role_min_agents(role), do: Map.get(role, :min_agents, 1)

  @doc """
  Returns the max_agents for a role (default: 1).
  """
  def role_max_agents(role), do: Map.get(role, :max_agents, 1)

  @doc """
  Returns whether agents in this role share context (default: true).
  """
  def role_share_context?(role), do: Map.get(role, :share_context, true)

  @doc """
  Gets a role by ID from a preset.
  """
  def get_role(%__MODULE__{roles: roles}, role_id) do
    Enum.find(roles, fn role -> role.id == role_id end)
  end
end
