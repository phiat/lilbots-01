defmodule Lilbots.MockLLM do
  @moduledoc """
  Mock LLM module for testing.

  Uses a process dictionary or Agent to store expected responses per-process,
  allowing tests to define what responses should be returned.

  ## Usage

      # In test setup
      Lilbots.MockLLM.start_link()
      Lilbots.MockLLM.set_response("This is a mock response")

      # Or set multiple responses to be returned in sequence
      Lilbots.MockLLM.set_responses([
        "First response",
        "Second response"
      ])

      # Or set responses based on a pattern matching function
      Lilbots.MockLLM.set_response_fn(fn _model, messages, _opts ->
        last_message = List.last(messages)
        {:ok, "Response to: \#{last_message.content}", default_metrics()}
      end)
  """

  @behaviour Lilbots.LLM.Behaviour

  use Agent

  @doc """
  Starts the MockLLM agent.
  """
  def start_link(_opts \\ []) do
    Agent.start_link(fn -> %{responses: [], response_fn: nil, call_count: 0} end, name: __MODULE__)
  end

  @doc """
  Stops the MockLLM agent.
  """
  def stop do
    if Process.whereis(__MODULE__) do
      Agent.stop(__MODULE__)
    end
  end

  @doc """
  Resets the mock state.
  """
  def reset do
    Agent.update(__MODULE__, fn _ -> %{responses: [], response_fn: nil, call_count: 0} end)
  end

  @doc """
  Sets a single response to be returned by all calls.
  """
  def set_response(response) when is_binary(response) do
    Agent.update(__MODULE__, fn state ->
      %{state | responses: [response], response_fn: nil}
    end)
  end

  @doc """
  Sets a list of responses to be returned in sequence.
  """
  def set_responses(responses) when is_list(responses) do
    Agent.update(__MODULE__, fn state ->
      %{state | responses: responses, response_fn: nil}
    end)
  end

  @doc """
  Sets a function to generate responses dynamically.

  The function receives (model, messages, opts) and should return
  {:ok, response, metrics} or {:error, reason}.
  """
  def set_response_fn(fun) when is_function(fun, 3) do
    Agent.update(__MODULE__, fn state ->
      %{state | response_fn: fun}
    end)
  end

  @doc """
  Gets the number of times chat was called.
  """
  def call_count do
    Agent.get(__MODULE__, fn state -> state.call_count end)
  end

  @doc """
  Returns default metrics for mock responses.
  """
  def default_metrics do
    %{
      provider: "mock",
      model: "mock-model",
      duration_ms: 100,
      prompt_tokens: 50,
      completion_tokens: 100,
      total_tokens: 150,
      tokens_per_second: 1000.0
    }
  end

  @impl true
  def chat(model, messages, opts \\ []) do
    Agent.get_and_update(__MODULE__, fn state ->
      state = %{state | call_count: state.call_count + 1}

      result =
        cond do
          state.response_fn != nil ->
            state.response_fn.(model, messages, opts)

          state.responses != [] ->
            # Pop first response, or keep using last one if only one left
            {response, remaining} =
              case state.responses do
                [single] -> {single, [single]}
                [first | rest] -> {first, rest}
                [] -> {"Mock response", []}
              end

            state = %{state | responses: remaining}
            {{:ok, response, default_metrics()}, state}

          true ->
            {{:ok, "Mock LLM response", default_metrics()}, state}
        end

      case result do
        {{:ok, _, _} = ok_result, new_state} -> {ok_result, new_state}
        {{:error, _} = error, new_state} -> {error, new_state}
        {:ok, response, metrics} -> {{:ok, response, metrics}, state}
        {:error, reason} -> {{:error, reason}, state}
      end
    end)
  end
end
