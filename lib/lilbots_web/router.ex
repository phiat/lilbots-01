defmodule LilbotsWeb.Router do
  use LilbotsWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LilbotsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Health check (no pipeline needed)
  get "/health", LilbotsWeb.HealthController, :check

  scope "/", LilbotsWeb do
    pipe_through :browser

    live_session :default, on_mount: [] do
      live "/", DashboardLive, :index
      live "/meta", MetaPresetLive, :index
    end
  end

  if Mix.env() in [:dev] do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser
      live_dashboard "/dashboard", metrics: LilbotsWeb.Telemetry
    end
  end
end
