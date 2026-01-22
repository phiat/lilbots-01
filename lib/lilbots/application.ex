defmodule Lilbots.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      LilbotsWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:lilbots, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Lilbots.PubSub},
      # Agent Registry for named process lookup
      {Registry, keys: :unique, name: Lilbots.AgentRegistry},
      # Dynamic supervisor for agents
      Lilbots.AgentSupervisor,
      # Start to serve requests, typically the last entry
      LilbotsWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Lilbots.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    LilbotsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
