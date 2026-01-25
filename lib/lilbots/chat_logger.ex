defmodule Lilbots.ChatLogger do
  @moduledoc """
  Logs all chat interactions to files for persistence and debugging.

  Logs are stored in JSONL format (one JSON object per line) at:
  - `priv/logs/chats/{agent_id}/{date}.jsonl` - per-agent logs
  - `priv/logs/chats/all/{date}.jsonl` - combined global log

  Each log entry includes:
  - timestamp
  - agent_id, agent_name, model
  - user_message, assistant_response
  - metadata (temperature, prompt_prefix, response_time_ms)
  """

  require Logger

  @log_dir "priv/logs/chats"

  @doc """
  Log a chat interaction.

  ## Parameters
  - agent: The agent state struct
  - user_message: The user's input message
  - response: The assistant's response (or {:error, reason})
  - opts: Additional metadata
    - :prompt_prefix - fleet/group prompt prefix used
    - :response_time_ms - time taken for response
  """
  def log_chat(agent, user_message, response, opts \\ []) do
    entry = build_entry(agent, user_message, response, opts)

    # Log to both agent-specific and global logs
    Task.start(fn ->
      log_to_agent_file(agent.id, entry)
      log_to_global_file(entry)
    end)

    :ok
  end

  @doc """
  Log a meta preset session interaction.
  """
  def log_meta_preset(session_id, preset_id, role_id, agent_id, message, response, opts \\ []) do
    entry = %{
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
      type: "meta_preset",
      session_id: session_id,
      preset_id: preset_id,
      role_id: role_id,
      agent_id: agent_id,
      message: message,
      response: format_response(response),
      metadata: Keyword.get(opts, :metadata, %{})
    }

    Task.start(fn ->
      log_to_meta_preset_file(session_id, entry)
      log_to_global_file(entry)
    end)

    :ok
  end

  @doc """
  Get the log directory path.
  """
  def log_dir, do: @log_dir

  @doc """
  List all log files for an agent.
  """
  def list_agent_logs(agent_id) do
    agent_dir = Path.join([@log_dir, agent_id])

    case File.ls(agent_dir) do
      {:ok, files} ->
        files
        |> Enum.filter(&String.ends_with?(&1, ".jsonl"))
        |> Enum.sort(:desc)

      {:error, _} ->
        []
    end
  end

  @doc """
  Read log entries for an agent on a specific date.
  """
  def read_agent_log(agent_id, date \\ Date.utc_today()) do
    file_path = agent_log_path(agent_id, date)

    case File.read(file_path) do
      {:ok, content} ->
        entries =
          content
          |> String.split("\n", trim: true)
          |> Enum.map(&Jason.decode!/1)

        {:ok, entries}

      {:error, :enoent} ->
        {:ok, []}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Read the global log for a specific date.
  """
  def read_global_log(date \\ Date.utc_today()) do
    file_path = global_log_path(date)

    case File.read(file_path) do
      {:ok, content} ->
        entries =
          content
          |> String.split("\n", trim: true)
          |> Enum.map(&Jason.decode!/1)

        {:ok, entries}

      {:error, :enoent} ->
        {:ok, []}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Private functions

  defp build_entry(agent, user_message, response, opts) do
    %{
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
      type: "chat",
      agent_id: agent.id,
      agent_name: agent.name,
      model: agent.model,
      system_prompt: agent.system_prompt,
      user_message: user_message,
      response: format_response(response),
      metadata: %{
        temperature: agent.temperature,
        prompt_prefix: Keyword.get(opts, :prompt_prefix),
        response_time_ms: Keyword.get(opts, :response_time_ms),
        message_count: length(agent.messages),
        full_system_prompt: Keyword.get(opts, :full_system_prompt)
      }
    }
  end

  defp format_response({:ok, text, metrics}), do: %{status: "ok", content: text, metrics: metrics}
  defp format_response({:ok, text}), do: %{status: "ok", content: text}
  defp format_response({:error, reason}), do: %{status: "error", error: inspect(reason)}
  defp format_response(text) when is_binary(text), do: %{status: "ok", content: text}

  defp log_to_agent_file(agent_id, entry) do
    file_path = agent_log_path(agent_id, Date.utc_today())
    write_entry(file_path, entry)
  end

  defp log_to_global_file(entry) do
    file_path = global_log_path(Date.utc_today())
    write_entry(file_path, entry)
  end

  defp log_to_meta_preset_file(session_id, entry) do
    file_path = meta_preset_log_path(session_id)
    write_entry(file_path, entry)
  end

  defp write_entry(file_path, entry) do
    # Ensure directory exists
    file_path |> Path.dirname() |> File.mkdir_p!()

    # Append entry as JSON line
    line = Jason.encode!(entry) <> "\n"

    case File.write(file_path, line, [:append, :utf8]) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("Failed to write chat log to #{file_path}: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp agent_log_path(agent_id, date) do
    date_str = Date.to_iso8601(date)
    Path.join([@log_dir, agent_id, "#{date_str}.jsonl"])
  end

  defp global_log_path(date) do
    date_str = Date.to_iso8601(date)
    Path.join([@log_dir, "all", "#{date_str}.jsonl"])
  end

  defp meta_preset_log_path(session_id) do
    date_str = Date.to_iso8601(Date.utc_today())
    Path.join([@log_dir, "meta_presets", date_str, "#{session_id}.jsonl"])
  end
end
