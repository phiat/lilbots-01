defmodule LilbotsWeb.Components.AgentCard do
  @moduledoc """
  Function component for rendering an agent card in the dashboard grid.
  """
  use Phoenix.Component

  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Helpers.StatusHelpers, only: [status_color: 1]

  # ── Attributes ────────────────────────────────────────────────────────

  attr :agent, :map, required: true
  attr :selected, :boolean, default: false
  attr :stepping, :boolean, default: false
  attr :step_result, :any, default: nil
  attr :stream_text, :any, default: nil
  attr :agent_tools, :map, default: nil
  attr :expanded, :boolean, default: false
  attr :group, :string, default: nil
  attr :agent_cost, :float, default: 0.0

  # ── Render ────────────────────────────────────────────────────────────

  def agent_card(assigns) do
    ~H"""
    <div
      class={"neo-panel p-4 transition-all duration-300 agent-card-enter relative " <>
      if(@selected, do: "neo-panel-selected", else: "hover:border-[#00ffff]/50") <>
      " " <> status_glow(@agent.status) <>
      if(@stepping and is_nil(@step_result), do: " animate-pulse border-[#ffaa00]/50", else: "")}
      data-agent-id={@agent.id}
    >
      <!-- Card Header -->
      <div class="flex justify-between items-start mb-3">
        <div
          class="flex-1 min-w-0 cursor-pointer"
          phx-click="select_agent"
          phx-value-id={@agent.id}
          role="button"
          aria-label={"Configure agent #{@agent.name}"}
        >
          <div class="flex items-center gap-2 mb-1">
            <h3 class="font-bold text-lg text-gray-100 truncate">{@agent.name}</h3>
            <span class={"status-indicator w-2 h-2 rounded-full " <> status_color(@agent.status)}>
            </span>
            <!-- Connection Port (wire attachment point) -->
            <span class={"connection-port w-3 h-3 rounded-full border-2 transition-colors " <>
            if(length(@agent.connections) > 0,
              do: "bg-[#ff66aa]/30 border-[#ff66aa]",
              else: "bg-transparent border-gray-600")}>
            </span>
            <!-- Inline Spinner (when processing/streaming) -->
            <%= if @stepping and is_nil(@step_result) do %>
              <% agent_streaming? = is_binary(@stream_text) and @stream_text != "" %>
              <span class={"inline-block w-3 h-3 rounded-full border border-t-transparent animate-spin " <>
                if(agent_streaming?, do: "border-[#00ffff]", else: "border-[#ffaa00]")}>
              </span>
              <span class={"text-[8px] font-mono uppercase " <>
                if(agent_streaming?, do: "text-[#00ffff]", else: "text-[#ffaa00]")}>
                {if agent_streaming?, do: "TX", else: "RX"}
              </span>
            <% end %>
            <!-- Group Badge -->
            <%= if @group do %>
              <span class="px-1.5 py-0.5 bg-[#aa66ff]/20 text-[#aa66ff] text-xs font-mono border border-[#aa66ff]/30">
                {@group}
              </span>
            <% end %>
          </div>
          <p class="text-xs font-mono text-[#00ffff]/70 truncate">{@agent.model}</p>
        </div>
        <button
          phx-click="remove_agent"
          phx-value-id={@agent.id}
          aria-label={"Remove agent #{@agent.name}"}
          class="w-8 h-8 flex items-center justify-center text-gray-600 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-transparent hover:border-[#ff4444] transition-all touch-target"
        >
          <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
          </svg>
        </button>
      </div>
      
    <!-- Technical Details -->
      <div class="mb-3 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
        <div class="grid grid-cols-2 gap-y-1 gap-x-4 text-xs font-mono">
          <div class="flex">
            <span class="text-gray-400 w-14">ID:</span>
            <span class="text-gray-400">{truncate_id(@agent.id)}</span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">STATUS:</span>
            <span class={
              case @agent.status do
                :idle -> "text-[#00ff88]"
                :thinking -> "text-[#ffaa00]"
                :responding -> "text-[#00ffff]"
                :error -> "text-[#ff4444]"
                _ -> "text-gray-500"
              end
            }>
              {status_label(@agent.status)}
            </span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">TEMP:</span>
            <span class="text-gray-400">{@agent.temperature}</span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">TOOLS:</span>
            <span class={if @agent.tools_enabled, do: "text-[#00ff88]", else: "text-gray-500"}>
              {if @agent.tools_enabled, do: "ON", else: "OFF"}
            </span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">TIME:</span>
            <span class="text-[#ffaa00]">{format_response_time(@agent.last_response_time_ms)}</span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">WEB:</span>
            <span class={if @agent.web_search_enabled, do: "text-[#00ff88]", else: "text-gray-500"}>
              {if @agent.web_search_enabled, do: "ON", else: "OFF"}
            </span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">MSGS:</span>
            <span class="text-gray-400">{length(@agent.messages || [])}</span>
          </div>
          <div class="flex">
            <span class="text-gray-400 w-14">COST:</span>
            <span class="text-[#00ffff]">{format_cost(@agent_cost)}</span>
          </div>
          <%= if @agent.current_role do %>
            <div class="flex col-span-2 mt-1 pt-1 border-t border-[#2a2a35]">
              <span class="text-gray-400 w-14">ROLE:</span>
              <span class="text-[#aa66ff] font-bold">{format_role(@agent.current_role)}</span>
            </div>
          <% end %>
        </div>
      </div>
      
    <!-- Last Response Preview / Streaming Output -->
      <div class={if @step_result, do: "", else: "min-h-[60px]"}>
        <%= if is_binary(@stream_text) and @stream_text != "" and !@step_result do %>
          <!-- Streaming in progress -->
          <div
            id={"stream-#{@agent.id}"}
            phx-hook="AutoScroll"
            class="text-sm text-gray-300 max-h-32 overflow-y-auto neo-scrollbar"
          >
            <span class="text-[#00ffff] font-mono text-xs">&gt;</span>
            <div class="inline prose prose-invert prose-sm max-w-none">
              {Markdown.render(@stream_text)}
            </div>
            <span class="inline-block w-2 h-4 bg-[#00ffff] ml-0.5 animate-pulse"></span>
          </div>
        <% else %>
          <%= cond do %>
            <% @step_result -> %>
              <!-- Step result shown below -->
            <% @agent.last_response -> %>
              <!-- Show last response from meta preset or other sync calls -->
              <div class="mt-2 bg-[#0a0a0f] border-l-2 border-[#00ffff]">
                <div class="flex items-center justify-between p-2">
                  <button
                    phx-click="toggle_output"
                    phx-value-id={@agent.id}
                    class="flex items-center gap-1 text-left hover:bg-[#111118]/50 transition-colors text-xs font-mono text-[#00ffff]"
                  >
                    <span class={"transform inline-block transition-transform " <> if @expanded, do: "rotate-90", else: ""}>
                      ▶
                    </span>
                    RESPONSE
                  </button>
                  <div class="flex items-center gap-3">
                    <span class="text-[10px] text-gray-400 font-mono">
                      {String.length(@agent.last_response)} chars
                    </span>
                    <button
                      id={"copy-response-#{@agent.id}"}
                      phx-hook="CopyToClipboard"
                      data-content={@agent.last_response}
                      class="text-[10px] font-mono text-gray-500 hover:text-[#aa66ff] transition-colors"
                      aria-label="Copy response"
                    >
                      [COPY]
                    </button>
                  </div>
                </div>
                <div class={"px-2 pb-2 text-sm text-gray-300 prose prose-invert prose-sm max-w-none " <> if @expanded, do: "max-h-[500px] overflow-y-auto", else: "max-h-20 overflow-hidden"}>
                  <%= if @expanded do %>
                    {Markdown.render(@agent.last_response)}
                  <% else %>
                    {Markdown.render_truncated(@agent.last_response, 300)}
                  <% end %>
                </div>
              </div>
            <% true -> %>
              <div class="text-sm text-gray-400 italic font-mono">
                // Awaiting input...
              </div>
          <% end %>
        <% end %>
      </div>
      
    <!-- Tool Usage Badges -->
      <%= if @agent_tools && map_size(@agent_tools) > 0 do %>
        <div class="flex flex-wrap gap-1.5 mt-2">
          <span
            :for={{tool_name, count} <- Enum.sort_by(@agent_tools, fn {_, c} -> -c end)}
            :key={tool_name}
            class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-mono bg-[#1a1a2e] border border-[#ff88ff]/30 text-[#ff88ff]"
          >
            <span class="opacity-60">fn</span>
            {tool_name}
            <%= if count > 1 do %>
              <span class="text-[#ff88ff]/60">&times;{count}</span>
            <% end %>
          </span>
        </div>
      <% end %>
      
    <!-- Step Result -->
      <%= if @step_result do %>
        <div class="mt-3 bg-[#0a0a0f] border-l-2 cascade-reveal">
          <%= case @step_result do %>
            <% {:ok, resp} -> %>
              <div class="border-[#00ff88]">
                <div class="flex items-center justify-between p-3">
                  <button
                    phx-click="toggle_output"
                    phx-value-id={@agent.id}
                    class="flex items-center gap-1 text-left hover:bg-[#111118]/50 transition-colors text-xs font-mono text-[#00ff88]"
                  >
                    <span class={"transform inline-block transition-transform " <> if @expanded, do: "rotate-90", else: ""}>
                      ▶
                    </span>
                    OUTPUT
                  </button>
                  <div class="flex items-center gap-3">
                    <span class="text-[10px] text-gray-400 font-mono">
                      {String.length(resp)} chars
                    </span>
                    <button
                      id={"copy-output-#{@agent.id}"}
                      phx-hook="CopyToClipboard"
                      data-content={resp}
                      class="text-[10px] font-mono text-gray-500 hover:text-[#aa66ff] transition-colors"
                      aria-label="Copy output"
                    >
                      [COPY]
                    </button>
                  </div>
                </div>
                <div class={"px-3 pb-3 text-sm text-gray-300 prose prose-invert prose-sm max-w-none " <> if @expanded, do: "max-h-[500px] overflow-y-auto", else: "max-h-24 overflow-hidden"}>
                  <%= if @expanded do %>
                    {Markdown.render(resp)}
                  <% else %>
                    {Markdown.render_truncated(resp, 400)}
                  <% end %>
                </div>
              </div>
            <% {:error, err} -> %>
              <div class="border-[#ff4444] p-3">
                <div class="text-xs font-mono text-[#ff4444] mb-1">ERROR:</div>
                <span class="text-sm text-[#ff4444]">{inspect(err)}</span>
              </div>
          <% end %>
        </div>
      <% end %>
    </div>
    """
  end

  # ── Helpers ───────────────────────────────────────────────────────────

  defp status_glow(:idle), do: "glow-pulse-green"
  defp status_glow(:thinking), do: "glow-pulse-amber"
  defp status_glow(:responding), do: "glow-pulse-cyan"
  defp status_glow(:error), do: "glow-pulse-red"
  defp status_glow(_), do: ""

  defp status_label(:idle), do: "IDLE"
  defp status_label(:thinking), do: "PROCESSING"
  defp status_label(:responding), do: "TRANSMITTING"
  defp status_label(:error), do: "ERROR"
  defp status_label(_), do: "UNKNOWN"

  defp truncate_id(id) when is_binary(id), do: String.slice(id, 0..7)
  defp truncate_id(_), do: "--------"

  defp format_response_time(nil), do: "-"
  defp format_response_time(ms) when ms < 1000, do: "#{ms}ms"
  defp format_response_time(ms), do: "#{Float.round(ms / 1000, 1)}s"

  defp format_cost(cost) when is_number(cost) and cost > 0, do: "$#{Float.round(cost, 4)}"
  defp format_cost(_), do: "$0.00"

  defp format_role(role) when is_atom(role), do: role |> Atom.to_string() |> String.upcase()
  defp format_role(role) when is_binary(role), do: String.upcase(role)
  defp format_role(_), do: "-"
end
