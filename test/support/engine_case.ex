defmodule Lilbots.EngineCase do
  @moduledoc """
  Test case template for Engine tests.

  Provides setup for mock LLM and agent creation helpers.
  """

  use ExUnit.CaseTemplate

  alias Lilbots.{AgentSupervisor, MockLLM}

  using do
    quote do
      import Lilbots.EngineCase

      alias Lilbots.MetaPresets.{Engine, Registry}
      alias Lilbots.{Agent, AgentSupervisor, MockLLM}
    end
  end

  setup tags do
    # Start MockLLM if not already started
    case MockLLM.start_link() do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    # Reset mock state before each test
    MockLLM.reset()

    # Clean up any existing agents before and after test
    cleanup_agents()

    on_exit(fn ->
      cleanup_agents()
      # Stop any running sessions
      cleanup_sessions()
    end)

    {:ok, async: Map.get(tags, :async, false)}
  end

  @doc """
  Creates a test agent with the given ID and options.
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
  Creates multiple test agents.
  """
  def create_test_agents(ids, opts \\ []) do
    Enum.each(ids, fn id ->
      create_test_agent(id, opts)
    end)

    ids
  end

  @doc """
  Creates agents for a debate session with standard role assignments.
  """
  def create_debate_agents do
    agents = %{
      pro: "test_pro_agent",
      con: "test_con_agent",
      moderator: "test_mod_agent",
      adjudicator: "test_adj_agent"
    }

    Enum.each(Map.values(agents), fn id ->
      create_test_agent(id, name: "Test #{id}")
    end)

    agents
  end

  @doc """
  Sets up mock responses for a debate session.
  """
  def setup_debate_responses do
    MockLLM.set_response_fn(fn _model, messages, _opts ->
      last_message = List.last(messages)
      content = last_message[:content] || last_message["content"] || ""

      response =
        cond do
          String.contains?(content, "INTRODUCTION") ->
            "Welcome to the debate. Today we discuss the topic at hand."

          String.contains?(content, "OPENING") ->
            "I present my opening arguments for my assigned position."

          String.contains?(content, "REBUTTAL") ->
            "I counter the opposing arguments with my rebuttal."

          String.contains?(content, "CROSS-EXAMINATION") ->
            "Here are my pointed questions to expose weaknesses."

          String.contains?(content, "CLOSING") ->
            "In conclusion, my position is clearly the stronger one."

          String.contains?(content, "VERDICT") ->
            """
            ## Scores
            | Criterion   | Pro | Con |
            |-------------|-----|-----|
            | Logic       |  8  |  7  |
            | Evidence    |  7  |  8  |
            | Persuasion  |  8  |  7  |
            | Rebuttal    |  7  |  8  |
            | **TOTAL**   | 30  | 30  |

            ## Winner: TIE

            ## Reasoning
            Both sides presented compelling arguments.
            """

          true ->
            "Mock response for: #{String.slice(content, 0, 50)}..."
        end

      {:ok, response, MockLLM.default_metrics()}
    end)
  end

  defp cleanup_agents do
    # Get all agents and stop them
    case Registry.lookup(Lilbots.AgentRegistry, :_) do
      [] -> :ok
      _ -> :ok
    end

    # Use DynamicSupervisor to get children and terminate them
    children = DynamicSupervisor.which_children(AgentSupervisor)

    Enum.each(children, fn {_, pid, _, _} ->
      DynamicSupervisor.terminate_child(AgentSupervisor, pid)
    end)
  end

  defp cleanup_sessions do
    # Get all sessions from MetaPresetRegistry and stop them
    sessions =
      Lilbots.MetaPresetRegistry
      |> Registry.select([{{:"$1", :"$2", :_}, [], [{{:"$1", :"$2"}}]}])

    Enum.each(sessions, fn {session_id, pid} ->
      try do
        GenServer.stop(pid, :normal, 100)
      catch
        :exit, _ -> :ok
      end
    end)
  end
end
