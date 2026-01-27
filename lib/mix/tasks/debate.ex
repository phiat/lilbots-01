defmodule Mix.Tasks.Debate do
  @moduledoc """
  Run a formal debate with 4 agents: Pro, Con, Moderator, and Adjudicator.

  ## Usage

      mix debate "AI will benefit humanity"
      mix debate --steps "Should pineapple be on pizza?"

  Output is logged to logs/debate_<timestamp>.log
  """
  use Mix.Task

  alias Lilbots.{Agent, AgentSupervisor}
  alias Lilbots.MetaPresets.Engine

  @shortdoc "Run a formal debate with 4 agents"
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

    # Spawn 4 agents for the debate
    log(log_file, "=== PARTICIPANTS ===")
    {:ok, _pid1, pro_id} = AgentSupervisor.spawn_agent()
    {:ok, _pid2, con_id} = AgentSupervisor.spawn_agent()
    {:ok, _pid3, mod_id} = AgentSupervisor.spawn_agent()
    {:ok, _pid4, adj_id} = AgentSupervisor.spawn_agent()

    pro = Agent.get_state(pro_id)
    con = Agent.get_state(con_id)
    mod = Agent.get_state(mod_id)
    adj = Agent.get_state(adj_id)

    log_agent(log_file, "Pro", pro)
    log_agent(log_file, "Con", con)
    log_agent(log_file, "Moderator", mod)
    log_agent(log_file, "Adjudicator", adj)
    log(log_file, "")

    # Start debate session
    log(log_file, "Starting debate session...")

    assignments = %{
      pro: pro_id,
      con: con_id,
      moderator: mod_id,
      adjudicator: adj_id
    }

    result =
      case Engine.start_session(:debate, assignments, topic: topic) do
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
    AgentSupervisor.stop_agent(pro_id)
    AgentSupervisor.stop_agent(con_id)
    AgentSupervisor.stop_agent(mod_id)
    AgentSupervisor.stop_agent(adj_id)

    end_time = System.monotonic_time(:millisecond)
    duration = (end_time - start_time) / 1000

    # Calculate aggregate metrics
    {total_tokens, total_time_ms} = aggregate_metrics(result)

    log(log_file, "")
    log(log_file, "=== SUMMARY ===")
    log(log_file, "Duration: #{Float.round(duration, 1)}s")
    log(log_file, "Total tokens: #{total_tokens}")

    log(
      log_file,
      "Avg tokens/s: #{if total_time_ms > 0, do: Float.round(total_tokens / (total_time_ms / 1000), 1), else: 0}"
    )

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
    timestamp =
      DateTime.utc_now()
      |> DateTime.to_string()
      |> String.replace(~r/[:\s]/, "-")
      |> String.replace(".", "-")

    Path.join(@logs_dir, "debate_#{timestamp}.log")
  end

  defp log(file, text) do
    IO.puts(text)
    IO.write(file, strip_ansi(text) <> "\n")
  end

  defp strip_ansi(text) do
    String.replace(text, ~r/\e\[[0-9;]*m/, "")
  end

  defp log_agent(file, role, agent) do
    log(file, "  #{role}:")
    log(file, "    Name: #{agent.name}")
    log(file, "    ID: #{agent.id}")
    log(file, "    Model: #{agent.model}")
    log(file, "    Provider: groq")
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
        {:ok, List.flatten(results)}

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
    Enum.each(responses, &print_single_response(&1, log_file))
  end

  defp print_single_response(resp, log_file) do
    role = String.upcase(to_string(resp.role_id))
    color = role_color(resp.role_id)
    metrics_str = format_metrics(resp)

    # Console with color
    IO.puts(
      "\n#{color}[#{role}]#{IO.ANSI.reset()}#{IO.ANSI.faint()}#{metrics_str}#{IO.ANSI.reset()}"
    )

    # File without color
    IO.write(log_file, "\n[#{role}]#{metrics_str}\n")

    print_response_body(resp, log_file)
  end

  defp format_metrics(resp) do
    if Map.has_key?(resp, :metrics) do
      m = resp.metrics
      " [#{m.duration_ms}ms | #{m.completion_tokens} tokens | #{m.tokens_per_second} tok/s]"
    else
      ""
    end
  end

  defp print_response_body(%{content: content}, log_file) do
    content
    |> String.split("\n")
    |> Enum.each(fn line ->
      IO.puts("  #{line}")
      IO.write(log_file, "  #{line}\n")
    end)
  end

  defp print_response_body(resp, log_file) do
    error_msg = "Error: #{inspect(resp[:error])}"
    IO.puts("  #{IO.ANSI.red()}#{error_msg}#{IO.ANSI.reset()}")
    IO.write(log_file, "  #{error_msg}\n")
  end

  defp role_color(:pro), do: IO.ANSI.green()
  defp role_color(:con), do: IO.ANSI.red()
  defp role_color(:moderator), do: IO.ANSI.cyan()
  defp role_color(:adjudicator), do: IO.ANSI.yellow()
  defp role_color(_), do: IO.ANSI.white()

  defp aggregate_metrics({:ok, results}) when is_list(results) do
    results
    |> Enum.filter(&Map.has_key?(&1, :metrics))
    |> Enum.reduce({0, 0}, fn resp, {tokens, time} ->
      m = resp.metrics
      {tokens + m.total_tokens, time + m.duration_ms}
    end)
  end

  defp aggregate_metrics(_), do: {0, 0}
end
