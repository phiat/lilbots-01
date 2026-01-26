defmodule Lilbots.Tools.Memory do
  @moduledoc """
  Memory tools for agents to save and recall information across conversations.
  Uses ETS for in-memory storage (persists for lifetime of the application).

  Each agent has its own memory namespace.
  """

  alias Lilbots.Tools.Tool
  require Logger

  @table_name :agent_memories

  @doc """
  Initialize the memory ETS table.
  Call this from application startup.
  """
  def init do
    if :ets.whereis(@table_name) == :undefined do
      :ets.new(@table_name, [:set, :public, :named_table])
    end

    :ok
  end

  @doc """
  Returns the memory save tool definition.
  """
  def save_definition do
    Tool.new(%{
      id: :memory_save,
      name: "Save to Memory",
      description:
        "Save important information to long-term memory. Use this to remember facts, user preferences, or anything you want to recall later.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "key" => %{
            "type" => "string",
            "description" =>
              "A short key/label for this memory (e.g., 'user_name', 'favorite_color')"
          },
          "value" => %{
            "type" => "string",
            "description" => "The information to remember"
          }
        },
        "required" => ["key", "value"]
      },
      execute: &execute_save/1
    })
  end

  @doc """
  Returns the memory recall tool definition.
  """
  def recall_definition do
    Tool.new(%{
      id: :memory_recall,
      name: "Recall from Memory",
      description:
        "Recall previously saved information from memory. Use this to retrieve facts you've stored.",
      parameters: %{
        "type" => "object",
        "properties" => %{
          "key" => %{
            "type" => "string",
            "description" =>
              "The key/label of the memory to recall (optional - omit to list all memories)"
          }
        },
        "required" => []
      },
      execute: &execute_recall/1
    })
  end

  # Maximum value size in bytes (10KB)
  @max_value_size 10_240

  @doc """
  Execute memory save.
  """
  def execute_save(%{"key" => key, "value" => value} = params) do
    agent_id = Map.get(params, "_agent_id", "global")

    # Validate value size to prevent memory exhaustion
    if byte_size(value) > @max_value_size do
      {:error, "Value too large (max #{div(@max_value_size, 1024)}KB)"}
    else
      full_key = {agent_id, key}

      init()
      :ets.insert(@table_name, {full_key, value, DateTime.utc_now()})

      Logger.info("Memory save [#{agent_id}]: #{key} = #{String.slice(value, 0..50)}...")
      {:ok, "Saved '#{key}' to memory."}
    end
  end

  def execute_save(_), do: {:error, "Missing required parameters: key and value"}

  @doc """
  Execute memory recall.
  """
  def execute_recall(params) do
    agent_id = Map.get(params, "_agent_id", "global")
    key = Map.get(params, "key")

    init()

    if key do
      # Recall specific key
      full_key = {agent_id, key}

      case :ets.lookup(@table_name, full_key) do
        [{^full_key, value, saved_at}] ->
          Logger.info("Memory recall [#{agent_id}]: #{key}")
          {:ok, "Memory '#{key}' (saved #{format_time(saved_at)}): #{value}"}

        [] ->
          {:ok, "No memory found for key '#{key}'."}
      end
    else
      # List all memories for this agent
      pattern = {{agent_id, :_}, :_, :_}

      memories =
        @table_name
        |> :ets.match_object(pattern)
        |> Enum.map_join("\n", fn {{^agent_id, k}, v, saved_at} ->
          "- #{k}: #{String.slice(v, 0..100)}... (#{format_time(saved_at)})"
        end)

      if memories == "" do
        {:ok, "No memories saved yet."}
      else
        {:ok, "Saved memories:\n#{memories}"}
      end
    end
  end

  @doc """
  Get all memories for an agent.
  """
  def get_all(agent_id) do
    init()
    pattern = {{agent_id, :_}, :_, :_}

    @table_name
    |> :ets.match_object(pattern)
    |> Enum.map(fn {{^agent_id, key}, value, saved_at} ->
      %{key: key, value: value, saved_at: saved_at}
    end)
  end

  @doc """
  Clear all memories for an agent.
  """
  def clear(agent_id) do
    init()
    pattern = {{agent_id, :_}, :_, :_}

    @table_name
    |> :ets.match_object(pattern)
    |> Enum.each(fn {key, _, _} -> :ets.delete(@table_name, key) end)

    :ok
  end

  defp format_time(datetime) do
    Calendar.strftime(datetime, "%b %d %H:%M")
  end
end
