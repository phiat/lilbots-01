defmodule Lilbots.Tools.Whisper do
  @moduledoc """
  Private messaging tool for agents.

  Allows agents to send secret messages to specific roles that other roles cannot see.
  Useful for hidden information games (Werewolf, Murder Mystery, Spyfall).

  Messages are stored per session and injected into the recipient's context.
  """

  alias Lilbots.Tools.Tool

  @table :agent_whispers

  @doc """
  Initialize the ETS table for whispers.
  Thread-safe: handles concurrent initialization attempts.
  """
  def init do
    try do
      :ets.new(@table, [:named_table, :public, :bag])
    rescue
      ArgumentError ->
        # Table already exists, which is fine
        :ok
    end

    :ok
  end

  @doc """
  Tool definition for sending a whisper.
  """
  def definition do
    Tool.new(%{
      id: :whisper,
      name: "whisper",
      description: """
      Send a private message to a specific role. Only the recipient can see this message.
      Use this when you need to communicate secretly with another player/role.
      """,
      parameters: %{
        "type" => "object",
        "properties" => %{
          "to_role" => %{
            "type" => "string",
            "description" =>
              "The role to send the private message to (e.g., 'detective', 'moderator', 'pro')"
          },
          "message" => %{
            "type" => "string",
            "description" => "The private message content"
          }
        },
        "required" => ["to_role", "message"]
      },
      execute: &execute/1
    })
  end

  @doc """
  Execute the whisper tool - store a private message.
  """
  def execute(%{"to_role" => to_role, "message" => message} = args) do
    session_id = Map.get(args, "_session_id", "default")
    from_role = Map.get(args, "_role_id", "unknown")

    # Normalize role to atom if string
    to_role_atom =
      cond do
        is_atom(to_role) -> to_role
        is_binary(to_role) -> String.to_atom(to_role)
        true -> to_role
      end

    whisper = %{
      from_role: from_role,
      to_role: to_role_atom,
      message: message,
      timestamp: DateTime.utc_now()
    }

    # Store whisper: key is {session_id, to_role}
    init()
    :ets.insert(@table, {{session_id, to_role_atom}, whisper})

    {:ok, "Whisper sent to #{to_role}. They will see your message privately."}
  end

  def execute(_args) do
    {:error, "Missing required parameters: to_role, message"}
  end

  @doc """
  Get all whispers for a specific role in a session.
  """
  def get_whispers(session_id, role_id) do
    init()

    role_atom =
      cond do
        is_atom(role_id) -> role_id
        is_binary(role_id) -> String.to_atom(role_id)
        true -> role_id
      end

    @table
    |> :ets.lookup({session_id, role_atom})
    |> Enum.map(fn {_key, whisper} -> whisper end)
    |> Enum.sort_by(& &1.timestamp, DateTime)
  end

  @doc """
  Format whispers for injection into an agent's context.
  """
  def format_whispers_for_context(session_id, role_id) do
    whispers = get_whispers(session_id, role_id)

    if whispers == [] do
      nil
    else
      whisper_text =
        Enum.map_join(whispers, "\n", fn w ->
          from = w.from_role |> to_string() |> String.upcase()
          "[SECRET from #{from}]: #{w.message}"
        end)

      """
      ---
      [PRIVATE MESSAGES - Only you can see these]
      #{whisper_text}
      ---
      """
    end
  end

  @doc """
  Clear all whispers for a session.
  """
  def clear_session(session_id) do
    init()

    # Get all keys for this session and delete them
    @table
    |> :ets.match({{session_id, :"$1"}, :_})
    |> Enum.each(fn [role] ->
      :ets.delete(@table, {session_id, role})
    end)

    :ok
  end

  @doc """
  Clear all whispers (for testing).
  """
  def clear_all do
    init()
    :ets.delete_all_objects(@table)
    :ok
  end
end
