defmodule LilbotsWeb.Components.TutorialModal do
  @moduledoc """
  Function component for the tutorial / mission briefing modal overlay.
  """
  use Phoenix.Component

  # ── Attributes ────────────────────────────────────────────────────────

  attr :current_step, :map, required: true
  attr :step_number, :integer, required: true
  attr :total_steps, :integer, required: true
  attr :steps, :list, required: true

  # ── Render ────────────────────────────────────────────────────────────

  def tutorial_modal(assigns) do
    ~H"""
    <div
      id="tutorial-modal"
      phx-hook="TutorialHighlight"
      data-selector={@current_step.highlight_selector}
      class="fixed inset-0 z-[100] flex items-end justify-start pointer-events-none"
    >
      <!-- Dark Overlay - lighter to keep UI visible -->
      <div class="absolute inset-0 bg-black/50 pointer-events-auto" phx-click="hide_tutorial"></div>
      
    <!-- Tutorial Content - Bottom Left -->
      <div class="relative z-10 w-full max-w-md m-4 neo-panel p-0 border-2 border-[#ffaa00] shadow-[0_0_30px_rgba(255,170,0,0.3)] pointer-events-auto">
        <!-- Header -->
        <div class="p-4 border-b-2 border-[#2a2a35] bg-[#111118] flex items-center justify-between">
          <div class="flex items-center gap-3">
            <div class="w-10 h-10 bg-[#0a0a0f] border-2 border-[#ffaa00] flex items-center justify-center">
              <.step_icon icon={@current_step.icon} />
            </div>
            <div>
              <div class="text-xs font-mono text-gray-400 uppercase tracking-wider">
                MISSION BRIEFING // STEP {@step_number}/{@total_steps}
              </div>
              <h2 class="text-lg font-bold text-[#ffaa00] font-mono tracking-wide">
                {@current_step.title}
              </h2>
            </div>
          </div>
          <button
            phx-click="hide_tutorial"
            aria-label="Close tutorial"
            class="w-8 h-8 flex items-center justify-center text-gray-500 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-[#2a2a35] hover:border-[#ff4444] transition-colors"
          >
            X
          </button>
        </div>
        
    <!-- Body -->
        <div class="p-6 bg-[#0a0a0f]">
          <div class="min-h-[120px]">
            <p class="text-gray-300 font-mono text-sm leading-relaxed whitespace-pre-line">
              {@current_step.description}
            </p>
          </div>
          
    <!-- Progress Dots -->
          <div class="flex items-center justify-center gap-2 mt-6 pt-6 border-t border-[#2a2a35]">
            <button
              :for={step <- @steps}
              :key={step.id}
              phx-click="tutorial_goto"
              phx-value-step={step.id}
              aria-label={"Go to tutorial step #{step.id}"}
              class={"w-3 h-3 border transition-all duration-200 " <>
                cond do
                  step.id == @step_number -> "bg-[#ffaa00] border-[#ffaa00] scale-125"
                  step.id < @step_number -> "bg-[#00ff88] border-[#00ff88]"
                  true -> "bg-[#2a2a35] border-[#2a2a35] hover:border-[#ffaa00]/50"
                end}
            >
            </button>
          </div>
        </div>
        
    <!-- Footer Navigation -->
        <div class="p-4 border-t-2 border-[#2a2a35] bg-[#111118] flex items-center justify-between">
          <button
            phx-click="tutorial_prev"
            class={"neo-btn px-4 py-2 font-mono text-sm uppercase tracking-wider rounded-none " <>
              if(@step_number > 1,
                do: "bg-[#2a2a35]/50 text-gray-400 border-[#2a2a35] hover:border-[#00ffff] hover:text-[#00ffff]",
                else: "opacity-30 cursor-not-allowed bg-[#2a2a35]/50 text-gray-600 border-[#2a2a35]")}
            disabled={@step_number <= 1}
          >
            [&lt;] BACK
          </button>

          <button
            phx-click="hide_tutorial"
            class="neo-btn px-4 py-2 bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] font-mono text-sm uppercase tracking-wider rounded-none"
          >
            SKIP TUTORIAL
          </button>

          <%= if @step_number >= @total_steps do %>
            <button
              phx-click="tutorial_complete"
              class="neo-btn px-4 py-2 bg-[#00ff88]/10 text-[#00ff88] border-[#00ff88] font-mono text-sm uppercase tracking-wider rounded-none"
            >
              COMPLETE [X]
            </button>
          <% else %>
            <button
              phx-click="tutorial_next"
              class="neo-btn px-4 py-2 bg-[#ffaa00]/10 text-[#ffaa00] border-[#ffaa00] font-mono text-sm uppercase tracking-wider rounded-none"
            >
              NEXT [&gt;]
            </button>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  # ── Step Icon ────────────────────────────────────────────────────────

  attr :icon, :string, required: true

  defp step_icon(%{icon: "terminal"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M8 9l3 3-3 3m5 0h3M5 20h14a2 2 0 002-2V6a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "chart"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "bolt"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path stroke-linecap="square" stroke-width="2" d="M13 10V3L4 14h7v7l9-11h-7z" />
    </svg>
    """
  end

  defp step_icon(%{icon: "gear"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z"
      />
      <path stroke-linecap="square" stroke-width="2" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" />
    </svg>
    """
  end

  defp step_icon(%{icon: "grid"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M4 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2V6zM14 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2V6zM4 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2v-2zM14 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2v-2z"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "sliders"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M12 6V4m0 2a2 2 0 100 4m0-4a2 2 0 110 4m-6 8a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4m6 6v10m6-2a2 2 0 100-4m0 4a2 2 0 110-4m0 4v2m0-6V4"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "broadcast"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M8.111 16.404a5.5 5.5 0 017.778 0M12 20h.01m-7.08-7.071c3.904-3.905 10.236-3.905 14.141 0M1.394 9.393c5.857-5.857 15.355-5.857 21.213 0"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "output"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "lightbulb"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#ffaa00]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M9.663 17h4.673M12 3v1m6.364 1.636l-.707.707M21 12h-1M4 12H3m3.343-5.657l-.707-.707m2.828 9.9a5 5 0 117.072 0l-.548.547A3.374 3.374 0 0014 18.469V19a2 2 0 11-4 0v-.531c0-.895-.356-1.754-.988-2.386l-.548-.547z"
      />
    </svg>
    """
  end

  defp step_icon(%{icon: "check"} = assigns) do
    ~H"""
    <svg class="w-5 h-5 text-[#00ff88]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
      <path
        stroke-linecap="square"
        stroke-width="2"
        d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"
      />
    </svg>
    """
  end

  defp step_icon(assigns) do
    ~H"""
    <div class="w-3 h-3 bg-[#ffaa00]"></div>
    """
  end
end
