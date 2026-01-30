defmodule LilbotsWeb.Components.AgentConfigPanel do
  @moduledoc """
  Function component for the agent configuration sidebar panel.
  """
  use Phoenix.Component

  alias Lilbots.Presets
  alias LilbotsWeb.Helpers.Markdown
  import LilbotsWeb.Helpers.StatusHelpers, only: [status_color: 1]

  # ── Attributes ────────────────────────────────────────────────────────

  attr :agent, :map, required: true
  attr :agents, :list, required: true
  attr :agent_group, :string, default: nil
  attr :available_groups, :list, required: true

  # ── Render ────────────────────────────────────────────────────────────

  def agent_config_panel(assigns) do
    ~H"""
    <div data-tutorial="config-panel" class="neo-panel p-4 corner-brackets">
      <div class="flex justify-between items-center mb-4">
        <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2">
          <span class="w-2 h-2 bg-[#00ffff]"></span> UNIT CONFIG
        </h2>
        <div class="flex items-center gap-2">
          <button
            type="button"
            phx-click="randomize_agent"
            title="Randomize this agent's preset, model, and temperature"
            class="px-2 py-0.5 text-[10px] font-mono uppercase tracking-wider text-[#ff66aa] border border-[#ff66aa]/30 hover:bg-[#ff66aa]/10 transition-colors"
          >
            [~]
          </button>
          <button
            type="button"
            phx-click="apply_to_all"
            phx-value-field="all"
            title="Apply all config to every agent"
            class="px-2 py-0.5 text-[10px] font-mono uppercase tracking-wider text-[#ffaa00] border border-[#ffaa00]/30 hover:bg-[#ffaa00]/10 transition-colors"
          >
            apply all &gt;&gt;
          </button>
          <button
            phx-click="deselect_agent"
            aria-label="Close agent configuration panel"
            class="w-6 h-6 flex items-center justify-center text-gray-500 hover:text-white transition-colors"
          >
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
            </svg>
          </button>
        </div>
      </div>
      
    <!-- Agent ID Display -->
      <div class="mb-4 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
        <div class="text-xs font-mono text-gray-400 mb-1">UNIT ID</div>
        <div class="text-xs font-mono text-[#00ffff] break-all">{@agent.id}</div>
      </div>
      
    <!-- Preset Selector -->
      <div class="mb-4">
        <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
          Apply Preset
        </label>
        <form phx-change="apply_preset">
          <select
            name="preset"
            class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer"
          >
            <option value="current">// Current Config</option>
            <optgroup
              :for={category <- Presets.categories()}
              :key={category}
              label={category |> Atom.to_string() |> String.upcase()}
            >
              <option
                :for={preset <- Presets.by_category(category)}
                :key={preset.id}
                value={preset.id}
              >
                {preset.name}
              </option>
            </optgroup>
          </select>
        </form>
      </div>

      <form phx-change="update_agent">
        <div class="space-y-4">
          <div>
            <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
              Designation
            </label>
            <input
              type="text"
              name="agent[name]"
              value={@agent.name}
              class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm"
            />
          </div>
          <div>
            <label class="flex items-center text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
              Model <.apply_to_all_btn field="model" />
            </label>
            <select
              name="agent[model]"
              class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer"
            >
              <option
                :for={model <- Lilbots.Agent.models()}
                :key={model}
                value={model}
                selected={model == @agent.model}
              >
                {model}
              </option>
            </select>
          </div>
          <!-- Group Selector -->
          <div>
            <label class="flex items-center text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
              Group <.apply_to_all_btn field="group" />
            </label>
            <form phx-change="assign_agent_group">
              <input type="hidden" name="agent-id" value={@agent.id} />
              <select
                name="group"
                class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer border-[#aa66ff]/50"
              >
                <option
                  value=""
                  selected={@agent_group == nil}
                >
                  // No Group
                </option>
                <option
                  :for={group <- @available_groups}
                  :key={group}
                  value={group}
                  selected={@agent_group == group}
                >
                  {group}
                </option>
              </select>
            </form>
            <p class="text-xs text-gray-400 mt-1 font-mono">
              Assign to a group for shared prompts
            </p>
          </div>
          <div>
            <label class="flex items-center text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
              System Directive <.apply_to_all_btn field="system_prompt" />
            </label>
            <textarea
              name="agent[system_prompt]"
              rows="4"
              class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm resize-none"
            ><%= @agent.system_prompt %></textarea>
          </div>
          <div>
            <label class="flex items-center text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
              Entropy: <span class="text-[#ffaa00]">{@agent.temperature}</span>
              <.apply_to_all_btn field="temperature" />
            </label>
            <input
              type="range"
              name="agent[temperature]"
              min="0"
              max="2"
              step="0.1"
              value={@agent.temperature}
              class="w-full h-2 bg-[#2a2a35] rounded-none appearance-none cursor-pointer accent-[#00ffff]"
            />
          </div>
          <!-- Tool Toggles -->
          <div class="border-t border-[#2a2a35] pt-4 space-y-3">
            <label class="flex items-center text-xs font-mono text-gray-400 uppercase tracking-wider">
              Tool Config <.apply_to_all_btn field="tool_config" />
            </label>
            <label class="flex items-center gap-3 cursor-pointer group">
              <input
                type="hidden"
                name="agent[tools_enabled]"
                value="false"
              />
              <input
                type="checkbox"
                name="agent[tools_enabled]"
                value="true"
                checked={@agent.tools_enabled}
                class="w-4 h-4 bg-[#0a0a0f] border border-[#2a2a35] accent-[#00ffff] cursor-pointer"
              />
              <span class="text-sm font-mono text-gray-300 group-hover:text-white transition-colors">
                Tools Enabled
              </span>
            </label>
            <label class="flex items-center gap-3 cursor-pointer group">
              <input
                type="hidden"
                name="agent[web_search_enabled]"
                value="false"
              />
              <input
                type="checkbox"
                name="agent[web_search_enabled]"
                value="true"
                checked={@agent.web_search_enabled}
                class="w-4 h-4 bg-[#0a0a0f] border border-[#2a2a35] accent-[#00ffff] cursor-pointer"
              />
              <span class="text-sm font-mono text-gray-300 group-hover:text-white transition-colors">
                Web Search
              </span>
            </label>
            <%= if @agent.web_search_enabled do %>
              <div class="ml-7">
                <label class="block text-xs font-mono text-gray-400 mb-1">
                  Max searches per message
                </label>
                <input
                  type="number"
                  name="agent[web_search_max_uses]"
                  value={@agent.web_search_max_uses}
                  min="1"
                  max="20"
                  class="neo-input w-20 bg-[#0a0a0f] rounded-none px-2 py-1 text-gray-100 font-mono text-sm"
                />
              </div>
            <% end %>
          </div>
          <button
            type="button"
            phx-click="clone_agent"
            phx-value-id={@agent.id}
            class="w-full text-left text-xs font-mono text-gray-500 hover:text-[#00ffff] transition-colors py-2 border-t border-[#2a2a35]"
          >
            [+] CLONE UNIT
          </button>
          <button
            type="button"
            phx-click="clear_history"
            phx-value-id={@agent.id}
            class="w-full text-left text-xs font-mono text-gray-500 hover:text-[#ff4444] transition-colors py-2 border-t border-[#2a2a35]"
          >
            [!] CLEAR MEMORY BUFFER
          </button>
        </div>
      </form>
      
    <!-- Conversation History -->
      <%= if length(@agent.messages || []) > 0 do %>
        <div class="mt-4 border-t border-[#2a2a35] pt-4">
          <h4 class="text-xs font-mono text-[#00ffff] uppercase tracking-wider mb-3 flex items-center gap-2">
            <span class="w-1.5 h-1.5 bg-[#00ffff]"></span>
            COMMS LOG ({length(@agent.messages)} messages)
          </h4>
          <div class="space-y-2 max-h-64 overflow-y-auto neo-scrollbar">
            <div
              :for={{msg, idx} <- Enum.with_index(@agent.messages || [])}
              :key={idx}
              class={"p-3 text-sm font-mono " <>
                if msg_role(msg) == "user", do: "bg-[#1a1a25] border-l-2 border-[#00ffff]", else: "bg-[#0f0f18] border-l-2 border-[#00ff88]"}
            >
              <div class="flex items-center justify-between mb-1">
                <span class={"text-xs uppercase tracking-wider " <>
                    if msg_role(msg) == "user", do: "text-[#00ffff]", else: "text-[#00ff88]"}>
                  {if msg_role(msg) == "user", do: "> INPUT", else: "< OUTPUT"}
                </span>
                <button
                  id={"copy-msg-#{@agent.id}-#{idx}"}
                  phx-hook="CopyToClipboard"
                  data-content={msg_content(msg)}
                  class="text-xs text-gray-500 hover:text-[#aa66ff] transition-colors"
                  aria-label="Copy message"
                >
                  [COPY]
                </button>
              </div>
              <div class="text-gray-300 break-words prose prose-invert prose-sm max-w-none">
                {Markdown.render(msg_content(msg))}
              </div>
            </div>
          </div>
        </div>
      <% end %>
      
    <!-- Agent Connections Panel -->
      <div class="mt-4 border-t border-[#2a2a35] pt-4">
        <h4 class="text-xs font-mono text-[#ff66aa] uppercase tracking-wider mb-3 flex items-center gap-2">
          <span class="w-1.5 h-1.5 bg-[#ff66aa]"></span> CONNECTIONS
        </h4>
        <div class="text-xs text-gray-400 mb-3 font-mono">
          Depth: {@agent.conversation_depth}/10
          <button
            phx-click="reset_conversation_depth"
            phx-value-id={@agent.id}
            class="ml-2 text-[#ffaa00] hover:text-[#00ffff]"
          >
            [RESET]
          </button>
        </div>
        <!-- Topology Selector -->
        <div class="mb-3 flex items-center gap-2">
          <label for={"topology-#{@agent.id}"} class="text-xs text-gray-400 font-mono">
            TOPOLOGY:
          </label>
          <select
            id={"topology-#{@agent.id}"}
            phx-change="set_agent_topology"
            phx-value-id={@agent.id}
            name="topology"
            class="bg-[#0a0a0f] border border-[#2a2a35] text-xs text-gray-300 font-mono px-2 py-1 focus:border-[#ff66aa] focus:outline-none"
          >
            <option
              :for={topo <- Lilbots.Agent.topologies()}
              :key={topo}
              value={topo}
              selected={@agent.connection_topology == topo}
            >
              {topo |> Atom.to_string() |> String.upcase()}
            </option>
          </select>
        </div>
        <div class="space-y-2 max-h-48 overflow-y-auto neo-scrollbar">
          <div
            :for={other <- Enum.reject(@agents, &(&1.id == @agent.id))}
            :key={other.id}
            class="flex items-center justify-between p-2 bg-[#0a0a0f] border border-[#2a2a35]"
          >
            <div class="flex items-center gap-2">
              <span class={"w-2 h-2 rounded-full " <> status_color(other.status)}></span>
              <span class="text-sm font-mono text-gray-300 truncate max-w-[100px]">
                {other.name}
              </span>
            </div>
            <%= if other.id in @agent.connections do %>
              <button
                phx-click="disconnect_agents"
                phx-value-target={other.id}
                class="neo-btn px-2 py-1 text-xs font-mono bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] rounded-none"
              >
                UNPLUG
              </button>
            <% else %>
              <button
                phx-click="connect_agents"
                phx-value-target={other.id}
                class="neo-btn px-2 py-1 text-xs font-mono bg-[#ff66aa]/10 text-[#ff66aa] border-[#ff66aa] rounded-none"
              >
                PLUG IN
              </button>
            <% end %>
          </div>
        </div>
        <%= if length(@agent.connections) > 0 do %>
          <div class="mt-3 text-xs font-mono text-gray-400">
            Connected to {length(@agent.connections)} agent{if length(@agent.connections) !=
                                                                 1,
                                                               do: "s"}
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  # ── Helpers ───────────────────────────────────────────────────────────

  defp msg_role(msg), do: msg[:role] || msg["role"]
  defp msg_content(msg), do: msg[:content] || msg["content"]

  attr :field, :string, required: true

  defp apply_to_all_btn(assigns) do
    ~H"""
    <button
      type="button"
      phx-click="apply_to_all"
      phx-value-field={@field}
      title="Apply to all agents"
      class="ml-1 w-5 h-5 inline-flex items-center justify-center text-gray-500 hover:text-[#ffaa00] transition-colors"
    >
      <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24">
        <path
          stroke-linecap="round"
          stroke-width="2"
          d="M8.111 16.404a5.5 5.5 0 017.778 0M12 20h.01m-7.08-7.071c3.904-3.905 10.236-3.905 14.141 0"
        />
      </svg>
    </button>
    """
  end
end
