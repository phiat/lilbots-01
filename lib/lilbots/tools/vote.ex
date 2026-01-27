defmodule Lilbots.Tools.Vote do
  @moduledoc """
  Voting and polling tools for multi-agent decisions.

  Allows agents to create polls, cast votes, and tally results.
  Useful for consensus-building, panel decisions, and democratic interactions.
  """

  alias Lilbots.Tools.Tool

  @table :lilbots_votes

  @doc """
  Initialize the ETS table for votes.
  """
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set])
    end

    :ok
  end

  @doc """
  Tool definition for creating a poll.
  """
  def create_definition do
    Tool.new(%{
      id: :create_poll,
      name: "create_poll",
      description: """
      Create a new poll for agents to vote on. Specify a question and options.
      Returns a poll_id to reference when casting votes.
      """,
      parameters: %{
        "type" => "object",
        "properties" => %{
          "question" => %{
            "type" => "string",
            "description" => "The question being voted on"
          },
          "options" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "List of options to vote for"
          }
        },
        "required" => ["question", "options"]
      },
      execute: &execute_create/1
    })
  end

  @doc """
  Tool definition for casting a vote.
  """
  def vote_definition do
    Tool.new(%{
      id: :cast_vote,
      name: "cast_vote",
      description: """
      Cast your vote on an active poll. You can only vote once per poll.
      Use the poll_id from create_poll and choose one of the available options.
      """,
      parameters: %{
        "type" => "object",
        "properties" => %{
          "poll_id" => %{
            "type" => "string",
            "description" => "The ID of the poll to vote on"
          },
          "choice" => %{
            "type" => "string",
            "description" => "Your chosen option (must match one of the poll options)"
          }
        },
        "required" => ["poll_id", "choice"]
      },
      execute: &execute_vote/1
    })
  end

  @doc """
  Tool definition for getting poll results.
  """
  def results_definition do
    Tool.new(%{
      id: :poll_results,
      name: "poll_results",
      description: """
      Get the current results of a poll, showing vote counts for each option.
      """,
      parameters: %{
        "type" => "object",
        "properties" => %{
          "poll_id" => %{
            "type" => "string",
            "description" => "The ID of the poll to get results for"
          }
        },
        "required" => ["poll_id"]
      },
      execute: &execute_results/1
    })
  end

  @doc """
  Execute create poll - creates a new poll with options.
  """
  def execute_create(%{"question" => question, "options" => options} = args)
      when is_list(options) and length(options) >= 2 do
    init()

    session_id = Map.get(args, "_session_id", "default")
    poll_id = generate_poll_id()
    full_id = {session_id, poll_id}

    poll = %{
      id: poll_id,
      question: question,
      options: options,
      votes: %{},
      created_at: DateTime.utc_now(),
      closed: false
    }

    :ets.insert(@table, {full_id, poll})

    options_list =
      options |> Enum.with_index(1) |> Enum.map_join("\n", fn {opt, i} -> "  #{i}. #{opt}" end)

    {:ok,
     """
     Poll created: #{poll_id}

     Question: #{question}
     Options:
     #{options_list}

     Agents can vote using: cast_vote(poll_id: "#{poll_id}", choice: "<option>")
     """}
  end

  def execute_create(%{"options" => options}) when length(options) < 2 do
    {:error, "Poll must have at least 2 options"}
  end

  def execute_create(_args) do
    {:error, "Missing required parameters: question, options"}
  end

  @doc """
  Execute cast vote - records a vote for a poll.
  """
  def execute_vote(%{"poll_id" => poll_id, "choice" => choice} = args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    voter_id = Map.get(args, "_agent_id") || Map.get(args, "_role_id", "anonymous")
    full_id = {session_id, poll_id}

    case :ets.lookup(@table, full_id) do
      [{^full_id, poll}] ->
        cond do
          poll.closed ->
            {:error, "Poll is closed"}

          choice not in poll.options ->
            {:error, "Invalid choice. Options are: #{Enum.join(poll.options, ", ")}"}

          Map.has_key?(poll.votes, voter_id) ->
            {:error, "You have already voted in this poll"}

          true ->
            updated_votes = Map.put(poll.votes, voter_id, choice)
            updated_poll = %{poll | votes: updated_votes}
            :ets.insert(@table, {full_id, updated_poll})

            vote_count = map_size(updated_votes)
            {:ok, "Vote recorded for '#{choice}'. Total votes: #{vote_count}"}
        end

      [] ->
        {:error, "Poll not found: #{poll_id}"}
    end
  end

  def execute_vote(_args) do
    {:error, "Missing required parameters: poll_id, choice"}
  end

  @doc """
  Execute get results - returns current poll results.
  """
  def execute_results(%{"poll_id" => poll_id} = args) do
    init()

    session_id = Map.get(args, "_session_id", "default")
    full_id = {session_id, poll_id}

    case :ets.lookup(@table, full_id) do
      [{^full_id, poll}] -> format_poll_results(poll)
      [] -> {:error, "Poll not found: #{poll_id}"}
    end
  end

  def execute_results(_args) do
    {:error, "Missing required parameter: poll_id"}
  end

  @doc """
  Close a poll to prevent further voting.
  """
  def close_poll(session_id \\ "default", poll_id) do
    init()
    full_id = {session_id, poll_id}

    case :ets.lookup(@table, full_id) do
      [{^full_id, poll}] ->
        updated_poll = %{poll | closed: true}
        :ets.insert(@table, {full_id, updated_poll})
        :ok

      [] ->
        {:error, :not_found}
    end
  end

  @doc """
  Clear all polls for a session.
  """
  def clear_session(session_id) do
    init()

    :ets.tab2list(@table)
    |> Enum.filter(fn {{sid, _}, _} -> sid == session_id end)
    |> Enum.each(fn {key, _} -> :ets.delete(@table, key) end)

    :ok
  end

  @doc """
  Clear all polls (for testing).
  """
  def clear_all do
    init()
    :ets.delete_all_objects(@table)
    :ok
  end

  # Helper functions

  defp generate_poll_id do
    :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)
  end

  defp tally_votes(votes, options) do
    # Initialize all options with 0
    initial = Map.new(options, fn opt -> {opt, 0} end)

    # Count votes
    Enum.reduce(votes, initial, fn {_voter, choice}, acc ->
      Map.update(acc, choice, 1, &(&1 + 1))
    end)
  end

  defp format_poll_results(poll) do
    tally = tally_votes(poll.votes, poll.options)
    total = map_size(poll.votes)

    result_lines =
      tally
      |> Enum.sort_by(fn {_opt, count} -> -count end)
      |> Enum.map(&format_tally_line(&1, total))

    winner = determine_winner(tally)

    {:ok,
     """
     Poll Results: #{poll.question}

     #{Enum.join(result_lines, "\n")}

     Total votes: #{total}
     #{winner}
     """}
  end

  defp format_tally_line({opt, count}, total) do
    pct = if total > 0, do: Float.round(count / total * 100, 1), else: 0.0
    "  #{opt}: #{count} votes (#{pct}%)"
  end

  defp determine_winner(tally) do
    case Enum.max_by(tally, fn {_opt, count} -> count end, fn -> nil end) do
      nil -> "No winner (no votes)"
      {opt, count} -> check_for_tie(tally, opt, count)
    end
  end

  defp check_for_tie(tally, opt, count) do
    winners = Enum.filter(tally, fn {_o, c} -> c == count end)

    if length(winners) > 1 do
      tied = Enum.map_join(winners, ", ", fn {o, _} -> o end)
      "Tie between: #{tied}"
    else
      "Winner: #{opt}"
    end
  end
end
