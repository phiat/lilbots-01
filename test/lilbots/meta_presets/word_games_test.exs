defmodule Lilbots.MetaPresets.WordGamesTest do
  use ExUnit.Case, async: true

  alias Lilbots.MetaPresets.{Registry, MetaPreset}
  alias Lilbots.MetaPresets.Patterns.{Taboo, WordChain, RhymeBattle, Codenames, TicTacToe}

  describe "Taboo preset" do
    test "has correct structure" do
      preset = Taboo.definition()

      assert preset.id == :taboo
      assert preset.name == "Taboo"
      assert preset.topology == :broadcast
      assert preset.min_agents == 4
      assert preset.max_agents == 5
    end

    test "has required roles" do
      preset = Taboo.definition()
      role_ids = Enum.map(preset.roles, & &1.id)

      assert :host in role_ids
      assert :describer in role_ids
      assert :guesser in role_ids
      assert :judge in role_ids
    end

    test "host has correct tools" do
      preset = Taboo.definition()
      host = MetaPreset.get_role(preset, :host)

      assert :set_forbidden_words in host.tools
      assert :add_score in host.tools
      assert :leaderboard in host.tools
    end

    test "judge has check tool" do
      preset = Taboo.definition()
      judge = MetaPreset.get_role(preset, :judge)

      assert :check_forbidden_words in judge.tools
    end

    test "has phases for multiple rounds" do
      preset = Taboo.definition()

      # Should have intro + 5 rounds * 4 phases + finale
      assert length(preset.phases) > 20

      # First phase is intro
      assert hd(preset.phases).id == :intro
      # Last phase is finale
      assert List.last(preset.phases).id == :finale
    end
  end

  describe "WordChain preset" do
    test "has correct structure" do
      preset = WordChain.definition()

      assert preset.id == :word_chain
      assert preset.name == "Word Chain"
      assert preset.topology == :ring
      assert preset.turn_order == :round_robin
      assert preset.min_agents == 4
      assert preset.max_agents == 9
    end

    test "has judge and player roles" do
      preset = WordChain.definition()
      role_ids = Enum.map(preset.roles, & &1.id)

      assert :judge in role_ids
      assert :player_1 in role_ids
      assert :player_2 in role_ids
      assert :player_3 in role_ids
    end

    test "judge has correct tools" do
      preset = WordChain.definition()
      judge = MetaPreset.get_role(preset, :judge)

      assert :list_used_words in judge.tools
      assert :add_score in judge.tools
      assert :leaderboard in judge.tools
    end

    test "players have track_word tool" do
      preset = WordChain.definition()
      player = MetaPreset.get_role(preset, :player_1)

      assert :track_word in player.tools
    end

    test "first 3 players are required" do
      preset = WordChain.definition()

      for i <- 1..3 do
        player = MetaPreset.get_role(preset, :"player_#{i}")
        assert player.required == true
      end

      # Player 4+ are optional
      player4 = MetaPreset.get_role(preset, :player_4)
      assert player4.required == false
    end
  end

  describe "RhymeBattle preset" do
    test "has correct structure" do
      preset = RhymeBattle.definition()

      assert preset.id == :rhyme_battle
      assert preset.name == "Rhyme Battle"
      assert preset.topology == :broadcast
      assert preset.min_agents == 4
      assert preset.max_agents == 6
    end

    test "has host, judge, and poet roles" do
      preset = RhymeBattle.definition()
      role_ids = Enum.map(preset.roles, & &1.id)

      assert :host in role_ids
      assert :judge in role_ids
      assert :poet_1 in role_ids
      assert :poet_2 in role_ids
    end

    test "judge has rhyme_check tool" do
      preset = RhymeBattle.definition()
      judge = MetaPreset.get_role(preset, :judge)

      assert :rhyme_check in judge.tools
    end

    test "host has scoring tools" do
      preset = RhymeBattle.definition()
      host = MetaPreset.get_role(preset, :host)

      assert :add_score in host.tools
      assert :leaderboard in host.tools
    end

    test "has compose phase with parallel execution" do
      preset = RhymeBattle.definition()

      compose_phases =
        Enum.filter(preset.phases, fn p ->
          String.contains?(to_string(p.id), "compose")
        end)

      assert length(compose_phases) > 0

      # Compose phases should have parallel turn order
      Enum.each(compose_phases, fn phase ->
        assert phase.turn_order == :parallel
      end)
    end
  end

  describe "Codenames preset" do
    test "has correct structure" do
      preset = Codenames.definition()

      assert preset.id == :codenames
      assert preset.name == "Codenames"
      assert preset.topology == :broadcast
      assert preset.min_agents == 5
      assert preset.max_agents == 7
    end

    test "has all required roles" do
      preset = Codenames.definition()
      role_ids = Enum.map(preset.roles, & &1.id)

      assert :referee in role_ids
      assert :red_spymaster in role_ids
      assert :blue_spymaster in role_ids
      assert :red_guesser_1 in role_ids
      assert :blue_guesser_1 in role_ids
    end

    test "referee has board tools" do
      preset = Codenames.definition()
      referee = MetaPreset.get_role(preset, :referee)

      assert :generate_board in referee.tools
      assert :view_board in referee.tools
      assert :reveal_word in referee.tools
    end

    test "spymasters have view_board tool" do
      preset = Codenames.definition()

      red_spy = MetaPreset.get_role(preset, :red_spymaster)
      blue_spy = MetaPreset.get_role(preset, :blue_spymaster)

      assert :view_board in red_spy.tools
      assert :view_board in blue_spy.tools
    end

    test "guessers have no tools" do
      preset = Codenames.definition()

      red_guesser = MetaPreset.get_role(preset, :red_guesser_1)
      blue_guesser = MetaPreset.get_role(preset, :blue_guesser_1)

      assert red_guesser.tools == []
      assert blue_guesser.tools == []
    end

    test "has setup and alternating team phases" do
      preset = Codenames.definition()

      # First phase is setup
      assert hd(preset.phases).id == :setup

      # Should have red and blue clue phases
      clue_phases =
        Enum.filter(preset.phases, fn p ->
          String.contains?(to_string(p.id), "clue_")
        end)

      red_clues = Enum.filter(clue_phases, &String.contains?(to_string(&1.id), "red"))
      blue_clues = Enum.filter(clue_phases, &String.contains?(to_string(&1.id), "blue"))

      assert length(red_clues) > 0
      assert length(blue_clues) > 0
    end
  end

  describe "TicTacToe preset" do
    test "has correct structure" do
      preset = TicTacToe.definition()

      assert preset.id == :tic_tac_toe
      assert preset.name == "Tic-Tac-Toe"
      assert preset.topology == :broadcast
      assert preset.min_agents == 3
      assert preset.max_agents == 3
    end

    test "has all required roles" do
      preset = TicTacToe.definition()
      role_ids = Enum.map(preset.roles, & &1.id)

      assert :referee in role_ids
      assert :player_x in role_ids
      assert :player_o in role_ids
    end

    test "referee has board management tools" do
      preset = TicTacToe.definition()
      referee = MetaPreset.get_role(preset, :referee)

      assert :generate_ttt_board in referee.tools
      assert :view_ttt_board in referee.tools
    end

    test "players have move and view tools" do
      preset = TicTacToe.definition()
      player_x = MetaPreset.get_role(preset, :player_x)
      player_o = MetaPreset.get_role(preset, :player_o)

      assert :ttt_move in player_x.tools
      assert :view_ttt_board in player_x.tools
      assert :ttt_move in player_o.tools
      assert :view_ttt_board in player_o.tools
    end

    test "has setup and alternating move phases" do
      preset = TicTacToe.definition()

      # First phase is setup
      assert hd(preset.phases).id == :setup

      # Last phase is finale
      assert List.last(preset.phases).id == :finale

      # Should have X and O move phases
      x_moves =
        Enum.filter(preset.phases, fn p ->
          String.starts_with?(to_string(p.id), "x_move")
        end)

      o_moves =
        Enum.filter(preset.phases, fn p ->
          String.starts_with?(to_string(p.id), "o_move")
        end)

      # 5 X moves, 4 O moves (X goes first, 9 total positions)
      assert length(x_moves) == 5
      assert length(o_moves) == 4
    end
  end

  describe "Registry integration" do
    test "all word game presets are registered" do
      preset_ids = Registry.list()

      assert :taboo in preset_ids
      assert :word_chain in preset_ids
      assert :rhyme_battle in preset_ids
      assert :codenames in preset_ids
      assert :tic_tac_toe in preset_ids
    end

    test "can fetch each preset" do
      for id <- [:taboo, :word_chain, :rhyme_battle, :codenames, :tic_tac_toe] do
        assert {:ok, preset} = Registry.get(id)
        assert preset.id == id
      end
    end

    test "total preset count is 13" do
      # 8 original + 4 word game presets + 1 tic-tac-toe
      assert length(Registry.list()) == 13
    end
  end

  describe "Preset validation" do
    test "all word game presets pass validation" do
      for id <- [:taboo, :word_chain, :rhyme_battle, :codenames, :tic_tac_toe] do
        {:ok, preset} = Registry.get(id)
        assert :ok = MetaPreset.validate(preset)
      end
    end
  end
end
