defmodule LilbotsWeb.Helpers.StatusHelpers do
  @moduledoc """
  Shared status display helpers for agent components.
  """

  def status_color(:idle), do: "bg-[#00ff88]"
  def status_color(:thinking), do: "bg-[#ffaa00] led-blink"
  def status_color(:responding), do: "bg-[#00ffff]"
  def status_color(:error), do: "bg-[#ff4444]"
  def status_color(_), do: "bg-gray-500"
end
