defmodule Lilbots.CostTracker do
  @moduledoc """
  GenServer that tracks LLM API cost per-agent and globally.

  Subscribes to the `"agents"` PubSub topic to capture metrics from both
  streaming (`:agent_stream_done`) and synchronous (`:cost_event`) chat paths.
  Computes dollar cost from token counts using per-model pricing, maintains
  running totals in an ETS table, and broadcasts summaries on the `"costs"` topic.

  ## Public API

      CostTracker.get_agent_cost(agent_id)
      CostTracker.get_global_cost()
      CostTracker.reset()
  """

  use GenServer
  require Logger

  alias Lilbots.Tools.WebSearchRateLimiter

  @table :lilbots_costs
  @max_data_points 30

  # Pricing per 1M tokens (input / output)
  @pricing %{
    "groq/compound-mini" => %{input: 0.04, output: 0.04},
    "groq/compound" => %{input: 0.04, output: 0.04},
    "llama-3.3-70b-versatile" => %{input: 0.59, output: 0.79},
    "llama-3.1-8b-instant" => %{input: 0.05, output: 0.08},
    "openai/gpt-oss-20b" => %{input: 0.10, output: 0.30},
    "openai/gpt-oss-120b" => %{input: 0.30, output: 1.20},
    "qwen/qwen3-32b" => %{input: 0.20, output: 0.50},
    "llama-4-maverick" => %{input: 0.50, output: 0.77},
    "meta-llama/llama-4-maverick-17b-128e-instruct" => %{input: 0.50, output: 0.77},
    "llama-4-scout" => %{input: 0.11, output: 0.34},
    "meta-llama/llama-4-scout-17b-16e-instruct" => %{input: 0.11, output: 0.34},
    # Anthropic models
    "anthropic/claude-opus-4-5-20251101" => %{input: 5.00, output: 25.00},
    "anthropic/claude-sonnet-4-5-20250929" => %{input: 3.00, output: 15.00},
    "anthropic/claude-haiku-4-5-20251001" => %{input: 1.00, output: 5.00},
    "anthropic/claude-opus-4-1-20250805" => %{input: 15.00, output: 75.00},
    "anthropic/claude-opus-4-20250514" => %{input: 15.00, output: 75.00},
    "anthropic/claude-sonnet-4-20250514" => %{input: 3.00, output: 15.00},
    "anthropic/claude-3-7-sonnet-20250219" => %{input: 3.00, output: 15.00},
    "anthropic/claude-3-5-haiku-20241022" => %{input: 0.80, output: 4.00},
    "anthropic/claude-3-haiku-20240307" => %{input: 0.25, output: 1.25},
    # Google Gemini models
    "gemini/gemini-2.5-pro" => %{input: 1.25, output: 10.00},
    "gemini/gemini-2.5-flash" => %{input: 0.30, output: 2.50},
    "gemini/gemini-2.0-flash" => %{input: 0.10, output: 0.40},
    "gemini/gemini-2.0-flash-lite" => %{input: 0.075, output: 0.30}
  }

  @default_pricing %{input: 0.10, output: 0.30}

  # -------------------------------------------------------------------
  # Client API
  # -------------------------------------------------------------------

  def start_link(_opts \\ []) do
    GenServer.start_link(__MODULE__, :ok, name: __MODULE__)
  end

  @doc """
  Returns cost data for a single agent.

      %{total_cost: float, total_tokens: integer, data_points: [float]}
  """
  def get_agent_cost(agent_id) do
    case :ets.lookup(@table, {:agent, agent_id}) do
      [{_, data}] -> data
      [] -> %{total_cost: 0.0, total_tokens: 0, data_points: []}
    end
  end

  @doc """
  Returns global cost summary across all agents.

      %{total_cost: float, total_tokens: integer, per_agent: %{agent_id => %{...}}, data_points: [float]}
  """
  def get_global_cost do
    case :ets.lookup(@table, :global) do
      [{_, data}] -> data
      [] -> %{total_cost: 0.0, total_tokens: 0, per_agent: %{}, data_points: []}
    end
  end

  @doc "Clears all cost data."
  def reset do
    GenServer.call(__MODULE__, :reset)
  end

  # -------------------------------------------------------------------
  # GenServer callbacks
  # -------------------------------------------------------------------

  @impl true
  def init(:ok) do
    # Table created by TableOwner — survives CostTracker restarts
    :ets.insert(
      @table,
      {:global, %{total_cost: 0.0, total_tokens: 0, per_agent: %{}, data_points: []}}
    )

    Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")

    Logger.info("CostTracker started")
    {:ok, %{warned_models: MapSet.new()}}
  end

  @impl true
  def handle_call(:reset, _from, state) do
    :ets.delete_all_objects(@table)

    :ets.insert(
      @table,
      {:global, %{total_cost: 0.0, total_tokens: 0, per_agent: %{}, data_points: []}}
    )

    # Also reset web search counter
    WebSearchRateLimiter.reset_count()

    broadcast_update()
    {:reply, :ok, state}
  end

  # Streaming path -- metrics arrive with full token counts
  @impl true
  def handle_info({:agent_stream_done, agent_id, _full_text, metrics}, state) do
    {:noreply, record_cost(agent_id, metrics, state)}
  end

  # Sync path -- explicit cost event broadcast from Agent
  def handle_info({:cost_event, agent_id, metrics}, state) do
    {:noreply, record_cost(agent_id, metrics, state)}
  end

  # Ignore all other PubSub messages from the "agents" topic
  def handle_info(_msg, state) do
    {:noreply, state}
  end

  # -------------------------------------------------------------------
  # Internal helpers
  # -------------------------------------------------------------------

  defp record_cost(agent_id, metrics, state) do
    model = Map.get(metrics, :model, "unknown")
    {cost, state} = compute_cost(model, metrics, state)
    tokens = Map.get(metrics, :total_tokens, 0)

    update_agent(agent_id, cost, tokens)
    update_global(agent_id, cost, tokens)
    broadcast_update()

    state
  end

  defp compute_cost(model, metrics, state) do
    {pricing, state} = pricing_for_model(model, state)

    prompt_tokens = Map.get(metrics, :prompt_tokens, 0)
    completion_tokens = Map.get(metrics, :completion_tokens, 0)

    input_cost = prompt_tokens / 1_000_000 * pricing.input
    output_cost = completion_tokens / 1_000_000 * pricing.output

    {Float.round(input_cost + output_cost, 8), state}
  end

  defp pricing_for_model(model, state) do
    case Map.fetch(@pricing, model) do
      {:ok, pricing} ->
        {pricing, state}

      :error ->
        state = warn_unknown_model(model, state)
        {@default_pricing, state}
    end
  end

  defp warn_unknown_model(model, %{warned_models: warned} = state) do
    if MapSet.member?(warned, model) do
      state
    else
      Logger.warning("Unknown model pricing: #{model} — using default rates")
      %{state | warned_models: MapSet.put(warned, model)}
    end
  end

  defp update_agent(agent_id, cost, tokens) do
    key = {:agent, agent_id}

    current =
      case :ets.lookup(@table, key) do
        [{_, data}] -> data
        [] -> %{total_cost: 0.0, total_tokens: 0, data_points: []}
      end

    updated = %{
      total_cost: Float.round(current.total_cost + cost, 8),
      total_tokens: current.total_tokens + tokens,
      data_points: append_data_point(current.data_points, cost)
    }

    :ets.insert(@table, {key, updated})
  end

  defp update_global(agent_id, cost, tokens) do
    current =
      case :ets.lookup(@table, :global) do
        [{_, data}] -> data
        [] -> %{total_cost: 0.0, total_tokens: 0, per_agent: %{}, data_points: []}
      end

    agent_summary = get_agent_cost(agent_id)

    updated = %{
      total_cost: Float.round(current.total_cost + cost, 8),
      total_tokens: current.total_tokens + tokens,
      per_agent: Map.put(current.per_agent, agent_id, agent_summary),
      data_points: append_data_point(current.data_points, cost)
    }

    :ets.insert(@table, {:global, updated})
  end

  defp append_data_point(points, value) do
    (points ++ [value])
    |> Enum.take(-@max_data_points)
  end

  defp broadcast_update do
    summary = get_global_cost()

    Phoenix.PubSub.broadcast(
      Lilbots.PubSub,
      "costs",
      {:cost_updated, summary}
    )
  end
end
