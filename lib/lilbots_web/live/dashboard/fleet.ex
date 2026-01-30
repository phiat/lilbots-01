defmodule LilbotsWeb.DashboardLive.FleetHandlers do
  @moduledoc false

  import Phoenix.Component, only: [assign: 3]

  alias Lilbots.{Agent, Fleet}

  def handle_event("update_fleet_prompt", %{"fleet_prompt" => prompt}, socket) do
    fleet_config = Fleet.update_fleet_prompt(socket.assigns.fleet_config, prompt)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("toggle_fleet_prompt", _params, socket) do
    fleet_config = Fleet.toggle_fleet_prompt(socket.assigns.fleet_config)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("assign_agent_group", %{"agent-id" => agent_id, "group" => ""}, socket) do
    fleet_config = Fleet.assign_agent_to_group(socket.assigns.fleet_config, agent_id, nil)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("assign_agent_group", %{"agent-id" => agent_id, "group" => group}, socket) do
    fleet_config = Fleet.assign_agent_to_group(socket.assigns.fleet_config, agent_id, group)
    # Also ensure the group exists in config
    fleet_config = Fleet.add_group(fleet_config, group)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("update_group_prompt", %{"group" => group, "prompt" => prompt}, socket) do
    fleet_config = Fleet.update_group_prompt(socket.assigns.fleet_config, group, prompt)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  def handle_event("toggle_group", %{"group" => group}, socket) do
    fleet_config = Fleet.toggle_group(socket.assigns.fleet_config, group)
    {:noreply, assign(socket, :fleet_config, fleet_config)}
  end

  # Apply config from the selected agent to all other agents
  def handle_event("apply_to_all", %{"field" => field}, socket) do
    source = Enum.find(socket.assigns.agents, &(&1.id == socket.assigns.selected_agent))

    if source do
      {:noreply, broadcast_config_to_all(socket, field, source)}
    else
      {:noreply, socket}
    end
  end

  # ── Apply-to-all helpers ─────────────────────────────────────────────

  defp broadcast_config_to_all(socket, field, source) do
    targets = Enum.reject(socket.assigns.agents, &(&1.id == source.id))
    config = extract_config(field, source)

    # Apply non-group config to each target agent
    if config != %{} do
      Enum.each(targets, fn agent -> Agent.update_config(agent.id, config) end)
    end

    # Apply group assignment for "group" and "all" fields
    apply_group_to_all(socket, field, source, targets)
  end

  defp extract_config("model", source), do: %{model: source.model}
  defp extract_config("temperature", source), do: %{temperature: source.temperature}
  defp extract_config("system_prompt", source), do: %{system_prompt: source.system_prompt}
  defp extract_config("tools_enabled", source), do: %{tools_enabled: source.tools_enabled}

  defp extract_config("web_search_enabled", source),
    do: %{web_search_enabled: source.web_search_enabled}

  defp extract_config("web_search_max_uses", source),
    do: %{web_search_max_uses: source.web_search_max_uses}

  defp extract_config("tool_config", source) do
    %{
      tools_enabled: source.tools_enabled,
      web_search_enabled: source.web_search_enabled,
      web_search_max_uses: source.web_search_max_uses
    }
  end

  defp extract_config("all", source) do
    %{
      model: source.model,
      temperature: source.temperature,
      system_prompt: source.system_prompt,
      tools_enabled: source.tools_enabled,
      web_search_enabled: source.web_search_enabled,
      web_search_max_uses: source.web_search_max_uses
    }
  end

  defp extract_config("group", _source), do: %{}
  defp extract_config(_unknown, _source), do: %{}

  defp apply_group_to_all(socket, field, source, targets)
       when field in ["group", "all"] do
    source_group = Fleet.get_agent_group(socket.assigns.fleet_config, source.id)

    fleet_config =
      Enum.reduce(targets, socket.assigns.fleet_config, fn agent, fc ->
        Fleet.assign_agent_to_group(fc, agent.id, source_group)
      end)

    assign(socket, :fleet_config, fleet_config)
  end

  defp apply_group_to_all(socket, _field, _source, _targets), do: socket
end
