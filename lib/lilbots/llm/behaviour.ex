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
end
