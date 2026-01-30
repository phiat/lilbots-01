defmodule Lilbots.Tools.TableOwner do
  @moduledoc """
  Owns all application ETS tables.

  By creating all ETS tables under a single supervised GenServer during
  application startup, we eliminate race conditions where concurrent calls
  could both see a table as missing and both attempt `:ets.new/2`, causing
  a `:badarg` crash. This also ensures tables survive GenServer restarts
  (e.g., CostTracker crashing no longer destroys cost data).
  """

  use GenServer

  @doc false
  def start_link(_opts), do: GenServer.start_link(__MODULE__, [], name: __MODULE__)

  @impl true
  def init(_) do
    # Tool tables
    for table <- [
          :lilbots_scores,
          :lilbots_votes,
          :lilbots_codenames,
          :lilbots_ttt,
          :lilbots_word_tracker,
          :agent_memories,
          :lilbots_timers,
          :lilbots_forbidden_words
        ] do
      :ets.new(table, [:named_table, :public, :set])
    end

    # CostTracker table (read_concurrency for frequent UI reads)
    :ets.new(:lilbots_costs, [:set, :public, :named_table, read_concurrency: true])

    # Web search counter table (uses update_counter for atomic increments)
    :ets.new(:lilbots_web_search_stats, [:set, :public, :named_table])
    :ets.insert(:lilbots_web_search_stats, {:count, 0})

    {:ok, %{}}
  end
end
