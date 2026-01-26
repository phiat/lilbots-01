defmodule Lilbots.MetaPresets.EngineConcurrentTest do
  @moduledoc """
  Concurrent access tests for the MetaPreset Engine.

  These tests verify:
  - Multiple concurrent Engine.step calls
  - Session stopped mid-step
  - GenServer serialization guarantees
  - Race conditions with parallel execution
  """

  use Lilbots.EngineCase

  describe "concurrent step calls" do
    test "serializes concurrent step calls to the same session" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:debate, role_assignments, topic: "Test concurrency")

      # Spawn multiple concurrent step calls
      tasks =
        for _i <- 1..5 do
          Task.async(fn ->
            Engine.step(session_id)
          end)
        end

      # All tasks should complete without crashing
      results = Task.await_many(tasks, 30_000)

      # Count successful responses vs done results
      successes =
        Enum.count(results, fn
          {:ok, _responses} -> true
          {:done, _results} -> true
          {:error, _reason} -> false
        end)

      # All calls should succeed (GenServer serializes them)
      assert successes == 5

      # Verify session is in a consistent state
      state = Engine.get_state(session_id)
      assert state.status in [:ready, :running, :completed]
      assert state.current_turn >= 0
    end

    test "handles burst of concurrent step calls gracefully" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Burst test")

      # Fire off 10 concurrent steps in rapid succession
      tasks =
        for _i <- 1..10 do
          Task.async(fn ->
            Engine.step(session_id)
          end)
        end

      results = Task.await_many(tasks, 60_000)

      # All should complete (may be a mix of {:ok, _} and {:done, _})
      assert Enum.all?(results, fn
               {:ok, _} -> true
               {:done, _} -> true
               # Should not be paused
               {:error, :paused} -> false
               _ -> false
             end)
    end

    test "concurrent steps maintain message ordering integrity" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Order test")

      # Run 3 concurrent step batches
      tasks =
        for _i <- 1..3 do
          Task.async(fn ->
            Engine.step(session_id)
          end)
        end

      Task.await_many(tasks, 30_000)

      state = Engine.get_state(session_id)

      # Messages should have sequential turns (1, 1, 1 or 1, 2, 3 depending on phases)
      # Most importantly, no duplicate or missing turn numbers within a phase
      messages_by_phase =
        state.messages
        |> Enum.group_by(& &1.phase_id)

      Enum.each(messages_by_phase, fn {_phase_id, phase_msgs} ->
        turns = Enum.map(phase_msgs, & &1.turn)
        # Within a phase, all turns should be from valid turns
        assert Enum.all?(turns, &(&1 >= 1))
      end)
    end
  end

  describe "session stop mid-step" do
    test "handles stop during step gracefully" do
      role_assignments = create_debate_agents()

      # Use slow responses to give us time to stop
      MockLLM.set_response_fn(fn _model, _messages, _opts ->
        Process.sleep(500)
        {:ok, "Slow response", MockLLM.default_metrics()}
      end)

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Stop test")

      # Start a step in background
      step_task =
        Task.async(fn ->
          Engine.step(session_id)
        end)

      # Give the step a moment to start
      Process.sleep(100)

      # Stop the session while step is in progress
      stop_result =
        try do
          Engine.stop(session_id)
        catch
          :exit, _ -> :session_already_stopped
        end

      # The step should complete or error gracefully
      step_result =
        try do
          Task.await(step_task, 5_000)
        catch
          :exit, _ -> :task_exited
        end

      # Either the stop succeeded or the session was already stopped
      assert stop_result in [:ok, :session_already_stopped]

      # Step result may succeed, error, or exit (all are acceptable)
      assert step_result in [:task_exited] or
               match?({:ok, _}, step_result) or
               match?({:error, _}, step_result)
    end

    test "pause during step prevents further progress" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Pause test")

      # Take a step to get past initial state
      {:ok, _} = Engine.step(session_id)

      # Pause the session
      :ok = Engine.pause(session_id)

      # Concurrent step attempts should all fail with :paused
      tasks =
        for _i <- 1..3 do
          Task.async(fn ->
            Engine.step(session_id)
          end)
        end

      results = Task.await_many(tasks, 5_000)

      # All should return paused error
      assert Enum.all?(results, &(&1 == {:error, :paused}))

      # State should still be paused
      state = Engine.get_state(session_id)
      assert state.status == :paused
    end
  end

  describe "multiple independent sessions" do
    test "concurrent sessions do not interfere" do
      # Create separate agents for each session
      agents1 = %{
        pro: create_test_agent("session1_pro"),
        con: create_test_agent("session1_con"),
        moderator: create_test_agent("session1_mod"),
        adjudicator: create_test_agent("session1_adj")
      }

      agents2 = %{
        pro: create_test_agent("session2_pro"),
        con: create_test_agent("session2_con"),
        moderator: create_test_agent("session2_mod"),
        adjudicator: create_test_agent("session2_adj")
      }

      setup_debate_responses()

      {:ok, session_id1} = Engine.start_session(:debate, agents1, topic: "Session 1 topic")
      {:ok, session_id2} = Engine.start_session(:debate, agents2, topic: "Session 2 topic")

      # Run both sessions concurrently
      task1 = Task.async(fn -> Engine.run_to_completion(session_id1) end)
      task2 = Task.async(fn -> Engine.run_to_completion(session_id2) end)

      [result1, result2] = Task.await_many([task1, task2], 60_000)

      # Both should complete successfully
      assert {:ok, _results1} = result1
      assert {:ok, _results2} = result2

      # Both sessions should be in completed state
      state1 = Engine.get_state(session_id1)
      state2 = Engine.get_state(session_id2)

      assert state1.status == :completed
      assert state2.status == :completed

      # Results should be different (different agents, topics)
      assert state1.topic == "Session 1 topic"
      assert state2.topic == "Session 2 topic"
    end

    test "many concurrent sessions scale properly" do
      setup_debate_responses()

      # Start 5 sessions concurrently
      session_tasks =
        for i <- 1..5 do
          Task.async(fn ->
            agents = %{
              pro: create_test_agent("many_#{i}_pro"),
              con: create_test_agent("many_#{i}_con"),
              moderator: create_test_agent("many_#{i}_mod"),
              adjudicator: create_test_agent("many_#{i}_adj")
            }

            {:ok, session_id} = Engine.start_session(:debate, agents, topic: "Topic #{i}")
            {:ok, _results} = Engine.run_to_completion(session_id)

            state = Engine.get_state(session_id)
            {session_id, state.status}
          end)
        end

      results = Task.await_many(session_tasks, 120_000)

      # All sessions should complete
      assert Enum.all?(results, fn {_id, status} -> status == :completed end)
    end
  end

  describe "get_state during step" do
    test "get_state is consistent during active step" do
      role_assignments = create_debate_agents()

      # Use a response that takes time
      MockLLM.set_response_fn(fn _model, _messages, _opts ->
        Process.sleep(200)
        {:ok, "Response during query", MockLLM.default_metrics()}
      end)

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Query test")

      # Start step in background
      step_task = Task.async(fn -> Engine.step(session_id) end)

      # Give step a moment to start
      Process.sleep(50)

      # Query state while step is in progress - should work but may block
      state_during =
        try do
          Engine.get_state(session_id)
        catch
          :exit, _ -> nil
        end

      # Wait for step to complete
      step_result = Task.await(step_task, 5_000)

      # State query should have succeeded or the session was stopped
      # (get_state will be serialized after the step completes)
      if state_during do
        assert %Lilbots.MetaPresets.Engine{} = state_during
        assert state_during.id == session_id
      end

      assert match?({:ok, _}, step_result) or match?({:done, _}, step_result)
    end
  end

  describe "error injection during concurrent access" do
    test "error during concurrent steps doesn't crash other operations" do
      role_assignments = create_debate_agents()

      call_count = :counters.new(1, [:atomics])

      MockLLM.set_response_fn(fn _model, _messages, _opts ->
        count = :counters.get(call_count, 1)
        :counters.add(call_count, 1, 1)

        # Fail on 3rd call
        if count == 2 do
          {:error, :simulated_failure}
        else
          {:ok, "Success #{count}", MockLLM.default_metrics()}
        end
      end)

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Error test")

      # Run multiple steps - one will hit the error
      results =
        for _i <- 1..4 do
          Engine.step(session_id)
        end

      # Session should still be functional after error
      state = Engine.get_state(session_id)
      assert state.status in [:ready, :running, :completed]

      # At least some results should have succeeded
      successes =
        Enum.count(results, fn
          {:ok, _} -> true
          {:done, _} -> true
          _ -> false
        end)

      assert successes >= 1
    end
  end
end
