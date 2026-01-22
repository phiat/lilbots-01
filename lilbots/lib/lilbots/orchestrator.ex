defmodule Lilbots.Orchestrator do
  @moduledoc """
  Orchestrates multi-agent interactions.
  Handles "step" execution where all agents process a prompt and we wait for results.
  """
  require Logger

  alias Lilbots.{Agent, AgentSupervisor}

  @doc """
  Execute a single step: send a message to all agents and wait for responses.
  Returns a map of agent_id => response.
  """
  def step(message, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, 60_000)
    agent_ids = Keyword.get(opts, :agents, AgentSupervisor.list_agents())

    Logger.info("Orchestrator step: #{length(agent_ids)} agents")

    # Send to all agents in parallel
    tasks = Enum.map(agent_ids, fn agent_id ->
      Task.async(fn ->
        {agent_id, Agent.chat_sync(agent_id, message, timeout)}
      end)
    end)

    # Wait for all responses
    results = Task.await_many(tasks, timeout + 5_000)

    # Build result map
    Enum.into(results, %{}, fn {agent_id, result} ->
      {agent_id, result}
    end)
  end

  @doc """
  Execute a step with context from previous responses.
  Each agent sees what other agents said.
  """
  def step_with_context(message, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, 60_000)
    agent_ids = Keyword.get(opts, :agents, AgentSupervisor.list_agents())
    context = Keyword.get(opts, :context, %{})

    # Build context string from previous responses
    context_str = if map_size(context) > 0 do
      context_lines = Enum.map_join(context, "\n", fn {id, {:ok, resp}} ->
        state = Agent.get_state(id)
        name = if is_map(state), do: state.name, else: id
        "[#{name}]: #{resp}"
      end)
      "Previous responses:\n#{context_lines}\n\n"
    else
      ""
    end

    full_message = context_str <> message

    step(full_message, agents: agent_ids, timeout: timeout)
  end

  @doc """
  Run multiple rounds of conversation.
  """
  def run_rounds(initial_message, rounds, opts \\ []) do
    Enum.reduce(1..rounds, {initial_message, []}, fn round, {message, history} ->
      Logger.info("Round #{round}")

      results = step_with_context(message, Keyword.put(opts, :context,
        if(history == [], do: %{}, else: List.last(history))
      ))

      {message, history ++ [results]}
    end)
    |> elem(1)
  end

  @doc """
  Get all agent states.
  """
  def get_all_states do
    AgentSupervisor.list_agents()
    |> Enum.map(fn id ->
      {id, Agent.get_state(id)}
    end)
    |> Enum.into(%{})
  end

  @doc """
  Broadcast a system message to all agents (adds to their context).
  """
  def broadcast_context(message) do
    AgentSupervisor.list_agents()
    |> Enum.each(fn agent_id ->
      Agent.chat_sync(agent_id, "[System]: #{message}")
    end)
  end
end
