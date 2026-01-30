defmodule LilbotsWeb.DashboardLive.Shuffle do
  @moduledoc false

  alias Lilbots.{Agent, Presets}

  def handle_event("shuffle_all", %{"field" => field}, socket) do
    Enum.each(socket.assigns.agents, &shuffle_agent(&1.id, field))
    {:noreply, socket}
  end

  def handle_event("randomize_agent", _params, socket) do
    agent_id = socket.assigns.selected_agent

    if agent_id do
      preset = Presets.random()
      model = Enum.random(Agent.models())
      temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)

      Agent.update_config(agent_id, %{
        system_prompt: preset.system_prompt,
        temperature: temp,
        model: model
      })

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  # ── Shuffle helpers ────────────────────────────────────────────────────

  defp shuffle_agent(agent_id, "presets") do
    preset = Presets.random()
    Agent.update_config(agent_id, %{system_prompt: preset.system_prompt})
  end

  defp shuffle_agent(agent_id, "models"), do: shuffle_model(agent_id, Agent.models())
  defp shuffle_agent(agent_id, "models_cheap"), do: shuffle_model(agent_id, cheap_models())
  defp shuffle_agent(agent_id, "models_premium"), do: shuffle_model(agent_id, premium_models())
  defp shuffle_agent(agent_id, "models_groq"), do: shuffle_model(agent_id, groq_models())
  defp shuffle_agent(agent_id, "models_gemini"), do: shuffle_model(agent_id, gemini_models())

  defp shuffle_agent(agent_id, "models_anthropic"),
    do: shuffle_model(agent_id, anthropic_models())

  defp shuffle_agent(agent_id, "temps") do
    temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)
    Agent.update_config(agent_id, %{temperature: temp})
  end

  defp shuffle_agent(agent_id, "all") do
    preset = Presets.random()
    model = Enum.random(Agent.models())
    temp = Float.round(0.5 + :rand.uniform() * 0.6, 2)

    Agent.update_config(agent_id, %{
      system_prompt: preset.system_prompt,
      model: model,
      temperature: temp
    })
  end

  defp shuffle_agent(_agent_id, _field), do: :ok

  defp shuffle_model(agent_id, models),
    do: Agent.update_config(agent_id, %{model: Enum.random(models)})

  # ── Model category helpers ──────────────────────────────────────────────

  # Cheap: input < $0.30/1M tokens
  defp cheap_models do
    [
      "groq/compound-mini",
      "groq/compound",
      "llama-3.1-8b-instant",
      "gemini/gemini-2.0-flash-lite",
      "openai/gpt-oss-20b",
      "gemini/gemini-2.0-flash",
      "meta-llama/llama-4-scout-17b-16e-instruct",
      "qwen/qwen3-32b",
      "anthropic/claude-3-haiku-20240307"
    ]
  end

  # Premium: input >= $0.30/1M tokens
  defp premium_models do
    [
      "openai/gpt-oss-120b",
      "gemini/gemini-2.5-flash",
      "meta-llama/llama-4-maverick-17b-128e-instruct",
      "llama-3.3-70b-versatile",
      "anthropic/claude-3-5-haiku-20241022",
      "anthropic/claude-haiku-4-5-20251001",
      "gemini/gemini-2.5-pro",
      "anthropic/claude-sonnet-4-20250514",
      "anthropic/claude-3-7-sonnet-20250219",
      "anthropic/claude-sonnet-4-5-20250929",
      "anthropic/claude-opus-4-5-20251101",
      "anthropic/claude-opus-4-20250514",
      "anthropic/claude-opus-4-1-20250805"
    ]
  end

  defp groq_models do
    Agent.models()
    |> Enum.reject(&(String.starts_with?(&1, "anthropic/") or String.starts_with?(&1, "gemini/")))
  end

  defp gemini_models do
    Agent.models()
    |> Enum.filter(&String.starts_with?(&1, "gemini/"))
  end

  defp anthropic_models do
    Agent.models()
    |> Enum.filter(&String.starts_with?(&1, "anthropic/"))
  end
end
