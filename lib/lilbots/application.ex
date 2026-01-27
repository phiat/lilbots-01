defmodule Lilbots.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  alias Lilbots.Tools.{ForbiddenWords, Memory, Timer}

  @impl true
  def start(_type, _args) do
    validate_groq_api_key()
    validate_anthropic_api_key()
    validate_gemini_api_key()
    validate_brave_search_key()

    children =
      [
        LilbotsWeb.Telemetry,
        {DNSCluster, query: Application.get_env(:lilbots, :dns_cluster_query) || :ignore},
        {Phoenix.PubSub, name: Lilbots.PubSub},
        # Agent Registry for named process lookup
        {Registry, keys: :unique, name: Lilbots.AgentRegistry},
        # MetaPreset session registry
        {Registry, keys: :unique, name: Lilbots.MetaPresetRegistry},
        # ETS table owner for tool modules (must start before agents)
        {Lilbots.Tools.TableOwner, []},
        # Rate limiter for Brave Search API (1 req/sec)
        {Lilbots.Tools.WebSearchRateLimiter, []},
        # Task supervisor for agent async work (prevents orphaned tasks)
        {Task.Supervisor, name: Lilbots.TaskSupervisor},
        # Dynamic supervisor for agents
        Lilbots.AgentSupervisor,
        # Cost tracking GenServer (subscribes to "agents" PubSub)
        Lilbots.CostTracker,
        # Start to serve requests, typically the last entry
        LilbotsWeb.Endpoint
      ] ++ revolt_children()

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Lilbots.Supervisor]
    result = Supervisor.start_link(children, opts)

    # Initialize ETS tables for tools not managed by TableOwner
    Memory.init()
    Timer.init()
    ForbiddenWords.init()

    # Spawn 4 default agents on startup
    spawn_default_agents()

    result
  end

  defp spawn_default_agents do
    count = Application.get_env(:lilbots, :default_agent_count, 4)

    for _ <- 1..count do
      Lilbots.AgentSupervisor.spawn_agent()
    end
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    LilbotsWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp validate_groq_api_key do
    case System.get_env("GROQ_API_KEY") do
      nil ->
        require Logger
        Logger.warning("GROQ_API_KEY environment variable is not set")

      "" ->
        require Logger
        Logger.warning("GROQ_API_KEY environment variable is empty")

      _key ->
        :ok
    end
  end

  defp validate_anthropic_api_key do
    case System.get_env("ANTHROPIC_API_KEY") do
      nil ->
        require Logger
        Logger.info("ANTHROPIC_API_KEY not set — Anthropic models will be unavailable")

      "" ->
        require Logger
        Logger.warning("ANTHROPIC_API_KEY environment variable is empty")

      _key ->
        :ok
    end
  end

  defp validate_gemini_api_key do
    case System.get_env("GEMINI_API_KEY") do
      nil ->
        require Logger
        Logger.info("GEMINI_API_KEY not set — Gemini models will be unavailable")

      "" ->
        require Logger
        Logger.warning("GEMINI_API_KEY environment variable is empty")

      _key ->
        :ok
    end
  end

  defp validate_brave_search_key do
    case System.get_env("BRAVE_SEARCH_API_KEY") do
      nil ->
        require Logger
        Logger.info("BRAVE_SEARCH_API_KEY not set — web_search tool will be unavailable")

      "" ->
        require Logger
        Logger.warning("BRAVE_SEARCH_API_KEY environment variable is empty")

      _key ->
        :ok
    end
  end

  # Conditionally start the Revolt bridge and listener when REVOLT_ENABLED=true
  # and a bot token is configured. The bridge always starts (but defaults to
  # disabled internally); the listener only starts when enabled so we don't
  # poll when the feature is off.
  defp revolt_children do
    config = Application.get_env(:lilbots, Lilbots.Platforms.Revolt, [])
    enabled = Keyword.get(config, :enabled, false)
    has_token = Keyword.get(config, :bot_token, "") != ""

    if has_token do
      require Logger
      Logger.info("Revolt bridge registered (enabled=#{enabled})")

      base = [Lilbots.Platforms.Revolt.Bridge]

      if enabled do
        base ++ [Lilbots.Platforms.Revolt.Listener]
      else
        base
      end
    else
      []
    end
  end
end
