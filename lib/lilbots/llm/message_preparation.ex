defmodule Lilbots.LLM.MessagePreparation do
  @moduledoc """
  Shared message preparation logic for LLM providers.

  Both Anthropic and Gemini require:
  - System messages extracted from the message list (sent as a top-level field)
  - Alternating user/assistant (or user/model) roles with no consecutive same-role messages

  This module provides the common algorithms so each provider only needs to
  supply its own message format mapping and merge strategy.

  ## Usage

      alias Lilbots.LLM.MessagePreparation

      {system_text, non_system_messages} = MessagePreparation.extract_system(messages)

      formatted_messages
      |> MessagePreparation.enforce_alternating(&my_merge_fn/2)
  """

  @doc """
  Extract the role string from a message map.

  Handles both atom-keyed (`%{role: "user"}`) and string-keyed
  (`%{"role" => "user"}`) maps. Returns `"user"` as fallback.

  ## Examples

      iex> MessagePreparation.role(%{role: :assistant})
      "assistant"

      iex> MessagePreparation.role(%{"role" => "system"})
      "system"

      iex> MessagePreparation.role(%{})
      "user"
  """
  @spec role(map()) :: String.t()
  def role(%{role: r}), do: to_string(r)
  def role(%{"role" => r}), do: to_string(r)
  def role(_), do: "user"

  @doc """
  Extract the content from a message map.

  Handles both atom-keyed (`%{content: "hello"}`) and string-keyed
  (`%{"content" => "hello"}`) maps. Returns `""` as fallback.

  ## Examples

      iex> MessagePreparation.content(%{content: "hello"})
      "hello"

      iex> MessagePreparation.content(%{"content" => "world"})
      "world"

      iex> MessagePreparation.content(%{})
      ""
  """
  @spec content(map()) :: term()
  def content(%{content: c}), do: c
  def content(%{"content" => c}), do: c
  def content(_), do: ""

  @doc """
  Separate system messages from other messages.

  Returns `{system_text, other_messages}` where `system_text` is `nil` when
  there are no system messages, or a string with all system message contents
  joined by `"\\n\\n"`.

  ## Examples

      iex> messages = [%{role: "system", content: "Be helpful."}, %{role: "user", content: "Hi"}]
      iex> {system, others} = MessagePreparation.extract_system(messages)
      iex> system
      "Be helpful."
      iex> length(others)
      1

      iex> MessagePreparation.extract_system([%{role: "user", content: "Hi"}])
      {nil, [%{role: "user", content: "Hi"}]}
  """
  @spec extract_system(list(map())) :: {String.t() | nil, list(map())}
  def extract_system(messages) do
    {system_msgs, other_msgs} =
      Enum.split_with(messages, fn msg ->
        role(msg) == "system"
      end)

    system_text =
      case system_msgs do
        [] -> nil
        msgs -> Enum.map_join(msgs, "\n\n", &content/1)
      end

    {system_text, other_msgs}
  end

  @doc """
  Ensure no two consecutive messages share the same role.

  When consecutive same-role messages are found, they are merged using the
  provided `merge_fn`. The merge function receives two message maps (both
  with the same `"role"` key) and must return a single merged message map.

  ## Parameters

    - `messages` - list of formatted message maps (must have `"role"` key)
    - `merge_fn` - `(map(), map()) -> map()` called to merge consecutive
      same-role messages

  ## Examples

      iex> msgs = [%{"role" => "user", "content" => "a"}, %{"role" => "user", "content" => "b"}]
      iex> merge = fn a, b -> %{"role" => a["role"], "content" => a["content"] <> " " <> b["content"]} end
      iex> MessagePreparation.enforce_alternating(msgs, merge)
      [%{"role" => "user", "content" => "a b"}]
  """
  @spec enforce_alternating(list(map()), (map(), map() -> map())) :: list(map())
  def enforce_alternating(messages, merge_fn) do
    messages
    |> Enum.chunk_while(
      nil,
      fn msg, acc ->
        cond do
          acc == nil ->
            {:cont, msg}

          acc["role"] == msg["role"] ->
            {:cont, merge_fn.(acc, msg)}

          true ->
            {:cont, acc, msg}
        end
      end,
      fn
        nil -> {:cont, []}
        acc -> {:cont, acc, nil}
      end
    )
  end
end
