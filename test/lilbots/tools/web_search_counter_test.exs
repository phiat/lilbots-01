defmodule Lilbots.Tools.WebSearchCounterTest do
  @moduledoc """
  Tests for web search counter functionality in WebSearchRateLimiter.
  """

  use ExUnit.Case, async: false

  alias Lilbots.CostTracker
  alias Lilbots.Tools.WebSearchRateLimiter

  describe "get_search_count/0" do
    test "returns 0 initially after reset" do
      WebSearchRateLimiter.reset_count()
      assert WebSearchRateLimiter.get_search_count() == 0
    end
  end

  describe "reset_count/0" do
    test "resets the counter to 0" do
      # Manually increment the counter via ETS to simulate searches
      :ets.update_counter(:lilbots_web_search_stats, :count, 5)

      assert WebSearchRateLimiter.get_search_count() > 0

      WebSearchRateLimiter.reset_count()

      assert WebSearchRateLimiter.get_search_count() == 0
    end
  end

  describe "CostTracker.reset/0 integration" do
    test "resets web search counter when cost tracker is reset" do
      # Increment the counter manually
      :ets.update_counter(:lilbots_web_search_stats, :count, 3)

      assert WebSearchRateLimiter.get_search_count() > 0

      CostTracker.reset()

      assert WebSearchRateLimiter.get_search_count() == 0
    end
  end
end
