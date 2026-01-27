import Config

# Load .env file in dev/test environments
# In production, environment variables should be set by the deployment system
if config_env() in [:dev, :test] do
  case Dotenvy.source([".env"]) do
    {:ok, env} ->
      for {key, val} <- env, do: System.put_env(key, val)

    {:error, _} ->
      :ok
  end
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/lilbots start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :lilbots, LilbotsWeb.Endpoint, server: true
end

# Allow PORT env var to override port (useful for running tests on separate port)
port = String.to_integer(System.get_env("PORT") || "4000")
config :lilbots, LilbotsWeb.Endpoint, http: [port: port]

# Number of agents to spawn on startup (default: 4)
if agent_count = System.get_env("LILBOTS_AGENT_COUNT") do
  config :lilbots, :default_agent_count, String.to_integer(agent_count)
end

# Revolt chat bridge configuration from environment variables
revolt_enabled = System.get_env("REVOLT_ENABLED", "false") == "true"

if revolt_bot_token = System.get_env("REVOLT_BOT_TOKEN") do
  revolt_config = [
    enabled: revolt_enabled,
    bot_token: revolt_bot_token,
    api_url: System.get_env("REVOLT_API_URL", "http://localhost:8080/api"),
    bot_id: System.get_env("REVOLT_BOT_ID", "01KFVNDSF567D15NDT0PKH3TFF"),
    channels: %{
      general: "01KFVNCC573E6NK2X8Q2F1AP7K",
      agent_chat: "01KFVND7F7QC40Q52C2M0T1J39",
      bot_feed: "01KFVND7FNWRM6D9SXB4HCS4D7",
      commands: "01KFVND7G3EPDZFMPZ7P1FEEZ0",
      debates: "01KFVND7GGFAS90FYSEX5Y0M4F",
      trivia: "01KFVND7GY086H6B3D5DFEEP81"
    }
  ]

  config :lilbots, Lilbots.Platforms.Revolt, revolt_config
end

if config_env() == :prod do
  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :lilbots, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :lilbots, LilbotsWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :lilbots, LilbotsWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :lilbots, LilbotsWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
