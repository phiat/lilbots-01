defmodule LilbotsWeb.LiveCase do
  @moduledoc """
  Test case template for LiveView tests.

  Provides setup for mock LLM, agent lifecycle cleanup,
  and helpers for creating test agents.
  """

  use ExUnit.CaseTemplate

  alias Lilbots.{AgentSupervisor, MockLLM}

  using do
    quote do
      use LilbotsWeb.ConnCase

      import LilbotsWeb.LiveCase

      alias Lilbots.{Agent, AgentSupervisor, MockLLM}
    end
  end

  setup _tags do
    start_or_restart_mock_llm()
    cleanup_agents()

    on_exit(fn ->
      cleanup_agents()
    end)

    :ok
  end

  @doc """
  Creates a test agent with the given ID and options.
  Returns the agent ID.
  """
  def create_test_agent(id, opts \\ []) do
    args = %{
      id: id,
      name: Keyword.get(opts, :name, "Test Agent #{id}"),
      model: Keyword.get(opts, :model, "mock-model"),
      system_prompt: Keyword.get(opts, :system_prompt, "You are a test agent."),
      temperature: Keyword.get(opts, :temperature, 0.7)
    }

    {:ok, _pid, ^id} = AgentSupervisor.spawn_agent(args)
    id
  end

  @doc """
  Creates multiple test agents from a list of IDs.
  """
  def create_test_agents(ids) do
    Enum.each(ids, &create_test_agent/1)
    ids
  end

  defp start_or_restart_mock_llm do
    case MockLLM.start_link() do
      {:ok, _pid} ->
        :ok

      {:error, {:already_started, _}} ->
        try do
          MockLLM.reset()
        catch
          :exit, _ ->
            Process.sleep(10)
            {:ok, _} = MockLLM.start_link()
            :ok
        end
    end
  end

  defp cleanup_agents do
    children = DynamicSupervisor.which_children(AgentSupervisor)

    Enum.each(children, fn {_, pid, _, _} ->
      DynamicSupervisor.terminate_child(AgentSupervisor, pid)
    end)
  end
end
