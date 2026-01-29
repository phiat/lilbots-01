defmodule Lilbots.LLM.BehaviourTest do
  use ExUnit.Case, async: true

  alias Lilbots.LLM.Behaviour

  describe "web_search_limit_reached?/2" do
    test "returns false when max_uses is 0" do
      refute Behaviour.web_search_limit_reached?([web_search_max_uses: 0], ["web_search"])
    end

    test "returns false when usage is below limit" do
      refute Behaviour.web_search_limit_reached?([web_search_max_uses: 3], ["web_search"])
    end

    test "returns true when usage equals limit" do
      tools_used = ["web_search", "web_search", "web_search"]
      assert Behaviour.web_search_limit_reached?([web_search_max_uses: 3], tools_used)
    end

    test "returns true when usage exceeds limit" do
      tools_used = ["web_search", "web_search", "web_search", "web_search"]
      assert Behaviour.web_search_limit_reached?([web_search_max_uses: 3], tools_used)
    end

    test "only counts web_search tool" do
      tools_used = ["calculator", "web_search", "dice"]
      refute Behaviour.web_search_limit_reached?([web_search_max_uses: 2], tools_used)
    end
  end

  describe "extract_tool_statuses/2" do
    test "extracts success status for normal results" do
      names = ["tool1", "tool2"]

      results = [
        %{content: "result 1"},
        %{content: "result 2"}
      ]

      assert Behaviour.extract_tool_statuses(names, results) == [
               {"tool1", :ok},
               {"tool2", :ok}
             ]
    end

    test "extracts error status for error results" do
      names = ["tool1", "tool2"]

      results = [
        %{content: "Error: Something failed"},
        %{content: "result 2"}
      ]

      assert Behaviour.extract_tool_statuses(names, results) == [
               {"tool1", :error},
               {"tool2", :ok}
             ]
    end

    test "handles string keys in results" do
      names = ["tool1"]
      results = [%{"content" => "Error: timeout"}]

      assert Behaviour.extract_tool_statuses(names, results) == [{"tool1", :error}]
    end

    test "handles missing content" do
      names = ["tool1"]
      results = [%{}]

      assert Behaviour.extract_tool_statuses(names, results) == [{"tool1", :ok}]
    end
  end

  describe "tools_to_disable/1" do
    test "returns empty list when no failures" do
      results = [{"tool1", :ok}, {"tool2", :ok}]
      assert Behaviour.tools_to_disable(results) == []
    end

    test "returns empty list for single failure" do
      results = [{"tool1", :error}]
      assert Behaviour.tools_to_disable(results) == []
    end

    test "returns tool with two consecutive failures" do
      results = [{"tool1", :error}, {"tool1", :error}]
      assert Behaviour.tools_to_disable(results) == ["tool1"]
    end

    test "returns tool with more than two consecutive failures" do
      results = [{"web_search", :error}, {"web_search", :error}, {"web_search", :error}]
      assert Behaviour.tools_to_disable(results) == ["web_search"]
    end

    test "does not count failures broken by success" do
      results = [
        {"tool1", :error},
        {"tool1", :ok},
        {"tool1", :error}
      ]

      assert Behaviour.tools_to_disable(results) == []
    end

    test "only counts trailing consecutive failures" do
      results = [
        {"tool1", :ok},
        {"tool1", :error},
        {"tool1", :error}
      ]

      assert Behaviour.tools_to_disable(results) == ["tool1"]
    end

    test "handles mixed tools correctly" do
      results = [
        {"tool1", :ok},
        {"tool2", :error},
        {"tool2", :error},
        {"tool1", :error}
      ]

      # tool2 has 2 consecutive failures at the end (before tool1's failure)
      # tool1 only has 1 failure
      assert Behaviour.tools_to_disable(results) == ["tool2"]
    end

    test "multiple tools can be disabled" do
      results = [
        {"tool1", :error},
        {"tool2", :error},
        {"tool1", :error},
        {"tool2", :error}
      ]

      disabled = Behaviour.tools_to_disable(results)
      assert "tool1" in disabled
      assert "tool2" in disabled
    end

    test "success after failures resets the count" do
      results = [
        {"tool1", :error},
        {"tool1", :error},
        {"tool1", :ok}
      ]

      assert Behaviour.tools_to_disable(results) == []
    end
  end
end
