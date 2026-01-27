defmodule LilbotsWeb.Helpers.Markdown do
  @moduledoc """
  Helper functions for rendering markdown content safely in templates.
  """

  import Phoenix.HTML, only: [raw: 1]

  @doc """
  Converts markdown text to HTML and returns it as safe HTML.
  Sanitizes output to prevent XSS attacks.
  """
  def render(nil), do: raw("")
  def render(""), do: raw("")

  def render(text) when is_binary(text) do
    text
    |> Earmark.as_html!(
      code_class_prefix: "language-",
      smartypants: false,
      escape: true
    )
    |> HtmlSanitizeEx.basic_html()
    |> raw()
  end

  @doc """
  Renders markdown with a character limit, adding ellipsis if truncated.
  """
  def render_truncated(text, max_chars \\ 500)
  def render_truncated(nil, _), do: raw("")
  def render_truncated("", _), do: raw("")

  def render_truncated(text, max_chars) when is_binary(text) do
    if String.length(text) > max_chars do
      text
      |> String.slice(0, max_chars)
      |> Kernel.<>("...")
      |> render()
    else
      render(text)
    end
  end
end
