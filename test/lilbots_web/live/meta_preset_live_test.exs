defmodule LilbotsWeb.MetaPresetLiveTest do
  use LilbotsWeb.LiveCase, async: false

  describe "mount" do
    test "renders preset list with known patterns", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/meta")

      assert html =~ "META PRESETS"
      assert html =~ "Debate"
      assert html =~ "Brainstorm"
    end

    test "shows select-a-pattern prompt when nothing selected", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/meta")

      assert html =~ "Select a pattern to begin"
    end
  end

  describe "select_preset" do
    test "shows role assignment form", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/meta")

      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      html = render(view)
      assert html =~ "ASSIGN ROLES"
      assert html =~ "Pro"
      assert html =~ "Con"
      assert html =~ "Moderator"
    end

    test "switching presets resets role assignments", %{conn: conn} do
      create_test_agent("mp_a1", name: "Alpha")

      {:ok, view, _html} = live(conn, "/meta")

      # Select debate
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      # Assign agent to pro role via form_change
      render_change(view, "form_change", %{"role_pro" => "mp_a1"})
      # Verify role assignment chip exists (remove button for that agent/role)
      assert has_element?(view, "[phx-click=remove_agent][phx-value-agent=mp_a1]")

      # Switch to brainstorm — assignments should reset
      view |> element("[phx-click=select_preset][phx-value-id=brainstorm]") |> render_click()

      assert render(view) =~ "ASSIGN ROLES"
      # Role assignment chip should be gone
      refute has_element?(view, "[phx-click=remove_agent][phx-value-agent=mp_a1]")
    end
  end

  describe "form_change" do
    test "assigns agent to role", %{conn: conn} do
      create_test_agent("fc_agent", name: "FormBot")

      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      render_change(view, "form_change", %{"role_pro" => "fc_agent"})

      assert render(view) =~ "FormBot"
    end

    test "updates topic", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      render_change(view, "form_change", %{"topic" => "Is AI sentient?"})

      assert render(view) =~ "Is AI sentient?"
    end
  end

  describe "remove_agent from role" do
    test "removes agent from role assignment", %{conn: conn} do
      create_test_agent("rm_mp_agent", name: "Removable")

      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      render_change(view, "form_change", %{"role_pro" => "rm_mp_agent"})
      # Verify role assignment chip exists
      assert has_element?(view, "[phx-click=remove_agent][phx-value-agent=rm_mp_agent]")

      render_click(view, "remove_agent", %{"role" => "pro", "agent" => "rm_mp_agent"})
      # Role assignment chip should be gone
      refute has_element?(view, "[phx-click=remove_agent][phx-value-agent=rm_mp_agent]")
    end
  end

  describe "start_session" do
    test "starts with valid assignments", %{conn: conn} do
      create_test_agent("ss_pro", name: "ProBot")
      create_test_agent("ss_con", name: "ConBot")
      create_test_agent("ss_mod", name: "ModBot")
      create_test_agent("ss_adj", name: "AdjBot")

      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      render_change(view, "form_change", %{"role_pro" => "ss_pro"})
      render_change(view, "form_change", %{"role_con" => "ss_con"})
      render_change(view, "form_change", %{"role_moderator" => "ss_mod"})
      render_change(view, "form_change", %{"role_adjudicator" => "ss_adj"})
      render_change(view, "form_change", %{"topic" => "Test topic"})

      render_click(view, "start_session", %{})
      Process.sleep(100)

      html = render(view)
      assert html =~ "STATUS"
      assert html =~ "PHASE"
    end

    test "start button disabled with incomplete roles", %{conn: conn} do
      create_test_agent("inc_pro", name: "OnlyPro")

      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      # Only assign one role — debate needs all 4
      render_change(view, "form_change", %{"role_pro" => "inc_pro"})

      html = render(view)
      # The start button should have the disabled attribute
      assert html =~ "cursor-not-allowed"
    end
  end

  describe "step" do
    test "advances session and produces results", %{conn: conn} do
      MockLLM.set_response_fn(fn _model, _messages, _opts ->
        {:ok, "Mock debate response", MockLLM.default_metrics()}
      end)

      create_test_agent("st_pro", name: "StepPro")
      create_test_agent("st_con", name: "StepCon")
      create_test_agent("st_mod", name: "StepMod")
      create_test_agent("st_adj", name: "StepAdj")

      {:ok, view, _html} = live(conn, "/meta")
      view |> element("[phx-click=select_preset][phx-value-id=debate]") |> render_click()

      render_change(view, "form_change", %{"role_pro" => "st_pro"})
      render_change(view, "form_change", %{"role_con" => "st_con"})
      render_change(view, "form_change", %{"role_moderator" => "st_mod"})
      render_change(view, "form_change", %{"role_adjudicator" => "st_adj"})
      render_change(view, "form_change", %{"topic" => "Step test"})

      render_click(view, "start_session", %{})
      Process.sleep(100)

      # Step forward
      render_click(view, "step", %{})
      # Wait for async :do_step
      Process.sleep(200)

      html = render(view)
      assert html =~ "responses"
    end
  end

  describe "result toggling" do
    test "toggle_result does not crash", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/meta")

      # Sending toggle_result when no session — should not crash
      render_click(view, "toggle_result", %{"idx" => "0"})
      assert render(view) =~ "META PRESETS"
    end

    test "expand_all and collapse_all do not crash", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/meta")

      render_click(view, "expand_all", %{})
      assert render(view) =~ "META PRESETS"

      render_click(view, "collapse_all", %{})
      assert render(view) =~ "META PRESETS"
    end
  end
end
