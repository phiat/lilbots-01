defmodule LilbotsWeb.PageController do
  use LilbotsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
