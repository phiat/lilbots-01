defmodule Lilbots.Platforms.Revolt.BridgeTest do
  @moduledoc """
  Tests for the Revolt bridge GenServer.

  Tests cover:
  - Enable/disable toggling
  - Status reporting
  - PubSub event handling when enabled and disabled
  """

  use ExUnit.Case, async: false

  @moduletag capture_log: true

  alias Lilbots.Platforms.Revolt.Bridge

  setup do
    # Ensure bridge is running (it may already be via the supervision tree)
    case GenServer.whereis(Bridge) do
      nil ->
        {:ok, _pid} = Bridge.start_link()

      _pid ->
        :ok
    end

    # Always disable and capture baseline count before each test
    Bridge.disable()
    baseline = Bridge.status().events_forwarded

    on_exit(fn ->
      try do
        if GenServer.whereis(Bridge), do: Bridge.disable()
      catch
        :exit, _ -> :ok
      end
    end)

    {:ok, baseline: baseline}
  end

  describe "enable/disable" do
    test "starts disabled (or is disabled by setup)" do
      status = Bridge.status()
      assert status.enabled == false
    end

    test "can be enabled" do
      assert :ok = Bridge.enable()
      status = Bridge.status()
      assert status.enabled == true
    end

    test "can be disabled after enabling" do
      Bridge.enable()
      assert :ok = Bridge.disable()
      status = Bridge.status()
      assert status.enabled == false
    end
  end

  describe "status/0" do
    test "returns expected fields" do
      status = Bridge.status()

      assert Map.has_key?(status, :enabled)
      assert Map.has_key?(status, :events_forwarded)
      assert Map.has_key?(status, :started_at)
      assert Map.has_key?(status, :channels)
      assert is_integer(status.events_forwarded)
      assert %DateTime{} = status.started_at
    end

    test "channels map includes expected keys" do
      status = Bridge.status()
      channels = status.channels

      assert Map.has_key?(channels, :agent_chat)
      assert Map.has_key?(channels, :bot_feed)
      assert Map.has_key?(channels, :commands)
      assert Map.has_key?(channels, :general)
    end
  end

  describe "PubSub event handling when disabled" do
    test "does not increment counter for agent_created when disabled", %{baseline: baseline} do
      fake_state = %{name: "TestBot", id: "t001", model: "test-model"}

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_created, fake_state}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline
    end

    test "does not increment counter for agent_removed when disabled", %{baseline: baseline} do
      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_removed, "t002"}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline
    end

    test "does not increment counter for agent_error when disabled", %{baseline: baseline} do
      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_error, "t003", :timeout}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline
    end
  end

  describe "PubSub event handling when enabled" do
    # Note: These tests verify the bridge increments its event counter when
    # enabled. The actual HTTP posts will fail (no Revolt server in test),
    # but the bridge handles errors gracefully via async tasks.

    test "counts agent_created events when enabled", %{baseline: baseline} do
      Bridge.enable()

      fake_state = %{name: "TestBot", id: "t010", model: "test-model"}

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_created, fake_state}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 1
    end

    test "counts agent_removed events when enabled", %{baseline: baseline} do
      Bridge.enable()

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_removed, "t011"}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 1
    end

    test "counts agent_error events when enabled", %{baseline: baseline} do
      Bridge.enable()

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_error, "t012", :some_error}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 1
    end

    test "counts agent_responded events when enabled", %{baseline: baseline} do
      Bridge.enable()

      fake_state = %{name: "TestBot", id: "t013", last_response: "Hello!"}

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:agent_responded, fake_state}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 1
    end

    test "counts message_sent events when enabled", %{baseline: baseline} do
      Bridge.enable()

      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:message_sent, "from001", "to001", "Test message"}
      )

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 1
    end

    test "accumulates event count across multiple events", %{baseline: baseline} do
      Bridge.enable()

      fake_state = %{name: "Bot", id: "t020", model: "test"}

      for _ <- 1..3 do
        Phoenix.PubSub.broadcast(
          Lilbots.PubSub,
          "agents",
          {:agent_created, fake_state}
        )

        Process.sleep(10)
      end

      Process.sleep(50)
      status = Bridge.status()
      assert status.events_forwarded == baseline + 3
    end
  end

  describe "unhandled messages" do
    test "ignores unknown PubSub events without crashing" do
      Phoenix.PubSub.broadcast(
        Lilbots.PubSub,
        "agents",
        {:unknown_event, "some_data"}
      )

      Process.sleep(50)

      # Bridge should still be alive
      assert is_map(Bridge.status())
    end
  end
end
