import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :lilbots, LilbotsWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "/GVvk5NpERVpXXzrtl0tpY1JKtLF9zTMZjmzIr4ToJ340l+xSoOrDq0FbtV0CH2C",
  server: false

# Use mock LLM module for testing
config :lilbots, :llm_module, Lilbots.MockLLM

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Don't spawn default agents during tests — tests create their own
config :lilbots, :default_agent_count, 0

# Skip API key validation warnings in test env
config :lilbots, :skip_api_key_validation, true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
