defmodule LilbotsWeb.Components.NewAgentModal do
  @moduledoc """
  Function component for the new agent creation form modal.
  """
  use Phoenix.Component

  alias Lilbots.Presets

  # ── Attributes ────────────────────────────────────────────────────────

  attr :new_agent, :map, required: true

  # ── Render ────────────────────────────────────────────────────────────

  def new_agent_modal(assigns) do
    ~H"""
    <div class="fixed inset-0 bg-black/70 modal-backdrop flex items-center justify-center z-50 p-4">
      <div class="neo-panel w-full max-w-lg p-6 corner-brackets">
        <div class="flex items-center justify-between mb-6">
          <h2 class="text-xl font-bold text-[#00ffff] font-mono uppercase tracking-wider">
            // INITIALIZE NEW UNIT
          </h2>
          <button
            phx-click="hide_new_form"
            aria-label="Close new agent form"
            class="w-8 h-8 flex items-center justify-center text-gray-500 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-[#2a2a35] hover:border-[#ff4444] transition-colors"
          >
            X
          </button>
        </div>
        <form phx-change="update_new_agent" phx-submit="create_agent">
          <div class="space-y-5">
            <!-- Preset Selector -->
            <div>
              <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                Preset Template
              </label>
              <select
                name="preset"
                phx-change="select_preset"
                class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono cursor-pointer"
              >
                <option value="custom">// Custom Configuration</option>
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
                    {preset.name} - {preset.description}
                  </option>
                </optgroup>
              </select>
              <p class="text-xs text-gray-400 mt-1 font-mono">
                Select a preset to auto-fill configuration
              </p>
            </div>

            <div class="border-t border-[#2a2a35] pt-5">
              <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                Designation (Optional)
              </label>
              <input
                type="text"
                name="agent[name]"
                value={@new_agent.name}
                placeholder="Auto-generated if blank"
                class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono placeholder:text-gray-600"
              />
            </div>
            <div>
              <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                Model Architecture
              </label>
              <select
                name="agent[model]"
                class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono cursor-pointer"
              >
                <option
                  :for={model <- Lilbots.Agent.models()}
                  :key={model}
                  value={model}
                  selected={model == @new_agent.model}
                >
                  {model}
                </option>
              </select>
            </div>
            <div>
              <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                System Directive
              </label>
              <textarea
                name="agent[system_prompt]"
                rows="4"
                placeholder="Initialize behavioral parameters..."
                class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono placeholder:text-gray-600 resize-none"
              ><%= @new_agent.system_prompt %></textarea>
            </div>
            <div>
              <label class="block text-xs font-mono text-gray-400 uppercase tracking-wider mb-2">
                Entropy Level: <span class="text-[#ffaa00]">{@new_agent.temperature}</span>
              </label>
              <div class="relative">
                <input
                  type="range"
                  name="agent[temperature]"
                  min="0"
                  max="2"
                  step="0.1"
                  value={@new_agent.temperature}
                  class="w-full h-2 bg-[#2a2a35] rounded-none appearance-none cursor-pointer accent-[#00ffff]"
                />
                <div class="flex justify-between text-xs font-mono text-gray-400 mt-1">
                  <span>DETERMINISTIC</span>
                  <span>CREATIVE</span>
                </div>
              </div>
            </div>
          </div>
          <div class="flex gap-3 mt-8">
            <button
              type="submit"
              class="neo-btn flex-1 px-4 py-3 bg-[#00ffff]/10 text-[#00ffff] border-[#00ffff] font-mono uppercase tracking-wider rounded-none"
            >
              DEPLOY UNIT
            </button>
            <button
              type="button"
              phx-click="hide_new_form"
              class="neo-btn px-4 py-3 bg-[#2a2a35]/50 text-gray-400 border-[#2a2a35] font-mono uppercase tracking-wider rounded-none"
            >
              ABORT
            </button>
          </div>
        </form>
      </div>
    </div>
    """
  end
end
