defmodule LilbotsWeb.DashboardLive.Tutorial do
  @moduledoc false

  import Phoenix.Component, only: [assign: 2]

  @tutorial_steps [
    %{
      id: 1,
      title: "WELCOME TO LILBOTS CONTROL SYSTEM",
      description:
        "This is your command center for managing multiple AI agents. Each agent operates independently with its own model, personality, and conversation history. Let's walk through the key features of this control interface.",
      highlight_selector: nil,
      icon: "terminal"
    },
    %{
      id: 2,
      title: "SYSTEM STATUS BAR",
      description:
        "The status bar displays real-time information about your deployed units. Monitor active agent count, status breakdown (idle, processing, error), and system capacity at a glance.",
      highlight_selector: "[data-tutorial='status-bar']",
      icon: "chart"
    },
    %{
      id: 3,
      title: "QUICK SPAWN",
      description:
        "Deploy a new agent instantly with randomized parameters. Quick spawn creates a unit with default settings and an auto-generated designation. Ideal for rapid prototyping and testing.",
      highlight_selector: "[data-tutorial='quick-spawn']",
      icon: "bolt"
    },
    %{
      id: 4,
      title: "CONFIG NEW",
      description:
        "Create a fully customized agent. Choose from preset personality templates, select your preferred model architecture, set a custom system directive, and fine-tune the entropy (temperature) level.",
      highlight_selector: "[data-tutorial='config-new']",
      icon: "gear"
    },
    %{
      id: 5,
      title: "AGENT GRID",
      description:
        "Your deployed units appear here as interactive cards. Each card displays the agent's designation, model, status indicator, and a preview of their last response. Click any card to access its configuration panel.",
      highlight_selector: "[data-tutorial='agent-grid']",
      icon: "grid"
    },
    %{
      id: 6,
      title: "AGENT CONFIGURATION PANEL",
      description:
        "When you select an agent, this panel lets you modify its parameters in real-time. Update the designation, swap models, rewrite the system directive, adjust entropy levels, or clear the memory buffer.",
      highlight_selector: "[data-tutorial='config-panel']",
      icon: "sliders"
    },
    %{
      id: 7,
      title: "BROADCAST COMMAND",
      description:
        "Send a single message to ALL active agents simultaneously. Each agent will process the message independently based on its unique configuration. Results appear in the response panel below.",
      highlight_selector: "[data-tutorial='broadcast-panel']",
      icon: "broadcast"
    },
    %{
      id: 8,
      title: "RESULTS PANEL",
      description:
        "After executing a broadcast, all agent responses are collected here. Compare outputs side-by-side, view response times, and copy individual responses to your clipboard.",
      highlight_selector: "[data-tutorial='results-panel']",
      icon: "output"
    },
    %{
      id: 9,
      title: "TIPS AND BEST PRACTICES",
      description:
        "// Deploy diverse agents with different models and prompts for varied perspectives.\n// Use lower entropy (0.0-0.3) for factual tasks, higher (0.7-1.2) for creative output.\n// Clear memory buffers periodically to reset conversation context.\n// Monitor status indicators - amber means processing, red indicates errors.",
      highlight_selector: nil,
      icon: "lightbulb"
    },
    %{
      id: 10,
      title: "MISSION BRIEFING COMPLETE",
      description:
        "You're ready to command your AI fleet. Deploy agents, configure their parameters, and broadcast messages to see them respond in parallel. Click the [?] HELP button in the header anytime to revisit this guide. Good luck, operator.",
      highlight_selector: nil,
      icon: "check"
    }
  ]

  def steps, do: @tutorial_steps

  def default_assigns do
    %{show_tutorial: false, tutorial_step: 1, tutorial_steps: @tutorial_steps}
  end

  def handle_event("show_tutorial", _params, socket) do
    {:noreply, assign(socket, show_tutorial: true, tutorial_step: 1)}
  end

  def handle_event("hide_tutorial", _params, socket) do
    {:noreply, assign(socket, show_tutorial: false)}
  end

  def handle_event("tutorial_next", _params, socket) do
    total_steps = length(@tutorial_steps)
    current_step = socket.assigns.tutorial_step

    if current_step >= total_steps do
      {:noreply, assign(socket, show_tutorial: false)}
    else
      {:noreply, assign(socket, tutorial_step: current_step + 1)}
    end
  end

  def handle_event("tutorial_prev", _params, socket) do
    current_step = socket.assigns.tutorial_step

    if current_step > 1 do
      {:noreply, assign(socket, tutorial_step: current_step - 1)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tutorial_goto", %{"step" => step}, socket) do
    step_num = String.to_integer(step)
    total_steps = length(@tutorial_steps)

    if step_num >= 1 and step_num <= total_steps do
      {:noreply, assign(socket, tutorial_step: step_num)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("tutorial_complete", _params, socket) do
    {:noreply, assign(socket, show_tutorial: false)}
  end

  def get_current_tutorial_step(steps, step_num) do
    Enum.find(steps, fn s -> s.id == step_num end) || List.first(steps)
  end
end
