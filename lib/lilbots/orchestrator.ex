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

    # Send to all agents in parallel using supervised, unlinked tasks
    # so a crash won't take down the caller
    tagged_tasks =
      Enum.map(agent_ids, fn agent_id ->
        task =
          Task.Supervisor.async_nolink(Lilbots.TaskSupervisor, fn ->
            Agent.chat_sync(agent_id, message, timeout)
          end)

        {agent_id, task}
      end)

    # Wait for all responses with proper error handling
    # safe_await_many takes {agent_id, task} pairs so it can return the
    # correct agent_id even when a task crashes or times out
    results = safe_await_many(tagged_tasks, timeout + 5_000)

    # Build result map, handling both success and error cases
    # Note: Agent.chat_sync now returns {:ok, response, metrics} on success
    Enum.into(results, %{}, fn
      {agent_id, {:ok, response, metrics}} ->
        {agent_id, {:ok, response, metrics}}

      {agent_id, {:error, reason}} ->
        Logger.warning("Agent #{agent_id} returned error: #{inspect(reason)}")
        {agent_id, {:error, reason}}
    end)
  end

  # Safely await multiple tasks, catching crashes and timeouts.
  # Accepts {agent_id, task} pairs so the agent_id is always available,
  # even when a task crashes or times out.
  defp safe_await_many(tagged_tasks, timeout) do
    Enum.map(tagged_tasks, fn {agent_id, task} ->
      try do
        case Task.yield(task, timeout) || Task.shutdown(task) do
          {:ok, result} ->
            {agent_id, result}

          {:exit, reason} ->
            Logger.error("Task for agent #{agent_id} crashed: #{inspect(reason)}")
            {agent_id, {:error, {:task_crashed, reason}}}

          nil ->
            Logger.warning("Task for agent #{agent_id} timed out")
            {agent_id, {:error, :timeout}}
        end
      rescue
        e ->
          Logger.error("Error awaiting task for agent #{agent_id}: #{inspect(e)}")
          {agent_id, {:error, {:exception, e}}}
      end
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
    context_str = build_context_string(context)
    full_message = context_str <> message

    step(full_message, agents: agent_ids, timeout: timeout)
  end

  defp build_context_string(context) when map_size(context) == 0, do: ""

  defp build_context_string(context) do
    context_lines =
      context
      |> Enum.filter(&successful_response?/1)
      |> Enum.map_join("\n", &format_response/1)

    if context_lines == "", do: "", else: "Previous responses:\n#{context_lines}\n\n"
  end

  defp successful_response?({_id, {:ok, _resp, _metrics}}), do: true
  defp successful_response?({_id, {:ok, _resp}}), do: true
  defp successful_response?(_), do: false

  defp format_response({id, {:ok, resp, _metrics}}) do
    label = get_agent_label(id)
    "[#{label}]: #{resp}"
  end

  defp format_response({id, {:ok, resp}}) do
    label = get_agent_label(id)
    "[#{label}]: #{resp}"
  end

  defp get_agent_label(id) do
    case Agent.get_state(id) do
      {:error, :not_found} -> id
      %{name: name} -> name
      _ -> id
    end
  end

  @doc """
  Run multiple rounds of conversation.
  """
  def run_rounds(initial_message, rounds, opts \\ []) do
    Enum.reduce(1..rounds, {initial_message, []}, fn round, {message, history} ->
      Logger.info("Round #{round}")

      results =
        step_with_context(
          message,
          Keyword.put(opts, :context, if(history == [], do: %{}, else: List.last(history)))
        )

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
