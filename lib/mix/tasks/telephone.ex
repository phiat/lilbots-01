defmodule Mix.Tasks.Telephone do
  @moduledoc """
  Run a game of telephone with N agents passing a message down the chain.

  Each agent rephrases the message they receive before passing it to the next.
  At the end, the original and final messages are shown side-by-side.

  ## Usage

      mix telephone "The quick brown fox jumped over the lazy dog"
      mix telephone --nodes 7 "Hello world"

  Options:
    --nodes  Number of agents in the chain (default: 5, min: 3, max: 10)

  Output is logged to logs/telephone_<timestamp>.log
  """
  use Mix.Task

  alias Lilbots.{Agent, AgentSupervisor}

  @shortdoc "Run a telephone game with N agents rephrasing a message"
  @logs_dir "logs"

  @default_nodes 5
  @min_nodes 3
  @max_nodes 10

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    {opts, rest, _} = OptionParser.parse(args, switches: [nodes: :integer])

    message = Enum.join(rest, " ")
    message = if message == "", do: "The quick brown fox jumped over the lazy dog", else: message

    nodes = opts |> Keyword.get(:nodes, @default_nodes) |> clamp(@min_nodes, @max_nodes)

    {log_file, log_path} = setup_logging()
    start_time = System.monotonic_time(:millisecond)

    log(log_file, "=== TELEPHONE GAME ===")
    log(log_file, "Started: #{DateTime.utc_now() |> DateTime.to_string()}")
    log(log_file, "Nodes: #{nodes}")
    log(log_file, "Original message: #{message}")
    log(log_file, "")

    agent_ids = spawn_agents(nodes, log_file)

    log(log_file, "")
    log(log_file, "=== PASSING MESSAGE ===")
    log(log_file, "")

    {final_message, all_metrics} = run_telephone(agent_ids, message, log_file)

    cleanup_agents(agent_ids)

    end_time = System.monotonic_time(:millisecond)
    duration = (end_time - start_time) / 1000

    {total_tokens, total_time_ms} = aggregate_metrics(all_metrics)

    log(log_file, "")
    log(log_file, "=== COMPARISON ===")
    print_comparison(log_file, message, final_message)

    log(log_file, "")
    log(log_file, "=== SUMMARY ===")
    log(log_file, "Duration: #{Float.round(duration, 1)}s")
    log(log_file, "Total tokens: #{total_tokens}")
    log(log_file, "Avg tokens/s: #{calculate_tokens_per_second(total_tokens, total_time_ms)}")
    log(log_file, "Nodes: #{nodes}")
    log(log_file, "Ended: #{DateTime.utc_now() |> DateTime.to_string()}")

    File.close(log_file)

    IO.puts("\n#{IO.ANSI.cyan()}Log saved: #{log_path}#{IO.ANSI.reset()}")
  end

  defp clamp(value, min, max), do: value |> max(min) |> min(max)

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

    Path.join(@logs_dir, "telephone_#{timestamp}.log")
  end

  defp log(file, text) do
    IO.puts(text)
    IO.write(file, strip_ansi(text) <> "\n")
  end

  defp strip_ansi(text) do
    String.replace(text, ~r/\e\[[0-9;]*m/, "")
  end

  defp spawn_agents(count, log_file) do
    log(log_file, "=== NODES ===")

    system_prompt = """
    You are a node in a telephone game. Your job is to rephrase the message you receive.

    Rules:
    - Rephrase the message using different words while preserving the core meaning
    - Do NOT explain what you are doing - just output the rephrased message
    - Keep similar length and tone
    - Do not add commentary or meta-text
    - Output ONLY the rephrased message, nothing else
    """

    1..count
    |> Enum.map(fn i ->
      {:ok, _pid, agent_id} = AgentSupervisor.spawn_agent(%{system_prompt: system_prompt})
      agent = Agent.get_state(agent_id)

      log(log_file, "  Node #{i}:")
      log(log_file, "    Name: #{agent.name}")
      log(log_file, "    ID: #{agent.id}")
      log(log_file, "    Model: #{agent.model}")

      agent_id
    end)
  end

  defp run_telephone(agent_ids, initial_message, log_file) do
    agent_ids
    |> Enum.with_index(1)
    |> Enum.reduce({initial_message, []}, fn {agent_id, index}, {current_message, metrics_acc} ->
      agent = Agent.get_state(agent_id)
      color = node_color(index, length(agent_ids))

      IO.puts("#{color}[NODE #{index}: #{agent.name}]#{IO.ANSI.reset()}")
      IO.write(log_file, "[NODE #{index}: #{agent.name}]\n")

      IO.puts("#{IO.ANSI.faint()}  Input: #{truncate(current_message, 60)}#{IO.ANSI.reset()}")
      IO.write(log_file, "  Input: #{current_message}\n")

      case Agent.chat_sync(agent_id, current_message, timeout: 60_000) do
        {:ok, response, metrics} ->
          IO.puts("#{IO.ANSI.faint()}  Output: #{truncate(response, 60)}#{IO.ANSI.reset()}")

          IO.puts(
            "#{IO.ANSI.faint()}  [#{metrics.duration_ms}ms | #{metrics.completion_tokens} tokens | #{metrics.tokens_per_second} tok/s]#{IO.ANSI.reset()}"
          )

          IO.write(log_file, "  Output: #{response}\n")

          IO.write(
            log_file,
            "  [#{metrics.duration_ms}ms | #{metrics.completion_tokens} tokens | #{metrics.tokens_per_second} tok/s]\n"
          )

          IO.puts("")
          IO.write(log_file, "\n")
          {response, [metrics | metrics_acc]}

        {:error, reason} ->
          error_msg = "Error: #{inspect(reason)}"
          IO.puts("#{IO.ANSI.red()}  #{error_msg}#{IO.ANSI.reset()}")
          IO.write(log_file, "  #{error_msg}\n")
          IO.puts("")
          IO.write(log_file, "\n")
          {current_message, metrics_acc}
      end
    end)
  end

  defp cleanup_agents(agent_ids) do
    Enum.each(agent_ids, &AgentSupervisor.stop_agent/1)
  end

  defp aggregate_metrics(metrics_list) do
    metrics_list
    |> Enum.reduce({0, 0}, fn m, {tokens, time} ->
      {tokens + m.total_tokens, time + m.duration_ms}
    end)
  end

  defp calculate_tokens_per_second(total_tokens, total_time_ms) do
    if total_time_ms > 0 do
      Float.round(total_tokens / (total_time_ms / 1000), 1)
    else
      0
    end
  end

  defp print_comparison(log_file, original, final) do
    log(log_file, "")
    log(log_file, "#{IO.ANSI.green()}ORIGINAL:#{IO.ANSI.reset()}")
    log(log_file, "  #{original}")
    log(log_file, "")
    log(log_file, "#{IO.ANSI.yellow()}FINAL:#{IO.ANSI.reset()}")
    log(log_file, "  #{final}")
    log(log_file, "")

    similarity = calculate_similarity(original, final)
    log(log_file, "Word overlap: #{Float.round(similarity * 100, 1)}%")
  end

  defp calculate_similarity(str1, str2) do
    words1 = str1 |> String.downcase() |> String.split(~r/\W+/, trim: true) |> MapSet.new()
    words2 = str2 |> String.downcase() |> String.split(~r/\W+/, trim: true) |> MapSet.new()

    intersection = MapSet.intersection(words1, words2) |> MapSet.size()
    union = MapSet.union(words1, words2) |> MapSet.size()

    if union > 0, do: intersection / union, else: 0.0
  end

  defp truncate(str, max_len) do
    if String.length(str) > max_len do
      String.slice(str, 0, max_len) <> "..."
    else
      str
    end
  end

  defp node_color(index, _total) do
    colors = [
      IO.ANSI.green(),
      IO.ANSI.cyan(),
      IO.ANSI.blue(),
      IO.ANSI.magenta(),
      IO.ANSI.yellow()
    ]

    Enum.at(colors, rem(index - 1, length(colors)))
  end
end
