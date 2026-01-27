defmodule LilbotsWeb.Components.GameBoards do
  @moduledoc """
  Function components for rendering visual game boards.
  Dispatches to game-specific renderers based on game type.
  """
  use Phoenix.Component

  @doc """
  Generic game board dispatcher.
  Renders the appropriate board based on game_type.
  """
  attr :game_type, :atom, required: true
  attr :board, :map, required: true
  attr :view_type, :string, default: "spectator"

  def game_board(assigns) do
    ~H"""
    <div class="neo-panel p-3 mb-4">
      <div class="text-xs font-mono text-[#ff66aa] uppercase tracking-wider mb-2">
        GAME BOARD
      </div>
      {render_board(assigns)}
    </div>
    """
  end

  defp render_board(%{game_type: :codenames} = assigns), do: codenames_board(assigns)
  defp render_board(%{game_type: :tic_tac_toe} = assigns), do: tic_tac_toe_board(assigns)
  defp render_board(assigns), do: text_board(assigns)

  # ── Codenames (5x5 word grid) ──

  attr :board, :map, required: true
  attr :view_type, :string, default: "spectator"

  def codenames_board(assigns) do
    ~H"""
    <div class="space-y-2">
      <!-- Score bar -->
      <div class="flex justify-between text-xs font-mono">
        <span class="text-red-400">RED: {@board.red_remaining}</span>
        <span class={[
          "px-2 py-0.5 border",
          if(@board.status == :game_over,
            do: "text-[#ff4444] border-[#ff4444]",
            else: "text-[#00ffff] border-[#00ffff]"
          )
        ]}>
          {if @board.status == :game_over, do: "GAME OVER", else: "IN PLAY"}
        </span>
        <span class="text-blue-400">BLUE: {@board.blue_remaining}</span>
      </div>
      
    <!-- Board grid -->
      <div class="grid grid-cols-5 gap-1">
        <%= for row <- @board.grid, cell <- row do %>
          <div class={[
            "p-2 text-center font-mono text-[11px] border-2 transition-all duration-300 min-h-[48px] flex items-center justify-center",
            codenames_cell_class(cell, @view_type)
          ]}>
            <span class={[
              "font-bold leading-tight",
              if(cell.revealed, do: "text-white", else: "text-gray-200")
            ]}>
              {String.upcase(cell.word)}
            </span>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp codenames_cell_class(%{revealed: true} = cell, _view_type) do
    revealed_team_class(cell.team)
  end

  defp codenames_cell_class(cell, "spymaster") do
    spymaster_team_class(cell.team)
  end

  defp codenames_cell_class(_cell, _view_type) do
    "bg-[#111118] border-[#2a2a35]"
  end

  defp revealed_team_class(:red), do: "bg-red-900/60 border-red-500"
  defp revealed_team_class(:blue), do: "bg-blue-900/60 border-blue-500"
  defp revealed_team_class(:neutral), do: "bg-gray-800/60 border-gray-600"
  defp revealed_team_class(:assassin), do: "bg-black border-[#ff4444]"

  defp spymaster_team_class(:red), do: "bg-red-900/20 border-red-800/50"
  defp spymaster_team_class(:blue), do: "bg-blue-900/20 border-blue-800/50"
  defp spymaster_team_class(:neutral), do: "bg-[#111118] border-[#2a2a35]"
  defp spymaster_team_class(:assassin), do: "bg-[#111118] border-[#ff4444]/30"

  # ── Tic-Tac-Toe (3x3 grid) ──

  attr :board, :map, required: true

  def tic_tac_toe_board(assigns) do
    ~H"""
    <div class="space-y-2">
      <div class="grid grid-cols-3 gap-1 max-w-[200px] mx-auto">
        <%= for {cell, idx} <- Enum.with_index(@board.grid) do %>
          <div class={[
            "aspect-square flex items-center justify-center border-2 font-mono text-3xl font-bold transition-all duration-300",
            ttt_cell_class(cell)
          ]}>
            <%= case cell do %>
              <% :x -> %>
                <span class="text-[#00ffff]">X</span>
              <% :o -> %>
                <span class="text-[#ff66aa]">O</span>
              <% nil -> %>
                <span class="text-gray-700 text-sm">{idx + 1}</span>
            <% end %>
          </div>
        <% end %>
      </div>
      <div class="text-center font-mono text-xs">
        <%= case @board.status do %>
          <% :in_progress -> %>
            <span class="text-[#ffaa00]">
              {String.upcase(to_string(@board.current_turn))}'s turn
            </span>
          <% :x_wins -> %>
            <span class="text-[#00ffff] font-bold">X WINS!</span>
          <% :o_wins -> %>
            <span class="text-[#ff66aa] font-bold">O WINS!</span>
          <% :draw -> %>
            <span class="text-gray-400">DRAW</span>
        <% end %>
      </div>
    </div>
    """
  end

  defp ttt_cell_class(cell) do
    case cell do
      :x -> "bg-[#00ffff]/10 border-[#00ffff]/50"
      :o -> "bg-[#ff66aa]/10 border-[#ff66aa]/50"
      nil -> "bg-[#111118] border-[#2a2a35]"
    end
  end

  # ── Fallback: Text Board ──

  attr :board, :map, required: true

  def text_board(assigns) do
    ~H"""
    <pre class="font-mono text-xs text-gray-400 bg-[#0a0a0f] p-3 border border-[#2a2a35] overflow-x-auto">{inspect(@board, pretty: true, limit: :infinity)}</pre>
    """
  end
end
