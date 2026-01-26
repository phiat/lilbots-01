defmodule LilbotsWeb.Components.Wire do
  @moduledoc """
  SVG wire component for visualizing agent connections.
  Renders curved "cable" lines between connected agents.
  """
  use Phoenix.Component

  attr :from, :map, required: true, doc: "Source coordinates {x, y, id}"
  attr :to, :map, required: true, doc: "Target coordinates {x, y, id}"
  attr :active, :boolean, default: false, doc: "Whether the wire is currently transmitting"
  attr :color, :string, default: "#ff66aa", doc: "Wire color"

  def wire(assigns) do
    # Validate coordinates are present and numeric before rendering
    if valid_position?(assigns.from) and valid_position?(assigns.to) do
      render_wire(assigns)
    else
      # Return empty fragment if positions are invalid
      ~H""
    end
  end

  defp render_wire(assigns) do
    ~H"""
    <svg
      class="absolute inset-0 pointer-events-none overflow-visible"
      aria-hidden="true"
      role="presentation"
    >
      <defs>
        <linearGradient id={"wire-gradient-#{@from.id}-#{@to.id}"} x1="0%" y1="0%" x2="100%" y2="0%">
          <stop offset="0%" style={"stop-color: #{@color}"} />
          <stop offset="100%" style={"stop-color: #{@color}"} />
        </linearGradient>
        <%= if @active do %>
          <filter id={"wire-glow-#{@from.id}-#{@to.id}"}>
            <feGaussianBlur stdDeviation="3" result="blur" />
            <feMerge>
              <feMergeNode in="blur" />
              <feMergeNode in="SourceGraphic" />
            </feMerge>
          </filter>
        <% end %>
      </defs>
      <path
        d={calculate_cable_path(@from, @to)}
        fill="none"
        stroke={"url(#wire-gradient-#{@from.id}-#{@to.id})"}
        stroke-width="2"
        stroke-linecap="round"
        opacity="0.5"
        class={if @active, do: "wire-pulse", else: ""}
        filter={if @active, do: "url(#wire-glow-#{@from.id}-#{@to.id})", else: ""}
      />
      <!-- Connection ports -->
      <circle cx={@from.x} cy={@from.y} r="4" fill={@color} opacity="0.7" class="wire-port" />
      <circle cx={@to.x} cy={@to.y} r="4" fill={@color} opacity="0.7" class="wire-port" />
    </svg>
    """
  end

  # Validates that a position map has numeric x and y coordinates
  defp valid_position?(%{x: x, y: y}) when is_number(x) and is_number(y), do: true
  defp valid_position?(_), do: false

  @doc """
  Renders all wires for a set of agent connections.
  """
  attr :connections, :list, required: true, doc: "List of {from_id, to_id} tuples"
  attr :positions, :map, required: true, doc: "Map of agent_id => {x, y}"
  attr :active_wires, :map, default: %{}, doc: "Map of {from_id, to_id} => true for active wires"
  attr :in_front, :boolean, default: false, doc: "Whether wires render in front of cards"

  def wire_overlay(assigns) do
    # Pre-filter connections to only those with valid positions
    valid_connections =
      Enum.filter(assigns.connections, fn {from_id, to_id} ->
        from_pos = Map.get(assigns.positions, from_id)
        to_pos = Map.get(assigns.positions, to_id)
        valid_position?(from_pos) and valid_position?(to_pos)
      end)

    assigns = assign(assigns, :valid_connections, valid_connections)

    ~H"""
    <div
      class="absolute inset-0 pointer-events-none wire-overlay"
      style={"z-index: #{if @in_front, do: 50, else: 1};"}
    >
      <%= for {from_id, to_id} <- @valid_connections do %>
        <% from_pos = Map.get(@positions, from_id) %>
        <% to_pos = Map.get(@positions, to_id) %>
        <.wire
          from={Map.put(from_pos, :id, from_id)}
          to={Map.put(to_pos, :id, to_id)}
          active={Map.get(@active_wires, {from_id, to_id}, false)}
          color="#ff66aa"
        />
      <% end %>
    </div>
    """
  end

  defp calculate_cable_path(from, to) do
    # Bezier curve for natural cable droop
    # Calculate midpoint with droop
    mid_x = (from.x + to.x) / 2
    # Droop amount based on distance
    distance = abs(to.x - from.x) + abs(to.y - from.y)
    # Cap droop at 80px
    droop = min(distance * 0.2, 80)
    mid_y = max(from.y, to.y) + droop

    "M #{from.x} #{from.y} Q #{mid_x} #{mid_y} #{to.x} #{to.y}"
  end
end
