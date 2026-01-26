defmodule Lilbots.MetaPresets.EngineTest do
  @moduledoc """
  Tests for the debate engine functionality.

  These tests verify:
  - Session creation and state management
  - Phase progression through the debate
  - Role assignment validation
  - Metrics inclusion in responses
  """

  use Lilbots.EngineCase

  describe "Engine.start_session/3" do
    test "creates a valid session with correct initial state" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:debate, role_assignments, topic: "AI is beneficial")

      assert is_binary(session_id)
      assert String.length(session_id) > 0

      state = Engine.get_state(session_id)

      assert state.id == session_id
      assert state.status == :ready
      assert state.current_phase_index == phase_index(:debate, :introduction)
      assert state.current_turn == 0
      assert state.topic == "AI is beneficial"
      assert state.role_assignments == role_assignments
      assert state.messages == []
      assert state.results == []
      assert state.meta_preset.id == :debate
    end

    test "returns error for unknown preset" do
      Process.flag(:trap_exit, true)

      result =
        case Engine.start_session(:nonexistent_preset, %{}, []) do
          {:ok, _} -> :unexpected_ok
          {:error, _} = err -> err
        end

      # May receive EXIT message
      receive do
        {:EXIT, _pid, _reason} -> :ok
      after
        100 -> :ok
      end

      assert match?({:error, _}, result)
    end

    test "accepts optional initial_message for chain topologies" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:debate, role_assignments,
          topic: "Test topic",
          initial_message: "Starting message"
        )

      state = Engine.get_state(session_id)

      assert state.initial_message == "Starting message"
    end

    test "records started_at timestamp" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      before_start = DateTime.utc_now()
      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")
      after_start = DateTime.utc_now()

      state = Engine.get_state(session_id)

      assert DateTime.compare(state.started_at, before_start) in [:gt, :eq]
      assert DateTime.compare(state.started_at, after_start) in [:lt, :eq]
    end
  end

  describe "Engine.get_state/1" do
    test "returns current state of the session" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      state = Engine.get_state(session_id)

      assert %Lilbots.MetaPresets.Engine{} = state
      assert state.id == session_id
      assert state.status == :ready
    end

    test "reflects state changes after stepping" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      initial_state = Engine.get_state(session_id)
      assert initial_state.current_turn == 0
      assert initial_state.messages == []

      {:ok, _responses} = Engine.step(session_id)

      updated_state = Engine.get_state(session_id)
      # After intro phase (1 turn), advances to next phase, turn resets to 0
      assert updated_state.current_turn == 0
      assert updated_state.current_phase_index == phase_index(:debate, :opening)
      assert length(updated_state.messages) > 0
    end
  end

  describe "Engine.step/1" do
    test "advances through introduction phase" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "AI benefits")

      {:ok, responses} = Engine.step(session_id)

      # Introduction phase has only moderator speaking
      assert length(responses) == 1
      [moderator_response] = responses

      assert moderator_response.role_id == :moderator
      assert moderator_response.agent_id in role_assignments.moderator
      assert moderator_response.phase_id == :introduction
      assert moderator_response.turn == 1
      assert is_binary(moderator_response.content)
    end

    test "advances to opening phase after introduction" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Step through introduction (1 turn)
      {:ok, _} = Engine.step(session_id)

      state_after_intro = Engine.get_state(session_id)
      # Should have moved to next phase (opening)
      assert state_after_intro.current_phase_index == phase_index(:debate, :opening)
      assert state_after_intro.current_turn == 0
    end

    test "opening phase has pro and con speakers" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Step through introduction
      {:ok, _} = Engine.step(session_id)

      # Step through opening
      {:ok, opening_responses} = Engine.step(session_id)

      # Opening phase has both pro and con
      assert length(opening_responses) == 2

      role_ids = Enum.map(opening_responses, & &1.role_id)
      assert :pro in role_ids
      assert :con in role_ids

      Enum.each(opening_responses, fn response ->
        assert response.phase_id == :opening
      end)
    end

    test "returns error when session is paused" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      :ok = Engine.pause(session_id)

      assert {:error, :paused} = Engine.step(session_id)
    end

    test "returns {:done, results} when session is already completed" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Run to completion
      {:ok, _} = Engine.run_to_completion(session_id)

      # Trying to step again should return done
      assert {:done, _results} = Engine.step(session_id)
    end
  end

  describe "phase progression" do
    test "follows correct debate phase order" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      observed_phases = []

      # Step through the debate and track phase IDs
      observed_phases = step_and_collect_phases(session_id, observed_phases)

      # Verify we saw all expected phases (cross is between rebuttal and closing)
      assert :introduction in observed_phases
      assert :opening in observed_phases
      assert :rebuttal in observed_phases
      assert :closing in observed_phases
      assert :verdict in observed_phases
    end

    test "rebuttal phase runs for multiple turns" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Step through to rebuttal phase
      # Introduction: 1 turn, Opening: 1 turn
      # intro
      {:ok, _} = Engine.step(session_id)
      # opening
      {:ok, _} = Engine.step(session_id)

      # Now in rebuttal phase (2 turns)
      state = Engine.get_state(session_id)
      assert state.current_phase_index == phase_index(:debate, :rebuttal)

      # First rebuttal turn
      {:ok, rebuttal_1} = Engine.step(session_id)
      assert Enum.all?(rebuttal_1, &(&1.phase_id == :rebuttal))

      # Second rebuttal turn
      {:ok, rebuttal_2} = Engine.step(session_id)
      assert Enum.all?(rebuttal_2, &(&1.phase_id == :rebuttal))

      # Should now advance to cross-examination
      state_after = Engine.get_state(session_id)
      assert state_after.current_phase_index == phase_index(:debate, :cross)
    end

    test "session completes after verdict phase" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Run to completion
      {:ok, all_results} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)

      assert state.status == :completed
      assert state.ended_at != nil
      assert length(all_results) > 0

      # Last responses should be from verdict phase
      last_results = List.last(all_results)
      assert Enum.any?(last_results, &(&1.phase_id == :verdict))
    end
  end

  describe "role assignments validation" do
    test "uses correct agent for each role" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      {:ok, _all_results} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)

      # Check that each role was assigned to the correct agent
      Enum.each(state.results, fn result ->
        expected_agents = Map.get(role_assignments, result.role_id)

        assert result.agent_id in expected_agents,
               "Role #{result.role_id} should use one of #{inspect(expected_agents)}, got #{result.agent_id}"
      end)
    end

    test "handles missing role assignment gracefully" do
      # Create agents but leave one role unassigned
      incomplete_assignments = %{
        pro: create_test_agent("pro_agent"),
        con: create_test_agent("con_agent"),
        moderator: create_test_agent("mod_agent")
        # adjudicator is missing
      }

      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, incomplete_assignments, topic: "Test")

      # Should still be able to step through phases
      {:ok, intro_responses} = Engine.step(session_id)
      # moderator responds
      assert length(intro_responses) == 1

      # When verdict phase comes, adjudicator will be skipped (nil)
      {:ok, _all} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :completed

      # Should have no results from adjudicator
      adjudicator_results = Enum.filter(state.results, &(&1.role_id == :adjudicator))
      assert adjudicator_results == []
    end

    test "supports multiple adjudicators in verdict phase" do
      # Create debate with 3 adjudicators
      role_assignments = create_debate_agents(num_adjudicators: 3)
      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:debate, role_assignments, topic: "Multi-judge debate")

      {:ok, _all} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :completed

      # Should have 3 verdict results from adjudicators
      verdict_results =
        Enum.filter(state.results, fn r ->
          r.role_id == :adjudicator and r.phase_id == :verdict
        end)

      assert length(verdict_results) == 3,
             "Expected 3 adjudicator verdicts, got #{length(verdict_results)}"

      # Verify all 3 different adjudicators responded
      adjudicator_ids = Enum.map(verdict_results, & &1.agent_id) |> Enum.uniq()
      assert length(adjudicator_ids) == 3, "Expected 3 unique adjudicators"
      assert Enum.sort(adjudicator_ids) == Enum.sort(["test_adj_1", "test_adj_2", "test_adj_3"])
    end
  end

  describe "metrics in responses" do
    test "includes metrics in successful responses" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      {:ok, responses} = Engine.step(session_id)

      Enum.each(responses, fn response ->
        assert Map.has_key?(response, :metrics), "Response should include metrics"
        metrics = response.metrics

        assert Map.has_key?(metrics, :provider)
        assert Map.has_key?(metrics, :model)
        assert Map.has_key?(metrics, :duration_ms)
        assert Map.has_key?(metrics, :prompt_tokens)
        assert Map.has_key?(metrics, :completion_tokens)
        assert Map.has_key?(metrics, :total_tokens)
        assert Map.has_key?(metrics, :tokens_per_second)
      end)
    end

    test "includes timestamp in responses" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      {:ok, responses} = Engine.step(session_id)

      Enum.each(responses, fn response ->
        assert Map.has_key?(response, :timestamp)
        assert %DateTime{} = response.timestamp
      end)
    end

    test "includes turn number in responses" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      {:ok, turn1_responses} = Engine.step(session_id)

      Enum.each(turn1_responses, fn response ->
        assert response.turn == 1
      end)

      {:ok, turn2_responses} = Engine.step(session_id)

      Enum.each(turn2_responses, fn response ->
        # Turn resets per phase
        assert response.turn == 1
      end)
    end
  end

  describe "pause and resume" do
    test "pause stops session from progressing" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      :ok = Engine.pause(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :paused
    end

    test "resume allows session to continue" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      :ok = Engine.pause(session_id)
      :ok = Engine.resume(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :ready

      # Should be able to step again
      {:ok, _responses} = Engine.step(session_id)
    end

    test "resume returns error if not paused" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      assert {:error, :not_paused} = Engine.resume(session_id)
    end
  end

  describe "run_to_completion/2" do
    test "runs entire debate session" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      {:ok, all_results} = Engine.run_to_completion(session_id)

      assert is_list(all_results)
      assert length(all_results) > 0

      # Should have results from all phases
      all_phase_ids =
        all_results
        |> List.flatten()
        |> Enum.map(& &1.phase_id)
        |> Enum.uniq()

      assert :introduction in all_phase_ids
      assert :opening in all_phase_ids
      assert :rebuttal in all_phase_ids
      assert :cross in all_phase_ids
      assert :closing in all_phase_ids
      assert :verdict in all_phase_ids
    end

    test "respects max_turns option" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # With max_turns of 2, should not complete
      result = Engine.run_to_completion(session_id, max_turns: 2)

      assert {:error, :max_turns_exceeded, partial_results} = result
      assert length(partial_results) == 2
    end
  end

  describe "session cleanup" do
    test "stop/1 terminates the session" do
      role_assignments = create_debate_agents()
      setup_debate_responses()

      {:ok, session_id} = Engine.start_session(:debate, role_assignments, topic: "Test")

      # Session should exist
      state = Engine.get_state(session_id)
      assert state.id == session_id

      # Stop the session
      :ok = Engine.stop(session_id)

      # Small delay to allow process to terminate
      Process.sleep(50)

      # Session should no longer exist (get_state will fail)
      assert catch_exit(Engine.get_state(session_id))
    end
  end

  describe "edge cases and error handling" do
    test "handles empty role assignments" do
      setup_debate_responses()

      # Empty role assignments should still create a session
      {:ok, session_id} = Engine.start_session(:debate, %{}, topic: "Test")

      state = Engine.get_state(session_id)
      assert state.status == :ready
      assert state.role_assignments == %{}

      # Stepping should work but produce no responses (all speakers skipped)
      {:ok, responses} = Engine.step(session_id)
      assert responses == []

      # Should still be able to run to completion (all phases skipped)
      {:ok, all_results} = Engine.run_to_completion(session_id)

      final_state = Engine.get_state(session_id)
      assert final_state.status == :completed
      # All results should be empty lists (no speakers assigned)
      assert Enum.all?(all_results, &(&1 == []))
    end

    test "handles all nil role assignments" do
      setup_debate_responses()

      nil_assignments = %{pro: nil, con: nil, moderator: nil, adjudicator: nil}

      {:ok, session_id} = Engine.start_session(:debate, nil_assignments, topic: "Test")

      state = Engine.get_state(session_id)
      assert state.status == :ready
      assert state.role_assignments == nil_assignments

      # All speakers should be skipped (nil agent IDs)
      {:ok, responses} = Engine.step(session_id)
      assert responses == []

      # Run to completion - should complete with no actual responses
      {:ok, _all_results} = Engine.run_to_completion(session_id)

      final_state = Engine.get_state(session_id)
      assert final_state.status == :completed
      assert final_state.results == []
    end

    test "handles non-existent agent IDs gracefully" do
      setup_debate_responses()

      # Use agent IDs that don't exist in the supervisor
      fake_assignments = %{
        pro: "fake_id_123",
        con: "nonexistent_agent",
        moderator: "missing_mod",
        adjudicator: "no_such_agent"
      }

      {:ok, session_id} = Engine.start_session(:debate, fake_assignments, topic: "Test")

      state = Engine.get_state(session_id)
      assert state.status == :ready

      # When stepping, Agent.chat_sync will fail for non-existent agents
      # The engine should handle this gracefully and return error responses
      {:ok, responses} = Engine.step(session_id)

      # Responses should exist but contain errors (since agents don't exist)
      assert length(responses) > 0

      Enum.each(responses, fn response ->
        # Each response should have an error key since the agent doesn't exist
        assert Map.has_key?(response, :error) or Map.has_key?(response, :content)
      end)
    end

    test "returns error for invalid preset ID" do
      Process.flag(:trap_exit, true)

      result = Engine.start_session(:nonexistent_preset, %{}, topic: "Test")

      # Drain any EXIT messages
      receive do
        {:EXIT, _pid, _reason} -> :ok
      after
        100 -> :ok
      end

      assert {:error, {:error, :preset_not_found}} = result
    end

    test "handles partial role assignments" do
      setup_debate_responses()

      # Only assign some roles, leave others unassigned (not even nil)
      partial_assignments = %{
        pro: create_test_agent("partial_pro"),
        con: create_test_agent("partial_con")
        # moderator and adjudicator not assigned at all
      }

      {:ok, session_id} = Engine.start_session(:debate, partial_assignments, topic: "Test")

      state = Engine.get_state(session_id)
      assert state.status == :ready

      # Should be able to run through - unassigned roles are skipped
      {:ok, _all_results} = Engine.run_to_completion(session_id)

      final_state = Engine.get_state(session_id)
      assert final_state.status == :completed

      # Should have results only from pro and con (the assigned roles)
      assigned_roles = final_state.results |> Enum.map(& &1.role_id) |> Enum.uniq()
      assert :pro in assigned_roles
      assert :con in assigned_roles
      refute :moderator in assigned_roles
      refute :adjudicator in assigned_roles
    end

    test "handles mixed valid and nil role assignments" do
      setup_debate_responses()

      mixed_assignments = %{
        pro: create_test_agent("mixed_pro"),
        con: nil,
        moderator: create_test_agent("mixed_mod"),
        adjudicator: nil
      }

      {:ok, session_id} = Engine.start_session(:debate, mixed_assignments, topic: "Test")

      {:ok, _all_results} = Engine.run_to_completion(session_id)

      final_state = Engine.get_state(session_id)
      assert final_state.status == :completed

      # Should have results only from pro and moderator
      assigned_roles = final_state.results |> Enum.map(& &1.role_id) |> Enum.uniq()
      assert :pro in assigned_roles
      assert :moderator in assigned_roles
      refute :con in assigned_roles
      refute :adjudicator in assigned_roles
    end
  end

  # Helper function to step through and collect phase IDs
  defp step_and_collect_phases(session_id, phases) do
    case Engine.step(session_id) do
      {:ok, responses} ->
        new_phases = Enum.map(responses, & &1.phase_id)
        step_and_collect_phases(session_id, phases ++ new_phases)

      {:done, responses} ->
        new_phases = Enum.map(responses, & &1.phase_id)
        phases ++ new_phases
    end
  end

  describe "Brainstorm preset" do
    test "runs through all 5 phases to completion" do
      # Create brainstorm agents
      create_test_agent("facilitator", name: "Facilitator")
      create_test_agent("wild_ideas", name: "Wild Ideas")
      create_test_agent("critic", name: "Critic")
      create_test_agent("synthesizer", name: "Synthesizer")

      role_assignments = %{
        facilitator: ["facilitator"],
        wild_ideas: ["wild_ideas"],
        critic: ["critic"],
        synthesizer: ["synthesizer"]
      }

      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:brainstorm, role_assignments, topic: "New product ideas")

      {:ok, _all_results} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :completed

      # Verify all 5 phases were executed
      phase_ids = state.results |> Enum.map(& &1.phase_id) |> Enum.uniq()
      assert :warmup in phase_ids
      assert :divergent in phase_ids
      assert :idea_dump in phase_ids
      assert :evaluation in phase_ids
      assert :prioritization in phase_ids
    end
  end

  describe "Writer's Room preset" do
    test "runs through all 4 phases to completion" do
      # Create writer's room agents
      create_test_agent("lead_writer", name: "Lead Writer")
      create_test_agent("editor", name: "Editor")
      create_test_agent("character_expert", name: "Character Expert")
      create_test_agent("plot_consultant", name: "Plot Consultant")

      role_assignments = %{
        lead_writer: ["lead_writer"],
        editor: ["editor"],
        character_expert: ["character_expert"],
        plot_consultant: ["plot_consultant"]
      }

      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:writers_room, role_assignments, topic: "A mystery short story")

      {:ok, _all_results} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :completed

      # Verify all 4 phases were executed
      phase_ids = state.results |> Enum.map(& &1.phase_id) |> Enum.uniq()
      assert :concept in phase_ids
      assert :draft in phase_ids
      assert :feedback in phase_ids
      assert :revision in phase_ids
    end
  end

  describe "Panel Discussion preset" do
    test "runs with multiple panelists using multi-agent role" do
      # Create panel discussion agents
      create_test_agent("moderator", name: "Moderator")
      create_test_agent("panelist_1", name: "Expert A")
      create_test_agent("panelist_2", name: "Expert B")
      create_test_agent("panelist_3", name: "Expert C")

      role_assignments = %{
        moderator: ["moderator"],
        panelist: ["panelist_1", "panelist_2", "panelist_3"]
      }

      setup_debate_responses()

      {:ok, session_id} =
        Engine.start_session(:panel_discussion, role_assignments, topic: "AI Ethics")

      {:ok, _all_results} = Engine.run_to_completion(session_id)

      state = Engine.get_state(session_id)
      assert state.status == :completed

      # Verify all phases were executed
      phase_ids = state.results |> Enum.map(& &1.phase_id) |> Enum.uniq()
      assert :introduction in phase_ids
      assert :opening_statements in phase_ids
      assert :discussion_round_1 in phase_ids
      assert :discussion_round_2 in phase_ids
      assert :closing in phase_ids

      # Verify all 3 panelists participated
      panelist_results = Enum.filter(state.results, &(&1.role_id == :panelist))
      panelist_ids = panelist_results |> Enum.map(& &1.agent_id) |> Enum.uniq()
      assert length(panelist_ids) == 3
    end
  end
end
