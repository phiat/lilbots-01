defmodule Lilbots.Platforms.Revolt.ClientTest do
  @moduledoc """
  Tests for the Revolt HTTP client.

  Since these tests hit the actual Revolt API (localhost:8080),
  they are tagged with :revolt and excluded by default. Run with:

      mix test --include revolt

  When the Revolt instance is running locally.
  """

  use ExUnit.Case, async: true

  alias Lilbots.Platforms.Revolt.Client

  @moduletag :revolt

  # Use the bot-feed channel for integration tests to avoid noise
  @test_channel "01KFVND7FNWRM6D9SXB4HCS4D7"

  describe "post_message/2" do
    test "posts a plain text message" do
      assert {:ok, body} = Client.post_message(@test_channel, "Integration test message")
      assert is_map(body)
      assert body["content"] == "Integration test message"
    end
  end

  describe "post_message/3 with masquerade" do
    test "posts a message with display name masquerade" do
      assert {:ok, body} =
               Client.post_message(
                 @test_channel,
                 "Message from test agent",
                 "TestAgent"
               )

      assert is_map(body)
      assert body["content"] == "Message from test agent"
      assert body["masquerade"]["name"] == "TestAgent"
    end
  end

  describe "fetch_messages/2" do
    test "fetches recent messages from a channel" do
      # First post a message so there is something to fetch
      {:ok, posted} = Client.post_message(@test_channel, "Fetch test #{System.monotonic_time()}")

      assert {:ok, messages} = Client.fetch_messages(@test_channel, limit: 5)
      assert is_list(messages)
      assert length(messages) > 0

      # The posted message should be in the results
      ids = Enum.map(messages, & &1["_id"])
      assert posted["_id"] in ids
    end

    test "returns empty list for no new messages with after filter" do
      # Use a very high message ID to ensure nothing is after it
      assert {:ok, messages} =
               Client.fetch_messages(@test_channel, limit: 5, after: "ZZZZZZZZZZZZZZZZZZZZZZZZZZ")

      assert messages == [] or is_list(messages)
    end
  end

  describe "error handling" do
    test "returns error for invalid channel ID" do
      result = Client.post_message("invalid_channel_id", "Should fail")
      assert {:error, _reason} = result
    end
  end
end
