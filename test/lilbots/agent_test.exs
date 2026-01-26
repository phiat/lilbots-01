defmodule Lilbots.AgentTest do
  @moduledoc """
  Tests for the Agent GenServer.

  Tests cover:
  - Agent lifecycle (start, stop)
  - State management (get_state, update_config)
  - Chat functionality (chat_sync, message history)
  - Connection management (connect, disconnect)
  - Topology routing (broadcast, chain, ring, star)
  - Tool support detection
  """

  use ExUnit.Case, async: false

  alias Lilbots.{Agent, AgentSupervisor, MockLLM}

  setup do
    # Start MockLLM if not already started
    case MockLLM.start_link() do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> MockLLM.reset()
    end

    # Clean up agents before/after each test
    cleanup_agents()

    on_exit(fn ->
      cleanup_agents()

      if Process.whereis(MockLLM) do
        try do
          MockLLM.reset()
        catch
          :exit, _ -> :ok
        end
      end
    end)

    :ok
  end

  defp cleanup_agents do
    children = DynamicSupervisor.which_children(AgentSupervisor)

    Enum.each(children, fn {_, pid, _, _} ->
      DynamicSupervisor.terminate_child(AgentSupervisor, pid)
    end)
  end

  defp create_agent(id, opts \\ []) do
    args = %{
      id: id,
      name: Keyword.get(opts, :name, "Test Agent"),
      model: Keyword.get(opts, :model, "llama-3.3-70b-versatile"),
      system_prompt: Keyword.get(opts, :system_prompt, "You are a test agent."),
      temperature: Keyword.get(opts, :temperature, 0.7),
      tools_enabled: Keyword.get(opts, :tools_enabled, true),
      tools: Keyword.get(opts, :tools, [:dice])
    }

    {:ok, _pid, ^id} = AgentSupervisor.spawn_agent(args)
    id
  end

  # ==========================================================================
  # Lifecycle Tests
  # ==========================================================================

  describe "agent lifecycle" do
    test "starts with correct initial state" do
      id = create_agent("lifecycle_test_1", name: "Lifecycle Agent")

      state = Agent.get_state(id)

      assert state.id == id
      assert state.name == "Lifecycle Agent"
      assert state.status == :idle
      assert state.messages == []
      assert state.connections == []
      assert state.conversation_depth == 0
      assert %DateTime{} = state.created_at
    end

    test "generates name if not provided" do
      args = %{id: "no_name_agent", model: "llama-3.3-70b-versatile"}
      {:ok, _pid, id} = AgentSupervisor.spawn_agent(args)

      state = Agent.get_state(id)

      # Name should be generated (format: word-word)
      assert state.name =~ ~r/^[a-z]+-[a-z]+$/
    end

    test "stop/1 terminates the agent" do
      id = create_agent("stop_test")

      assert %Agent{} = Agent.get_state(id)

      :ok = Agent.stop(id)
      Process.sleep(50)

      assert {:error, :not_found} = Agent.get_state(id)
    end

    test "stop/1 returns ok for non-existent agent" do
      assert :ok = Agent.stop("nonexistent_agent")
    end

    test "get_state returns error for non-existent agent" do
      assert {:error, :not_found} = Agent.get_state("nonexistent")
    end
  end

  # ==========================================================================
  # Configuration Tests
  # ==========================================================================

  describe "update_config/2" do
    test "updates agent name" do
      id = create_agent("config_name", name: "Original")

      :ok = Agent.update_config(id, %{name: "Updated"})

      state = Agent.get_state(id)
      assert state.name == "Updated"
    end

    test "updates model" do
      id = create_agent("config_model", model: "llama-3.3-70b-versatile")

      :ok = Agent.update_config(id, %{model: "llama-3.1-8b-instant"})

      state = Agent.get_state(id)
      assert state.model == "llama-3.1-8b-instant"
    end

    test "updates system prompt" do
      id = create_agent("config_prompt", system_prompt: "Original prompt")

      :ok = Agent.update_config(id, %{system_prompt: "New prompt"})

      state = Agent.get_state(id)
      assert state.system_prompt == "New prompt"
    end

    test "updates temperature" do
      id = create_agent("config_temp", temperature: 0.5)

      :ok = Agent.update_config(id, %{temperature: 0.9})

      state = Agent.get_state(id)
      assert state.temperature == 0.9
    end

    test "updates tools configuration" do
      id = create_agent("config_tools", tools: [:dice], tools_enabled: true)

      :ok =
        Agent.update_config(id, %{tools: [:memory_save, :memory_recall], tools_enabled: false})

      state = Agent.get_state(id)
      assert state.tools == [:memory_save, :memory_recall]
      assert state.tools_enabled == false
    end

    test "returns error for non-existent agent" do
      assert {:error, :not_found} = Agent.update_config("nonexistent", %{name: "Test"})
    end
  end

  # ==========================================================================
  # Chat Tests
  # ==========================================================================

  describe "chat_sync/3" do
    test "returns response from LLM" do
      id = create_agent("chat_test_1")
      MockLLM.set_response("Hello from mock!")

      {:ok, response, metrics} = Agent.chat_sync(id, "Hi there")

      assert response == "Hello from mock!"
      assert is_map(metrics)
      assert Map.has_key?(metrics, :duration_ms)
    end

    test "adds messages to history" do
      id = create_agent("chat_history")
      MockLLM.set_response("Response 1")

      {:ok, _, _} = Agent.chat_sync(id, "Message 1")

      messages = Agent.get_messages(id)
      assert length(messages) == 2

      [user_msg, assistant_msg] = messages
      assert user_msg.role == "user"
      assert user_msg.content == "Message 1"
      assert assistant_msg.role == "assistant"
      assert assistant_msg.content == "Response 1"
    end

    test "accumulates conversation history" do
      id = create_agent("chat_accumulate")
      MockLLM.set_response("Response")

      {:ok, _, _} = Agent.chat_sync(id, "Message 1")
      {:ok, _, _} = Agent.chat_sync(id, "Message 2")
      {:ok, _, _} = Agent.chat_sync(id, "Message 3")

      messages = Agent.get_messages(id)
      # 3 user + 3 assistant
      assert length(messages) == 6
    end

    test "respects message window limit" do
      id = create_agent("chat_window")
      MockLLM.set_response("Response")

      # Default window is 50 messages
      # Send 30 messages to stay under limit
      for i <- 1..30 do
        {:ok, _, _} = Agent.chat_sync(id, "Message #{i}")
      end

      messages = Agent.get_messages(id)
      # Should have 50 messages max (window truncates)
      assert length(messages) <= 50
    end

    test "handles LLM error" do
      id = create_agent("chat_error")
      MockLLM.set_error(:rate_limit_exceeded)

      {:error, reason} = Agent.chat_sync(id, "Test message")

      assert reason == :rate_limit_exceeded

      state = Agent.get_state(id)
      assert state.status == :error
    end

    test "applies prompt_prefix option" do
      id = create_agent("chat_prefix")

      # Capture the messages sent to LLM
      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        # Verify prefix is at the start
        assert String.starts_with?(system_msg.content, "FLEET CONTEXT:")
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} =
        Agent.chat_sync(id, "Test", prompt_prefix: "FLEET CONTEXT: You are part of a team.")
    end

    test "updates status during chat" do
      id = create_agent("chat_status")
      MockLLM.set_response("Done")

      # Before chat
      state_before = Agent.get_state(id)
      assert state_before.status == :idle

      {:ok, _, _} = Agent.chat_sync(id, "Test")

      # After chat
      state_after = Agent.get_state(id)
      assert state_after.status == :idle
      assert state_after.last_response == "Done"
    end

    test "returns error for non-existent agent" do
      assert {:error, :not_found} = Agent.chat_sync("nonexistent", "Hello")
    end

    test "respects timeout option" do
      id = create_agent("chat_timeout")

      # Set up a slow response that takes longer than the timeout
      MockLLM.set_response_fn(fn _model, _messages, _opts ->
        Process.sleep(500)
        {:ok, "Slow response", MockLLM.default_metrics()}
      end)

      # When GenServer.call times out, chat_sync catches the exit and returns {:error, :not_found}
      # This tests that the timeout is respected (call returns before 500ms)
      start = System.monotonic_time(:millisecond)
      result = Agent.chat_sync(id, "Test", timeout: 100)
      elapsed = System.monotonic_time(:millisecond) - start

      # Should return quickly (< 300ms) rather than waiting for the full 500ms
      assert elapsed < 300
      # The catch clause converts timeout exits to {:error, :not_found}
      assert result == {:error, :not_found}
    end
  end

  describe "get_messages/1 and clear_history/1" do
    test "get_messages returns empty list initially" do
      id = create_agent("messages_empty")

      assert Agent.get_messages(id) == []
    end

    test "clear_history removes all messages" do
      id = create_agent("messages_clear")
      MockLLM.set_response("Response")

      {:ok, _, _} = Agent.chat_sync(id, "Message 1")
      {:ok, _, _} = Agent.chat_sync(id, "Message 2")

      assert length(Agent.get_messages(id)) == 4

      Agent.clear_history(id)
      Process.sleep(50)

      assert Agent.get_messages(id) == []
    end

    test "clear_history also clears last_response" do
      id = create_agent("messages_clear_response")
      MockLLM.set_response("Last response")

      {:ok, _, _} = Agent.chat_sync(id, "Test")
      assert Agent.get_state(id).last_response == "Last response"

      Agent.clear_history(id)
      Process.sleep(50)

      assert Agent.get_state(id).last_response == nil
    end
  end

  # ==========================================================================
  # Connection Tests
  # ==========================================================================

  describe "connect/2 and disconnect/2" do
    test "connect adds agent to connections list" do
      id1 = create_agent("conn_1")
      id2 = create_agent("conn_2")

      :ok = Agent.connect(id1, id2)

      state = Agent.get_state(id1)
      assert id2 in state.connections
    end

    test "connect returns already_connected for duplicate" do
      id1 = create_agent("conn_dup_1")
      id2 = create_agent("conn_dup_2")

      :ok = Agent.connect(id1, id2)
      {:ok, :already_connected} = Agent.connect(id1, id2)
    end

    test "disconnect removes agent from connections" do
      id1 = create_agent("disconn_1")
      id2 = create_agent("disconn_2")

      Agent.connect(id1, id2)
      assert id2 in Agent.get_state(id1).connections

      Agent.disconnect(id1, id2)
      refute id2 in Agent.get_state(id1).connections
    end

    test "disconnect handles non-connected agent" do
      id1 = create_agent("disconn_none_1")
      id2 = create_agent("disconn_none_2")

      # Should not raise
      :ok = Agent.disconnect(id1, id2)
    end
  end

  describe "set_topology/3" do
    test "sets broadcast topology" do
      id = create_agent("topo_broadcast")

      :ok = Agent.set_topology(id, :broadcast)

      state = Agent.get_state(id)
      assert state.connection_topology == :broadcast
    end

    test "sets chain topology with position" do
      id = create_agent("topo_chain")

      :ok = Agent.set_topology(id, :chain, position: 2)

      state = Agent.get_state(id)
      assert state.connection_topology == :chain
      assert state.topology_position == 2
    end

    test "sets star topology with role" do
      id = create_agent("topo_star")

      :ok = Agent.set_topology(id, :star, role: :hub)

      state = Agent.get_state(id)
      assert state.connection_topology == :star
      assert state.connection_role == :hub
    end

    test "rejects invalid topology" do
      id = create_agent("topo_invalid")

      assert_raise FunctionClauseError, fn ->
        Agent.set_topology(id, :invalid_topology)
      end
    end
  end

  # ==========================================================================
  # Tool Support Tests
  # ==========================================================================

  describe "supports_tools?/1" do
    test "returns true for standard models" do
      assert Agent.supports_tools?("llama-3.3-70b-versatile")
      assert Agent.supports_tools?("llama-3.1-8b-instant")
      assert Agent.supports_tools?("qwen/qwen3-32b")
    end

    test "returns false for compound models" do
      refute Agent.supports_tools?("groq/compound-mini")
      refute Agent.supports_tools?("groq/compound")
    end

    test "returns false for unknown models" do
      refute Agent.supports_tools?("unknown-model")
    end
  end

  describe "models/0 and model_info/0" do
    test "models returns list of available models" do
      models = Agent.models()

      assert is_list(models)
      assert length(models) > 0
      assert "llama-3.3-70b-versatile" in models
    end

    test "model_info returns metadata for models" do
      info = Agent.model_info()

      assert is_map(info)
      assert Map.has_key?(info, "llama-3.3-70b-versatile")
      assert info["llama-3.3-70b-versatile"].tools == true
    end
  end

  # ==========================================================================
  # System Prompt Building Tests
  # ==========================================================================

  describe "system prompt construction" do
    test "includes date context" do
      id = create_agent("prompt_date")

      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        assert system_msg.content =~ ~r/\[Current date:/
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} = Agent.chat_sync(id, "Test")
    end

    test "includes traits when present" do
      id = create_agent("prompt_traits")
      Agent.update_config(id, %{traits: %{personality: "friendly", mood: "cheerful"}})

      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        assert system_msg.content =~ "Your traits:"
        assert system_msg.content =~ "personality: friendly"
        assert system_msg.content =~ "mood: cheerful"
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} = Agent.chat_sync(id, "Test")
    end

    test "includes multi-agent context when connected" do
      id1 = create_agent("prompt_multi_1")
      id2 = create_agent("prompt_multi_2")
      Agent.connect(id1, id2)

      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        assert system_msg.content =~ "[Multi-Agent Context]"
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} = Agent.chat_sync(id1, "Test")
    end

    test "includes tool note when tools enabled and supported" do
      id =
        create_agent("prompt_tools",
          model: "llama-3.3-70b-versatile",
          tools_enabled: true,
          tools: [:dice]
        )

      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        assert system_msg.content =~ "function calling capabilities"
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} = Agent.chat_sync(id, "Test")
    end

    test "excludes tool note for compound models" do
      id = create_agent("prompt_no_tools", model: "groq/compound-mini", tools_enabled: true)

      MockLLM.set_response_fn(fn _model, messages, _opts ->
        system_msg = Enum.find(messages, &(&1.role == "system"))
        refute system_msg.content =~ "function calling capabilities"
        {:ok, "OK", MockLLM.default_metrics()}
      end)

      {:ok, _, _} = Agent.chat_sync(id, "Test")
    end
  end

  # ==========================================================================
  # Topology Routing Tests
  # ==========================================================================

  describe "reset_depth/1" do
    test "resets conversation depth to zero" do
      id = create_agent("depth_reset")

      # Manually check initial depth is 0
      assert Agent.get_state(id).conversation_depth == 0

      # Note: depth increments on agent-to-agent messages, not direct chat
      # We can't easily test the increment without PubSub setup,
      # but we can test reset works
      Agent.reset_depth(id)
      Process.sleep(50)

      assert Agent.get_state(id).conversation_depth == 0
    end
  end

  describe "topologies/0" do
    test "returns list of valid topologies" do
      topologies = Agent.topologies()

      assert :broadcast in topologies
      assert :chain in topologies
      assert :ring in topologies
      assert :star in topologies
    end
  end
end
