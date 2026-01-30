defmodule LilbotsWeb.DashboardLive.Streaming do
  @moduledoc false

  import Phoenix.Component, only: [assign: 2, assign: 3]

  @max_token_buffer 10_000

  def handle_info({:agent_token, agent_id, token}, socket) do
    # Buffer tokens instead of re-rendering per token
    token_buffer = Map.update(socket.assigns.token_buffer, agent_id, token, &(&1 <> token))
    new_buffer = Map.get(token_buffer, agent_id, "")

    # Schedule a flush if one isn't already pending
    socket =
      if socket.assigns.flush_pending do
        assign(socket, :token_buffer, token_buffer)
      else
        Process.send_after(self(), :flush_tokens, 50)
        assign(socket, token_buffer: token_buffer, flush_pending: true)
      end

    # If buffer exceeds max, force an immediate flush
    socket =
      if byte_size(new_buffer) > @max_token_buffer do
        send(self(), :flush_tokens)
        socket
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_info(:flush_tokens, socket) do
    buffer = socket.assigns.token_buffer
    streaming = socket.assigns.streaming_responses

    # Merge buffered tokens into streaming_responses
    updated_streaming =
      Enum.reduce(buffer, streaming, fn {agent_id, text}, acc ->
        Map.update(acc, agent_id, text, &(&1 <> text))
      end)

    {:noreply,
     assign(socket,
       streaming_responses: updated_streaming,
       token_buffer: %{},
       flush_pending: false
     )}
  end

  def handle_info({:agent_stream_done, agent_id, full_text, metrics}, socket) do
    # Move from streaming to final results.
    # Don't delete from streaming_responses here — the template hides streaming
    # when step_results exists, and maybe_finalize_streaming clears it in bulk.
    # This avoids a race where buffered tokens haven't flushed yet.
    step_results = Map.put(socket.assigns.step_results, agent_id, {:ok, full_text})
    step_timings = Map.put(socket.assigns.step_timings, agent_id, metrics.duration_ms)
    stream_complete = MapSet.put(socket.assigns.stream_complete, agent_id)

    # Track tool usage per agent
    agent_tools = Map.get(metrics, :tools_used, %{})

    tools_used =
      if map_size(agent_tools) > 0,
        do: Map.put(socket.assigns.tools_used, agent_id, agent_tools),
        else: socket.assigns.tools_used

    # Stop buffering tokens for this agent (no more will arrive)
    buffer = Map.delete(socket.assigns.token_buffer, agent_id)

    socket =
      assign(socket,
        step_results: step_results,
        step_timings: step_timings,
        stream_complete: stream_complete,
        token_buffer: buffer,
        tools_used: tools_used
      )

    {:noreply, maybe_finalize_streaming(socket)}
  end

  def handle_info({:agent_stream_error, agent_id, reason}, socket) do
    step_results = Map.put(socket.assigns.step_results, agent_id, {:error, reason})
    stream_complete = MapSet.put(socket.assigns.stream_complete, agent_id)
    buffer = Map.delete(socket.assigns.token_buffer, agent_id)

    socket =
      assign(socket,
        step_results: step_results,
        stream_complete: stream_complete,
        token_buffer: buffer
      )

    {:noreply, maybe_finalize_streaming(socket)}
  end

  # Check if all agents finished streaming; if so, unsubscribe and reset state.
  def maybe_finalize_streaming(socket) do
    all_done =
      socket.assigns.agents != [] and
        MapSet.size(socket.assigns.stream_complete) >= length(socket.assigns.agents)

    if all_done do
      Enum.each(socket.assigns.stream_subscriptions, fn topic ->
        Phoenix.PubSub.unsubscribe(Lilbots.PubSub, topic)
      end)

      assign(socket,
        stepping: false,
        stream_subscriptions: [],
        streaming_responses: %{},
        token_buffer: %{},
        flush_pending: false
      )
    else
      socket
    end
  end
end
