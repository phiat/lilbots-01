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
end
