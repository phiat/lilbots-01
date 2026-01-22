defmodule Lilbots.Fleet do
  @moduledoc """
  Fleet management module for Lilbots.
  Handles fleet-wide prompts and agent grouping.

  Prompt stacking order: Fleet -> Group -> Agent
  """

  @default_groups ["Team A", "Team B", "Debaters", "Analysts", "Researchers"]

  @doc """
  Returns the default fleet configuration.
  """
  def default_config do
    %{
      fleet_prompt: "",
      fleet_prompt_enabled: false,
      groups: %{},  # group_name => %{prompt: "", enabled: true}
      agent_groups: %{}  # agent_id => group_name
    }
  end

  @doc """
  Returns the list of available group names.
  """
  def available_groups, do: @default_groups

  @doc """
  Adds a new group to the configuration.
  """
  def add_group(config, group_name) do
    groups = Map.put_new(config.groups, group_name, %{prompt: "", enabled: true})
    %{config | groups: groups}
  end

  @doc """
  Updates a group's prompt.
  """
  def update_group_prompt(config, group_name, prompt) do
    groups = Map.update(config.groups, group_name, %{prompt: prompt, enabled: true}, fn group ->
      %{group | prompt: prompt}
    end)
    %{config | groups: groups}
  end

  @doc """
  Toggles a group's enabled state.
  """
  def toggle_group(config, group_name) do
    groups = Map.update(config.groups, group_name, %{prompt: "", enabled: true}, fn group ->
      %{group | enabled: !group.enabled}
    end)
    %{config | groups: groups}
  end

  @doc """
  Assigns an agent to a group. Use nil to unassign.
  """
  def assign_agent_to_group(config, agent_id, group_name) do
    agent_groups = if group_name do
      Map.put(config.agent_groups, agent_id, group_name)
    else
      Map.delete(config.agent_groups, agent_id)
    end
    %{config | agent_groups: agent_groups}
  end

  @doc """
  Gets the group an agent belongs to, or nil if unassigned.
  """
  def get_agent_group(config, agent_id) do
    Map.get(config.agent_groups, agent_id)
  end

  @doc """
  Builds the prompt prefix for an agent based on fleet and group settings.
  Returns the combined prefix string to prepend to messages or system prompts.
  """
  def build_prompt_prefix(config, agent_id) do
    parts = []

    # Add fleet prompt if enabled
    parts = if config.fleet_prompt_enabled and config.fleet_prompt != "" do
      parts ++ [config.fleet_prompt]
    else
      parts
    end

    # Add group prompt if agent is in a group and group is enabled
    parts = case Map.get(config.agent_groups, agent_id) do
      nil -> parts
      group_name ->
        case Map.get(config.groups, group_name) do
          nil -> parts
          %{prompt: prompt, enabled: true} when prompt != "" ->
            parts ++ [prompt]
          _ -> parts
        end
    end

    case parts do
      [] -> nil
      _ -> Enum.join(parts, "\n\n")
    end
  end

  @doc """
  Updates the fleet prompt.
  """
  def update_fleet_prompt(config, prompt) do
    %{config | fleet_prompt: prompt}
  end

  @doc """
  Toggles the fleet prompt enabled state.
  """
  def toggle_fleet_prompt(config) do
    %{config | fleet_prompt_enabled: !config.fleet_prompt_enabled}
  end

  @doc """
  Gets all agents in a specific group.
  """
  def agents_in_group(config, group_name) do
    config.agent_groups
    |> Enum.filter(fn {_id, g} -> g == group_name end)
    |> Enum.map(fn {id, _} -> id end)
  end

  @doc """
  Gets groups that have at least one agent assigned.
  """
  def active_groups(config) do
    config.agent_groups
    |> Map.values()
    |> Enum.uniq()
  end
end
