defmodule Lilbots.Platforms.Revolt.Client do
  @moduledoc """
  HTTP client for the Revolt chat API.

  Wraps `Req` to provide simple functions for posting messages and
  fetching channel history from a self-hosted Revolt instance.

  ## Configuration

  Reads from application env under `:lilbots, Lilbots.Platforms.Revolt`:

      config :lilbots, Lilbots.Platforms.Revolt,
        api_url: "http://localhost:8080/api",
        bot_token: "..."

  ## Examples

      iex> Lilbots.Platforms.Revolt.Client.post_message("01KFVND7F7QC40Q52C2M0T1J39", "Hello!")
      {:ok, %{"_id" => "...", "content" => "Hello!"}}

      iex> Lilbots.Platforms.Revolt.Client.post_message("01KFVND7F7QC40Q52C2M0T1J39", "Hi!", "AgentName")
      {:ok, %{"_id" => "...", "content" => "Hi!", "masquerade" => %{"name" => "AgentName"}}}
  """

  require Logger

  @doc """
  Post a message to a Revolt channel.

  ## Parameters

    - `channel_id` - The Revolt channel ID
    - `content` - The message text content
    - `display_name` - Optional display name override via masquerade

  ## Returns

    - `{:ok, response_body}` on success
    - `{:error, reason}` on failure
  """
  def post_message(channel_id, content, display_name \\ nil) do
    body = build_message_body(content, display_name)

    case Req.post(base_req(), url: "/channels/#{channel_id}/messages", json: body) do
      {:ok, %Req.Response{status: 200, body: body}} ->
        {:ok, body}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("Revolt API error #{status}: #{inspect(body)}")
        {:error, {:http_error, status, body}}

      {:error, reason} ->
        Logger.error("Revolt API request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  @doc """
  Fetch recent messages from a Revolt channel.

  ## Parameters

    - `channel_id` - The Revolt channel ID
    - `opts` - Options:
      - `:limit` - Max messages to return (default: 10)
      - `:after` - Only fetch messages after this message ID

  ## Returns

    - `{:ok, [message]}` on success
    - `{:error, reason}` on failure
  """
  def fetch_messages(channel_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 10)

    query_params =
      [limit: limit]
      |> maybe_add_param(:after, Keyword.get(opts, :after))

    case Req.get(base_req(), url: "/channels/#{channel_id}/messages", params: query_params) do
      {:ok, %Req.Response{status: 200, body: body}} when is_list(body) ->
        {:ok, body}

      {:ok, %Req.Response{status: 200, body: %{"messages" => messages}}} ->
        {:ok, messages}

      {:ok, %Req.Response{status: status, body: body}} ->
        Logger.warning("Revolt API error #{status}: #{inspect(body)}")
        {:error, {:http_error, status, body}}

      {:error, reason} ->
        Logger.error("Revolt API request failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  # ---------------------------------------------------------------------------
  # Private helpers
  # ---------------------------------------------------------------------------

  defp build_message_body(content, nil), do: %{content: content}

  defp build_message_body(content, display_name) do
    %{content: content, masquerade: %{name: display_name}}
  end

  defp base_req do
    config = Application.get_env(:lilbots, Lilbots.Platforms.Revolt, [])
    api_url = Keyword.get(config, :api_url, "http://localhost:8080/api")
    bot_token = Keyword.get(config, :bot_token, "")

    Req.new(
      base_url: api_url,
      headers: [
        {"x-bot-token", bot_token},
        {"content-type", "application/json"}
      ]
    )
  end

  defp maybe_add_param(params, _key, nil), do: params
  defp maybe_add_param(params, key, value), do: [{key, value} | params]
end
