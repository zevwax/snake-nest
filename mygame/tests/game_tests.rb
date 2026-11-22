require 'app/main.rb'

def new_game
  Object.new.extend Main
end

def test_combat_sigils args, assert
  game = new_game
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@enemy_hp, 10)
  attackers = [game.make_unit('alpha'), game.make_unit('snake'), nil, game.make_unit('poison')]
  defenders = [nil, game.make_unit('snake'), nil, game.make_unit('alpha')]
  game.attack attackers, defenders, false
  assert.equal! 9, game.instance_variable_get(:@enemy_hp), 'unblocked attack'
  assert.equal! nil, defenders[1], 'alpha buffs adjacent snake'
  assert.equal! nil, defenders[3], 'poison kills a card'
end

def test_siren_restricts_play args, assert
  game = new_game
  player = [nil, nil, nil, nil]
  enemy = [nil, game.make_unit('siren'), nil, nil]
  game.instance_variable_set(:@player, player)
  game.instance_variable_set(:@enemy, enemy)
  assert.equal! false, game.allowed_lane?(player, 0)
  assert.equal! true, game.allowed_lane?(player, 1)
  player[1] = game.make_unit('snake')
  assert.equal! true, game.allowed_lane?(player, 0), 'occupied siren lane does not block all plays'
end

def test_run_and_rewards args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  assert.equal! 8, game.instance_variable_get(:@run_deck).length
  assert.equal! 3, game.instance_variable_get(:@hand).length
  assert.equal! 3, game.instance_variable_get(:@energy)
  game.instance_variable_set(:@hand, ['alpha'])
  game.instance_variable_set(:@selected, 0)
  game.play_card 0
  assert.equal! 1, game.instance_variable_get(:@energy)
  assert.equal! 'alpha', game.instance_variable_get(:@player)[0][:id]
  game.instance_variable_set(:@enemy_hp, 1)
  game.end_turn
  assert.equal! :reward, game.instance_variable_get(:@screen)
end

def test_all_screens_render args, assert
  game = new_game
  game.tick args
  [:menu, :play, :deck, :online].each do |screen|
    game.instance_variable_set(:@screen, screen)
    game.tick args
  end
  game.start_run
  game.tick args
  game.won_battle
  game.tick args
  game.lost_battle
  game.tick args
  assert.equal! :result, game.instance_variable_get(:@screen)
end
