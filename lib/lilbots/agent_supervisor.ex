defmodule Lilbots.AgentSupervisor do
  @moduledoc """
  DynamicSupervisor for managing agent processes.
  Allows spawning and stopping agents dynamically.
  """
  use DynamicSupervisor

  def start_link(init_arg) do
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

  defp generate_id do
    :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
  end
end
