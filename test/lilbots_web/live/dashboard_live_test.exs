defmodule LilbotsWeb.DashboardLiveTest do
  use LilbotsWeb.LiveCase, async: false

  describe "mount" do
    test "renders dashboard with zero agents", %{conn: conn} do
      {:ok, view, html} = live(conn, "/")

      assert html =~ "LILBOTS"
      assert html =~ "NO UNITS DEPLOYED"
      assert has_element?(view, "h1", "LILBOTS")
    end

    test "renders with pre-existing agents", %{conn: conn} do
      create_test_agent("agent_1", name: "Alpha")
      create_test_agent("agent_2", name: "Bravo")

      {:ok, _view, html} = live(conn, "/")

      assert html =~ "Alpha"
      assert html =~ "Bravo"
      refute html =~ "NO UNITS DEPLOYED"
    end
  end

  describe "spawn_agent" do
    test "agent card appears after spawn", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=spawn_agent]") |> render_click()
      # PubSub propagation
      Process.sleep(50)

      html = render(view)
      assert html =~ "data-agent-id"
      refute html =~ "NO UNITS DEPLOYED"
    end
  end

  describe "new agent form" do
    test "show_new_form renders modal", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_new_form]") |> render_click()

      assert render(view) =~ "INITIALIZE NEW UNIT"
    end

    test "hide_new_form closes modal", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_new_form]") |> render_click()
      assert render(view) =~ "INITIALIZE NEW UNIT"

      view
      |> element("button[aria-label=\"Close new agent form\"]")
      |> render_click()

      refute render(view) =~ "INITIALIZE NEW UNIT"
    end

    test "create_agent creates agent and closes modal", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_new_form]") |> render_click()
      assert render(view) =~ "INITIALIZE NEW UNIT"

      # The form uses phx-submit="create_agent"
      view |> form("form[phx-submit=create_agent]") |> render_submit()
      Process.sleep(50)

      html = render(view)
      refute html =~ "INITIALIZE NEW UNIT"
      assert html =~ "data-agent-id"
    end
  end

  describe "remove_agent" do
    test "agent disappears after removal", %{conn: conn} do
      create_test_agent("rm_agent", name: "RemoveMe")

      {:ok, view, html} = live(conn, "/")
      assert html =~ "RemoveMe"

      view |> element("[phx-click=remove_agent][phx-value-id=rm_agent]") |> render_click()
      Process.sleep(50)

      refute render(view) =~ "RemoveMe"
    end
  end

  describe "clone_agent" do
    test "cloning creates new agent and selects it", %{conn: conn} do
      create_test_agent("clone_src", name: "Original")
      {:ok, view, _html} = live(conn, "/")

      # Select the agent to open config panel
      view |> element("[phx-click=select_agent][phx-value-id=clone_src]") |> render_click()
      assert render(view) =~ "UNIT CONFIG"

      # Clone the agent
      view |> element("[phx-click=clone_agent][phx-value-id=clone_src]") |> render_click()
      Process.sleep(50)

      html = render(view)
      # Should now have 2 agent cards
      assert length(Regex.scan(~r/data-agent-id/, html)) == 2
      # Config panel should still be open (auto-selected the clone)
      assert html =~ "UNIT CONFIG"
    end
  end

  describe "clear_all" do
    test "all agents removed", %{conn: conn} do
      create_test_agent("ca_1", name: "One")
      create_test_agent("ca_2", name: "Two")

      {:ok, view, html} = live(conn, "/")
      assert html =~ "One"
      assert html =~ "Two"

      view |> element("[phx-click=clear_all]") |> render_click()

      html = render(view)
      refute html =~ "data-agent-id"
      assert html =~ "NO UNITS DEPLOYED"
    end
  end

  describe "select/deselect" do
    test "config panel shows on select", %{conn: conn} do
      create_test_agent("sel_agent", name: "Selected")

      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=select_agent][phx-value-id=sel_agent]") |> render_click()

      assert render(view) =~ "UNIT CONFIG"
    end

    test "config panel hides on deselect", %{conn: conn} do
      create_test_agent("desel_agent", name: "Deselected")

      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=select_agent][phx-value-id=desel_agent]") |> render_click()
      assert render(view) =~ "UNIT CONFIG"

      view |> element("[phx-click=deselect_agent]") |> render_click()

      refute render(view) =~ "UNIT CONFIG"
    end
  end

  describe "tutorial" do
    test "show_tutorial renders tutorial modal", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()

      assert render(view) =~ "WELCOME TO LILBOTS CONTROL SYSTEM"
    end

    test "hide_tutorial closes modal", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()
      assert render(view) =~ "WELCOME TO LILBOTS CONTROL SYSTEM"

      view
      |> element("button[aria-label=\"Close tutorial\"]")
      |> render_click()

      refute render(view) =~ "WELCOME TO LILBOTS CONTROL SYSTEM"
    end

    test "tutorial_next advances to next step", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()
      assert render(view) =~ "WELCOME TO LILBOTS CONTROL SYSTEM"

      view |> element("[phx-click=tutorial_next]") |> render_click()
      assert render(view) =~ "SYSTEM STATUS BAR"
    end

    test "tutorial_prev goes back one step", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()
      view |> element("[phx-click=tutorial_next]") |> render_click()
      assert render(view) =~ "SYSTEM STATUS BAR"

      view |> element("[phx-click=tutorial_prev]") |> render_click()
      assert render(view) =~ "WELCOME TO LILBOTS CONTROL SYSTEM"
    end

    test "tutorial_goto jumps to specific step", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()

      # Jump to step 5 (AGENT GRID)
      render_click(view, "tutorial_goto", %{"step" => "5"})
      assert render(view) =~ "AGENT GRID"
    end

    test "tutorial_complete closes tutorial from last step", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("[phx-click=show_tutorial]") |> render_click()

      # Navigate to last step (10) via goto
      render_click(view, "tutorial_goto", %{"step" => "10"})
      assert render(view) =~ "MISSION BRIEFING COMPLETE"

      view |> element("[phx-click=tutorial_complete]") |> render_click()
      refute render(view) =~ "MISSION BRIEFING COMPLETE"
    end
  end

  describe "broadcast" do
    test "update_step_message stores text", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      render_change(view, "update_step_message", %{"message" => "hello world"})

      # The textarea should reflect the stored message
      html = render(view)
      assert html =~ "hello world"
    end

    test "run_step triggers stepping state", %{conn: conn} do
      create_test_agent("step_agent", name: "Stepper")

      {:ok, view, _html} = live(conn, "/")

      render_change(view, "update_step_message", %{"message" => "test broadcast"})
      render_submit(view, "run_step", %{})

      # Should be in stepping state
      Process.sleep(50)
      html = render(view)
      assert html =~ "PROCESSING" or html =~ "Streaming" or html =~ "Querying"
    end
  end

  describe "clear_results" do
    test "does not crash", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      # Fire the event directly — no results panel visible, but event should be safe
      render_click(view, "clear_results", %{})

      assert render(view) =~ "LILBOTS"
    end
  end

  describe "fleet config" do
    test "update_fleet_prompt stores prompt", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      render_change(view, "update_fleet_prompt", %{"fleet_prompt" => "Be concise."})

      assert render(view) =~ "Be concise."
    end
  end
end
