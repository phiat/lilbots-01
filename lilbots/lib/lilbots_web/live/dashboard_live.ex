defmodule LilbotsWeb.DashboardLive do
  use LilbotsWeb, :live_view

  alias Lilbots.{Agent, AgentSupervisor, Orchestrator}

  @max_agents 10

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lilbots.PubSub, "agents")
    end

    agents = load_agents()

    {:ok,
     socket
     |> assign(:agents, agents)
     |> assign(:step_message, "")
     |> assign(:step_results, %{})
     |> assign(:stepping, false)
     |> assign(:selected_agent, nil)
     |> assign(:show_new_agent_form, false)
     |> assign(:new_agent, default_agent_config())
     |> assign(:sidebar_open, false)
     |> assign(:connected_at, DateTime.utc_now())}
  end

  @impl true
  def handle_event("spawn_agent", _params, socket) do
    if length(socket.assigns.agents) < @max_agents do
      {:ok, _pid, _id} = AgentSupervisor.spawn_agent()
      {:noreply, socket}
    else
      {:noreply, put_flash(socket, :error, "Maximum #{@max_agents} agents allowed")}
    end
  end

  def handle_event("show_new_form", _params, socket) do
    {:noreply, assign(socket, :show_new_agent_form, true)}
  end

  def handle_event("hide_new_form", _params, socket) do
    {:noreply, assign(socket, show_new_agent_form: false, new_agent: default_agent_config())}
  end

  def handle_event("update_new_agent", %{"agent" => params}, socket) do
    new_agent = %{
      name: params["name"] || "",
      model: params["model"] || "groq/compound-mini",
      system_prompt: params["system_prompt"] || "",
      temperature: parse_float(params["temperature"], 0.7)
    }
    {:noreply, assign(socket, :new_agent, new_agent)}
  end

  def handle_event("create_agent", _params, socket) do
    config = socket.assigns.new_agent
    if length(socket.assigns.agents) < @max_agents do
      name = if config.name == "", do: nil, else: config.name
      {:ok, _pid, _id} = AgentSupervisor.spawn_agent(%{
        name: name,
        model: config.model,
        system_prompt: config.system_prompt,
        temperature: config.temperature
      })
      {:noreply, assign(socket, show_new_agent_form: false, new_agent: default_agent_config())}
    else
      {:noreply, put_flash(socket, :error, "Maximum #{@max_agents} agents allowed")}
    end
  end

  def handle_event("remove_agent", %{"id" => id}, socket) do
    AgentSupervisor.stop_agent(id)
    {:noreply, socket}
  end

  def handle_event("clear_all", _params, socket) do
    AgentSupervisor.stop_all()
    {:noreply, assign(socket, agents: [], step_results: %{})}
  end

  def handle_event("select_agent", %{"id" => id}, socket) do
    {:noreply, assign(socket, selected_agent: id, sidebar_open: true)}
  end

  def handle_event("deselect_agent", _params, socket) do
    {:noreply, assign(socket, :selected_agent, nil)}
  end

  def handle_event("toggle_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, !socket.assigns.sidebar_open)}
  end

  def handle_event("close_sidebar", _params, socket) do
    {:noreply, assign(socket, :sidebar_open, false)}
  end

  def handle_event("update_agent", %{"agent" => params}, socket) do
    id = socket.assigns.selected_agent
    if id do
      Agent.update_config(id, %{
        name: params["name"],
        model: params["model"],
        system_prompt: params["system_prompt"],
        temperature: parse_float(params["temperature"], 0.7)
      })
    end
    {:noreply, socket}
  end

  def handle_event("update_step_message", %{"message" => message}, socket) do
    {:noreply, assign(socket, :step_message, message)}
  end

  def handle_event("run_step", _params, socket) do
    message = socket.assigns.step_message
    if message != "" and not socket.assigns.stepping do
      send(self(), {:run_step, message})
      {:noreply, assign(socket, stepping: true, step_results: %{})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("clear_history", %{"id" => id}, socket) do
    Agent.clear_history(id)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:run_step, message}, socket) do
    results = Orchestrator.step(message)
    {:noreply, assign(socket, step_results: results, stepping: false)}
  end

  def handle_info({:agent_created, _agent}, socket) do
    agents = load_agents()
    {:noreply, assign(socket, :agents, agents)}
  end

  def handle_info({:agent_updated, _agent}, socket) do
    agents = load_agents()
    {:noreply, assign(socket, :agents, agents)}
  end

  def handle_info({:agent_removed, _id}, socket) do
    agents = load_agents()
    selected = if socket.assigns.selected_agent in Enum.map(agents, & &1.id) do
      socket.assigns.selected_agent
    else
      nil
    end
    {:noreply, assign(socket, agents: agents, selected_agent: selected)}
  end

  def handle_info({:agent_responded, _agent}, socket) do
    agents = load_agents()
    {:noreply, assign(socket, :agents, agents)}
  end

  def handle_info({:agent_status, _id, _status}, socket) do
    agents = load_agents()
    {:noreply, assign(socket, :agents, agents)}
  end

  def handle_info({:agent_error, _id, _reason}, socket) do
    agents = load_agents()
    {:noreply, assign(socket, :agents, agents)}
  end

  defp load_agents do
    AgentSupervisor.list_agents()
    |> Enum.map(&Agent.get_state/1)
    |> Enum.filter(&is_map/1)
    |> Enum.sort_by(& &1.created_at)
  end

  defp default_agent_config do
    %{name: "", model: "groq/compound-mini", system_prompt: "", temperature: 0.7}
  end

  defp parse_float(str, default) do
    case Float.parse(str || "") do
      {f, _} -> f
      :error -> default
    end
  end

  defp status_color(:idle), do: "bg-[#00ff88]"
  defp status_color(:thinking), do: "bg-[#ffaa00] led-blink"
  defp status_color(:responding), do: "bg-[#00ffff]"
  defp status_color(:error), do: "bg-[#ff4444]"
  defp status_color(_), do: "bg-gray-500"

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

  defp truncate_id(id) when is_binary(id) do
    String.slice(id, 0..7)
  end
  defp truncate_id(_), do: "--------"

  defp format_timestamp(nil), do: "--:--:--"
  defp format_timestamp(dt) do
    Calendar.strftime(dt, "%H:%M:%S")
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-[#0a0a0f] text-gray-100 scanlines grid-pattern data-stream neo-scrollbar">
      <!-- Header Bar -->
      <header class="sticky top-0 z-40 bg-[#0a0a0f]/95 backdrop-blur border-b-2 border-[#2a2a35] px-4 py-3 md:px-6">
        <div class="max-w-7xl mx-auto flex items-center justify-between">
          <div class="flex items-center gap-4">
            <!-- Logo / Title -->
            <div class="flex items-center gap-3">
              <div class="w-10 h-10 bg-[#111118] border-2 border-[#00ffff] flex items-center justify-center">
                <div class="w-4 h-4 bg-[#00ffff] animate-pulse"></div>
              </div>
              <div>
                <h1 class="text-xl md:text-2xl font-bold tracking-tight gradient-text terminal-flicker">
                  LILBOTS
                </h1>
                <p class="text-xs text-gray-500 font-mono tracking-wider hidden sm:block">
                  MULTI-AGENT CONTROL SYSTEM v1.0
                </p>
              </div>
            </div>
          </div>

          <!-- Connection Status -->
          <div class="flex items-center gap-4">
            <div class="hidden md:flex items-center gap-2 text-xs font-mono text-gray-500">
              <div class="w-2 h-2 rounded-full bg-[#00ff88] connection-pulse"></div>
              <span>CONNECTED</span>
              <span class="text-gray-600">|</span>
              <span><%= format_timestamp(@connected_at) %> UTC</span>
            </div>

            <!-- Mobile sidebar toggle -->
            <button
              phx-click="toggle_sidebar"
              class="lg:hidden neo-btn px-3 py-2 bg-[#111118] text-[#00ffff] border-[#00ffff] rounded"
            >
              <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="square" stroke-width="2" d="M4 6h16M4 12h16M4 18h16" />
              </svg>
            </button>
          </div>
        </div>
      </header>

      <div class="max-w-7xl mx-auto px-4 py-6 md:px-6">
        <!-- System Status Bar -->
        <div class="mb-6 p-4 neo-panel rounded-none flex flex-wrap items-center justify-between gap-4">
          <div class="flex items-center gap-6 flex-wrap">
            <!-- Agent Count -->
            <div class="flex items-center gap-3">
              <div class="text-xs font-mono text-gray-500 uppercase tracking-wider">Units Online</div>
              <div class="flex items-center gap-1">
                <%= for i <- 1..@max_agents do %>
                  <div class={"w-3 h-6 border border-[#2a2a35] " <>
                    if(i <= length(@agents), do: "bg-[#00ffff]", else: "bg-[#111118]")}></div>
                <% end %>
              </div>
              <span class="font-mono text-[#00ffff] text-lg">
                <%= String.pad_leading(Integer.to_string(length(@agents)), 2, "0") %>/<%= @max_agents %>
              </span>
            </div>

            <!-- Status Summary -->
            <div class="hidden md:flex items-center gap-4 text-xs font-mono">
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#00ff88]"></div>
                <span class="text-gray-400">IDLE:</span>
                <span class="text-[#00ff88]"><%= Enum.count(@agents, & &1.status == :idle) %></span>
              </div>
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#ffaa00]"></div>
                <span class="text-gray-400">PROC:</span>
                <span class="text-[#ffaa00]"><%= Enum.count(@agents, & &1.status == :thinking) %></span>
              </div>
              <div class="flex items-center gap-2">
                <div class="w-2 h-2 bg-[#ff4444]"></div>
                <span class="text-gray-400">ERR:</span>
                <span class="text-[#ff4444]"><%= Enum.count(@agents, & &1.status == :error) %></span>
              </div>
            </div>
          </div>

          <!-- Control Buttons -->
          <div class="flex gap-2 flex-wrap">
            <button
              phx-click="spawn_agent"
              class="neo-btn px-4 py-2 bg-[#00ffff]/10 text-[#00ffff] border-[#00ffff] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={length(@agents) >= 10}
            >
              [+] QUICK SPAWN
            </button>
            <button
              phx-click="show_new_form"
              class="neo-btn px-4 py-2 bg-[#aa66ff]/10 text-[#aa66ff] border-[#aa66ff] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={length(@agents) >= 10}
            >
              [+] CONFIG NEW
            </button>
            <button
              phx-click="clear_all"
              class="neo-btn px-4 py-2 bg-[#ff4444]/10 text-[#ff4444] border-[#ff4444] font-mono text-sm uppercase tracking-wider rounded-none touch-target disabled:opacity-50 disabled:cursor-not-allowed"
              disabled={@agents == []}
            >
              [X] PURGE ALL
            </button>
          </div>
        </div>

        <!-- New Agent Form Modal -->
        <%= if @show_new_agent_form do %>
          <div class="fixed inset-0 bg-black/70 modal-backdrop flex items-center justify-center z-50 p-4">
            <div class="neo-panel w-full max-w-lg p-6 corner-brackets">
              <div class="flex items-center justify-between mb-6">
                <h2 class="text-xl font-bold text-[#00ffff] font-mono uppercase tracking-wider">
                  // INITIALIZE NEW UNIT
                </h2>
                <button
                  phx-click="hide_new_form"
                  class="w-8 h-8 flex items-center justify-center text-gray-500 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-[#2a2a35] hover:border-[#ff4444] transition-colors"
                >
                  X
                </button>
              </div>
              <form phx-change="update_new_agent" phx-submit="create_agent">
                <div class="space-y-5">
                  <div>
                    <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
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
                    <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                      Model Architecture
                    </label>
                    <select
                      name="agent[model]"
                      class="neo-input w-full bg-[#0a0a0f] rounded-none px-4 py-3 text-gray-100 font-mono cursor-pointer"
                    >
                      <%= for model <- Lilbots.Agent.models() do %>
                        <option value={model} selected={model == @new_agent.model}><%= model %></option>
                      <% end %>
                    </select>
                  </div>
                  <div>
                    <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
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
                    <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                      Entropy Level: <span class="text-[#ffaa00]"><%= @new_agent.temperature %></span>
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
                      <div class="flex justify-between text-xs font-mono text-gray-600 mt-1">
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
        <% end %>

        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- Agent Grid -->
          <div class="lg:col-span-2 space-y-4">
            <div class="flex items-center justify-between">
              <h2 class="text-sm font-mono text-gray-500 uppercase tracking-wider flex items-center gap-2">
                <span class="w-2 h-2 bg-[#00ffff]"></span>
                ACTIVE UNITS
              </h2>
              <span class="text-xs font-mono text-gray-600">
                GRID VIEW // <%= length(@agents) %> LOADED
              </span>
            </div>

            <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
              <%= for agent <- @agents do %>
                <div
                  class={"neo-panel p-4 cursor-pointer transition-all duration-300 agent-card-enter " <>
                    if(@selected_agent == agent.id, do: "neo-panel-selected", else: "hover:border-[#00ffff]/50") <>
                    " " <> status_glow(agent.status)}
                  phx-click="select_agent"
                  phx-value-id={agent.id}
                >
                  <!-- Card Header -->
                  <div class="flex justify-between items-start mb-3">
                    <div class="flex-1 min-w-0">
                      <div class="flex items-center gap-2 mb-1">
                        <h3 class="font-bold text-lg text-gray-100 truncate"><%= agent.name %></h3>
                        <span class={"status-indicator w-2 h-2 rounded-full " <> status_color(agent.status)}></span>
                      </div>
                      <p class="text-xs font-mono text-[#00ffff]/70 truncate"><%= agent.model %></p>
                    </div>
                    <button
                      phx-click="remove_agent"
                      phx-value-id={agent.id}
                      class="w-8 h-8 flex items-center justify-center text-gray-600 hover:text-[#ff4444] hover:bg-[#ff4444]/10 border border-transparent hover:border-[#ff4444] transition-all touch-target"
                    >
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                      </svg>
                    </button>
                  </div>

                  <!-- Technical Details -->
                  <div class="mb-3 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                    <div class="grid grid-cols-2 gap-2 text-xs font-mono">
                      <div>
                        <span class="text-gray-600">ID:</span>
                        <span class="text-gray-400 ml-1"><%= truncate_id(agent.id) %></span>
                      </div>
                      <div>
                        <span class="text-gray-600">STATUS:</span>
                        <span class={"ml-1 " <>
                          case agent.status do
                            :idle -> "text-[#00ff88]"
                            :thinking -> "text-[#ffaa00]"
                            :responding -> "text-[#00ffff]"
                            :error -> "text-[#ff4444]"
                            _ -> "text-gray-500"
                          end}><%= status_label(agent.status) %></span>
                      </div>
                      <div>
                        <span class="text-gray-600">TEMP:</span>
                        <span class="text-gray-400 ml-1"><%= agent.temperature %></span>
                      </div>
                      <div>
                        <span class="text-gray-600">MSGS:</span>
                        <span class="text-gray-400 ml-1"><%= length(agent.messages || []) %></span>
                      </div>
                    </div>
                  </div>

                  <!-- Last Response Preview -->
                  <div class="min-h-[60px]">
                    <%= if agent.last_response do %>
                      <div class="text-sm text-gray-300 line-clamp-2 cascade-reveal">
                        <span class="text-[#00ffff] font-mono text-xs">&gt;</span>
                        <%= String.slice(agent.last_response, 0..100) %><%= if String.length(agent.last_response) > 100, do: "..." %>
                      </div>
                    <% else %>
                      <div class="text-sm text-gray-600 italic font-mono">
                        // Awaiting input...
                      </div>
                    <% end %>
                  </div>

                  <!-- Step Result -->
                  <%= if result = @step_results[agent.id] do %>
                    <div class="mt-3 p-3 bg-[#0a0a0f] border-l-2 cascade-reveal">
                      <%= case result do %>
                        <% {:ok, resp} -> %>
                          <div class="border-[#00ff88]">
                            <div class="text-xs font-mono text-[#00ff88] mb-1">OUTPUT:</div>
                            <span class="text-sm text-gray-300"><%= String.slice(resp, 0..150) %><%= if String.length(resp) > 150, do: "..." %></span>
                          </div>
                        <% {:error, err} -> %>
                          <div class="border-[#ff4444]">
                            <div class="text-xs font-mono text-[#ff4444] mb-1">ERROR:</div>
                            <span class="text-sm text-[#ff4444]"><%= inspect(err) %></span>
                          </div>
                      <% end %>
                    </div>
                  <% end %>
                </div>
              <% end %>

              <!-- Empty State -->
              <%= if @agents == [] do %>
                <div class="col-span-1 md:col-span-2 neo-panel p-12 text-center">
                  <div class="w-16 h-16 mx-auto mb-4 border-2 border-dashed border-[#2a2a35] flex items-center justify-center">
                    <div class="w-6 h-6 border-2 border-[#00ffff]/30"></div>
                  </div>
                  <p class="text-gray-500 font-mono mb-2">NO UNITS DEPLOYED</p>
                  <p class="text-xs text-gray-600 font-mono">
                    Initialize agents using [+] QUICK SPAWN or [+] CONFIG NEW
                  </p>
                </div>
              <% end %>
            </div>
          </div>

          <!-- Sidebar -->
          <div class={"lg:block space-y-6 " <>
            if(@sidebar_open, do: "fixed lg:relative inset-0 lg:inset-auto z-50 lg:z-auto bg-[#0a0a0f] lg:bg-transparent p-4 lg:p-0 overflow-y-auto", else: "hidden lg:block")}>

            <!-- Mobile close button -->
            <div class="lg:hidden flex justify-end mb-4">
              <button
                phx-click="close_sidebar"
                class="neo-btn px-4 py-2 bg-[#111118] text-gray-400 border-[#2a2a35]"
              >
                CLOSE [X]
              </button>
            </div>

            <!-- Agent Configuration -->
            <%= if @selected_agent do %>
              <% agent = Enum.find(@agents, & &1.id == @selected_agent) %>
              <%= if agent do %>
                <div class="neo-panel p-4 corner-brackets">
                  <div class="flex justify-between items-center mb-4">
                    <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2">
                      <span class="w-2 h-2 bg-[#00ffff]"></span>
                      UNIT CONFIG
                    </h2>
                    <button
                      phx-click="deselect_agent"
                      class="w-6 h-6 flex items-center justify-center text-gray-500 hover:text-white transition-colors"
                    >
                      <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path stroke-linecap="square" stroke-width="2" d="M6 18L18 6M6 6l12 12" />
                      </svg>
                    </button>
                  </div>

                  <!-- Agent ID Display -->
                  <div class="mb-4 p-2 bg-[#0a0a0f] border border-[#2a2a35]">
                    <div class="text-xs font-mono text-gray-600 mb-1">UNIT ID</div>
                    <div class="text-xs font-mono text-[#00ffff] break-all"><%= agent.id %></div>
                  </div>

                  <form phx-change="update_agent">
                    <div class="space-y-4">
                      <div>
                        <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                          Designation
                        </label>
                        <input
                          type="text"
                          name="agent[name]"
                          value={agent.name}
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm"
                        />
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                          Model
                        </label>
                        <select
                          name="agent[model]"
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm cursor-pointer"
                        >
                          <%= for model <- Lilbots.Agent.models() do %>
                            <option value={model} selected={model == agent.model}><%= model %></option>
                          <% end %>
                        </select>
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                          System Directive
                        </label>
                        <textarea
                          name="agent[system_prompt]"
                          rows="4"
                          class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm resize-none"
                        ><%= agent.system_prompt %></textarea>
                      </div>
                      <div>
                        <label class="block text-xs font-mono text-gray-500 uppercase tracking-wider mb-2">
                          Entropy: <span class="text-[#ffaa00]"><%= agent.temperature %></span>
                        </label>
                        <input
                          type="range"
                          name="agent[temperature]"
                          min="0"
                          max="2"
                          step="0.1"
                          value={agent.temperature}
                          class="w-full h-2 bg-[#2a2a35] rounded-none appearance-none cursor-pointer accent-[#00ffff]"
                        />
                      </div>
                      <button
                        type="button"
                        phx-click="clear_history"
                        phx-value-id={agent.id}
                        class="w-full text-left text-xs font-mono text-gray-500 hover:text-[#ff4444] transition-colors py-2 border-t border-[#2a2a35]"
                      >
                        [!] CLEAR MEMORY BUFFER
                      </button>
                    </div>
                  </form>
                </div>
              <% end %>
            <% end %>

            <!-- Step Execution Panel -->
            <div class="neo-panel p-4 corner-brackets">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2 mb-4">
                <span class="w-2 h-2 bg-[#00ffff]"></span>
                BROADCAST COMMAND
              </h2>
              <p class="text-xs text-gray-500 mb-4 font-mono">
                Transmit directive to all active units simultaneously.
              </p>
              <form phx-submit="run_step">
                <textarea
                  name="message"
                  phx-change="update_step_message"
                  value={@step_message}
                  rows="4"
                  placeholder="Enter command directive..."
                  class="neo-input w-full bg-[#0a0a0f] rounded-none px-3 py-2 text-gray-100 font-mono text-sm mb-4 resize-none placeholder:text-gray-600"
                  disabled={@stepping}
                ><%= @step_message %></textarea>

                <button
                  type="submit"
                  class={"neo-btn w-full px-4 py-3 font-mono uppercase tracking-wider rounded-none touch-target " <>
                    if(@stepping,
                      do: "bg-[#ffaa00]/10 text-[#ffaa00] border-[#ffaa00] cursor-wait",
                      else: "bg-[#00ff88]/10 text-[#00ff88] border-[#00ff88] disabled:opacity-50 disabled:cursor-not-allowed")}
                  disabled={@stepping or @step_message == "" or @agents == []}
                >
                  <%= if @stepping do %>
                    <span class="flex items-center justify-center gap-3">
                      <span class="tech-spinner"></span>
                      PROCESSING...
                    </span>
                  <% else %>
                    [>] EXECUTE STEP
                  <% end %>
                </button>
              </form>
            </div>

            <!-- System Diagnostics -->
            <div class="neo-panel p-4">
              <h2 class="text-sm font-mono text-[#00ffff] uppercase tracking-wider flex items-center gap-2 mb-4">
                <span class="w-2 h-2 bg-[#00ffff]"></span>
                DIAGNOSTICS
              </h2>
              <div class="space-y-3">
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-500">UNITS ACTIVE</span>
                  <span class="text-sm font-mono text-[#00ffff]"><%= length(@agents) %></span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-500">IDLE</span>
                  <span class="text-sm font-mono text-[#00ff88]"><%= Enum.count(@agents, & &1.status == :idle) %></span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-500">PROCESSING</span>
                  <span class="text-sm font-mono text-[#ffaa00]"><%= Enum.count(@agents, & &1.status == :thinking) %></span>
                </div>
                <div class="flex justify-between items-center py-2 border-b border-[#2a2a35]">
                  <span class="text-xs font-mono text-gray-500">ERRORS</span>
                  <span class="text-sm font-mono text-[#ff4444]"><%= Enum.count(@agents, & &1.status == :error) %></span>
                </div>
                <div class="flex justify-between items-center py-2">
                  <span class="text-xs font-mono text-gray-500">CAPACITY</span>
                  <div class="flex items-center gap-2">
                    <div class="w-24 h-2 bg-[#2a2a35]">
                      <div
                        class="h-full bg-[#00ffff] transition-all duration-300"
                        style={"width: #{length(@agents) / @max_agents * 100}%"}
                      ></div>
                    </div>
                    <span class="text-xs font-mono text-gray-400"><%= round(length(@agents) / @max_agents * 100) %>%</span>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>

        <!-- Footer -->
        <footer class="mt-12 py-4 border-t border-[#2a2a35] text-center">
          <p class="text-xs font-mono text-gray-600">
            LILBOTS CONTROL SYSTEM // PHOENIX LIVEVIEW // ELIXIR OTP
          </p>
        </footer>
      </div>
    </div>
    """
  end
end
