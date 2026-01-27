defmodule Lilbots.Tools.TableOwner do
  @moduledoc """
  Owns ETS tables for tool modules.

  By creating all tool ETS tables under a single supervised GenServer during
  application startup, we eliminate the race condition where concurrent calls
  to a tool's `init/0` could both see the table as missing and both attempt
  `:ets.new/2`, causing a `:badarg` crash.
  """

  use GenServer

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, [], name: __MODULE__)

  @impl true
  def init(_) do
    tables = [
      :lilbots_scores,
      :lilbots_votes,
      :lilbots_codenames,
      :lilbots_ttt,
      :lilbots_word_tracker
    ]

    for table <- tables do
      :ets.new(table, [:named_table, :public, :set])
    end

    {:ok, %{}}
  end
end
