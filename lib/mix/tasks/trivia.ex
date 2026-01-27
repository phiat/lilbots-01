defmodule Mix.Tasks.Trivia do
  @moduledoc """
  Run a trivia game with 1 host and 2-4 contestants.

  ## Usage

      mix trivia "Science and Technology"
      mix trivia "Pop Culture" --contestants 3

  Output is logged to logs/trivia_<timestamp>.log
  """
  use Mix.Task

  alias Lilbots.{Agent, AgentSupervisor}
  alias Lilbots.MetaPresets.Engine
  alias Lilbots.Tools.{Score, Timer}

  @shortdoc "Run a trivia game with host and contestants"
  @logs_dir "logs"

  @impl Mix.Task
  def run(args) do
    # Start the application
    Mix.Task.run("app.start")

    {opts, rest, _} = OptionParser.parse(args, switches: [contestants: :integer])
    topic = Enum.join(rest, " ")
    topic = if topic == "", do: "General Knowledge", else: topic
    num_contestants = Keyword.get(opts, :contestants, 2) |> min(4) |> max(2)

    # Setup logging
    {log_file, log_path} = setup_logging()
    start_time = System.monotonic_time(:millisecond)

    log(log_file, "=== TRIVIA GAME ===")
    log(log_file, "Started: #{DateTime.utc_now() |> DateTime.to_string()}")
    log(log_file, "Topic: #{topic}")
    log(log_file, "Contestants: #{num_contestants}")
    log(log_file, "")

    # Reset game state
    Score.init()
    Timer.init()
    Score.reset_game("trivia")

    # Spawn agents
    log(log_file, "=== PARTICIPANTS ===")
    {:ok, _pid, host_id} = AgentSupervisor.spawn_agent()
    host = Agent.get_state(host_id)
    log_agent(log_file, "Host", host)

    contestant_ids =
      for i <- 1..num_contestants do
        {:ok, _pid, id} = AgentSupervisor.spawn_agent()
        agent = Agent.get_state(id)
        log_agent(log_file, "Contestant #{i}", agent)
        {:"contestant_#{i}", id}
      end

    log(log_file, "")

    # Build role assignments
    assignments =
      Map.new([{:host, host_id} | contestant_ids])

    result =
      case Engine.start_session(:trivia, assignments, topic: topic) do
        {:ok, session_id} ->
          log(log_file, "  Session ID: #{session_id}")
          log(log_file, "")
          run_game(session_id, log_file)

        {:error, reason} ->
          log(log_file, "ERROR: Failed to start session: #{inspect(reason)}")
          {:error, reason}
      end

    # Cleanup
    log(log_file, "")
    log(log_file, "Cleaning up...")
    AgentSupervisor.stop_agent(host_id)
    Enum.each(contestant_ids, fn {_role, id} -> AgentSupervisor.stop_agent(id) end)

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

    Path.join(@logs_dir, "trivia_#{timestamp}.log")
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
  end

  defp run_game(session_id, log_file) do
    log(log_file, "Running trivia game...")
    log(log_file, "")
    start_time = System.monotonic_time(:millisecond)

    case Engine.run_to_completion(session_id, max_turns: 50) do
      {:ok, results} ->
        end_time = System.monotonic_time(:millisecond)
        duration = (end_time - start_time) / 1000

        log(log_file, "Game completed in #{Float.round(duration, 1)}s")
        log(log_file, "")
        print_results(List.flatten(results), log_file)
        {:ok, List.flatten(results)}

      {:error, reason, partial} ->
        log(log_file, "ERROR: Game failed: #{inspect(reason)}")
        log(log_file, "Partial results:")
        print_results(List.flatten(partial), log_file)
        {:error, reason}
    end
  end

  defp print_results(results, log_file) do
    results
    |> Enum.chunk_by(& &1.phase_id)
    |> Enum.each(fn responses ->
      phase = hd(responses).phase_id
      phase_str = phase |> to_string() |> String.replace("_", " ") |> String.upcase()
      log(log_file, "=== #{phase_str} ===")
      print_responses(responses, log_file)
      log(log_file, "")
    end)
  end

  defp print_responses(responses, log_file) do
    Enum.each(responses, &print_single_response(&1, log_file))
  end

  defp print_single_response(resp, log_file) do
    role = resp.role_id |> to_string() |> String.replace("_", " ") |> String.upcase()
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
      tool_str = if Map.get(m, :tool_rounds, 0) > 0, do: " | #{m.tool_rounds} tools", else: ""
      " [#{m.duration_ms}ms | #{m.completion_tokens} tok#{tool_str}]"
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

  defp role_color(:host), do: IO.ANSI.magenta()
  defp role_color(:contestant_1), do: IO.ANSI.green()
  defp role_color(:contestant_2), do: IO.ANSI.cyan()
  defp role_color(:contestant_3), do: IO.ANSI.yellow()
  defp role_color(:contestant_4), do: IO.ANSI.blue()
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
