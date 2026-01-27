# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :lilbots,
  generators: [timestamp_type: :utc_datetime],
  max_tool_rounds: 10

# Configure the endpoint
config :lilbots, LilbotsWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: LilbotsWeb.ErrorHTML, json: LilbotsWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Lilbots.PubSub,
  live_view: [signing_salt: "U1VbmbCw"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  lilbots: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  lilbots: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Revolt chat bridge (defaults, overridden by runtime.exs env vars)
config :lilbots, Lilbots.Platforms.Revolt,
  enabled: false,
  api_url: "http://localhost:8080/api",
  bot_token: "",
  bot_id: "01KFVNDSF567D15NDT0PKH3TFF",
  channels: %{
    general: "01KFVNCC573E6NK2X8Q2F1AP7K",
    agent_chat: "01KFVND7F7QC40Q52C2M0T1J39",
    bot_feed: "01KFVND7FNWRM6D9SXB4HCS4D7",
    commands: "01KFVND7G3EPDZFMPZ7P1FEEZ0",
    debates: "01KFVND7GGFAS90FYSEX5Y0M4F",
    trivia: "01KFVND7GY086H6B3D5DFEEP81"
  }

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
