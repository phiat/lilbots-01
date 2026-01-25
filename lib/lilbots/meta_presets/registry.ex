defmodule Lilbots.MetaPresets.Registry do
  @moduledoc """
  Registry of available meta presets.
  Similar to Lilbots.Presets but for interaction patterns.
  """

  alias Lilbots.MetaPresets.Patterns.{
    Brainstorm,
    Codenames,
    Debate,
    PanelDiscussion,
    RhymeBattle,
    Taboo,
    Telephone,
    TicTacToe,
    Trivia,
    WordChain,
    WritersRoom
  }

  @presets %{
    brainstorm: &Brainstorm.definition/0,
    codenames: &Codenames.definition/0,
    debate: &Debate.definition/0,
    panel_discussion: &PanelDiscussion.definition/0,
    rhyme_battle: &RhymeBattle.definition/0,
    taboo: &Taboo.definition/0,
    telephone: &Telephone.definition/0,
    telephone_lossy: &Telephone.lossy_variant/0,
    telephone_creative: &Telephone.creative_variant/0,
    tic_tac_toe: &TicTacToe.definition/0,
    trivia: &Trivia.definition/0,
    word_chain: &WordChain.definition/0,
    writers_room: &WritersRoom.definition/0
  }

  @doc """
  Returns all available meta preset IDs.
  """
  def list do
    Map.keys(@presets)
  end

  @doc """
  Returns all meta presets as a list of {id, preset} tuples.
  """
  def all do
    Enum.map(@presets, fn {id, loader} -> {id, loader.()} end)
  end

  @doc """
  Gets a meta preset by ID.
  """
  def get(id) when is_atom(id) do
    case Map.get(@presets, id) do
      nil -> {:error, :not_found}
      loader -> {:ok, loader.()}
    end
  end

  def get(id) when is_binary(id) do
    get(String.to_existing_atom(id))
  rescue
    ArgumentError -> {:error, :not_found}
  end

  @doc """
  Gets a meta preset by ID, raises if not found.
  """
  def get!(id) do
    case get(id) do
      {:ok, preset} -> preset
      {:error, :not_found} -> raise ArgumentError, "Meta preset not found: #{id}"
    end
  end
end
