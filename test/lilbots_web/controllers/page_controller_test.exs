defmodule LilbotsWeb.PageControllerTest do
  use LilbotsWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "LILBOTS"
  end
end
