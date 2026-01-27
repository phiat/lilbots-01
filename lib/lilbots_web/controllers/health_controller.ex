defmodule LilbotsWeb.HealthController do
  use LilbotsWeb, :controller

  def check(conn, _params) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, "ok")
  end
end
