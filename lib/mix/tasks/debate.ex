defmodule Mix.Tasks.Debate do
  @moduledoc """
  Run a debate between two agents.

  ## Usage

      mix debate "AI will benefit humanity"
      mix debate --steps "Should pineapple be on pizza?"
  """
  use Mix.Task

  alias Lilbots.{Agent, AgentSupervisor}
  alias Lilbots.MetaPresets.Engine

  @shortdoc "Run a debate between two agents"

  @impl Mix.Task
  def run(args) do
    # Start the application
    Mix.Task.run("app.start")

    {opts, rest, _} = OptionParser.parse(args, switches: [steps: :boolean])
    topic = Enum.join(rest, " ")
    topic = if topic == "", do: "AI will benefit humanity more than harm it", else: topic
    step_mode = Keyword.get(opts, :steps, false)

    IO.puts("\n#{IO.ANSI.cyan()}=== DEBATE TEST ==#{IO.ANSI.reset()}")
    IO.puts("Topic: #{topic}")
    IO.puts("Mode: #{if step_mode, do: "Step-by-step", else: "Run all"}\n")

    # Spawn two agents
    IO.puts("#{IO.ANSI.yellow()}Spawning agents...#{IO.ANSI.reset()}")
    {:ok, _pid1, id1} = AgentSupervisor.spawn_agent()
    {:ok, _pid2, id2} = AgentSupervisor.spawn_agent()

    agent1 = Agent.get_state(id1)
    agent2 = Agent.get_state(id2)

    IO.puts("  Pro:  #{agent1.name} (#{id1})")
    IO.puts("  Con:  #{agent2.name} (#{id2})\n")

    # Start debate session
    IO.puts("#{IO.ANSI.yellow()}Starting debate session...#{IO.ANSI.reset()}")
    assignments = %{pro: id1, con: id2}

    case Engine.start_session(:debate, assignments, topic: topic) do
      {:ok, session_id} ->
        IO.puts("  Session ID: #{session_id}\n")

        if step_mode do
          run_steps(session_id)
        else
          run_all(session_id)
        end

      {:error, reason} ->
        IO.puts("#{IO.ANSI.red()}Failed to start session: #{inspect(reason)}#{IO.ANSI.reset()}")
    end

    # Cleanup
    IO.puts("\n#{IO.ANSI.yellow()}Cleaning up...#{IO.ANSI.reset()}")
    AgentSupervisor.stop_agent(id1)
    AgentSupervisor.stop_agent(id2)
    IO.puts("#{IO.ANSI.green()}Done!#{IO.ANSI.reset()}\n")
  end

  defp run_all(session_id) do
    IO.puts("#{IO.ANSI.yellow()}Running debate to completion...#{IO.ANSI.reset()}\n")
    start_time = System.monotonic_time(:millisecond)

    case Engine.run_to_completion(session_id, max_turns: 20) do
      {:ok, results} ->
        end_time = System.monotonic_time(:millisecond)
        duration = (end_time - start_time) / 1000

        IO.puts("#{IO.ANSI.green()}Debate completed in #{Float.round(duration, 1)}s#{IO.ANSI.reset()}\n")
        print_results(List.flatten(results))

      {:error, reason, partial} ->
        IO.puts("#{IO.ANSI.red()}Debate failed: #{inspect(reason)}#{IO.ANSI.reset()}")
        IO.puts("Partial results:")
        print_results(List.flatten(partial))
    end
  end

  defp run_steps(session_id) do
    IO.puts("#{IO.ANSI.yellow()}Running debate step by step...#{IO.ANSI.reset()}\n")
    do_steps(session_id, 1)
  end

  defp do_steps(session_id, turn) do
    state = Engine.get_state(session_id)
    phase = Enum.at(state.meta_preset.phases, state.current_phase_index)
    phase_name = if phase, do: phase.name, else: "Complete"

    IO.puts("#{IO.ANSI.cyan()}--- Turn #{turn}: #{phase_name} ---#{IO.ANSI.reset()}")

    case Engine.step(session_id) do
      {:ok, responses} ->
        print_responses(responses)
        do_steps(session_id, turn + 1)

      {:done, responses} ->
        print_responses(responses)
        IO.puts("\n#{IO.ANSI.green()}Debate complete!#{IO.ANSI.reset()}")
    end
  end

  defp print_results(results) do
    results
    |> Enum.group_by(& &1.phase_id)
    |> Enum.each(fn {phase, responses} ->
      IO.puts("#{IO.ANSI.magenta()}=== #{String.upcase(to_string(phase))} ===#{IO.ANSI.reset()}")
      print_responses(responses)
      IO.puts("")
    end)
  end

  defp print_responses(responses) do
    Enum.each(responses, fn resp ->
      role = String.upcase(to_string(resp.role_id))
      color = if resp.role_id == :pro, do: IO.ANSI.green(), else: IO.ANSI.red()

      IO.puts("\n#{color}[#{role}]#{IO.ANSI.reset()}")

      if Map.has_key?(resp, :content) do
        resp.content
        |> String.split("\n")
        |> Enum.take(10)
        |> Enum.each(&IO.puts("  #{&1}"))

        if length(String.split(resp.content, "\n")) > 10 do
          IO.puts("  #{IO.ANSI.faint()}... (truncated)#{IO.ANSI.reset()}")
        end
      else
        IO.puts("  #{IO.ANSI.red()}Error: #{inspect(resp[:error])}#{IO.ANSI.reset()}")
      end
    end)
  end
end
