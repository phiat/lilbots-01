defmodule Lilbots.AgentSupervisor do
  @moduledoc """
  DynamicSupervisor for managing agent processes.
  Allows spawning and stopping agents dynamically.
  """
  use DynamicSupervisor

  # Counter key for persistent_term
  @counter_key {__MODULE__, :spawn_counter}

  def start_link(init_arg) do
    # Initialize spawn counter (atomics ref stored in persistent_term)
    unless :persistent_term.get(@counter_key, nil) do
      counter = :atomics.new(1, signed: false)
      :persistent_term.put(@counter_key, counter)
    end

    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(
      strategy: :one_for_one,
      # Limit to 100 agents
      max_children: 100
    )
  end

  @doc """
  Spawn a new agent with the given configuration.
  """
  def spawn_agent(config \\ %{}) do
    id = config[:id] || generate_id()
    agent_config = Map.put(config, :id, id)

    case DynamicSupervisor.start_child(__MODULE__, {Lilbots.Agent, agent_config}) do
      {:ok, pid} -> {:ok, pid, id}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Stop an agent by ID.
  """
  def stop_agent(agent_id) do
    Lilbots.Agent.stop(agent_id)
  end

  @doc """
  List all running agent IDs.
  """
  def list_agents do
    Registry.select(Lilbots.AgentRegistry, [{{:"$1", :_, :_}, [], [:"$1"]}])
  end

  @doc """
  Get the count of running agents.
  """
  def count_agents do
    DynamicSupervisor.count_children(__MODULE__)
  end

  @doc """
  Stop all agents.
  """
  def stop_all do
    list_agents()
    |> Enum.each(&stop_agent/1)
  end

  @doc """
  Reset the spawn counter. Useful for testing or fresh starts.
  """
  def reset_counter do
    counter = :persistent_term.get(@counter_key)
    :atomics.put(counter, 1, 0)
  end

  # Generate sequential ID like a001, a002, etc.
  # IDs sort lexicographically in spawn order.
  defp generate_id do
    counter = :persistent_term.get(@counter_key)
    n = :atomics.add_get(counter, 1, 1)
    "a#{String.pad_leading(Integer.to_string(n), 3, "0")}"
  end
end
