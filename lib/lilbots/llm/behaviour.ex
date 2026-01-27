defmodule Lilbots.LLM.Behaviour do
  @moduledoc """
  Behaviour definition for LLM clients.

  This allows for easy mocking in tests while keeping the real implementation
  in production.
  """

  @type model :: String.t()
  @type message :: %{role: String.t(), content: String.t()}
  @type metrics :: %{
          provider: String.t(),
          model: String.t(),
          duration_ms: non_neg_integer(),
          prompt_tokens: non_neg_integer(),
          completion_tokens: non_neg_integer(),
          total_tokens: non_neg_integer(),
          tokens_per_second: float()
        }

  @callback chat(model(), [message()], keyword()) ::
              {:ok, String.t(), metrics()} | {:error, term()}

  @doc """
  Stream a chat completion, sending tokens to the receiver pid as messages.

  Messages sent to receiver_pid:
    - `{:llm_stream_start, ref}` — stream is beginning
    - `{:llm_token, ref, text}` — a content token
    - `{:llm_done, ref, full_text, metrics}` — stream complete
    - `{:llm_error, ref, reason}` — stream failed

  Returns `:ok` immediately (non-blocking). The ref correlates messages to the request.
  """
  @callback chat_stream(model(), [message()], keyword(), pid()) ::
              :ok | {:error, term()}

  @doc """
  Checks whether the web_search tool usage limit has been reached.

  Used by all LLM providers to decide whether to filter out the web_search
  tool from the request body before making API calls.
  """
  @spec web_search_limit_reached?(keyword(), [String.t()]) :: boolean()
  def web_search_limit_reached?(tool_context, tools_used) do
    ws_max = Keyword.get(tool_context, :web_search_max_uses, 0)
    ws_used = Enum.count(tools_used, &(&1 == "web_search"))
    ws_max > 0 and ws_used >= ws_max
  end
end
