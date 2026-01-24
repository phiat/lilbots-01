defmodule Mix.Tasks.Debate do
  @moduledoc """
  Run a debate between two agents.

  ## Usage

      mix debate "AI will benefit humanity"
      mix debate --steps "Should pineapple be on pizza?"

  Output is logged to logs/debate_<timestamp>.log
  """
  use Mix.Task

  alias Lilbots.{Agent, AgentSupervisor}
  alias Lilbots.MetaPresets.Engine

  @shortdoc "Run a debate between two agents"
  @logs_dir "logs"

  @impl Mix.Task
  def run(args) do
    # Start the application
    Mix.Task.run("app.start")

    {opts, rest, _} = OptionParser.parse(args, switches: [steps: :boolean])
    topic = Enum.join(rest, " ")
    topic = if topic == "", do: "AI will benefit humanity more than harm it", else: topic
    step_mode = Keyword.get(opts, :steps, false)

    # Setup logging
    {log_file, log_path} = setup_logging()
    start_time = System.monotonic_time(:millisecond)

    log(log_file, "=== DEBATE TEST ===")
    log(log_file, "Started: #{DateTime.utc_now() |> DateTime.to_string()}")
    log(log_file, "Topic: #{topic}")
    log(log_file, "Mode: #{if step_mode, do: "Step-by-step", else: "Run all"}")
    log(log_file, "")

    # Spawn two agents
    log(log_file, "Spawning agents...")
    {:ok, _pid1, id1} = AgentSupervisor.spawn_agent()
    {:ok, _pid2, id2} = AgentSupervisor.spawn_agent()

    agent1 = Agent.get_state(id1)
    agent2 = Agent.get_state(id2)

    log(log_file, "  Pro:  #{agent1.name} (#{id1})")
    log(log_file, "  Con:  #{agent2.name} (#{id2})")
    log(log_file, "")

    # Start debate session
    log(log_file, "Starting debate session...")
    assignments = %{pro: id1, con: id2}

    result = case Engine.start_session(:debate, assignments, topic: topic) do
      {:ok, session_id} ->
        log(log_file, "  Session ID: #{session_id}")
        log(log_file, "")

        if step_mode do
          run_steps(session_id, log_file)
        else
          run_all(session_id, log_file)
        end

      {:error, reason} ->
        log(log_file, "ERROR: Failed to start session: #{inspect(reason)}")
        {:error, reason}
    end

    # Cleanup
    log(log_file, "")
    log(log_file, "Cleaning up...")
    AgentSupervisor.stop_agent(id1)
    AgentSupervisor.stop_agent(id2)

    end_time = System.monotonic_time(:millisecond)
    duration = (end_time - start_time) / 1000

    log(log_file, "")
    log(log_file, "=== SUMMARY ===")
    log(log_file, "Duration: #{Float.round(duration, 1)}s")
    log(log_file, "Result: #{if match?({:ok, _}, result), do: "SUCCESS", else: "FAILED"}")
    log(log_file, "Ended: #{DateTime.utc_now() |> DateTime.to_string()}")

    File.close(log_file)

    # Print log location
    IO.puts("\n#{IO.ANSI.cyan()}Log saved: #{log_path}#{IO.ANSI.reset()}")
  end

  defp setup_logging do
    File.mkdir_p!(@logs_dir)
    path = generate_log_path()
    {:ok, file} = File.open(path, [:write, :utf8])
    {file, path}
  end

  defp generate_log_path do
    timestamp = DateTime.utc_now()
      |> DateTime.to_string()
      |> String.replace(~r/[:\s]/, "-")
      |> String.replace(".", "-")
    Path.join(@logs_dir, "debate_#{timestamp}.log")
  end

  defp log(file, text) do
    # Write to both console and file
    # Strip ANSI codes for file, keep for console
    IO.puts(text)
    IO.write(file, strip_ansi(text) <> "\n")
  end

  defp strip_ansi(text) do
    String.replace(text, ~r/\e\[[0-9;]*m/, "")
  end

  defp run_all(session_id, log_file) do
    log(log_file, "Running debate to completion...")
    log(log_file, "")
    start_time = System.monotonic_time(:millisecond)

    case Engine.run_to_completion(session_id, max_turns: 20) do
      {:ok, results} ->
        end_time = System.monotonic_time(:millisecond)
        duration = (end_time - start_time) / 1000

        log(log_file, "Debate completed in #{Float.round(duration, 1)}s")
        log(log_file, "")
        print_results(List.flatten(results), log_file)
        {:ok, results}

      {:error, reason, partial} ->
        log(log_file, "ERROR: Debate failed: #{inspect(reason)}")
        log(log_file, "Partial results:")
        print_results(List.flatten(partial), log_file)
        {:error, reason}
    end
  end

  defp run_steps(session_id, log_file) do
    log(log_file, "Running debate step by step...")
    log(log_file, "")
    do_steps(session_id, 1, log_file, [])
  end

  defp do_steps(session_id, turn, log_file, acc) do
    state = Engine.get_state(session_id)
    phase = Enum.at(state.meta_preset.phases, state.current_phase_index)
    phase_name = if phase, do: phase.name, else: "Complete"

    log(log_file, "--- Turn #{turn}: #{phase_name} ---")

    case Engine.step(session_id) do
      {:ok, responses} ->
        print_responses(responses, log_file)
        do_steps(session_id, turn + 1, log_file, acc ++ responses)

      {:done, responses} ->
        print_responses(responses, log_file)
        log(log_file, "")
        log(log_file, "Debate complete!")
        {:ok, acc ++ responses}
    end
  end

  defp print_results(results, log_file) do
    # Use chunk_by to preserve chronological order (group_by returns unordered map)
    results
    |> Enum.chunk_by(& &1.phase_id)
    |> Enum.each(fn responses ->
      phase = hd(responses).phase_id
      log(log_file, "=== #{String.upcase(to_string(phase))} ===")
      print_responses(responses, log_file)
      log(log_file, "")
    end)
  end

  defp print_responses(responses, log_file) do
    Enum.each(responses, fn resp ->
      role = String.upcase(to_string(resp.role_id))
      color = if resp.role_id == :pro, do: IO.ANSI.green(), else: IO.ANSI.red()

      # Console with color
      IO.puts("\n#{color}[#{role}]#{IO.ANSI.reset()}")
      # File without color
      IO.write(log_file, "\n[#{role}]\n")

      if Map.has_key?(resp, :content) do
        resp.content
        |> String.split("\n")
        |> Enum.each(fn line ->
          IO.puts("  #{line}")
          IO.write(log_file, "  #{line}\n")
        end)
      else
        error_msg = "Error: #{inspect(resp[:error])}"
        IO.puts("  #{IO.ANSI.red()}#{error_msg}#{IO.ANSI.reset()}")
        IO.write(log_file, "  #{error_msg}\n")
      end
    end)
  end
end
