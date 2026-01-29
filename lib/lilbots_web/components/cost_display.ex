defmodule LilbotsWeb.Components.CostDisplay do
  @moduledoc """
  Pure SVG function components for rendering cost tracking visuals.

  Matches the neubrutalist neon-on-dark aesthetic used throughout the dashboard.
  No JavaScript chart libraries -- all rendering is done with inline SVG.
  """
  use Phoenix.Component

  # -------------------------------------------------------------------
  # cost_badge -- compact inline cost + token count
  # -------------------------------------------------------------------

  attr :cost, :float, required: true
  attr :tokens, :integer, required: true

  @doc """
  Renders a compact badge showing dollar cost and token count.

  Example: `$0.0042 | 847 tok`
  """
  def cost_badge(assigns) do
    ~H"""
    <span class="inline-flex items-center gap-1.5 px-2 py-0.5 border border-[#2a2a35] bg-[#0a0a0f] font-mono text-[11px]">
      <span class="text-[#00ff88]">{format_cost(@cost)}</span>
      <span class="text-gray-600">|</span>
      <span class="text-gray-400">{format_tokens(@tokens)} tok</span>
    </span>
    """
  end

  # -------------------------------------------------------------------
  # cost_sparkline -- SVG polyline of recent cost data points
  # -------------------------------------------------------------------

  attr :data_points, :list, required: true
  attr :width, :integer, default: 120
  attr :height, :integer, default: 30

  @doc """
  Renders a small SVG sparkline of the last N cost values.

  Points are normalized to fill the viewbox. Stroke is neon cyan on
  a transparent background with no axes.
  """
  def cost_sparkline(assigns) do
    points = build_polyline_points(assigns.data_points, assigns.width, assigns.height)
    assigns = assign(assigns, :points, points)

    ~H"""
    <svg
      width={@width}
      height={@height}
      viewBox={"0 0 #{@width} #{@height}"}
      class="inline-block"
      aria-label="Cost sparkline"
    >
      <%= if @points != "" do %>
        <polyline
          points={@points}
          fill="none"
          stroke="#00ffff"
          stroke-width="1.5"
          stroke-linejoin="round"
          stroke-linecap="round"
        />
      <% end %>
    </svg>
    """
  end

  # -------------------------------------------------------------------
  # cost_summary_panel -- full dashboard panel
  # -------------------------------------------------------------------

  attr :global_cost, :map, required: true
  attr :web_search_count, :integer, default: 0

  @doc """
  Renders a full cost summary panel matching the dashboard aesthetic.

  Shows total session cost, total tokens, web search count, per-agent
  proportional bars, and a sparkline of global cost over time.
  """
  def cost_summary_panel(assigns) do
    max_agent_cost =
      assigns.global_cost
      |> Map.get(:per_agent, %{})
      |> Map.values()
      |> Enum.map(& &1.total_cost)
      |> Enum.max(fn -> 0.0 end)

    assigns = assign(assigns, :max_agent_cost, max_agent_cost)

    ~H"""
    <div class="neo-panel p-4">
      <h2 class="text-sm font-mono text-[#00ff88] uppercase tracking-wider flex items-center gap-2 mb-4">
        <span class="w-2 h-2 bg-[#00ff88]"></span> SESSION COST
      </h2>

      <div class="space-y-3">
        <%!-- Total cost large display --%>
        <div class="flex items-baseline gap-3">
          <span class="text-2xl font-mono font-bold text-[#00ff88]">
            {format_cost(@global_cost.total_cost)}
          </span>
          <span class="text-xs font-mono text-gray-400">
            {format_tokens(@global_cost.total_tokens)} tokens
          </span>
          <%= if @web_search_count > 0 do %>
            <span class="text-xs font-mono text-[#00ffff]" title="Web searches this session">
              WEB: {@web_search_count}
            </span>
          <% end %>
        </div>

        <%!-- Global sparkline --%>
        <%= if length(@global_cost.data_points) > 1 do %>
          <div class="py-1">
            <.cost_sparkline data_points={@global_cost.data_points} width={200} height={32} />
          </div>
        <% end %>

        <%!-- Per-agent bars --%>
        <%= if map_size(@global_cost.per_agent) > 0 do %>
          <div class="pt-2 border-t border-[#2a2a35] space-y-2">
            <div class="text-xs font-mono text-gray-400 uppercase tracking-wider">
              Per Agent
            </div>
            <%= for {agent_id, agent_data} <- Enum.sort_by(@global_cost.per_agent, fn {_id, d} -> -d.total_cost end) do %>
              <div class="flex items-center gap-2">
                <span class="text-[10px] font-mono text-gray-400 w-16 truncate" title={agent_id}>
                  {String.slice(agent_id, 0..7)}
                </span>
                <div class="flex-1 h-2 bg-[#1a1a25] border border-[#2a2a35]">
                  <div
                    class="h-full bg-[#00ffff] transition-all duration-300"
                    style={"width: #{bar_width(agent_data.total_cost, @max_agent_cost)}%"}
                  >
                  </div>
                </div>
                <span class="text-[10px] font-mono text-[#00ff88] w-16 text-right">
                  {format_cost(agent_data.total_cost)}
                </span>
              </div>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  # -------------------------------------------------------------------
  # Private helpers
  # -------------------------------------------------------------------

  defp format_cost(cost) when cost < 0.01, do: "$#{Float.round(cost, 4)}"
  defp format_cost(cost), do: "$#{Float.round(cost, 2)}"

  defp format_tokens(n) when n >= 1_000_000 do
    "#{Float.round(n / 1_000_000, 1)}M"
  end

  defp format_tokens(n) when n >= 1_000 do
    "#{Float.round(n / 1_000, 1)}k"
  end

  defp format_tokens(n), do: "#{n}"

  defp bar_width(_cost, max) when max == 0 or max == 0.0, do: 0
  defp bar_width(cost, max), do: Float.round(cost / max * 100, 1)

  defp build_polyline_points([], _w, _h), do: ""
  defp build_polyline_points([_single], _w, _h), do: ""

  defp build_polyline_points(data_points, width, height) do
    max_val = Enum.max(data_points)
    min_val = Enum.min(data_points)
    range = if max_val == min_val, do: 1.0, else: max_val - min_val

    count = length(data_points)
    padding = 2
    usable_w = width - padding * 2
    usable_h = height - padding * 2

    data_points
    |> Enum.with_index()
    |> Enum.map_join(" ", fn {val, idx} ->
      x = padding + idx / max(count - 1, 1) * usable_w
      # Invert Y so higher values go up
      y = padding + (1.0 - (val - min_val) / range) * usable_h
      "#{Float.round(x, 1)},#{Float.round(y, 1)}"
    end)
  end
end
