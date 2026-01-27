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

  ## Error Injection

      # Return an error on the next call
      Lilbots.MockLLM.set_error(:rate_limit_exceeded)
      {:error, :rate_limit_exceeded} = LLM.impl().chat(model, messages, opts)

      # Return an error after n successful calls
      Lilbots.MockLLM.set_error_after(2, :timeout)  # First 2 calls succeed, 3rd fails
  """

  @behaviour Lilbots.LLM.Behaviour

  use Agent

  @doc """
  Starts the MockLLM agent.
  """
  def start_link(_opts \\ []) do
    Agent.start_link(fn -> initial_state() end, name: __MODULE__)
  end

  defp initial_state do
    %{
      responses: [],
      response_fn: nil,
      call_count: 0,
      error: nil,
      error_after: nil
    }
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
    Agent.update(__MODULE__, fn _ -> initial_state() end)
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
  Sets an error to return on the next chat call.

  The error will be returned once, then cleared.

  ## Example

      MockLLM.set_error(:rate_limit_exceeded)
      {:error, :rate_limit_exceeded} = MockLLM.chat(model, messages, opts)
  """
  def set_error(error_reason) do
    Agent.update(__MODULE__, fn state ->
      %{state | error: error_reason, error_after: nil}
    end)
  end

  @doc """
  Sets an error to return after n successful calls.

  The first n calls will succeed normally, then the (n+1)th call will return the error.
  The error is returned once and then cleared.

  ## Example

      MockLLM.set_error_after(2, :timeout)
      # First 2 calls succeed
      {:ok, _, _} = MockLLM.chat(model, messages, opts)
      {:ok, _, _} = MockLLM.chat(model, messages, opts)
      # Third call fails
      {:error, :timeout} = MockLLM.chat(model, messages, opts)
  """
  def set_error_after(n, error_reason) when is_integer(n) and n >= 0 do
    Agent.update(__MODULE__, fn state ->
      %{state | error: nil, error_after: {n, error_reason}}
    end)
  end

  @doc """
  Clears any pending error state.
  """
  def clear_error do
    Agent.update(__MODULE__, fn state ->
      %{state | error: nil, error_after: nil}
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

  @doc """
  Simulates streaming by splitting the response into word-by-word tokens.

  Sends {:llm_stream_start, ref}, then {:llm_token, ref, word} per word,
  then {:llm_done, ref, full_text, metrics}.
  """
  @impl true
  def chat_stream(model, messages, opts, receiver_pid) do
    # Get the response that chat/3 would return
    case chat(model, messages, opts) do
      {:ok, response, metrics} ->
        stream_success(response, metrics, receiver_pid)

      {:error, reason} ->
        stream_error(reason, receiver_pid)
    end
  end

  defp stream_success(response, metrics, receiver_pid) do
    ref = make_ref()
    send(receiver_pid, {:llm_stream_start, ref})

    full_text = send_word_tokens(response, ref, receiver_pid)

    send(receiver_pid, {:llm_done, ref, full_text, metrics})
    :ok
  end

  defp stream_error(reason, receiver_pid) do
    ref = make_ref()
    send(receiver_pid, {:llm_stream_start, ref})
    send(receiver_pid, {:llm_error, ref, reason})
    :ok
  end

  defp send_word_tokens(response, ref, receiver_pid) do
    response
    |> String.split(" ")
    |> Enum.with_index()
    |> Enum.reduce("", fn {word, idx}, acc ->
      token = if idx == 0, do: word, else: " " <> word
      send(receiver_pid, {:llm_token, ref, token})
      acc <> token
    end)
  end

  @impl true
  def chat(model, messages, opts \\ []) do
    Agent.get_and_update(__MODULE__, fn state ->
      state = %{state | call_count: state.call_count + 1}

      # Check for error injection conditions first
      case check_error_condition(state) do
        {:error, reason, new_state} ->
          {{:error, reason}, new_state}

        {:ok, new_state} ->
          # No error, proceed with normal response generation
          generate_response(model, messages, opts, new_state)
      end
    end)
  end

  # Checks if an error should be returned based on current state.
  # Returns {:error, reason, new_state} if error should be returned,
  # or {:ok, state} to proceed with normal response.
  defp check_error_condition(state) do
    cond do
      # Immediate error set
      state.error != nil ->
        {:error, state.error, %{state | error: nil}}

      # Error after n calls
      state.error_after != nil ->
        {n, reason} = state.error_after

        if state.call_count > n do
          # Time to return the error (call_count already incremented)
          {:error, reason, %{state | error_after: nil}}
        else
          {:ok, state}
        end

      true ->
        {:ok, state}
    end
  end

  # Generates the appropriate response based on state configuration.
  defp generate_response(model, messages, opts, state) do
    result = build_response(model, messages, opts, state)
    normalize_response(result, state)
  end

  defp build_response(model, messages, opts, %{response_fn: fn_ref} = _state)
       when fn_ref != nil do
    fn_ref.(model, messages, opts)
  end

  defp build_response(_model, _messages, _opts, %{responses: []} = state) do
    {{:ok, "Mock LLM response", default_metrics()}, state}
  end

  defp build_response(_model, _messages, _opts, %{responses: responses} = state)
       when responses != [] do
    {response, remaining} = pop_response(responses)
    {{:ok, response, default_metrics()}, %{state | responses: remaining}}
  end

  defp build_response(_model, _messages, _opts, state) do
    {{:ok, "Mock LLM response", default_metrics()}, state}
  end

  defp pop_response([single]), do: {single, [single]}
  defp pop_response([first | rest]), do: {first, rest}

  defp normalize_response({{:ok, _, _} = ok_result, new_state}, _state),
    do: {ok_result, new_state}

  defp normalize_response({{:error, _} = error, new_state}, _state), do: {error, new_state}
  defp normalize_response({:ok, response, metrics}, state), do: {{:ok, response, metrics}, state}
  defp normalize_response({:error, reason}, state), do: {{:error, reason}, state}
end
