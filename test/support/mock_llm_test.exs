defmodule Lilbots.MockLLMTest do
  @moduledoc """
  Tests for MockLLM error injection functionality.
  """

  use ExUnit.Case, async: false

  alias Lilbots.MockLLM

  setup do
    # Handle case where MockLLM might already be started by other tests
    case MockLLM.start_link() do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> MockLLM.reset()
    end

    on_exit(fn ->
      # Only stop if process exists and we're the last test using it
      if Process.whereis(MockLLM) do
        try do
          MockLLM.stop()
        catch
          :exit, _ -> :ok
        end
      end
    end)

    :ok
  end

  describe "set_error/1" do
    test "returns error on next chat call" do
      MockLLM.set_error(:rate_limit_exceeded)

      result = MockLLM.chat("model", [%{role: "user", content: "hello"}])

      assert {:error, :rate_limit_exceeded} = result
    end

    test "clears error after returning it once" do
      MockLLM.set_error(:rate_limit_exceeded)

      # First call returns error
      assert {:error, :rate_limit_exceeded} =
               MockLLM.chat("model", [%{role: "user", content: "hello"}])

      # Second call succeeds
      assert {:ok, _, _} = MockLLM.chat("model", [%{role: "user", content: "hello"}])
    end

    test "works with various error atoms" do
      MockLLM.set_error(:timeout)
      assert {:error, :timeout} = MockLLM.chat("model", [])

      MockLLM.set_error(:connection_refused)
      assert {:error, :connection_refused} = MockLLM.chat("model", [])

      MockLLM.set_error(:invalid_api_key)
      assert {:error, :invalid_api_key} = MockLLM.chat("model", [])
    end

    test "works with string error reasons" do
      MockLLM.set_error("API quota exceeded")

      assert {:error, "API quota exceeded"} = MockLLM.chat("model", [])
    end

    test "works with tuple error reasons" do
      MockLLM.set_error({:http_error, 503})

      assert {:error, {:http_error, 503}} = MockLLM.chat("model", [])
    end
  end

  describe "set_error_after/2" do
    test "first n calls succeed, then error is returned" do
      MockLLM.set_error_after(2, :timeout)

      # First two calls succeed
      assert {:ok, _, _} = MockLLM.chat("model", [])
      assert {:ok, _, _} = MockLLM.chat("model", [])

      # Third call fails
      assert {:error, :timeout} = MockLLM.chat("model", [])
    end

    test "clears error_after state after returning error" do
      MockLLM.set_error_after(1, :timeout)

      # First call succeeds
      assert {:ok, _, _} = MockLLM.chat("model", [])

      # Second call fails
      assert {:error, :timeout} = MockLLM.chat("model", [])

      # Third call succeeds again
      assert {:ok, _, _} = MockLLM.chat("model", [])
    end

    test "set_error_after(0, reason) returns error on first call" do
      MockLLM.set_error_after(0, :immediate_failure)

      assert {:error, :immediate_failure} = MockLLM.chat("model", [])
    end

    test "call_count is still incremented on error" do
      MockLLM.set_error_after(1, :timeout)

      # success, count = 1
      MockLLM.chat("model", [])
      # error, count = 2
      MockLLM.chat("model", [])
      # success, count = 3
      MockLLM.chat("model", [])

      assert MockLLM.call_count() == 3
    end
  end

  describe "clear_error/0" do
    test "clears pending set_error" do
      MockLLM.set_error(:rate_limit_exceeded)
      MockLLM.clear_error()

      assert {:ok, _, _} = MockLLM.chat("model", [])
    end

    test "clears pending set_error_after" do
      MockLLM.set_error_after(1, :timeout)
      MockLLM.clear_error()

      # Both calls should succeed now
      assert {:ok, _, _} = MockLLM.chat("model", [])
      assert {:ok, _, _} = MockLLM.chat("model", [])
    end
  end

  describe "reset/0" do
    test "clears error state" do
      MockLLM.set_error(:rate_limit_exceeded)
      MockLLM.reset()

      assert {:ok, _, _} = MockLLM.chat("model", [])
    end

    test "clears error_after state" do
      MockLLM.set_error_after(1, :timeout)
      MockLLM.reset()

      # Both calls should succeed
      assert {:ok, _, _} = MockLLM.chat("model", [])
      assert {:ok, _, _} = MockLLM.chat("model", [])
    end

    test "resets call_count" do
      MockLLM.chat("model", [])
      MockLLM.chat("model", [])
      assert MockLLM.call_count() == 2

      MockLLM.reset()
      assert MockLLM.call_count() == 0
    end
  end

  describe "interaction with response configuration" do
    test "set_error takes precedence over set_response" do
      MockLLM.set_response("custom response")
      MockLLM.set_error(:rate_limit_exceeded)

      assert {:error, :rate_limit_exceeded} = MockLLM.chat("model", [])

      # After error clears, custom response is used
      assert {:ok, "custom response", _} = MockLLM.chat("model", [])
    end

    test "set_error takes precedence over set_response_fn" do
      MockLLM.set_response_fn(fn _, _, _ -> {:ok, "from function", MockLLM.default_metrics()} end)
      MockLLM.set_error(:api_error)

      assert {:error, :api_error} = MockLLM.chat("model", [])

      # After error clears, function is used
      assert {:ok, "from function", _} = MockLLM.chat("model", [])
    end
  end
end
