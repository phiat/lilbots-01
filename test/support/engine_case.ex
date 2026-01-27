defmodule Lilbots.EngineCase do
  @moduledoc """
  Test case template for Engine tests.

  Provides setup for mock LLM and agent creation helpers.
  Includes prompt validation to catch unreplaced template placeholders.
  """

  use ExUnit.CaseTemplate

  alias Lilbots.{AgentSupervisor, MockLLM}

  using do
    quote do
      import Lilbots.EngineCase

      alias Lilbots.{Agent, AgentSupervisor, MockLLM}
      alias Lilbots.MetaPresets.{Engine, Registry}
    end
  end

  setup tags do
    # Start or restart MockLLM — handles stale linked process from previous test
    start_or_restart_mock_llm()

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
  Get the index of a phase by its ID for a given preset.

  ## Example

      iex> phase_index(:debate, :rebuttal)
      2
  """
  def phase_index(preset_id, phase_id) do
    preset = Lilbots.MetaPresets.Registry.get!(preset_id)
    Enum.find_index(preset.phases, &(&1.id == phase_id))
  end

  @doc """
  Get the phase struct by its ID for a given preset.
  """
  def get_phase(preset_id, phase_id) do
    preset = Lilbots.MetaPresets.Registry.get!(preset_id)
    Enum.find(preset.phases, &(&1.id == phase_id))
  end

  @doc """
  Creates agents for a debate session with standard role assignments.

  Now returns list-based role_assignments: %{role => [agent_ids]}

  ## Options
  - :num_adjudicators - Number of adjudicators to create (default: 1, max: 7)
  """
  def create_debate_agents(opts \\ []) do
    num_adjudicators = Keyword.get(opts, :num_adjudicators, 1) |> min(7)

    # Create basic agents
    create_test_agent("test_pro_agent", name: "Pro Debater")
    create_test_agent("test_con_agent", name: "Con Debater")
    create_test_agent("test_mod_agent", name: "Moderator")

    # Create adjudicator(s)
    adjudicator_ids =
      for i <- 1..num_adjudicators do
        id = "test_adj_#{i}"
        create_test_agent(id, name: "Judge #{i}")
        id
      end

    # Return list-based role_assignments
    %{
      pro: ["test_pro_agent"],
      con: ["test_con_agent"],
      moderator: ["test_mod_agent"],
      adjudicator: adjudicator_ids
    }
  end

  @doc """
  Sets up mock responses for a debate session.

  Validates that template placeholders have been properly replaced in prompts
  before generating mock responses. This catches template rendering bugs early.
  """
  def setup_debate_responses do
    MockLLM.set_response_fn(fn _model, messages, _opts ->
      validate_messages_structure(messages)

      last_message = List.last(messages)
      content = last_message[:content] || last_message["content"] || ""

      validate_prompt_replaced(content)

      response = generate_debate_response(content)
      {:ok, response, MockLLM.default_metrics()}
    end)
  end

  # Generates mock response based on debate phase detected in content
  defp generate_debate_response(content) do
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
        generate_verdict_response()

      true ->
        "Mock response for: #{String.slice(content, 0, 50)}..."
    end
  end

  defp generate_verdict_response do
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
  end

  @doc """
  Validates that template placeholders were properly replaced in content.

  Raises if any `{{placeholder}}` patterns are found that should have been
  substituted during template rendering. This catches bugs where template
  variables are not being passed correctly to the prompt builder.

  ## Examples

      iex> validate_prompt_replaced("Hello, the topic is AI")
      :ok

      iex> validate_prompt_replaced("Topic: {{topic}}")
      ** (RuntimeError) Unreplaced template placeholders found: [["{{topic}}"]]
  """
  def validate_prompt_replaced(content) when is_binary(content) do
    unreplaced = Regex.scan(~r/\{\{[a-z_]+\}\}/, content)

    if unreplaced != [] do
      raise "Unreplaced template placeholders found: #{inspect(unreplaced)}"
    end

    :ok
  end

  @doc """
  Validates that messages have the proper structure expected by the LLM.

  Messages should be a list of maps with :role and :content keys (or string equivalents).
  """
  def validate_messages_structure(messages) when is_list(messages) do
    if messages == [] do
      raise "Messages list cannot be empty"
    end

    Enum.each(messages, fn message ->
      unless is_map(message) do
        raise "Message must be a map, got: #{inspect(message)}"
      end

      has_role = Map.has_key?(message, :role) or Map.has_key?(message, "role")
      has_content = Map.has_key?(message, :content) or Map.has_key?(message, "content")

      unless has_role do
        raise "Message missing :role key: #{inspect(message)}"
      end

      unless has_content do
        raise "Message missing :content key: #{inspect(message)}"
      end
    end)

    :ok
  end

  def validate_messages_structure(messages) do
    raise "Messages must be a list, got: #{inspect(messages)}"
  end

  # MockLLM uses Agent.start_link which links to the calling test process.
  # When a test exits, the linked MockLLM dies. The next test's setup may see
  # {:already_started, old_pid} before the old process fully exits, then
  # reset() fails because the process is dead. This handles that race.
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

    Enum.each(sessions, fn {_session_id, pid} ->
      try do
        GenServer.stop(pid, :normal, 100)
      catch
        :exit, _ -> :ok
      end
    end)
  end
end
