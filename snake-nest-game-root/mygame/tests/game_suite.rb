require 'app/main.rb'
require 'app/progress_cloud.rb'

def new_game
  game = Object.new.extend Main
  # The tossed dice decide who starts a battle and every timeline behind it, so
  # the suite pins the roll here; the opening tests pin their own faces.
  game.instance_variable_set(:@opening_toss_values, [6, 2])
  game.instance_variable_set(:@opening_first, :player)
  game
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
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@run_deck).length
  assert.equal! 0, game.instance_variable_get(:@hand).length
  348.times { game.update_battle_animation }
  assert.equal! 4, game.instance_variable_get(:@hand).length
  assert.equal! 2, game.instance_variable_get(:@energy)
  game.instance_variable_set(:@energy, 4)
  game.instance_variable_set(:@hand, ['alpha'])
  game.instance_variable_set(:@selected, 0)
  game.play_card 0
  assert.equal! 0, game.instance_variable_get(:@energy)
  assert.equal! nil, game.instance_variable_get(:@player)[0]
  126.times { game.update_battle_animation }
  assert.equal! 'alpha', game.instance_variable_get(:@player)[0][:id]
  game.instance_variable_set(:@enemy_hp, 1)
  # The first turn of a battle has no attack phase; this test strikes on turn two.
  game.instance_variable_set(:@battle_first_turn, false)
  game.end_turn(:side)
  30.times { game.update_battle_animation }
  assert.equal! :battle, game.instance_variable_get(:@screen)
  52.times { game.update_battle_animation }
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
end

def test_all_screens_render args, assert
  game = new_game
  game.tick args
  [:menu, :play, :deck, :online].each do |screen|
    game.instance_variable_set(:@screen, screen)
    game.tick args
  end
  game.start_run
  game.start_battle
  game.tick args
  game.won_battle
  game.tick args
  game.lost_battle
  game.tick args
  assert.equal! :result, game.instance_variable_get(:@screen)
end

def test_online_protocol_and_view args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :online)
  game.instance_variable_set(:@net_leaving, false)
  game.online_response('join', { 'status' => 'waiting', 'token' => 'a' * 64 })
  assert.equal! 'a' * 64, game.instance_variable_get(:@net_token)
  me = { 'hp' => 8, 'energy' => 3, 'hand' => ['snake'], 'board' => [nil, nil, nil, nil] }
  enemy = { 'hp' => 8, 'hand_count' => 3, 'board' => [nil, nil, nil, nil] }
  game.online_response('poll', { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'round' => 1, 'me' => me, 'enemy' => enemy })
  assert.equal! :online_battle, game.instance_variable_get(:@screen)
  game.online_battle_screen
  game.online_response('leave', { 'status' => 'finished', 'player' => 0, 'winner' => 1, 'turn' => 0, 'round' => 1, 'me' => me, 'enemy' => enemy })
  assert.equal! :online_battle, game.instance_variable_get(:@screen)
  assert.equal! 'a' * 64, game.instance_variable_get(:@net_token)
  assert.equal! true, game.instance_variable_get(:@net_history_due)
end

def test_online_request_can_be_created args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@release_latest, 12)
  screen = game.instance_variable_get(:@screen)
  game.online_start
  assert.equal! screen, game.instance_variable_get(:@screen)
  assert.equal! true, game.instance_variable_get(:@net_searching)
  assert.equal! 'join', game.instance_variable_get(:@net_op)
  assert.true! !!game.instance_variable_get(:@net_request)
end

def test_card_hover_eases_and_returns args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  args.inputs.mouse.x = 270
  args.inputs.mouse.y = 230
  game.card 190, 105, 'alpha', true, false, 100, 180
  tilt = game.instance_variable_get(:@card_tilts)['deck:190:105']
  assert.true! tilt[0] > 0
  assert.true! tilt[1] > 0
  assert.true! tilt[2] > 0
  before = tilt[2]
  args.inputs.mouse.x = 1000
  args.inputs.mouse.y = 600
  game.card 190, 105, 'alpha', true, false, 100, 180
  assert.true! tilt[2] < before
end

def test_wrapping_preserves_utf8_codepoints args, assert
  game = new_game
  game.tick args
  text = 'привет💠мир'
  lines = game.wrap_text(text, 30, 1)
  assert.equal! text, lines.join
  assert.equal! game.editor_chars(text), lines
  assert.equal! 'длинноесловоещё', game.wrap_text('длинноеслово ещё', 30, 45).join.gsub(' ', '')
end

def test_card_pixel_font_mapping_and_fallback args, assert
  game = new_game
  assert.equal! [6, 32], game.card_glyph_position('A')
  assert.equal! [96, 128], game.card_glyph_position('А')
  assert.equal! [102, 160], game.card_glyph_position('ё')
  assert.equal! nil, game.card_glyph_position('💠')
  result = []
  assert.equal! true, game.card_pixel_text(result, 'AЯё', 60, 0, 120, 3, [255, 255, 255])
  assert.equal! 3, result.length
  assert.equal! false, game.card_pixel_text(result, 'A💠', 60, 0, 120, 3, [255, 255, 255])
  assert.equal! 3, result.length
end

def test_tooltip_shows_transferred_sigils_instead_of_old_effect args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@tooltip, { id: 'snake', x: 10, y: 400, entry: { sigils: ['ALPHA', 'FLYING', 'FLYING'] } })
  args.outputs[:nest_scene].primitives.clear
  game.render_card_tooltip
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }.join(' ')
  assert.true! labels.include?('Neighboring allies gain +1 damage') && labels.split('Attacks the opponent').length == 3
  assert.true! !labels.include?('No sigil')
  game.instance_variable_set(:@tooltip, { id: 'alpha', x: 10, y: 400, entry: { sigils: [] } })
  args.outputs[:nest_scene].primitives.clear
  game.render_card_tooltip
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }.join(' ')
  assert.true! labels.include?('NO SIGILS')
  assert.true! !labels.include?('Neighboring allies gain +1 damage')
end

def test_menu_text_uses_background_pixel_grid args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@language, 'ru')
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_menu_text].primitives.clear
  game.menu
  target = args.outputs[:nest_menu_text]
  assert.equal! 1280, target.w
  assert.equal! 720, target.h
  glyphs = target.primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length > 20
  assert.true! glyphs.all? { |p| p[:w] == 12 && p[:h] == 16 && p[:scale_quality_enum] == 0 }
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_menu_text && p[:scale_quality_enum] == 0 }
end

def test_main_menu_omits_slogans args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, nil)
  def game.menu_pixel_text(text, *args); (@seen_menu_text ||= []) << text; end
  game.menu
  shown = game.instance_variable_get(:@seen_menu_text)
  assert.true! !shown.include?('A CARD DUEL IN THE DARK')
  assert.true! !shown.include?('THE NEST IS LISTENING')
  assert.true! shown.include?('PLAY')
end

def test_background_animation_keeps_source_timing_and_loops args, assert
  game = new_game
  root = 'sprites/nest/resources_e3d2ddf/background/frames/'
  assert.equal! root + '0000.png', game.background_frame(0)
  assert.equal! root + '0000.png', game.background_frame(5)
  assert.equal! root + '0001.png', game.background_frame(6)
  assert.equal! root + '2521.png', game.background_frame(2522 * 6 - 1)
  assert.equal! root + '0000.png', game.background_frame(2522 * 6)
end

def test_offline_animations_resolve_each_strike_in_order args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@player, [game.make_unit('snake'), game.make_unit('double'), nil, nil])
  game.instance_variable_set(:@enemy_hp, 20)
  # The first turn of a battle has no attack phase; this test strikes on turn two.
  game.instance_variable_set(:@battle_first_turn, false)
  game.end_turn(:side)
  30.times { game.update_battle_animation }
  16.times { game.update_battle_animation }
  assert.equal! 20, game.instance_variable_get(:@enemy_hp)
  assert.equal! 1, game.instance_variable_get(:@wounds).length
  32.times { game.update_battle_animation }
  assert.equal! 20, game.instance_variable_get(:@enemy_hp)
  assert.equal! 2, game.instance_variable_get(:@wounds).length
  48.times { game.update_battle_animation }
  assert.equal! 20, game.instance_variable_get(:@enemy_hp)
  assert.equal! 3, game.instance_variable_get(:@wounds).length
  game.update_battle_animation
  18.times { game.update_battle_animation }
  assert.equal! 19, game.instance_variable_get(:@enemy_hp)
  assert.equal! 2, game.instance_variable_get(:@wounds).length
  36.times { game.update_battle_animation }
  assert.equal! 17, game.instance_variable_get(:@enemy_hp)
  assert.equal! 0, game.instance_variable_get(:@wounds).length
end

def test_outcome_screens_display_explicit_results args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@encounter, 2)
  game.won_battle
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
  args.outputs[:nest_scene].primitives.clear
  game.tick args
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'YOU WIN' }
  game.lost_battle
  args.outputs[:nest_scene].primitives.clear
  game.tick args
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'DEFEAT' }
  [0, 1].each do |winner|
    args.outputs[:nest_scene].primitives.clear
    game.instance_variable_set(:@screen, :online_result)
    game.instance_variable_set(:@net_view, { 'status' => 'finished', 'player' => 0, 'winner' => winner })
    game.tick args
    expected = winner == 0 ? 'YOU WIN' : 'DEFEAT'
    assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == expected }
  end
end

class TestClick
  attr_accessor :x, :y
  def initialize(x, y)
    @x, @y = x, y
  end
end

def test_engine_auto_test_runner_is_switched_off args, assert
  game = new_game
  game.tick args
  assert.equal! true, game.instance_variable_get(:@engine_auto_test_off)
  # calling it twice is harmless
  game.disable_engine_auto_test
  assert.equal! true, game.instance_variable_get(:@engine_auto_test_off)
end

def test_a_raised_frame_is_reported_instead_of_closing_the_game args, assert
  game = new_game
  game.tick args
  def game.map_screen
    raise 'boom in the map'
  end
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@transition, nil)
  args.outputs.primitives.clear
  game.tick args
  texts = args.outputs.primitives.map { |primitive| primitive.is_a?(Hash) ? primitive[:text] : nil }.compact
  assert.true! texts.any? { |text| text.include?('SNAKE NEST STOPPED THIS FRAME') }
  assert.true! texts.any? { |text| text.include?('boom in the map') }
  # the next tick draws the same report instead of retrying the broken frame
  args.outputs.primitives.clear
  game.tick args
  texts = args.outputs.primitives.map { |primitive| primitive.is_a?(Hash) ? primitive[:text] : nil }.compact
  assert.true! texts.any? { |text| text.include?('boom in the map') }
  assert.nil! game.instance_variable_get(:@transition)
end

def test_encounter_victory_opens_the_shop args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@encounter, 1)
  game.won_battle
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
  # The shop is not a node any more: a won round opens it right away.
  game.instance_variable_set(:@click, TestClick.new(600, 300))
  game.encounter_result_screen
  assert.equal! :shop, game.instance_variable_get(:@screen), 'a won battle opens its shop'
  assert.equal! 3, game.instance_variable_get(:@shop_offers).length
end

def test_resource_battle_rules args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  # Hearts are the hunt deck on both sides: four vouched cards stand on four
  # hearts, and the computer opens the hunt with a four-card deck of its own.
  assert.equal! 4, game.instance_variable_get(:@player_hp)
  assert.equal! 4, game.instance_variable_get(:@enemy_hp)
  assert.equal! 4, game.instance_variable_get(:@enemy_draw).length, 'the computer deck opens at four cards'
  assert.equal! 4, game.instance_variable_get(:@battle_enemy_base_hp)
  assert.equal! 0, game.instance_variable_get(:@battle_enemy_perm_hp)
  assert.equal! 0, game.instance_variable_get(:@enemy_hand).length
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@enemy, [game.make_unit('snake'), game.make_unit('double'), nil, game.make_unit('snake')])
  game.queue_attacks :enemy
  lanes = game.instance_variable_get(:@animation_queue).map { |e| e[:lane] }
  assert.equal! [3, 1, 1, 0], lanes
  assert.equal! 0, game.online_lane({ 'player' => 0 }, 0)
  assert.equal! 3, game.online_lane({ 'player' => 1 }, 0)
  assert.equal! 0, game.online_lane({ 'player' => 1 }, 3)
end

def test_drag_only_and_foil_survives_play_and_discard args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@energy, 4)
  game.instance_variable_set(:@hand, [{ id: 'alpha', foil: true }])
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(Main::HAND_LEFT + 15, Main::PLAYER_HAND_Y + 30)
  game.begin_card_drag(:offline_hand, 0, 'alpha', Main::HAND_LEFT, Main::PLAYER_HAND_Y, 82, 120, true)
  assert.true! !!game.instance_variable_get(:@drag)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(game.board_lane_x(0) + 30, Main::PLAYER_ROW_Y + 50)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! nil, game.instance_variable_get(:@drag)
  assert.equal! 0, game.instance_variable_get(:@hand).length
  30.times { game.update_battle_animation }
  unit = game.instance_variable_get(:@player)[0]
  assert.equal! 'alpha', unit[:id]
  assert.equal! true, unit[:foil]
  game.attack_one([game.make_unit('poison'), nil, nil, nil], game.instance_variable_get(:@player), true, 0)
  assert.equal! true, game.instance_variable_get(:@discard)[-1][:foil]
end

def test_invalid_drop_preserves_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  entry = game.instance_variable_get(:@hand)[0]
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(320, 50)
  game.begin_card_drag(:offline_hand, 0, game.card_id(entry), 305, 20, 82, 120, game.card_foil?(entry))
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(700, 100)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! entry, game.instance_variable_get(:@hand)[0]
  assert.equal! nil, game.instance_variable_get(:@drag)
end

def test_death_reaches_discard_after_animation args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@player, [game.make_unit('poison'), nil, nil, nil])
  game.instance_variable_set(:@enemy, [game.make_unit('alpha'), nil, nil, nil])
  # The first turn of a battle has no attack phase; this test strikes on turn two.
  game.instance_variable_set(:@battle_first_turn, false)
  game.end_turn(:side)
  30.times { game.update_battle_animation }
  16.times { game.update_battle_animation }
  assert.equal! 1, game.instance_variable_get(:@dying).length
  assert.equal! 0, game.instance_variable_get(:@enemy_discard).length
  SnakeNestBoardExit::EXIT_TICKS.times { game.update_battle_animation }
  assert.equal! 0, game.instance_variable_get(:@dying).length
  assert.equal! 'alpha', game.instance_variable_get(:@enemy_discard)[0]
end

def test_online_journal_replays_without_skipping_or_duplicate_events args, assert
  game = new_game
  game.tick args
  initial = {
    'status' => 'playing', 'player' => 0, 'turn' => 0, 'round' => 1, 'winner' => nil,
    'me' => { 'hp' => 9, 'energy' => 3, 'board' => [nil, nil, nil, nil], 'hand' => ['snake'], 'deck' => ['snake'], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'energy' => 3, 'board' => [nil, nil, nil, nil], 'hand_count' => 1, 'deck_count' => 1, 'discard_top' => nil }
  }
  placed = game.copy_online_value(initial)
  placed['me']['hand'] = []
  placed['me']['board'][0] = { 'id' => 'snake', 'hp' => 2 }
  placed['me']['energy'] = 2
  ended = game.copy_online_value(placed)
  ended['enemy']['hp'] = 8
  ended['enemy']['hand_count'] = 2
  ended['enemy']['deck_count'] = 0
  ended['turn'] = 1
  ended['round'] = 2
  events = [ { 'id' => 10, 'before' => nil, 'after' => initial }, { 'id' => 11, 'before' => initial, 'after' => placed }, { 'id' => 12, 'before' => placed, 'after' => ended } ]
  game.online_response('history', { 'events' => events })
  game.online_response('history', { 'events' => events })
  assert.equal! 3, game.instance_variable_get(:@net_events).length
  168.times { game.update_online_animation }
  assert.equal! 1, game.instance_variable_get(:@net_visual)['me']['hand'].length
  32.times { game.update_online_animation }
  assert.equal! 'snake', game.instance_variable_get(:@net_visual)['me']['board'][0]['id']
  142.times { game.update_online_animation }
  assert.equal! 9, game.instance_variable_get(:@net_visual)['enemy']['hp']
  assert.equal! 1, game.instance_variable_get(:@net_wounds).length
  258.times { game.update_online_animation }
  assert.equal! 8, game.instance_variable_get(:@net_visual)['enemy']['hp']
  assert.equal! 1, game.instance_variable_get(:@net_visual)['turn']
  assert.equal! false, game.online_animating?
end

def test_six_card_name_glyphs_follow_template_slots args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'snake', false, false, 101, 141)
  glyphs = args.outputs[:nest_card_0].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 5, glyphs.length
  expected = game.editor_chars('CREEP').map { |c| game.vertical_glyph_source(c)[0] }
  assert.equal! expected, glyphs.map { |glyph| glyph[:source_x] }
  assert.true! glyphs.each_cons(2).all? { |a, b| b[:y] > a[:y] }
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'double', false, false, 101, 141)
  glyphs = args.outputs[:nest_card_0].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 6, glyphs.length
  assert.equal! game.editor_chars('ДУПЛЕТ').map { |c| game.vertical_glyph_source(c)[0] }, glyphs.map { |p| p[:source_x] }
  assert.true! glyphs.each_cons(2).all? { |a, b| b[:y] > a[:y] }
  # The blueprint marks six slots in the plate; a sixth letter fills the top one
  # instead of pushing the column down a slot.
  assert.equal! [18, 24, 30, 36, 42, 48], glyphs.map { |p| p[:y] }
  assert.true! glyphs.all? { |p| p[:y] >= 18 && p[:y] + p[:h] <= 54 }
end

def test_deck_warning_only_when_empty_and_empty_selection_persists args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@click, nil)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0])
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! !labels.include?('Select at least one voucher for the hunt deck.')
  assert.true! !labels.include?('DRAG FOILS BETWEEN RESERVE AND HUNT')
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(200, 150)
  game.begin_card_drag(:equipped, 0, 'snake', 190, 105, 100, 180, true)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(200, 450)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! [], game.instance_variable_get(:@equipped)
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! labels.include?('Select at least one voucher for the hunt deck.')
  assert.equal! false, game.start_run
  game.instance_variable_set(:@release_latest, 10)
  assert.equal! false, game.online_start
  restored = game.progress_validate_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! [], restored[:equipped]
  assert.equal! [], game.decode_collection('SNAKE1|snake||')[:equipped]
end

def test_starting_deck_uses_only_equipped_cards args, assert
  game = new_game
  game.instance_variable_set(:@foils, ['snake', 'double', 'alpha', 'siren'])
  game.instance_variable_set(:@equipped, [3, 0, 3 - 1])
  game.start_run
  game.start_battle
  deck = game.instance_variable_get(:@run_deck)
  assert.equal! ['siren', 'snake', 'alpha'], deck.map { |entry| entry[:id] }
  assert.true! deck.all? { |entry| entry[:foil] }
end

def test_card_perspective_is_a_projected_plane args, assert
  game = new_game
  flat = game.card_project(100, 100, 100, 150, 0, 0, 0, 0)
  assert.equal! [100.0, 100.0], flat
  left = game.card_project(100, 100, 100, 150, 0, 0, 1, 0)
  right = game.card_project(100, 100, 100, 150, 1, 0, 1, 0)
  assert.true! left[1] != right[1], 'yaw changes the projected heights, not just in-plane rotation'
  top = game.card_project(100, 100, 100, 150, 0, 1, 0, 1)
  bottom = game.card_project(100, 100, 100, 150, 0, 0, 0, 1)
  assert.true! top[0] != bottom[0], 'pitch changes the projected widths'
end

def test_discard_hand_and_board_grant_plates_after_flight args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake', foil: true }])
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(Main::HAND_LEFT + 15, Main::PLAYER_HAND_Y + 30)
  game.begin_card_drag(:offline_hand, 0, 'snake', Main::HAND_LEFT, Main::PLAYER_HAND_Y, 82, 120, true)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(Main::RIGHT_PILE_X + 10, Main::PLAYER_HAND_Y + 30)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! 0, game.instance_variable_get(:@hand).length
  assert.equal! 2, game.instance_variable_get(:@energy)
  # The pile takes the card when it lands, not on the tick it was let go, and the
  # card carries on from under the cursor.
  assert.equal! [], game.instance_variable_get(:@discard)
  flights = game.instance_variable_get(:@card_flights).to_a
  assert.equal! 1, flights.length
  assert.equal! [Main::RIGHT_PILE_X + 10 - 15, Main::PLAYER_HAND_Y + 30 - 30],
                [flights[0][:from_x], flights[0][:from_y]]
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_battle_animation }
  assert.equal! nil, game.instance_variable_get(:@card_flights)
  assert.equal! 'snake', game.instance_variable_get(:@discard)[-1][:id]
  assert.equal! true, game.instance_variable_get(:@discard)[-1][:foil]
  # One plate for the hand card, and it lands on its own beat.
  assert.equal! 3, game.instance_variable_get(:@energy)
  game.instance_variable_get(:@player)[2] = game.make_unit('alpha', true, 6)
  mouse.buttons.left.down = TestClick.new(game.board_lane_x(2) + 25, 260)
  game.begin_card_drag(:offline_board, 2, 'alpha', game.board_lane_x(2) + 19, 252, 82, 120, true)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(Main::RIGHT_PILE_X + 10, Main::PLAYER_HAND_Y + 30)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! nil, game.instance_variable_get(:@player)[2]
  # The card flies to the pile instead of blinking out of its slot.
  assert.equal! 1, game.instance_variable_get(:@dying).to_a.length
  assert.equal! [Main::RIGHT_PILE_X + 4, Main::PLAYER_HAND_Y + 22],
                [game.instance_variable_get(:@dying)[0][:from_x], game.instance_variable_get(:@dying)[0][:from_y]]
  assert.equal! 'snake', game.instance_variable_get(:@discard)[-1][:id]
  SnakeNestBoardExit::EXIT_TICKS.times { game.update_battle_animation }
  assert.equal! 'alpha', game.instance_variable_get(:@discard)[-1][:id]
  assert.equal! true, game.instance_variable_get(:@discard)[-1][:foil]
  # Two plates for a card off the board.
  assert.equal! 5, game.instance_variable_get(:@energy)
end

def test_forked_attacks_only_diagonal_lanes args, assert
  game = new_game
  game.instance_variable_set(:@enemy_hp, 9)
  game.instance_variable_set(:@enemy_discard, [])
  side = [nil, game.make_unit('double'), nil, nil]
  target = [nil, nil, nil, nil]
  game.attack(side, target, false)
  assert.equal! 7, game.instance_variable_get(:@enemy_hp)
  game.instance_variable_set(:@enemy_hp, 9)
  game.attack([game.make_unit('double'), nil, nil, nil], target, false)
  assert.equal! 8, game.instance_variable_get(:@enemy_hp)
end

def test_card_play_rolls_maximum_hp_and_dice_animation args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake', foil: true }])
  game.instance_variable_set(:@selected, 0)
  game.play_card(0)
  30.times { game.update_battle_animation }
  unit = game.instance_variable_get(:@player)[0]
  assert.true! unit[:hp] >= 1 && unit[:hp] <= 6
  assert.equal! unit[:hp], unit[:max_hp]
  assert.equal! :dice, game.instance_variable_get(:@animation_queue)[0][:type]
  assert.equal! true, game.battle_busy?
end

def test_online_discard_replays_plate_flight_and_fork_targets args, assert
  game = new_game
  before = {
    'status' => 'playing', 'player' => 1, 'turn' => 1, 'round' => 1, 'winner' => nil,
    'me' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, {'id' => 'snake', 'hp' => 4}, nil, nil], 'hand' => ['double'], 'deck' => [], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, nil, nil, nil], 'hand_count' => 1, 'deck_count' => 0, 'discard_top' => nil }
  }
  after = game.copy_online_value(before)
  after['me']['board'][1] = nil
  after['me']['energy'] = 4
  after['me']['discard'] << 'snake'
  game.prepare_online_event({ 'before' => before, 'after' => after })
  24.times { game.update_online_animation }
  assert.equal! 2, game.instance_variable_get(:@net_visual)['me']['energy']
  30.times { game.update_online_animation }
  assert.equal! 3, game.instance_variable_get(:@net_visual)['me']['energy']
  30.times { game.update_online_animation }
  assert.equal! 4, game.instance_variable_get(:@net_visual)['me']['energy']
  game.update_online_animation
  attack_before = game.copy_online_value(before)
  attack_before['me']['board'] = [nil, {'id' => 'double', 'hp' => 4}, nil, nil]
  attack_after = game.copy_online_value(attack_before)
  attack_after['turn'] = 0
  attack_after['enemy']['hp'] = 7
  game.prepare_online_event({ 'before' => attack_before, 'after' => attack_after })
  strikes = game.instance_variable_get(:@net_steps).select { |step| step[:type] == :strike }
  assert.equal! [2, 0], strikes.map { |step| step[:target_lane] }
end

def test_blueprint_combat_cards args, assert
  game = new_game
  game.instance_variable_set(:@enemy_hp, 9)
  game.instance_variable_set(:@enemy_discard, [])
  flyer = [game.make_unit('flyer'), nil, nil, nil]
  shield = [game.make_unit('armor', false, 6), nil, nil, nil]
  game.attack(flyer, shield, false)
  assert.equal! 8, game.instance_variable_get(:@enemy_hp)
  assert.equal! 6, shield[0][:hp], 'Flyer bypasses opposing card'
  game.attack([game.make_unit('snake'), nil, nil, nil], shield, false)
  assert.equal! 6, shield[0][:hp], 'Armor prevents one point'
  game.attack([game.make_unit('alpha'), game.make_unit('snake'), nil, nil], [nil, shield[0], nil, nil], false)
  assert.equal! 5, shield[0][:hp], 'Armor subtracts one from boosted damage'
  cobra = [game.make_unit('cobra', false, 6), nil, nil, nil]
  game.attack([game.make_unit('snake'), nil, nil, nil], cobra, false)
  assert.equal! 6, cobra[0][:hp], 'Cobra weakens the opposing attacker'
  game.attack([game.make_unit('poison'), nil, nil, nil], cobra, false)
  assert.equal! 6, cobra[0][:hp], 'Zero attack cannot poison'
  game.attack([game.make_unit('poison'), nil, nil, nil], shield, false)
  assert.equal! nil, shield[0], 'Lethal poison remains lethal through armor'
end

def test_online_replay_combat_cards args, assert
  game = new_game
  view = {
    'me' => { 'hp' => 9, 'board' => [ { 'id' => 'flyer', 'hp' => 6 }, { 'id' => 'snake', 'hp' => 6 }, nil, nil ], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'board' => [ { 'id' => 'armor', 'hp' => 6 }, { 'id' => 'cobra', 'hp' => 6 }, nil, nil ], 'discard_top' => nil }
  }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_wounds, [])
  game.online_strike({ owner: :me, lane: 0, target_lane: 0 })
  game.online_strike({ owner: :me, lane: 1, target_lane: 1 })
  assert.equal! 1, game.instance_variable_get(:@net_wounds).length
  assert.equal! 6, view['enemy']['board'][0]['hp']
  assert.equal! 6, view['enemy']['board'][1]['hp']
end

def test_enemy_discard_animation_credits_plate_on_arrival args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@enemy_hand, ['alpha', 'double', 'cobra'])
  game.instance_variable_set(:@enemy_energy, 2)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_plan, duration: 1 }])
  game.update_battle_animation
  assert.equal! 2, game.instance_variable_get(:@enemy_energy)
  24.times { game.update_battle_animation }
  assert.equal! 1, game.instance_variable_get(:@enemy_discard).length
  assert.equal! 2, game.instance_variable_get(:@enemy_energy)
  29.times { game.update_battle_animation }
  assert.equal! 2, game.instance_variable_get(:@enemy_energy)
  game.update_battle_animation
  assert.equal! 3, game.instance_variable_get(:@enemy_energy)
  54.times { game.update_battle_animation }
  assert.equal! 4, game.instance_variable_get(:@enemy_energy)
end

def test_variable_attack_cards_offline_and_replay args, assert
  game = new_game
  anteater = game.make_unit('anteater', false, 6)
  moon = game.make_unit('moon', false, 6)
  masochist = game.make_unit('masochist', false, 6)
  masochist[:hp] = 2
  attackers = [anteater, moon, masochist, nil]
  assert.equal! 3, game.unit_attack(anteater, attackers)
  assert.equal! 1, game.unit_attack(moon, attackers)
  assert.equal! 4, game.unit_attack(masochist, attackers)
  game.instance_variable_set(:@enemy_hp, 9)
  game.attack(attackers, [nil, nil, nil, nil], false)
  assert.equal! 1, game.instance_variable_get(:@enemy_hp)
  view = { 'me' => { 'hp' => 9, 'board' => [ { 'id' => 'anteater', 'hp' => 6, 'max_hp' => 6 }, { 'id' => 'moon', 'hp' => 6, 'max_hp' => 6 }, { 'id' => 'masochist', 'hp' => 2, 'max_hp' => 6 }, nil ], 'discard' => [] }, 'enemy' => { 'hp' => 9, 'board' => [nil, nil, nil, nil], 'discard_top' => nil } }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_wounds, [])
  3.times { |lane| game.online_strike({ owner: :me, lane: lane, target_lane: lane }) }
  assert.equal! 8, game.instance_variable_get(:@net_wounds).length
end

def test_empty_decks_never_recycle_discard args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@draw, [])
  game.instance_variable_set(:@hand, [])
  game.instance_variable_set(:@discard, [{ id: 'alpha', foil: true }])
  game.draw_card
  game.queue_draw
  assert.equal! [], game.instance_variable_get(:@hand)
  assert.equal! [], game.instance_variable_get(:@draw)
  assert.equal! [{ id: 'alpha', foil: true }], game.instance_variable_get(:@discard)
  assert.equal! [], game.instance_variable_get(:@animation_queue)
  game.instance_variable_set(:@enemy_draw, [])
  game.instance_variable_set(:@enemy_hand, [])
  game.instance_variable_set(:@enemy_discard, ['snake', 'double'])
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_draw, duration: 30 }])
  30.times { game.update_battle_animation }
  assert.equal! [], game.instance_variable_get(:@enemy_hand)
  assert.equal! [], game.instance_variable_get(:@enemy_draw)
  assert.equal! ['snake', 'double'], game.instance_variable_get(:@enemy_discard)
end

def test_offline_drag_highlights_only_legal_destinations args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake', foil: true }])
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@player, [nil, game.make_unit('snake'), nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, game.make_unit('siren'), nil])
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  targets = game.battle_drop_targets
  assert.equal! [:lane, :lane, :lane, :lane, :discard], targets.map { |target| target[:kind] }
  assert.equal! [:siren, :occupied, nil, :siren, nil], targets.map { |target| target[:reason] }
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_boxes
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:x] == game.board_lane_x(2) && p[:y] == Main::PLAYER_ROW_Y && p[:path].to_s.include?('resources_b3e8b69/card_slots/frames/available_') }
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('card_slots/frames/unavailable_') }
  assert.equal! 0, args.outputs[:nest_scene].primitives.count { |p| p.is_a?(Hash) && p[:semantic_text] }
  game.render_battle_drop_captions
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'Slot' && p[:r] == 255 && p[:g] == 0 }
  game.instance_variable_set(:@language, 'ru')
  assert.equal! 'пластин', game.translate('scales')
  assert.equal! 'сброса', game.translate('discard')
  game.instance_variable_set(:@energy, 1)
  assert.equal! [:siren, :occupied, :energy, :siren, nil], game.battle_drop_targets.map { |target| target[:reason] }
  game.instance_variable_set(:@drag, { kind: :offline_board, index: 1, id: 'snake' })
  assert.equal! [:discard], game.battle_drop_targets.map { |target| target[:kind] }
  game.instance_variable_set(:@player, [nil, game.make_unit('hacker'), nil, nil])
  game.instance_variable_set(:@drag, { kind: :offline_board, index: 1, id: 'hacker' })
  assert.equal! :discard, game.battle_drop_targets[0][:reason]
  game.instance_variable_set(:@drag, nil)
  assert.equal! [], game.battle_drop_targets
end

# The discard slot is the one destination that pays, so its box says what a card
# dropped into it is worth, in the colour of an open slot and inside the frame.
def test_the_lit_discard_slot_says_what_a_card_pays args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  # The playable lanes speak too ('Play the card', covered by their own test);
  # this box promises what the discard pays.
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] && p[:x] >= Main::RIGHT_PILE_X }
  # A card of the hand pays one plate, and the caption says one: the drop grants
  # exactly what the box promises.
  assert.equal! ['Pitch a', 'card to', 'gain 1', 'scale'], prims.map { |p| p[:semantic_text] }
  assert.equal! [[0, 220, 220]], prims.map { |p| [p[:r], p[:g], p[:b]] }.uniq
  box_x = Main::RIGHT_PILE_X
  box_w = Main::CARD_W
  assert.true! prims.all? { |p| p[:x] >= box_x && p[:x] + p[:semantic_text].length * Main::GLYPH_CELL_W <= box_x + box_w },
    'the hint of the slot stays inside its frame'
  assert.true! prims.all? { |p| p[:y] >= Main::PLAYER_HAND_Y && p[:y] + Main::GLYPH_CELL_H <= Main::PLAYER_HAND_Y + Main::CARD_H },
    'the hint of the slot stays inside its frame'
  # A card of the table pays two plates, and the caption follows the card under
  # the cursor instead of being fixed.
  game.instance_variable_set(:@player, [game.make_unit('alpha'), nil, nil, nil])
  game.instance_variable_set(:@drag, { kind: :offline_board, index: 0, id: 'alpha' })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  assert.equal! ['Pitch a', 'card to', 'gain 2', 'scales'], prims.map { |p| p[:semantic_text] }
  # A hand card with NUTRITIOUS pays two plates from the hand as well.
  game.instance_variable_set(:@player, [nil, nil, nil, nil])
  game.instance_variable_set(:@hand, [{ id: 'snake', sigils: ['NUTRITIOUS'] }])
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] && p[:x] >= Main::RIGHT_PILE_X }
  assert.equal! ['Pitch a', 'card to', 'gain 2', 'scales'], prims.map { |p| p[:semantic_text] }
  # A card that cannot be discarded keeps the red refusal instead.
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@player, [nil, game.make_unit('hacker'), nil, nil])
  game.instance_variable_set(:@drag, { kind: :offline_board, index: 1, id: 'hacker' })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  assert.equal! ['This card', 'cannot be', 'discarded'], prims.map { |p| p[:semantic_text] }
  assert.equal! [[255, 0, 0]], prims.map { |p| [p[:r], p[:g], p[:b]] }.uniq
end

def test_drop_boxes_sit_above_the_table_and_under_every_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@draw, [{ id: 'snake' }])
  game.instance_variable_set(:@player, [nil, game.make_unit('snake'), nil, nil])
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  rect_of = lambda do |p|
    [p[:x], p[:y], p[:w], p[:h]]
  end
  overlap = lambda do |a, b|
    a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3]
  end
  [:battle, :online_battle].each do |screen|
    if screen == :battle
      game.instance_variable_set(:@screen, :battle)
      game.instance_variable_set(:@card_index, 0)
      args.outputs[:nest_scene].primitives.clear
      game.battle_screen
    else
      view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
        'me' => { 'hp' => 9, 'energy' => 2, 'hand' => ['snake'], 'deck' => [], 'discard' => [], 'board' => [nil, { 'id' => 'snake', 'hp' => 5 }, nil, nil] },
        'enemy' => { 'hp' => 9, 'energy' => 2, 'hand_count' => 0, 'deck_count' => 0, 'discard_top' => nil, 'board' => [nil, nil, nil, nil] } }
      game.instance_variable_set(:@screen, :online_battle)
      game.instance_variable_set(:@net_view, view)
      game.instance_variable_set(:@net_visual, view)
      game.instance_variable_set(:@net_animation, nil)
      game.instance_variable_set(:@net_steps, [])
      game.instance_variable_set(:@net_events, [])
      game.instance_variable_set(:@drag, { kind: :online_hand, index: 0, id: 'snake' })
      game.instance_variable_set(:@card_index, 0)
      args.outputs[:nest_scene].primitives.clear
      game.online_battle_screen
    end
    prims = args.outputs[:nest_scene].primitives
    table = prims.index { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('table_sprite.png') }
    boxes = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.include?('/card_slots/frames/') }
    cards = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.start_with?('nest_card_') }
    assert.true! !!table && !boxes.empty? && !cards.empty?, "empty scene on #{screen}"
    # On the table art...
    assert.true! boxes.min > table, "boxes are under the table art on #{screen}"
    # ...and under every slot marker, pile and card the table and the board draw.
    covered = cards.select { |c| boxes.any? { |b| overlap.call(rect_of.call(prims[c]), rect_of.call(prims[b])) } }
    assert.true! !covered.empty?, "no card over a box on #{screen}"
    assert.true! boxes.max < cards.min, "a card is drawn under a box on #{screen}"
    # The scale and wound tokens of the table are drawn over the boxes too.
    tokens = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.include?('screens/battle/') }
    assert.true! !tokens.empty? && tokens.min > boxes.max, "a table token is under a box on #{screen}"
    # The caption of a refused drop is still readable over the card.
    captions = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:semantic_text] == 'Slot' }
    assert.true! !captions.empty?, "no caption on #{screen}"
    assert.true! captions.min > covered.max, "caption is under the card on #{screen}"
  end
  # The hand outline keeps its place over the hand cards.
  game.instance_variable_set(:@drag, { kind: :offline_side_deck, id: 'mouse' })
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  prims = args.outputs[:nest_scene].primitives
  cards = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.start_with?('nest_card_') }
  outline = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path] == :solid && prims[i][:g] == 255 && prims[i][:b] == 255 }
  hand_cards = cards.select { |c| overlap.call(rect_of.call(prims[c]), [Main::HAND_LEFT, Main::PLAYER_HAND_Y, Main::HAND_RIGHT - Main::HAND_LEFT, Main::CARD_H]) }
  assert.true! !outline.empty? && !hand_cards.empty?
  assert.true! outline.min > hand_cards.max
end

def test_online_drag_highlights_mirrored_legal_destinations args, assert
  game = new_game
  view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
    'me' => { 'energy' => 2, 'hand' => ['snake'], 'board' => [nil, { 'id' => 'snake' }, nil, nil] },
    'enemy' => { 'board' => [nil, nil, nil, { 'id' => 'siren' }] } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_view, view)
  game.instance_variable_set(:@drag, { kind: :online_hand, index: 0, id: 'snake' })
  targets = game.battle_drop_targets
  assert.equal! [:lane, :lane, :lane, :lane, :discard], targets.map { |target| target[:kind] }
  assert.equal! [nil, :siren, :occupied, :siren, nil], targets.map { |target| target[:reason] }, 'server lane 3 is player two visual lane 0'
  view['me']['energy'] = 1
  assert.equal! [:energy, :siren, :occupied, :siren, nil], game.battle_drop_targets.map { |target| target[:reason] }
  game.instance_variable_set(:@drag, { kind: :online_board, index: 1, id: 'snake' })
  assert.equal! [:discard], game.battle_drop_targets.map { |target| target[:kind] }
  view['me']['board'][1] = { 'id' => 'hacker' }
  game.instance_variable_set(:@drag, { kind: :online_board, index: 1, id: 'hacker' })
  assert.equal! :discard, game.battle_drop_targets[0][:reason]
  view['turn'] = 0
  assert.equal! [], game.battle_drop_targets
end

def test_transition_three_phases_and_locked_input args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@in_tick, true)
  game.switch_screen(:play)
  assert.equal! :menu, game.instance_variable_get(:@screen)
  assert.equal! 0, game.transition_alpha
  7.times { game.advance_transition }
  assert.true! game.transition_alpha > 0 && game.transition_alpha < 255
  8.times { game.advance_transition }
  assert.equal! 255, game.transition_alpha
  assert.equal! :menu, game.instance_variable_get(:@screen)
  14.times { game.advance_transition }
  assert.equal! 255, game.transition_alpha
  game.advance_transition
  assert.equal! :play, game.instance_variable_get(:@screen)
  assert.equal! 255, game.transition_alpha
  7.times { game.advance_transition }
  assert.true! game.transition_alpha > 0 && game.transition_alpha < 255
  8.times { game.advance_transition }
  assert.equal! nil, game.instance_variable_get(:@transition)
  assert.equal! 0, game.transition_alpha
  game.instance_variable_set(:@in_tick, false)
end

def test_transition_cover_stretches_until_the_destination_has_rendered args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_login)
  game.instance_variable_set(:@in_tick, true)
  game.switch_screen(:account_password, ready_frames: 3)
  # The fade-out ends and the screen is switched in behind the opaque cover.
  (Main::TRANSITION_PHASE_TICKS * 2).times { game.advance_transition }
  assert.equal! :account_password, game.instance_variable_get(:@screen)
  assert.equal! 255, game.transition_alpha
  # Without real renders behind the cover, the cover stays: the zero-alpha
  # segment stretches instead of revealing a half-loaded destination.
  10.times { game.advance_transition }
  assert.true! !!game.instance_variable_get(:@transition), 'the transition waits behind its cover'
  assert.equal! 255, game.transition_alpha
  # Each real render of the destination counts; the reveal begins only once
  # the owed frames are drawn, and then runs the usual fifteen ticks.
  2.times do
    game.render_scene(false)
    game.advance_transition
    assert.equal! 255, game.transition_alpha
  end
  game.render_scene(false)
  game.advance_transition
  assert.true! game.transition_alpha < 255, 'the reveal starts once the destination is ready'
  20.times { game.advance_transition }
  assert.equal! nil, game.instance_variable_get(:@transition)
  game.instance_variable_set(:@in_tick, false)
end

def test_name_check_reaches_the_password_screen_through_a_transition args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_login)
  game.instance_variable_get(:@account_fields)[:password] = 'secret'
  # In a real tick the answer is processed inside the frame, so the switch
  # to the password screen must ride the transition, not jump straight in.
  game.instance_variable_set(:@in_tick, true)
  game.account_response(:name_check, { 'password_required' => true, 'password_sent_email' => 'player@example.com' })
  assert.equal! :account_login, game.instance_variable_get(:@screen), 'no instant jump to the password screen'
  transition = game.instance_variable_get(:@transition)
  assert.equal! :account_password, transition[:to]
  assert.equal! Main::TRANSITION_PHASE_TICKS, transition[:need], 'the cover waits for the destination frames'
  assert.equal! :password, game.instance_variable_get(:@account_focus)
  assert.equal! '', game.instance_variable_get(:@account_fields)[:password]
  assert.equal! 'player@example.com', game.instance_variable_get(:@password_sent_email)
  # Driven the way tick_frame drives it, the transition lands on the password
  # screen and finishes.
  90.times do
    break unless game.instance_variable_get(:@transition)
    game.advance_transition
    game.render_scene(false)
  end
  assert.equal! nil, game.instance_variable_get(:@transition)
  assert.equal! :account_password, game.instance_variable_get(:@screen)
  game.instance_variable_set(:@in_tick, false)
end

def test_every_editor_field_target_is_opened_at_boot args, assert
  game = new_game
  game.tick args
  # A fresh render target flashes the checkerboard: the password field's
  # target must already exist before the password screen can show it.
  SnakeNestTextEditor::EDITOR_TARGET_FIELDS.each do |field|
    target = args.outputs["nest_editor_#{field}".to_sym]
    assert.equal! [1280, 720], [target.w, target.h], "the #{field} target is warmed at boot"
  end
  # Launch rests on the SN choice, which draws no editor field at all: every
  # target still waits warmed for its first real use.
  assert.true! !!(game.instance_variable_get(:@editor_targets_warm)[:nest_editor_username])
  assert.true! !!(game.instance_variable_get(:@editor_targets_warm)[:nest_editor_password])
  assert.true! !!(game.instance_variable_get(:@editor_targets_warm)[:nest_editor_email])
  # The first real password field drops its warm pixel, like the first card.
  game.instance_variable_set(:@screen, :account_password)
  game.account_password_screen
  assert.true! !game.instance_variable_get(:@editor_targets_warm)[:nest_editor_password]
  assert.true! !!(game.instance_variable_get(:@editor_targets_warm)[:nest_editor_email])
end

def test_offline_overkill_awards_one_fang_per_extra_direct_wound args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@player, [game.make_unit('alpha'), game.make_unit('snake'), nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@enemy_hp, 1)
  # The first turn of a battle has no attack phase; this test strikes on turn two.
  game.instance_variable_set(:@battle_first_turn, false)
  game.end_turn(:side)
  30.times { game.update_battle_animation }
  65.times { game.update_battle_animation }
  assert.equal! 0, game.instance_variable_get(:@fangs)
  18.times { game.update_battle_animation }
  assert.equal! 0, game.instance_variable_get(:@enemy_hp)
  assert.equal! 0, game.instance_variable_get(:@fangs)
  18.times { game.update_battle_animation }
  assert.equal! 1, game.instance_variable_get(:@fangs)
  18.times { game.update_battle_animation }
  assert.equal! 2, game.instance_variable_get(:@fangs)
  game.update_battle_animation
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
  assert.equal! 4, game.instance_variable_get(:@fangs), 'a victory pays two rubies on top of two overkill wounds'
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@fangs), 'fangs persist between battles'
  game.instance_variable_set(:@boss_battle, false)
  game.won_battle
  assert.equal! 6, game.instance_variable_get(:@fangs), 'a normal win pays exactly two rubies'
  game.start_battle
  game.instance_variable_set(:@boss_battle, true)
  game.won_battle
  assert.equal! 10, game.instance_variable_get(:@fangs), 'a boss win pays four rubies'
  game.won_battle
  assert.equal! 10, game.instance_variable_get(:@fangs), 'the same victory never pays twice'
  game.start_run
  game.start_battle
  assert.equal! 0, game.instance_variable_get(:@fangs), 'a new run starts without fangs'
end

def test_the_first_turn_of_a_battle_has_no_attack_phase args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  assert.equal! true, game.instance_variable_get(:@battle_first_turn)
  game.instance_variable_set(:@player, [game.make_unit('alpha'), nil, nil, nil])
  game.end_turn_after_draw
  queue = game.instance_variable_get(:@animation_queue)
  assert.true! queue.none? { |step| step[:type] == :attack }, 'the first turn of the first player strikes no blows'
  assert.true! queue.none? { |step| step[:type] == :collect_wounds && step[:side] == :player }
  assert.equal! false, game.instance_variable_get(:@battle_first_turn)
  game.instance_variable_set(:@animation_queue, [])
  game.end_turn_after_draw
  queue = game.instance_variable_get(:@animation_queue)
  assert.true! queue.any? { |step| step[:type] == :attack && step[:side] == :player }, 'from the second turn the attacks resolve as usual'
  # The enemy opening is skipped the same way when the enemy moves first.
  game.instance_variable_set(:@battle_first_turn, true)
  game.instance_variable_set(:@enemy, [game.make_unit('alpha'), nil, nil, nil])
  game.instance_variable_set(:@animation, { type: :enemy_phase, elapsed: 0, duration: 1 })
  game.instance_variable_set(:@animation_queue, [])
  game.update_battle_animation
  queue = game.instance_variable_get(:@animation_queue)
  assert.true! queue.none? { |step| step[:type] == :attack }, 'the first enemy turn strikes no blows either'
  assert.equal! false, game.instance_variable_get(:@battle_first_turn)
  game.instance_variable_set(:@animation, { type: :enemy_phase, elapsed: 0, duration: 1 })
  game.instance_variable_set(:@animation_queue, [])
  game.update_battle_animation
  queue = game.instance_variable_get(:@animation_queue)
  assert.true! queue.any? { |step| step[:type] == :attack && step[:side] == :enemy }, 'from the second enemy turn the attacks resolve'
end

def test_the_choice_of_three_is_taken_by_dragging_into_the_main_deck args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }])
  game.instance_variable_set(:@run_earned_foils, [])
  game.begin_bonus(:cards, :map)
  choices = game.instance_variable_get(:@bonus_choices)
  assert.equal! 3, choices.length
  # A drop over the room, outside the deck zone, takes nothing.
  game.instance_variable_set(:@drag, { kind: :bonus_choice, index: 0, id: choices[0], start_x: 395, start_y: 330, dx: 0, dy: 0 })
  args.inputs.mouse.buttons.left.up = TestClick.new(640, 640)
  assert.equal! false, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.equal! 1, game.instance_variable_get(:@run_deck).length
  assert.equal! :bonus, game.instance_variable_get(:@screen)
  # A drop over the main deck at the foot of the screen takes the card.
  game.instance_variable_set(:@drag, { kind: :bonus_choice, index: 1, id: choices[1], start_x: 565, start_y: 330, dx: 0, dy: 0 })
  args.inputs.mouse.buttons.left.up = TestClick.new(640, Main::PLAYER_HAND_Y + 40)
  assert.equal! true, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.equal! 2, game.instance_variable_get(:@run_deck).length
  assert.equal! choices[1], game.card_id(game.instance_variable_get(:@run_deck)[1])
  assert.equal! :map, game.instance_variable_get(:@screen)
end

def test_the_choice_hint_waits_nine_seconds_blinks_four_times_and_is_red args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count)
  assert.equal! false, game.bonus_cards_hint_visible?
  game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count - 539)
  assert.equal! false, game.bonus_cards_hint_visible?
  # Four blinks of nine ticks on and nine off after the nine seconds.
  flashes = (0...72).count do |step|
    game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count - 540 - step)
    game.bonus_cards_hint_visible?
  end
  assert.equal! 36, flashes
  game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count - 540 - 72)
  assert.equal! true, game.bonus_cards_hint_visible?
  game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count - 5000)
  assert.equal! true, game.bonus_cards_hint_visible?
  # While it shows, the words are red.
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@run_deck, [])
  game.begin_bonus(:cards, :map)
  game.instance_variable_set(:@bonus_entered_at, Kernel.tick_count - 5000)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] == 'Choose 1 of 3 cards to add to your deck.' }
  assert.true! prims.any? { |p| [p[:r], p[:g], p[:b]] == [255, 0, 0] }, 'the hint is red'
end

def test_the_box_disappears_when_no_stranger_is_left args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  # Every regular card researched: the box holds nothing and shows nothing,
  # never the empty plate.
  game.instance_variable_set(:@glossary_seen, Main::CARDS.keys.dup)
  game.instance_variable_set(:@next_card, game.next_box_pick)
  assert.equal! nil, game.instance_variable_get(:@next_card)
  game.instance_variable_set(:@screen, :map)
  assert.true! !game.next_box_visible?
  args.outputs[:nest_scene].primitives.clear
  game.render_next_box
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  assert.true! prims.none? { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_PLATE_PATH || p[:path] == SnakeNestNextBox::NEXT_BOX_PLATE_EMPTY_PATH }
end

def test_the_main_deck_comes_back_from_every_battle args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  before = game.instance_variable_get(:@run_deck).map { |entry| game.card_id(entry) }.sort
  game.start_battle
  # The battle may empty its piles freely; the deck itself never leaves.
  game.instance_variable_set(:@hand, game.instance_variable_get(:@draw).dup)
  game.instance_variable_set(:@draw, [])
  game.instance_variable_set(:@discard, game.instance_variable_get(:@hand).dup)
  game.instance_variable_set(:@hand, [])
  game.won_battle
  after = game.instance_variable_get(:@run_deck).map { |entry| game.card_id(entry) }.sort
  assert.equal! before, after, 'every card is back in the main deck before the map'
end

def test_a_backpack_on_the_road_keeps_its_vouchers_in_the_stock args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  # A backpack waits on the first road, but it opens only from a joined node.
  game.instance_variable_get(:@map)[:backpacks][:backpack_first] = true
  game.instance_variable_get(:@map)[:node] = :door_in
  assert.equal! false, game.map_backpack_pressable?(:backpack_first)
  assert.equal! false, game.map_choose_backpack(:backpack_first)
  game.instance_variable_get(:@map)[:node] = :skull1
  assert.equal! true, game.map_backpack_pressable?(:backpack_first)
  assert.equal! true, game.map_choose_backpack(:backpack_first)
  assert.equal! :skull1, game.instance_variable_get(:@map)[:node], 'the pawn does not move for a backpack'
  assert.equal! :bonus, game.instance_variable_get(:@screen)
  assert.equal! true, game.instance_variable_get(:@bonus_backpack)
  choices = game.instance_variable_get(:@bonus_choices)
  assert.equal! 2, choices.length
  assert.equal! 2, choices.uniq.length
  assert.true! choices.all? { |id| game.glossary_seen.include?(id) }, 'a backpack voucher is for a studied card'
  deck_before = game.instance_variable_get(:@run_deck).length
  assert.equal! true, game.choose_bonus_card(0)
  assert.equal! deck_before, game.instance_variable_get(:@run_deck).length, 'the voucher brings no card into this hunt'
  assert.equal! [choices[0]], game.instance_variable_get(:@run_earned_foils)
  assert.equal! true, game.instance_variable_get(:@bonus_treasure_done)
  assert.equal! :bonus, game.instance_variable_get(:@screen), 'the encounter stays for the finish'
  # Back on the map the backpack is gone.
  game.complete_bonus
  assert.equal! :map, game.instance_variable_get(:@screen)
  assert.equal! false, game.instance_variable_get(:@map)[:backpacks][:backpack_first]
  assert.equal! false, game.map_backpack_pressable?(:backpack_first)
  # Finishing the hunt at a backpack keeps every voucher found.
  game.instance_variable_get(:@map)[:backpacks][:backpack_second] = true
  game.instance_variable_get(:@map)[:node] = :skull2
  assert.equal! true, game.map_choose_backpack(:backpack_second)
  taken = game.instance_variable_get(:@bonus_choices)[1]
  assert.equal! true, game.choose_bonus_card(1)
  game.finish_run_at_river
  assert.equal! :result, game.instance_variable_get(:@screen)
  assert.true! game.instance_variable_get(:@foils).include?(taken)
  assert.true! game.instance_variable_get(:@result_text).include?('backpack')
end

def test_pressing_the_main_deck_opens_it_full_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  game.instance_variable_set(:@phase_draw_choice, false)
  # A plain press on the pile opens the whole deck...
  game.instance_variable_set(:@drag, { kind: :offline_main_deck, index: 0, id: 'snake', start_x: Main::LEFT_PILE_X + 10, start_y: Main::PLAYER_HAND_Y + 10, dx: 10, dy: 10 })
  args.inputs.mouse.buttons.left.up = TestClick.new(Main::LEFT_PILE_X + 10, Main::PLAYER_HAND_Y + 10)
  assert.equal! true, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.equal! :run_deck_view, game.instance_variable_get(:@screen)
  # ...full-screen, with the standard back button leading back to the table.
  args.outputs[:nest_scene].primitives.clear
  game.run_deck_view_screen
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('MAIN DECK')
  assert.true! game.screen_back_available?
  game.screen_back
  assert.equal! :battle, game.instance_variable_get(:@screen)
  # But in the draw of the turn the press belongs to the draw, not the deck.
  game.instance_variable_set(:@phase_draw_choice, true)
  game.instance_variable_set(:@drag, { kind: :offline_main_deck, index: 0, id: 'snake', start_x: Main::LEFT_PILE_X + 10, start_y: Main::PLAYER_HAND_Y + 10, dx: 10, dy: 10 })
  args.inputs.mouse.buttons.left.up = TestClick.new(Main::LEFT_PILE_X + 10, Main::PLAYER_HAND_Y + 10)
  assert.equal! nil, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.equal! :battle, game.instance_variable_get(:@screen)
end

def test_escape_on_a_back_screen_walks_back args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  # Where the BACK button stands, ESC is the button: it pops the history.
  game.instance_variable_set(:@screen, :settings)
  game.instance_variable_set(:@screen_history, [:menu])
  game.escape_pressed
  assert.equal! :menu, game.instance_variable_get(:@screen), 'ESC on a back screen goes back'
  # A volume edit in progress keeps ESC for itself instead of leaving.
  game.instance_variable_set(:@screen, :sound_settings)
  game.instance_variable_set(:@screen_history, [:settings])
  game.instance_variable_set(:@volume_edit, :music)
  game.escape_pressed
  assert.equal! :sound_settings, game.instance_variable_get(:@screen), 'ESC ends the volume edit, it does not navigate'
  game.instance_variable_set(:@volume_edit, nil)
  # On the deck view of a hunt the BACK button still wins over the pause.
  game.instance_variable_set(:@screen, :run_deck_view)
  game.instance_variable_set(:@screen_history, [:battle])
  game.escape_pressed
  assert.equal! :battle, game.instance_variable_get(:@screen), 'ESC on the deck view goes back to the table'
  assert.equal! nil, game.instance_variable_get(:@hunt_pause), 'back wins over pause on the deck view'
end

def test_escape_in_a_hunt_opens_and_closes_its_pause args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  # ESC on the map is the PAUSE MENU crumb: the pause of the hunt opens.
  args.inputs.keyboard.key_down.escape = true
  game.tick args
  args.inputs.keyboard.key_down.escape = false
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause), 'ESC in a hunt opens its pause'
  # ESC again is CONTINUE HUNT.
  game.escape_pressed
  assert.equal! nil, game.instance_variable_get(:@hunt_pause), 'ESC closes the pause it opened'
  # On the surrender question ESC is NO: back to the pause menu.
  game.instance_variable_set(:@hunt_pause, :surrender)
  game.escape_pressed
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause), 'ESC on the surrender question returns to the pause menu'
  # On the main menu there is nowhere to go back to and no hunt to pause.
  game.hunt_pause_close
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@screen_history, [:menu])
  game.instance_variable_set(:@hunt_resume_screen, nil)
  game.escape_pressed
  assert.equal! :menu, game.instance_variable_get(:@screen), 'ESC on the main menu does nothing'
  assert.equal! nil, game.instance_variable_get(:@hunt_pause)
end

def test_deck_view_shows_remaining_main_deck_in_one_centered_row args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  # One card has been taken: the main deck that remains is shorter than the hunt deck.
  game.instance_variable_get(:@draw).pop
  remaining = game.instance_variable_get(:@draw).length
  assert.true! remaining < game.instance_variable_get(:@run_deck).length
  game.instance_variable_set(:@deck_view_source, :main)
  args.outputs[:nest_scene].primitives.clear
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  game.run_deck_view_screen
  cards = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('nest_card_') }
  assert.equal! remaining, cards.length, 'only the cards left in the main deck are shown'
  assert.equal! 1, cards.map { |p| p[:y] }.uniq.length, 'one horizontal line'
  assert.true! (cards.first[:x] + cards.last[:x] + Main::CARD_W - 1280).abs <= 2, 'the line is centred on the screen'
  # Tooltips answer the pointer here like anywhere else.
  first = cards.first
  args.inputs.mouse.x = first[:x] + 5
  args.inputs.mouse.y = first[:y] + 5
  game.instance_variable_set(:@tooltip, nil)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.run_deck_view_screen
  assert.equal! game.card_id(game.instance_variable_get(:@draw).first), game.instance_variable_get(:@tooltip)[:id]
  # The hunt deck source shows every card of the hunt under its own name.
  game.instance_variable_set(:@deck_view_source, :hunt)
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  args.outputs[:nest_scene].primitives.clear
  game.run_deck_view_screen
  hunt_cards = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('nest_card_') }
  assert.equal! game.instance_variable_get(:@run_deck).length, hunt_cards.length
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('HUNT DECK')
end

def test_map_shows_the_hunt_deck_and_the_location_number args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  assert.equal! :map, game.instance_variable_get(:@screen)
  args.outputs[:nest_scene].primitives.clear
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  game.instance_variable_set(:@click, nil)
  game.map_screen
  prims = args.outputs[:nest_scene].primitives
  deck = prims.select { |p| p.is_a?(Hash) && p[:path] == Main::CARD_BACK_PATH }
  assert.true! deck.any? { |p| p[:x] == SnakeNestMapScreen::HUNT_DECK_X }, 'the hunt deck stands on the map'
  texts = prims.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('Location: 1/4'), 'the location number sits at the foot of the map'
  game.instance_variable_set(:@location_number, 4)
  game.instance_variable_set(:@run_endless, false)
  args.outputs[:nest_scene].primitives.clear
  game.map_screen
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('Final Location'), 'the last location is named, not numbered'
  # Pressing the pile opens the hunt deck full-screen.
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@click, TestClick.new(SnakeNestMapScreen::HUNT_DECK_X + 10, SnakeNestMapScreen::HUNT_DECK_Y + 10))
  game.map_screen
  game.instance_variable_set(:@click, nil)
  assert.equal! :run_deck_view, game.instance_variable_get(:@screen)
  assert.equal! :hunt, game.instance_variable_get(:@deck_view_source)
end

def test_enemy_card_flip_draws_the_perspective_tilt args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@render_enemy_card, true)
  # Mid-hover the opposing card is turned towards the player and tilted in
  # three dimensions like the player's own cards, not one flat sprite.
  game.card_draw(:nest_card_0, 200, 200, Main::CARD_W, Main::CARD_H, [0.6, -0.4, 1.0], [255, 255, 255], 1.0)
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 }
  assert.true! prims.length > 1, 'the flipped card is projected piece by piece'
  assert.true! prims.all? { |p| p.key?(:x2) }, 'every piece carries the hover tilt'
  # Halfway through the turn the card stands across the other diagonal: the
  # roll is really applied to the projection.
  args.outputs[:nest_scene].primitives.clear
  game.card_draw(:nest_card_0, 200, 200, Main::CARD_W, Main::CARD_H, [0.0, 0.0, 1.0], [255, 255, 255], 0.5)
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 }
  xs = prims.flat_map { |p| [p[:x], p[:x2], p[:x3]] }
  ys = prims.flat_map { |p| [p[:y], p[:y2], p[:y3]] }
  assert.true! (xs.max - xs.min) > (ys.max - ys.min), 'mid-flip the projected card is rolled a quarter turn'
end

def test_run_card_merge_and_sacrifice_preserve_modifiers args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  deck = game.instance_variable_get(:@run_deck)
  assert.equal! false, game.merge_run_cards(0, 2), 'different cards do not merge'
  assert.equal! true, game.merge_run_cards(0, 1)
  merged = deck[0]
  assert.equal! 'snake', merged[:id]
  assert.equal! false, merged[:foil]
  assert.equal! 2, merged[:dice]
  assert.equal! 2, merged[:attack_multiplier]
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils), 'original foil collection unchanged'
  assert.equal! true, game.sacrifice_run_card(2, 0)
  assert.equal! ['ALPHA'], deck[0][:sigils]
  assert.equal! false, game.sacrifice_run_card(0, 0)
  game.instance_variable_set(:@hand, [])
  game.instance_variable_set(:@draw, [deck[0]])
  game.queue_draw
  30.times { game.update_battle_animation }
  in_hand = game.instance_variable_get(:@hand)[0]
  assert.equal! 2, in_hand[:dice]
  assert.equal! ['ALPHA'], in_hand[:sigils]
  game.instance_variable_set(:@selected, 0)
  game.instance_variable_set(:@energy, 2)
  game.play_card(0)
  30.times { game.update_battle_animation }
  unit = game.instance_variable_get(:@player)[0]
  assert.true! unit[:hp] >= 2 && unit[:hp] <= 12
  assert.equal! 2, game.unit_attack(unit, [unit, nil, nil, nil])
  assert.equal! 1, game.sigil_count(unit, 'ALPHA')
  assert.equal! 2, game.instance_variable_get(:@animation_queue)[0][:rolls].length
  36.times { game.update_battle_animation }
  game.attack_one([game.make_unit('poison'), nil, nil, nil], game.instance_variable_get(:@player), true, 0)
  discarded = game.instance_variable_get(:@discard)[-1]
  assert.equal! 2, discarded[:dice]
  assert.equal! 2, discarded[:attack_multiplier]
  assert.equal! ['ALPHA'], discarded[:sigils]
end

def test_duplicate_merged_sigils_stack args, assert
  game = new_game
  game.instance_variable_set(:@run_deck, [{ id: 'alpha', foil: true }, { id: 'alpha', foil: false }, { id: 'snake', foil: false }])
  assert.equal! true, game.merge_run_cards(0, 1)
  entry = game.instance_variable_get(:@run_deck)[0]
  assert.equal! ['ALPHA', 'ALPHA'], entry[:sigils]
  alpha = game.make_unit('alpha', false, 6, entry)
  game.instance_variable_set(:@enemy_hp, 9)
  game.attack([nil, alpha, game.make_unit('snake'), nil], [nil, nil, nil, nil], false)
  assert.equal! 4, game.instance_variable_get(:@enemy_hp), 'merged alpha deals 2, then grants +2 to neighbor'
end

def test_location_routes_and_motion args, assert
  game = new_game
  game.new_location
  map = game.instance_variable_get(:@map)
  assert.equal! :door_in, map[:node], 'every location starts on its left door'
  assert.equal! [:skull1, :bonus1], game.map_available, 'the door opens both routes'
  assert.equal! false, game.map_choose(:boss)
  assert.equal! true, game.map_choose(:skull1)
  assert.equal! [], game.map_available
  assert.equal! 'sprites/nest/map/pawn/moving_00.png', game.map_pawn_path(map[:motion])
  21.times { game.update_map_motion }
  assert.equal! 'sprites/nest/map/pawn/moving_04.png', game.map_pawn_path(map[:motion])
  21.times { game.update_map_motion }
  assert.equal! [416.0, 552.0], game.map_position, 'the pawn lands on the first skull'
  assert.equal! 'sprites/nest/map/pawn/moving_07.png', game.map_pawn_path(map[:motion])
  assert.equal! 'sprites/nest/map/pawn/idle.png', game.map_pawn_path(nil)
  assert.equal! nil, game.take_map_arrival
  17.times { game.update_map_motion }
  assert.equal! nil, game.take_map_arrival
  game.update_map_motion
  assert.equal! :skull1, game.take_map_arrival
  assert.equal! nil, game.take_map_arrival
  # The door stays visited, so the route back to it closes; the first skull
  # forks to the second one and across to the second bonus.
  assert.equal! [:skull2, :bonus2], game.map_available
  game.map_choose(:skull2)
  60.times { game.update_map_motion }
  assert.equal! :skull2, game.take_map_arrival
  assert.equal! [:boss, :bonus1], game.map_available, 'the upper route ends on the boss and forks across'
  game.map_choose(:boss)
  60.times { game.update_map_motion }
  assert.equal! :boss, game.take_map_arrival
  assert.true! game.map_available.include?(:door_out), 'the boss opens the right door'
  assert.true! game.map_available.include?(:bonus2), 'and the lower route'
end

def test_location_generation_and_render args, assert
  game = new_game
  game.tick args
  previous = nil
  100.times do
    game.new_location(previous)
    pair = game.instance_variable_get(:@map)[:bonuses]
    assert.equal! 2, pair.uniq.length
    assert.true! previous.nil? || (pair & previous).empty?
    previous = pair
  end
  game.instance_variable_set(:@screen, :map)
  game.tick args
  assert.equal! :map, game.instance_variable_get(:@screen)
end

def test_the_boss_stands_on_the_row_of_the_doors args, assert
  game = new_game
  game.tick args
  door_in = Main::MAP_NODES[:door_in]
  door_out = Main::MAP_NODES[:door_out]
  boss = Main::MAP_NODES[:boss]
  skull2 = Main::MAP_NODES[:skull2]
  # The map of the drop is one middle row and two routes over and under it: the
  # doors sit at the ends of that row and the boss ends the hunt on it, right of
  # the last battle and left of the exit door. Nothing may lift it onto the row
  # of the skulls.
  assert.equal! door_in[:y], door_out[:y], 'the doors share one row'
  assert.equal! door_in[:y], boss[:y], 'the boss stands on the row of the doors'
  assert.true! boss[:x] > skull2[:x], 'the boss is right of the battles'
  assert.true! boss[:x] < door_out[:x], 'the boss is left of the exit door'
  # One plate of the drop is 256x192, so the boss keeps its plate clear of the
  # plate of the door it hands the hunt to.
  assert.true! boss[:x] + (Main::MAP_BOX_W / 2) < door_out[:x] - (Main::MAP_BOX_W / 2) + 1,
                'the plate of the boss does not run into the plate of the exit door'
  assert.true! boss[:y] + (Main::MAP_BOX_H / 2) <= skull2[:y] - (Main::MAP_BOX_H / 2),
                'the plate of the boss does not run into the plate of the last battle'
end

def test_playable_map_shop_and_boss_loop args, assert
  game = new_game
  game.tick args
  game.start_run
  assert.equal! :map, game.instance_variable_get(:@screen)
  game.map_choose(:skull1)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  assert.equal! :battle, game.instance_variable_get(:@screen)
  assert.equal! 1, game.instance_variable_get(:@encounter)
  game.won_battle
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
  game.instance_variable_set(:@click, TestClick.new(600, 300))
  game.encounter_result_screen
  assert.equal! :shop, game.instance_variable_get(:@screen), 'the shop follows the battle'
  game.instance_variable_set(:@shop_offers, [:cards, :merge, :remove])
  game.instance_variable_set(:@fangs, 5)
  assert.equal! true, game.buy_shop_offer(0)
  assert.equal! 3, game.instance_variable_get(:@fangs)
  game.switch_screen(:shop)
  game.leave_shop
  assert.equal! :map, game.instance_variable_get(:@screen), 'the shop hands the map back'
  assert.equal! [:skull2, :bonus2], game.map_available
  game.map_choose(:skull2)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  game.won_battle
  game.switch_screen(:shop)
  game.leave_shop
  game.map_choose(:boss)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  assert.equal! true, game.instance_variable_get(:@boss_battle)
  game.won_battle
  game.switch_screen(:shop)
  game.leave_shop
  assert.equal! :map, game.instance_variable_get(:@screen), 'the boss shop hands the map back too'
  assert.equal! 1, game.instance_variable_get(:@location_number)
  game.map_choose(:door_out)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  assert.equal! 2, game.instance_variable_get(:@location_number), 'the right door closes the location'
end

def test_map_route_frame_stays_whole_with_a_float_tick args, assert
  game = new_game
  game.tick args
  step = SnakeNestMapScreen::LINE_FRAME_TICKS
  frames = SnakeNestMapScreen::LINE_FRAMES
  assert.equal! '05', game.map_route_frame(step * 5 + 0.7)
  assert.equal! '23', game.map_route_frame(step * 23 + 0.99)
  assert.equal! '00', game.map_route_frame(step * frames + 0.5)
  # No floating tail may leak into the file name of an animated route tile.
  6.times do |index|
    name = game.map_route_frame((step * index) + 0.25)
    assert.equal! 2, name.length
    assert.true! name.match?(/\A\d\d\z/)
  end
end

def test_number_report_names_the_engine_types args, assert
  report = SnakeNestBoot.number_report
  assert.true! report.include?('numbers tick=')
  assert.true! report.include?('float_to_i=')
  assert.true! report.include?('quotient=')
  assert.true! report.include?('even=')
  # Written once per launch and again into a crash file, so a stopped frame can
  # be read without guessing at the engine's numeric types.
  assert.true! report.include?('even=yes')
end

def test_crash_panel_shows_the_trace_and_the_build args, assert
  game = new_game
  game.tick args
  message = '* ERROR: ** method_missing: even? ** instance: 0.0 ** on class: Float ** with modules: [NumericDeprecated, ValueType, Comparable]' * 2
  error = RuntimeError.new(message)
  error.set_backtrace(['app/battle_phases.rb:303:in draw_deny_flash?', 'app/main_part3.rb:412:in render'])
  game.instance_variable_set(:@crash, nil)
  game.crash_capture(error)
  args.outputs.primitives.clear
  game.crash_present
  rows = args.outputs.primitives.map { |p| p.is_a?(Hash) ? p[:text].to_s : '' }
  # The message is cut into consecutive pieces, never repeated: the backtrace
  # stays on the panel instead of being pushed off it.
  assert.true! rows.any? { |r| r.include?('battle_phases.rb:303') }
  assert.true! rows.any? { |r| r.include?('main_part3.rb:412') }
  assert.equal! 1, rows.count { |r| r.start_with?('RuntimeError:') }
  pieces = rows.find_all { |r| r.include?('method_missing') }
  assert.true! pieces.length >= 2
  assert.equal! pieces.uniq.length, pieces.length
  # Which build died, so a screenshot alone identifies it.
  build = rows.find { |r| r.start_with?('BUILD v') }
  assert.true! !!build
  assert.true! build.include?(SnakeNestRelease::CLIENT_VERSION.to_s)
  assert.true! build.include?(SnakeNestBuild::ID)
  # The version is printed once, whatever the id already carries: an archive is
  # packed with "v27 <fingerprint>" and must not read "v27 v27 <fingerprint>".
  version = SnakeNestRelease::CLIENT_VERSION.to_s
  assert.equal! 1, build.scan(/v#{version}\b/).length, build
  assert.equal! "v#{version} dev build", game.crash_build_stamp
  stamp = game.crash_build_stamp
  assert.equal! 1, stamp.scan("v#{version}").length
end

def test_draw_deny_flash_never_needs_even args, assert
  game = new_game
  game.tick args
  # Whatever the engine hands out for tick_count, the blink is whole-number %.
  [0.0, 4.5, 9.25, -3.0].each do |offset|
    game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - offset)
    flash = game.draw_deny_flash?
    assert.true! [true, false].include?(flash)
  end
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count)
  assert.equal! true, game.draw_deny_flash?
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS)
  assert.equal! false, game.draw_deny_flash?
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - (2 * SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS))
  assert.equal! true, game.draw_deny_flash?
end

def test_map_route_tiles_follow_the_direction_of_travel args, assert
  game = new_game
  game.tick args
  # The tile is turned exactly along the way from the first node to the
  # second: no folding back to a quarter turn, in either direction.
  checked = 0
  Main::MAP_EDGES.each do |from, destinations|
    destinations.each do |to|
      a = Main::MAP_NODES[from]
      b = Main::MAP_NODES[to]
      [[a, b], [b, a]].each do |one, two|
        dx = two[:x] - one[:x]
        dy = two[:y] - one[:y]
        length = Math.sqrt((dx * dx) + (dy * dy))
        angle = game.map_route_angle(dx / length, dy / length)
        expected = Math.atan2(dy, dx) * 180.0 / Math::PI
        assert.true! (angle - expected).abs < 0.001
        checked += 1
      end
    end
  end
  assert.true! checked >= 14
  # Straight right is level; straight left is turned all the way round, so
  # the dash still streams in the direction of travel.
  assert.equal! 0.0, game.map_route_angle(1.0, 0.0)
  assert.equal! 180.0, game.map_route_angle(-1.0, 0.0)
  # Opposite ways of travel are half a turn apart, never folded together.
  assert.true! (game.map_route_angle(-0.8, 0.6) - 143.13).abs < 0.1
  assert.true! (game.map_route_angle(0.8, -0.6) + 36.87).abs < 0.1
  assert.true! ((game.map_route_angle(0.8, -0.6) - game.map_route_angle(-0.8, 0.6)).abs - 180.0).abs < 0.001
  # Every tile of the drawn map obeys the same rule.
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  args.outputs[:nest_scene].primitives.clear
  game.render_scene(false)
  tiles = args.outputs[:nest_scene].primitives.select do |p|
    p.is_a?(Hash) && p[:path].to_s.include?('other/line/')
  end
  assert.true! tiles.length > 5
  tiles.each do |tile|
    assert.true! tile[:angle].abs <= 180.0001
  end
  # The two crossroads of the lens are turned through half a turn: their
  # tiles stream against the journey order, from the later node back.
  angles = tiles.map { |tile| tile[:angle] }
  SnakeNestMapScreen::REVERSED_ROUTES.each do |one_key, two_key|
    one = Main::MAP_NODES[one_key]
    two = Main::MAP_NODES[two_key]
    dx = two[:x] - one[:x]
    dy = two[:y] - one[:y]
    journey = Math.atan2(dy, dx) * 180.0 / Math::PI
    reversed = journey > 0 ? journey - 180.0 : journey + 180.0
    assert.true! angles.any? { |angle| (angle - reversed).abs < 0.1 },
      "the #{one_key}..#{two_key} road streams against the journey"
    assert.true! angles.none? { |angle| (angle - journey).abs < 0.1 },
      "no tile of the #{one_key}..#{two_key} road streams with the journey"
  end
end

def test_map_tooltip_stays_inside_its_plate_and_over_the_breadcrumbs args, assert
  game = new_game
  game.tick args
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  door = Main::MAP_NODES[:door_in]
  args.inputs.mouse.x = door[:x]
  args.inputs.mouse.y = door[:y]
  args.outputs[:nest_scene].primitives.clear
  game.render_scene(false)
  overlay = game.instance_variable_get(:@tooltip_overlay_primitives)
  assert.true! !!overlay && overlay.length > 4
  # The plate is the nine-slice of the drop, and the title sits in its head.
  slices = overlay.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
  assert.equal! 9, slices.length
  top = slices.map { |p| p[:y] + p[:h] }.max
  bottom = slices.map { |p| p[:y] }.min
  title = overlay.find { |p| p.is_a?(Hash) && p[:semantic_text].to_s == 'DOOR' }
  assert.true! !!title
  assert.true! title[:y] + title[:h] <= top, "title top #{title[:y] + title[:h]} over plate top #{top}"
  # Inside the title cell of the plate: art rows 17-24 of the sheet at two pixels
  # per art pixel, which is one glyph row of the container exactly.
  assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK, top - (title[:y] + title[:h])
  assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK + SnakeNestResourceCards::TOOLTIP_TEXT_H,
                top - title[:y]
  # The text under the title stays inside the plate too.
  body = overlay.select { |p| p.is_a?(Hash) && p[:semantic_text].to_s.start_with?('Transition') }
  assert.true! body.any?
  body.each { |glyph| assert.true! glyph[:y] >= bottom }
  # Nothing of the tooltip is left in the scene under the breadcrumbs.
  scene = args.outputs[:nest_scene].primitives
  assert.equal! 0, scene.count { |p| p.is_a?(Hash) && p[:semantic_text].to_s == 'DOOR' }
  # And it is composited after the strip, not before it.
  args.outputs.primitives.clear
  game.present_scene
  out = args.outputs.primitives
  strip = out.index { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') && p[:angle] == 90 }
  tip = out.index { |p| p.is_a?(Hash) && p[:semantic_text].to_s == 'DOOR' }
  assert.true! !!strip && !!tip
  assert.true! tip > strip
end

def test_run_lossable_vouchers_and_no_egress_anywhere args, assert
  game = new_game
  game.tick args
  # Four IMMORTAL starters and one ordinary voucher of the collection.
  game.instance_variable_set(:@foils, ['snake', 'snake', 'double', 'alpha', 'cobra'])
  # Four IMMORTAL starters staked, nothing found yet: nothing to lose.
  game.instance_variable_set(:@immortal_voucher_indices, [0, 1, 2, 3])
  game.instance_variable_set(:@run_staked_indices, [0, 1, 2, 3])
  game.instance_variable_set(:@run_earned_foils, [])
  game.instance_variable_set(:@location_number, 1)
  assert.equal! 0, game.run_lossable_vouchers
  # A voucher found in the run can be lost.
  game.instance_variable_set(:@run_earned_foils, ['snake'])
  assert.equal! 1, game.run_lossable_vouchers
  # A staked voucher without the mark counts on its own.
  game.instance_variable_set(:@run_earned_foils, [])
  game.instance_variable_set(:@run_staked_indices, [0, 4])
  assert.equal! 1, game.run_lossable_vouchers
  # The egress is gone from the game: no pool and no location offers it.
  assert.equal! false, game.bonus_pool.include?(:river)
  assert.equal! false, Main::MAP_BONUSES.include?(:river)
  assert.equal! false, Main::BONUS_ART.key?(:river)
  40.times do
    game.new_location
    pair = game.instance_variable_get(:@map)[:bonuses]
    assert.equal! false, pair.include?(:river)
    assert.equal! 2, pair.length
  end
  # Each backpack place is rolled on its own quarter: over many locations
  # every place waits sometimes and stays empty sometimes.
  seen = Hash.new(0)
  empty = Hash.new(0)
  200.times do
    game.new_location
    packs = game.instance_variable_get(:@map)[:backpacks]
    Main::MAP_BACKPACK_SPOTS.each_key do |spot|
      assert.true! [true, false].include?(packs[spot])
      packs[spot] ? seen[spot] += 1 : empty[spot] += 1
    end
  end
  Main::MAP_BACKPACK_SPOTS.each_key do |spot|
    assert.true! seen[spot] > 20 && empty[spot] > 20, "the backpack chance of #{spot} is a quarter"
  end
  # The pair never repeats the kinds of the previous location.
  20.times do
    game.new_location([:cards, :merge])
    pair = game.instance_variable_get(:@map)[:bonuses]
    assert.equal! false, pair.include?(:cards) || pair.include?(:merge)
  end
end

def test_map_conduit_is_a_thick_band_under_the_boxes args, assert
  game = new_game
  game.tick args
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  args.outputs[:nest_scene].primitives.clear
  game.render_scene(false)
  prims = args.outputs[:nest_scene].primitives
  width = SnakeNestMapScreen::CONNECTOR_WIDTH
  bands = prims.select { |p| p.is_a?(Hash) && p[:path] == :solid && p[:h] == width }
  # One band per edge of the lens, crossroads included, and each is as thick as
  # the drop says: a :line primitive used to collapse the conduit to a single pixel.
  assert.equal! 9, bands.length
  bands.each do |band|
    assert.equal! width, band[:h]
    assert.equal! 0, band[:r]
    assert.equal! 0, band[:g]
    assert.equal! 0, band[:b]
    assert.equal! 255, band[:a]
    assert.true! band[:w] > band[:h]
  end
  # The band between the left door and the first skull is turned to its edge.
  door = Main::MAP_NODES[:door_in]
  skull = Main::MAP_NODES[:skull1]
  length = Math.sqrt(((skull[:x] - door[:x])**2) + ((skull[:y] - door[:y])**2))
  band = bands.find { |b| (b[:w] - length).abs < 1.0 }
  assert.true! !!band
  assert.true! (band[:angle] - 35.22).abs < 0.1
  # Under the plates: every band is drawn before the first box of a node.
  first_box = prims.index { |p| p.is_a?(Hash) && p[:path].to_s.include?('node/bg/box') }
  last_band = prims.rindex { |p| p.is_a?(Hash) && p[:path] == :solid && p[:h] == width }
  assert.true! first_box > last_band
  # No hairline is left behind.
  assert.equal! 0, prims.count { |p| p.is_a?(Hash) && p[:primitive_marker] == :line }
end

def test_map_bonus_branch_skips_the_first_battle args, assert
  game = new_game
  game.tick args
  game.start_run
  game.map_choose(:bonus1)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  assert.equal! :bonus, game.instance_variable_get(:@screen), 'the lower left star is a bonus'
  game.complete_bonus
  assert.equal! [:bonus2, :skull2], game.map_available, 'the two bonus stars chain together'
  game.map_choose(:bonus2)
  60.times { game.update_map_motion }
  game.enter_map_node(game.take_map_arrival)
  assert.equal! :bonus, game.instance_variable_get(:@screen)
  game.complete_bonus
  assert.true! game.map_available.include?(:boss), 'both bonus stars reach the boss'
end

def test_bonus_foils_only_persist_at_river args, assert
  game = new_game
  def game.save_collection; end
  game.tick args
  game.start_run
  original = game.instance_variable_get(:@foils).dup
  game.begin_bonus(:treasure, :map)
  choice = game.instance_variable_get(:@bonus_choices)[0]
  game.choose_bonus_card(0)
  assert.equal! original, game.instance_variable_get(:@foils)
  assert.equal! [choice], game.instance_variable_get(:@run_earned_foils)
  game.lost_battle
  assert.equal! original, game.instance_variable_get(:@foils)
  assert.equal! [], game.instance_variable_get(:@run_earned_foils)
  game.instance_variable_set(:@foils, original.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  assert.equal! [], game.instance_variable_get(:@run_earned_foils)
  game.begin_bonus(:treasure, :map)
  choice = game.instance_variable_get(:@bonus_choices)[0]
  game.choose_bonus_card(0)
  game.finish_run_at_river
  assert.equal! original + [choice], game.instance_variable_get(:@foils)
  assert.equal! :result, game.instance_variable_get(:@screen)
end

def test_bonus_card_operations_and_screens args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:merge, :map)
  game.tick args
  assert.equal! true, game.bonus_select_run_card(0)
  assert.equal! true, game.bonus_select_run_card(1)
  assert.equal! [0, 1], game.instance_variable_get(:@bonus_slots), 'the click path feeds both mouths'
  assert.true! !!game.instance_variable_get(:@twins_stitched_at), 'the second card starts the stitch instead of merging at once'
  $shim_tick_count += Main::TWINS_STITCH_TICKS
  game.twins_update_stitch
  assert.true! game.bonus_drop_card({ kind: :twins_result, index: 0, id: 'snake' }, TestClick.new(640, Main::TWINS_POOL_Y + 40)), 'the bloomed child can be dragged into the deck'
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  $shim_tick_count -= Main::TWINS_STITCH_TICKS
  assert.equal! 3, game.instance_variable_get(:@run_deck).length, 'the bloomed child joins the deck where the parents left it'
  assert.equal! 2, game.instance_variable_get(:@run_deck)[-1][:dice]
  game.begin_bonus(:sacrifice, :map)
  assert.equal! true, game.bonus_select_run_card(0), 'sacrifice donor select'
  assert.equal! true, game.bonus_select_run_card(1), 'sacrifice recipient select'
  # Remove burns the chosen card on the campfire: the select puts it on the
  # fire, the REMOVE button drops it into the deck again without the card.
  game.begin_bonus(:remove, :map)
  assert.equal! true, game.bonus_select_run_card(0)
  assert.equal! [0], game.instance_variable_get(:@bonus_slots)
  assert.equal! 2, game.instance_variable_get(:@run_deck).length
  assert.equal! true, game.bonus_confirm_remove
  assert.equal! 1, game.instance_variable_get(:@run_deck).length
  game.begin_bonus(:remove, :map)
  assert.equal! true, game.bonus_select_run_card(0)
  assert.equal! true, game.bonus_confirm_remove
  assert.equal! 0, game.instance_variable_get(:@run_deck).length
  game.begin_bonus(:treasure, :map)
  game.instance_variable_set(:@bonus_backpack, true)
  game.instance_variable_set(:@bonus_treasure_done, true)
  game.tick args
  game.open_shop
  game.tick args
end

def test_river_keeps_all_earned_foils_with_large_collection args, assert
  game = new_game
  def game.save_collection; end
  game.instance_variable_set(:@foils, Array.new(100, 'snake'))
  game.instance_variable_set(:@run_earned_foils, ['alpha', 'double'])
  game.finish_run_at_river
  assert.equal! 102, game.instance_variable_get(:@foils).length
  assert.equal! ['alpha', 'double'], game.instance_variable_get(:@foils)[-2, 2]
end

def test_battle_layout_follows_resource_dimensions args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  assert.equal! [468, 554, 640, 726], (0...4).map { |i| game.board_lane_x(i) }
  assert.equal! 43, (Main::CARD_W / Main::PIXEL_X).round
  assert.equal! 67, (Main::CARD_H / Main::PIXEL_Y).round
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: game.card_id(game.instance_variable_get(:@hand)[0]) })
  targets = game.battle_drop_targets
  discard = targets[-1]
  assert.equal! Main::RIGHT_PILE_X, discard[:x]
  assert.equal! Main::PLAYER_HAND_Y, discard[:y]
  assert.equal! Main::CARD_W, discard[:w]
  assert.equal! Main::CARD_H, discard[:h]
  game.instance_variable_set(:@drag, nil)
  game.tick args
end

def test_nearest_neighbor_scaling_is_configured args, assert
  metadata = DR.read_file('metadata/game_metadata.txt')
  assert.true! metadata.lines.any? { |line| line.strip == 'scale_quality=0' }, 'all sprite and render-target scaling defaults to nearest neighbor'
  game = new_game
  game.tick args
  scene = args.outputs.primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_scene }
  assert.true! !!scene
  assert.equal! 0, scene[:scale_quality_enum], 'final scene presentation also uses nearest neighbor'
end

def test_localization_and_custom_font args, assert
  game = new_game
  game.tick args
  assert.true! !!DR.read_file(SnakeNestLocalization::FONT), 'provided TTF is present'
  game.instance_variable_set(:@language, 'en')
  assert.equal! 'PLAY', game.translate('PLAY')
  game.instance_variable_set(:@language, 'ru')
  assert.equal! 'ИГРАТЬ', game.translate('PLAY')
  assert.equal! 'ПЛАСТИНЫ ВРАГА  2', game.translate('ENEMY SCALES  2')
  assert.equal! 'Ячейка занята', game.translate('Lane occupied')
  assert.equal! 'Простой змей без сигила.', game.translate('A simple snake. No sigil.')
  args.outputs[:nest_scene].primitives.clear
  game.label(100, 200, 'PLAY')
  glyphs = args.outputs[:nest_scene].primitives
  assert.equal! 'ИГРАТЬ', glyphs[0][:semantic_text]
  assert.true! glyphs.all? { |p| p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  game.instance_variable_set(:@card_index, 0)
  game.card(100, 100, 'alpha', false, false, 100, 140)
  glyphs = args.outputs[:nest_card_0].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 5, glyphs.length
  assert.equal! game.vertical_glyph_source(game.editor_chars('АЛЬФА')[0]), [glyphs[0][:source_x], glyphs[0][:source_y]]
  assert.equal! false, game.set_language('invalid')
  assert.equal! 'en', game.language_from_save(nil)
  assert.equal! 'en', game.language_from_save('unexpected')
  assert.equal! 'ru', game.language_from_save('ru')
  def game.persist_language(value); @written_language = value; end
  assert.equal! true, game.set_language('ru')
  assert.equal! 'ru', game.instance_variable_get(:@written_language)
  assert.equal! true, game.set_language('en')
  assert.equal! 'en', game.instance_variable_get(:@written_language)
end

def test_threefold_text_and_temporary_card_removal args, assert
  game = new_game
  game.tick args
  assert.equal! nil, Main::CARDS['fetch']
  assert.equal! 3, Main::TEXT_SCALE
  args.outputs[:nest_scene].primitives.clear
  game.label(50, 300, 'PLAY', 18)
  first_glyph = args.outputs[:nest_scene].primitives[-1]
  game.label(50, 300, 'PLAY', 40)
  second_glyph = args.outputs[:nest_scene].primitives[-1]
  assert.equal! [first_glyph[:w], first_glyph[:h]], [second_glyph[:w], second_glyph[:h]]
  game.instance_variable_set(:@card_index, 0)
  game.card(100, 100, 'alpha', false, false, 101, 141)
  glyphs = args.outputs[:nest_card_0].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 5, glyphs.length
  assert.equal! game.vertical_glyph_source('A'), [glyphs[0][:source_x], glyphs[0][:source_y]]
  assert.equal! game.vertical_glyph_source('P'), [glyphs[2][:source_x], glyphs[2][:source_y]]
  assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/card_frame.png' }
  # Names are drawn from the pre-rotated atlas, so nothing is rotated at runtime.
  assert.equal! 0, args.outputs[:nest_card_0].primitives.count { |p| p.is_a?(Hash) && p[:angle] == 90 }
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'alpha', true, true, 101, 141, 5)
  assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/card_frame.png' }
  assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:source_x] == game.card_glyph_position('D')[0] && p[:source_y] == 384 - game.card_glyph_position('D')[1] - 8 }
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'snake', false, false, 101, 141)
  assert.true! !args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:text] == 'NONE' }
  saved = game.decode_collection('SNAKE1|snake,fetch,alpha,fetch,double,snake|1,2,4|fetch')
  assert.equal! ['snake', 'alpha', 'double', 'snake'], saved[:foils]
  assert.equal! [1, 2], saved[:equipped]
  assert.equal! ['fetch', 'fetch', 'fetch'], saved[:suspended]
  assert.equal! [0], game.decode_collection('SNAKE1|snake,fetch,alpha|1')[:equipped]
end

def test_available_cards_match_online_supported_set args, assert
  supported = ['snake', 'double', 'alpha', 'poison', 'siren', 'armor', 'cobra', 'flyer', 'masochist', 'anteater', 'moon', 'glitch_hacker']
  assert.equal! supported.sort, (Main::CARDS.keys - ['hacker', 'mouse', 'rock']).sort  # ROCK is a lesson-only card, never dealt or sent online
  assert.true! !Main::CARDS.key?('fetch')
end

def test_sound_settings_round_trip_and_independent_gain args, assert
  game = new_game
  game.tick args
  def game.persist_audio_settings; @written_audio = [@music_volume, @sfx_volume]; end
  game.instance_variable_set(:@master_volume, 100)
  game.update_audio_background
  assert.equal! [25, 10], game.decode_audio_settings(nil)
  assert.equal! [25, 10], game.decode_audio_settings('SNAKEAUDIO1|99|oops')
  assert.equal! [25, 10], game.decode_audio_settings('SNAKEAUDIO1|101|0')
  assert.equal! [60, 30], game.decode_audio_settings('SNAKEAUDIO1|60|30')
  game.instance_variable_set(:@music_volume, 25)
  game.instance_variable_set(:@sfx_volume, 100)
  assert.equal! true, game.change_volume(:music, 10)
  assert.equal! [35, 100], game.instance_variable_get(:@written_audio)
  assert.equal! 0.01, args.audio[:theme][:gain]
  game.play_sound('tooltip_appeared')
  channel = args.audio[:snake_sfx_1]
  assert.equal! 'sounds/sfx/tooltip_appeared.wav', channel[:input]
  assert.equal! 1.0, channel[:gain]
  game.change_volume(:effects, -30)
  assert.equal! [35, 70], game.instance_variable_get(:@written_audio)
  assert.equal! 0.7, channel[:gain]
  assert.equal! 0.01, args.audio[:theme][:gain]
  game.change_volume(:effects, -1000)
  assert.equal! 0, game.instance_variable_get(:@sfx_volume)
  game.change_volume(:music, 1000)
  assert.equal! 100, game.instance_variable_get(:@music_volume)
  assert.equal! false, game.change_volume(:invalid, 10)
  game.instance_variable_set(:@music_volume, 40)
  game.instance_variable_set(:@sfx_volume, 100)
  assert.equal! 40, game.volume_for(:music)
  assert.equal! 100, game.volume_for(:effects)
  assert.equal! true, game.volume_set(:music, 70)
  assert.equal! 70, game.instance_variable_get(:@music_volume)
  game.instance_variable_set(:@music_volume, 40)
  args.outputs[:nest_scene].primitives.clear
  # Pressing at the middle of the track puts the handle right under the cursor.
  args.inputs.mouse.x = 348
  args.inputs.mouse.y = 330
  args.inputs.mouse.buttons.left.click = TestClick.new(348, 330)
  args.inputs.mouse.buttons.left.down = TestClick.new(348, 330)
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 50, game.instance_variable_get(:@music_volume)
  # Holding the button drags the handle; the top of the track is 100%.
  args.inputs.mouse.buttons.left.click = nil
  args.inputs.mouse.y = 460
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 100, game.instance_variable_get(:@music_volume)
  args.inputs.mouse.y = 200
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 0, game.instance_variable_get(:@music_volume)
  # The drag keeps following the cursor even outside the track.
  args.inputs.mouse.x = 900
  args.inputs.mouse.y = 330
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 50, game.instance_variable_get(:@music_volume)
  # The release point is applied and then the drag ends with the grab.
  args.inputs.mouse.buttons.left.down = nil
  args.inputs.mouse.buttons.left.up = TestClick.new(348, 460)
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 100, game.instance_variable_get(:@music_volume)
  # Moving the cursor after the release changes nothing.
  args.inputs.mouse.buttons.left.up = nil
  args.inputs.mouse.y = 200
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 100, game.instance_variable_get(:@music_volume)
  # A press that starts off the track never takes the slider over.
  args.inputs.mouse.x = 1150
  args.inputs.mouse.buttons.left.click = TestClick.new(1150, 330)
  args.inputs.mouse.buttons.left.down = TestClick.new(1150, 330)
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  args.inputs.mouse.y = 200
  game.volume_slider(320, 200, 56, 260, :music, 'MUSIC')
  assert.equal! 100, game.instance_variable_get(:@music_volume)
  args.inputs.mouse.buttons.left.click = nil
  args.inputs.mouse.buttons.left.down = nil
  args.inputs.mouse.buttons.left.up = TestClick.new(1150, 200)
  # Master scales every channel and keeps the channel levels untouched.
  game.instance_variable_set(:@music_volume, 40)
  game.instance_variable_set(:@sfx_volume, 100)
  game.instance_variable_set(:@master_volume, 100)
  game.change_volume(:master, -50)
  assert.equal! 50, game.volume_for(:master)
  assert.equal! 40, game.volume_for(:music)
  assert.equal! 0.5, channel[:gain]
  assert.equal! 0.2, game.volume_gain(:music)
  assert.equal! 0.005, args.audio[:theme][:gain], 'ambience is one percent under a half master'
  game.change_volume(:master, -1000)
  assert.equal! 0, game.instance_variable_get(:@master_volume)
  assert.equal! 0.0, game.volume_gain(:effects)
  assert.equal! 0.0, args.audio[:theme][:gain]
  assert.equal! true, game.change_volume(:master, 60)
  assert.equal! 60, game.instance_variable_get(:@master_volume)
  assert.equal! 0.6, channel[:gain]
  game.instance_variable_set(:@master_volume, 35)
  saved = DR.parse_json(game.progress_snapshot_json)
  assert.equal! 35, game.progress_validate_snapshot(saved)[:master_volume]
  assert.equal! 35, game.progress_parse_snapshot(saved)[:master_volume]
  game.instance_variable_set(:@screen, :settings)
  game.tick args
  game.instance_variable_set(:@screen, :sound_settings)
  game.tick args
  # The mixer draws MASTER first, then the three channels it scales.
  def game.volume_slider(x, y, w, h, channel, title); (@slider_channels ||= []) << channel; end
  game.tick args
  assert.equal! [:master, :music, :effects, :ambient], game.instance_variable_get(:@slider_channels)
end

def test_volume_percent_field_moves_the_handle args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@master_volume, 50)
  box_x, box_y = game.volume_field_box(245)
  args.inputs.mouse.x = box_x + 4
  args.inputs.mouse.y = box_y + 4
  args.inputs.mouse.buttons.left.click = TestClick.new(box_x + 4, box_y + 4)
  assert.equal! true, game.volume_edit_update
  args.inputs.mouse.buttons.left.click = nil
  assert.equal! :master, game.instance_variable_get(:@volume_edit)
  assert.equal! '50', game.instance_variable_get(:@volume_edit_text)
  # Typing replaces the prefilled value and the handle follows it.
  ['7', '5', '0'].each do |digit|
    args.inputs.text << digit
    game.volume_edit_update
    args.inputs.text.clear
  end
  assert.equal! 100, game.volume_for(:master)
  assert.equal! '750', game.instance_variable_get(:@volume_edit_text)
  # A fourth digit is ignored and backspace edits the number again.
  args.inputs.text << '9'
  game.volume_edit_update
  args.inputs.text.clear
  assert.equal! '750', game.instance_variable_get(:@volume_edit_text)
  args.inputs.keyboard.key_down.backspace = true
  game.volume_edit_update
  args.inputs.keyboard.key_down.backspace = false
  assert.equal! '75', game.instance_variable_get(:@volume_edit_text)
  assert.equal! 75, game.volume_for(:master)
  # Enter commits the value and drops the focus.
  args.inputs.keyboard.key_down.enter = true
  game.volume_edit_update
  args.inputs.keyboard.key_down.enter = false
  assert.equal! nil, game.instance_variable_get(:@volume_edit)
  assert.equal! 75, game.volume_for(:master)
  # A click on a track drops the focus, and the track drags as usual.
  args.inputs.mouse.x = 273
  args.inputs.mouse.y = 200
  args.inputs.mouse.buttons.left.click = TestClick.new(273, 200)
  args.inputs.mouse.buttons.left.down = TestClick.new(273, 200)
  game.volume_edit_update
  assert.equal! nil, game.instance_variable_get(:@volume_edit)
  game.volume_slider(245, 200, 56, 260, :master, 'MASTER')
  args.inputs.mouse.buttons.left.click = nil
  args.inputs.mouse.buttons.left.down = nil
  assert.equal! 0, game.volume_for(:master)
end

def test_sound_screen_stacks_track_field_and_title args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :sound_settings)
  game.instance_variable_set(:@transition, nil)
  args.outputs.clear
  game.tick args
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  title = texts.find { |p| p[:semantic_text] == 'MASTER' }
  field = texts.find { |p| p[:semantic_text] == game.volume_for(:master).to_s + '%' }
  assert.true! !!title && !!field
  # Top to bottom: track, then the percentage field, then the channel name.
  assert.true! field[:y] + 16 <= SnakeNestMusic::VOLUME_TRACK_Y - 12
  assert.true! title[:y] + 16 <= field[:y]
  titles = texts.map { |p| p[:semantic_text] }.select { |text| ['MASTER', 'MUSIC', 'SOUND EFFECTS', 'AMBIENT'].include?(text) }
  assert.equal! ['MASTER', 'MUSIC', 'SOUND EFFECTS', 'AMBIENT'], titles
  assert.equal! [:master, :music, :effects, :ambient], SnakeNestMusic::VOLUME_COLUMNS.map { |column| column[0] }
end

def test_menu_lists_play_first args, assert
  game = new_game
  game.tick args
  def game.menu_nav_button(x, y, w, h, text, enabled = true)
    (@menu_buttons ||= []) << [y, text]
    false
  end
  game.instance_variable_set(:@screen, :menu)
  game.tick args
  buttons = game.instance_variable_get(:@menu_buttons)
  assert.equal! 7, buttons.length
  assert.equal! 'PLAY', buttons.max_by { |y, _text| y }[1]
  assert.equal! ['PLAY', 'GLOSSARY', 'DECK', 'SETTINGS', 'LEADERBOARD', 'CREDITS', 'EXIT'],
    buttons.sort_by { |y, _text| -y }.map { |_y, text| text }
end

def test_password_eye_toggles_the_mask args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_password)
  game.instance_variable_set(:@account_focus, :password)
  game.instance_variable_get(:@account_fields)[:password] = 'retro'
  # The eye starts crossed, so the field shows asterisks instead of the text.
  args.outputs[:nest_editor_password].primitives.clear
  game.auth_inline_field(420, 'Password:', :password, 460)
  glyphs = args.outputs[:nest_editor_password].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.equal! 5, glyphs.length
  assert.equal! [game.card_glyph_position('*')[0]], glyphs.map { |p| p[:source_x] }.uniq
  # Clicking the eye reveals the characters as typed, without losing focus.
  args.inputs.mouse.x = 884
  args.inputs.mouse.y = 448
  game.instance_variable_set(:@click, TestClick.new(884, 448))
  args.outputs[:nest_scene].primitives.clear
  game.password_eye_toggle(878, 420)
  game.instance_variable_set(:@click, nil)
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('/checkboxes/eye/checked') }
  assert.equal! true, game.instance_variable_get(:@password_visible)
  assert.equal! :password, game.instance_variable_get(:@account_focus)
  args.outputs[:nest_editor_password].primitives.clear
  game.auth_inline_field(420, 'Password:', :password, 460)
  glyphs = args.outputs[:nest_editor_password].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.equal! game.editor_chars('retro').map { |c| game.card_glyph_position(c)[0] }, glyphs.map { |p| p[:source_x] }
  # A second click crosses the eye again, and reopening the screen resets it.
  game.instance_variable_set(:@click, TestClick.new(884, 448))
  game.password_eye_toggle(878, 420)
  game.instance_variable_set(:@click, nil)
  assert.equal! false, game.instance_variable_get(:@password_visible)
  game.instance_variable_set(:@password_visible, true)
  game.account_open(:account_password)
  assert.equal! nil, game.instance_variable_get(:@password_visible)
end

def test_tooltip_holds_only_its_own_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@render_enemy_card, true)
  game.instance_variable_set(:@tip_rect, [900, 400, 430, 300])
  game.instance_variable_set(:@tip_key, 'battle:1005:680')
  game.instance_variable_set(:@tip_mouse, [950, 450])
  game.instance_variable_set(:@card_flips, {})
  args.inputs.mouse.x = 950
  args.inputs.mouse.y = 450
  # The opponent's MOUSE card is a different slot, so my tooltip leaves it alone.
  value, held = game.card_fx('mouse', 'battle:1180:60', false)
  assert.equal! false, held
  assert.equal! 0.0, value
  # The card the tooltip belongs to still holds its flip while the pointer is inside.
  value, held = game.card_fx('mouse', 'battle:1005:680', false)
  assert.equal! true, held
  assert.true! value > 0
  # Through the real drawing path: hovering my hand copy leaves the other flat.
  game.instance_variable_set(:@card_flips, {})
  game.instance_variable_set(:@tooltip, nil)
  args.inputs.mouse.x = 120
  args.inputs.mouse.y = 120
  game.card(100, 100, 'mouse', false, false, 101, 141)
  assert.equal! 'battle:100:100', game.instance_variable_get(:@tooltip)[:key]
  game.render_card_tooltip
  assert.equal! 'battle:100:100', game.instance_variable_get(:@tip_key)
  8.times { game.enemy_card(1180, 60, 'mouse', false, false, 101, 241) }
  assert.equal! 0.0, game.instance_variable_get(:@card_flips)['battle:1180:60']
  # Its own hover still turns it towards the player.
  args.inputs.mouse.x = 1200
  args.inputs.mouse.y = 80
  8.times { game.enemy_card(1180, 60, 'mouse', false, false, 101, 241) }
  assert.true! game.instance_variable_get(:@card_flips)['battle:1180:60'] > 0.5
end

def test_account_entry_and_json args, assert
  game = new_game
  game.tick args
  # A launch always opens the SN section, never a form straight away.
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
  assert.equal! '"a\\"b\\\\c"', game.account_json_string('a"b\\c')
  game.instance_variable_set(:@screen, :account_login)
  game.tick args
  game.instance_variable_set(:@screen, :account_register)
  game.tick args
end

def test_account_field_captions_are_inline_and_end_in_colon args, assert
  game = new_game
  def game.account_grid_label(*items); (@field_labels ||= []) << items; end
  def game.editor_draw(*items); (@drawn_fields ||= []) << items; end
  game.instance_variable_set(:@language, 'en')
  game.account_field(335, 500, 'USERNAME', :username, 580)
  game.account_field(335, 380, 'EMAIL', :email, 580)
  game.account_field(335, 260, 'PASSWORD', :password, 580)
  labels = game.instance_variable_get(:@field_labels)
  fields = game.instance_variable_get(:@drawn_fields)
  assert.equal! ['USERNAME:', 'EMAIL:', 'PASSWORD:'], labels.map { |item| item[0] }
  labels.each_with_index do |caption, index|
    field = fields[index]
    assert.true! caption[1] < field[1]
    assert.equal! 2, caption[3]
    assert.true! caption[2] >= field[2] && caption[2] < field[2] + field[4]
  end
  game.instance_variable_set(:@field_labels, [])
  game.instance_variable_set(:@language, 'ru')
  game.account_field(335, 500, 'USERNAME', :username, 580)
  assert.equal! 'ИМЯ ПОЛЬЗОВАТЕЛЯ:', game.instance_variable_get(:@field_labels)[0][0]
end

def test_play_menu_omits_decorative_sentences args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :play)
  game.instance_variable_set(:@click, nil)
  args.outputs[:nest_scene].primitives.clear
  game.play_menu
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! !labels.include?('CHOOSE YOUR PATH')
  assert.true! !labels.include?('A path opens beneath the table.')
  assert.true! !labels.include?('CHOOSE YOUR PATH')
end

def test_account_settings_use_pixel_grid_and_keep_fields_editable args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_settings)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  fields = game.instance_variable_get(:@account_fields)
  fields[:username] = 'snake'
  fields[:email] = 'snake@example.test'
  fields[:password] = 'Pass-123'
  game.instance_variable_set(:@account_confirmed_email, 'snake@example.test')
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_settings_text].primitives.clear
  game.account_settings_screen
  glyphs = args.outputs[:nest_settings_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length > 50
  assert.true! glyphs.all? { |p| p[:w] == 12 && p[:h] == 16 }
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_settings_text }
  assert.equal! 'snake', fields[:username]
  assert.equal! 'snake@example.test', fields[:email]
  assert.equal! 'Pass-123', fields[:password]
end

def test_account_profile_response args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.account_response(:get, { 'id' => 'id', 'email' => 'a@example.invalid', 'username' => 'snake_x' })
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
  game.progress_cloud_response(:load, { 'revision' => 0, 'state' => nil })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! :menu, game.instance_variable_get(:@screen)
  assert.equal! 'snake_x', game.instance_variable_get(:@account_fields)[:username]
  game.instance_variable_set(:@screen, :account_settings)
  game.tick args
end

def test_account_email_change_keeps_confirmed_address args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_confirmed_email, 'old@example.invalid')
  game.instance_variable_get(:@account_fields)[:email] = 'new@example.invalid'
  game.account_response(:email, { 'message' => 'pending' })
  assert.equal! 'old@example.invalid', game.instance_variable_get(:@account_fields)[:email]
end

def test_account_refresh_updates_session_without_changing_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.account_response(:refresh, { 'access_token' => 'new_access', 'refresh_token' => 'new_refresh', 'expires_in' => 3600 })
  assert.equal! 'new_access', game.instance_variable_get(:@account_token)
  assert.equal! :battle, game.instance_variable_get(:@screen)
end

def test_four_locations_win_and_endless args, assert
  game = new_game
  def game.save_collection; end
  game.tick args
  game.instance_variable_set(:@difficulty, :senior)
  game.instance_variable_set(:@rank, :novice)
  game.start_run
  game.instance_variable_set(:@run_earned_foils, ['alpha'])
  initial = game.instance_variable_get(:@foils).length
  3.times do |i|
    game.leave_location
    assert.equal! i + 2, game.instance_variable_get(:@location_number)
    assert.equal! :map, game.instance_variable_get(:@screen)
    assert.equal! :novice, game.instance_variable_get(:@rank)
  end
  game.leave_location
  assert.equal! :run_victory, game.instance_variable_get(:@screen)
  assert.equal! :senior, game.instance_variable_get(:@rank)
  assert.equal! :senior, game.instance_variable_get(:@run_promotion)
  assert.equal! initial, game.instance_variable_get(:@foils).length
  assert.equal! ['alpha'], game.instance_variable_get(:@run_earned_foils)
  game.continue_endless
  assert.equal! true, game.instance_variable_get(:@run_endless)
  assert.equal! 5, game.instance_variable_get(:@location_number)
  assert.equal! :map, game.instance_variable_get(:@screen)
  game.leave_location
  assert.equal! 6, game.instance_variable_get(:@location_number)
  assert.equal! :map, game.instance_variable_get(:@screen)
end

def test_difficulty_keeps_nine_hearts_and_expert_stays_locked args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@rank, :novice)
  game.instance_variable_set(:@difficulty, :expert)
  game.start_run
  assert.equal! :novice, game.instance_variable_get(:@run_difficulty)
  game.instance_variable_set(:@rank, :senior)
  game.instance_variable_set(:@difficulty, :expert)
  game.start_run
  assert.equal! :expert, game.instance_variable_get(:@run_difficulty)
  fought = 0
  Main::DIFFICULTY_ORDER.each do |difficulty|
    game.instance_variable_set(:@run_difficulty, difficulty)
    game.start_battle
    # The lesson keeps its scripted nine hearts; every other duel stands on
    # the hunt deck as it opened, plus its permanent campfire hearts.
    expected_hearts = difficulty == :tutorial ? 9 : game.instance_variable_get(:@run_deck).length + (game.instance_variable_get(:@run_permanent_hearts) || 0).to_i
    assert.equal! expected_hearts, game.instance_variable_get(:@player_hp), difficulty.to_s
    # The lesson's opponent stands on three hearts; every other duel stands
    # on the computer's own main deck: four cards at the first battle of the
    # hunt, one more from battle to battle, and never a permanent heart.
    expected_enemy = difficulty == :tutorial ? 3 : 4 + fought
    assert.equal! expected_enemy, game.instance_variable_get(:@enemy_hp), difficulty.to_s
    fought += 1 unless difficulty == :tutorial
  end
end

def test_account_progress_codec_round_trip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :senior)
  game.instance_variable_set(:@rank, :expert)
  game.instance_variable_set(:@master_unlocked, true)
  game.start_run
  game.instance_variable_set(:@message, "quote \" slash \\ line\nnext")
  raw = game.progress_snapshot_json
  decoded = game.progress_parse_snapshot(DR.parse_json(raw))
  assert.equal! game.instance_variable_get(:@run_deck), decoded[:run_deck]
  assert.equal! game.instance_variable_get(:@map), decoded[:map]
  assert.equal! :senior, decoded[:difficulty]
  assert.equal! :expert, decoded[:rank]
  assert.equal! true, decoded[:master_unlocked]
  assert.equal! "quote \" slash \\ line\nnext", decoded[:message]
end

def test_progress_cloud_revision_and_conflicts args, assert
  game = new_game
  game.extend SnakeNestProgressCloud
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 2, 'state' => { 'format' => 1 } })
  assert.equal! true, game.instance_variable_get(:@progress_loaded)
  assert.equal! 2, game.instance_variable_get(:@progress_revision)
  game.instance_variable_set(:@progress_pending_json, '{"format":1}')
  game.progress_cloud_response(:save, { 'ok' => true, 'revision' => 3 })
  assert.equal! 3, game.instance_variable_get(:@progress_revision)
  assert.equal! '{"format":1}', game.instance_variable_get(:@progress_saved_json)
  game.progress_cloud_response(:save, { 'ok' => false, 'revision' => 4 })
  assert.equal! true, game.instance_variable_get(:@progress_conflict)
  assert.equal! 3, game.instance_variable_get(:@progress_revision)
end

def test_progress_switch_resets_private_state args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['alpha', 'alpha'])
  game.instance_variable_set(:@music_volume, 75)
  game.instance_variable_set(:@master_unlocked, true)
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 0, 'state' => nil })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils)
  assert.equal! 25, game.instance_variable_get(:@music_volume)
  assert.equal! false, game.instance_variable_get(:@master_unlocked)
end

def test_guest_settings_land_on_the_account_at_sign_in args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@master_volume, 100)
  game.instance_variable_set(:@music_volume, 25)
  game.instance_variable_set(:@sfx_volume, 80)
  # The save the account already remembers.
  remote = DR.parse_json(game.progress_snapshot_json)
  # Before signing in, the player chooses another language and volumes.
  assert.equal! true, game.set_language('ru')
  assert.equal! true, game.change_volume(:master, -30)
  assert.equal! true, game.change_volume(:music, 15)
  assert.equal! true, game.change_volume(:effects, -10)
  assert.equal! true, game.instance_variable_get(:@local_settings_pending), 'guest choices are remembered'
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 1, 'state' => remote })
  assert.equal! true, game.progress_apply_loaded, 'the account save applies'
  # The guest choices win over the account save and are handed back to it.
  assert.equal! 'ru', game.instance_variable_get(:@language)
  assert.equal! 70, game.instance_variable_get(:@master_volume)
  assert.equal! 40, game.instance_variable_get(:@music_volume)
  assert.equal! 70, game.instance_variable_get(:@sfx_volume)
  assert.equal! false, game.instance_variable_get(:@local_settings_pending)
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
end

def test_sn_section_offers_settings_before_sign_in args, assert
  game = new_game
  game.tick args
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
  args.inputs.mouse.click = TestClick.new(640, 53)
  game.tick args
  args.inputs.mouse.click = nil
  120.times { game.tick args }
  assert.equal! :settings, game.instance_variable_get(:@screen)
end

def test_progress_conflict_keeps_both_copies args, assert
  game = new_game
  game.tick args
  local = DR.parse_json(game.progress_snapshot_json)
  game.instance_variable_set(:@fake_local, { 'revision' => 1, 'dirty' => true, 'state' => local })
  def game.progress_cache_read; @fake_local; end
  game.progress_cloud_reset
  game.instance_variable_set(:@music_volume, 70)
  remote = DR.parse_json(game.progress_snapshot_json)
  game.progress_cloud_response(:load, { 'revision' => 2, 'state' => remote })
  assert.equal! false, game.progress_apply_loaded
  assert.equal! true, game.instance_variable_get(:@progress_conflict)
  assert.equal! 1, game.instance_variable_get(:@fake_local)['revision']
end

def test_progress_lost_save_response_recognizes_matching_server args, assert
  game = new_game
  game.tick args
  local = DR.parse_json(game.progress_snapshot_json)
  game.instance_variable_set(:@fake_local, { 'revision' => 1, 'dirty' => true, 'state' => local })
  def game.progress_cache_read; @fake_local; end
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 2, 'state' => local })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! false, game.instance_variable_get(:@progress_conflict)
  assert.equal! false, game.instance_variable_get(:@progress_dirty)
end

def test_fast_progress_load_cancels_login_transition args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@transition, { to: :account_login, elapsed: 5 })
  # Avoid network side effects while checking the asynchronous transition.
  def game.progress_cloud_request(op, snapshot = nil); true; end
  game.account_response(:get, { 'id' => 'id', 'email' => 'a@example.invalid', 'username' => 'snake_x' })
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@transition)
  game.progress_cloud_response(:load, { 'revision' => 0, 'state' => nil })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
  assert.equal! :menu, game.instance_variable_get(:@transition)[:to]
end

def test_battle_progress_restores_state_and_account_language args, assert
  source = new_game
  source.tick args
  source.instance_variable_set(:@language, 'ru')
  source.start_run
  source.start_battle
  source.instance_variable_set(:@screen, :battle)
  source.instance_variable_set(:@transition, nil)
  source.instance_variable_set(:@energy, 1)
  source.instance_variable_set(:@fangs, 7)
  source.instance_variable_set(:@wounds, [{ lane: 1, target: :enemy }, { lane: 1, target: :enemy }])
  source.instance_variable_set(:@animation, { type: :wound, wound: source.instance_variable_get(:@wounds)[0], elapsed: 5, duration: 18 })
  source.instance_variable_set(:@animation_queue, [{ type: :wound, wound: source.instance_variable_get(:@wounds)[1], duration: 18 }])
  saved = DR.parse_json(source.progress_snapshot_json)
  target = new_game
  target.tick args
  def target.progress_cache_read; nil; end
  target.progress_cloud_response(:load, { 'revision' => 4, 'state' => saved })
  assert.equal! true, target.progress_apply_loaded
  assert.equal! :battle, target.instance_variable_get(:@screen)
  assert.equal! 'ru', target.instance_variable_get(:@language)
  assert.equal! 7, target.instance_variable_get(:@fangs)
  assert.equal! 1, target.instance_variable_get(:@energy)
  assert.equal! source.instance_variable_get(:@player), target.instance_variable_get(:@player)
  assert.equal! source.instance_variable_get(:@hand), target.instance_variable_get(:@hand)
  assert.equal! source.instance_variable_get(:@animation), target.instance_variable_get(:@animation)
  target.tick args
  assert.equal! 6, target.instance_variable_get(:@animation)[:elapsed]
end

def test_account_language_isolated_for_new_account args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  def game.progress_cache_read; nil; end
  game.progress_cloud_response(:load, { 'revision' => 0, 'state' => nil })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! 'en', game.instance_variable_get(:@language)
  game.set_language('ru')
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
end

def test_recovery_caches_latest_state_before_leaving_battle args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@account_id, 'account')
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@fangs, 9)
  def game.progress_cache_write(snapshot, dirty); @captured_recovery = [DR.parse_json(snapshot), dirty]; end
  def game.progress_cloud_request(op, snapshot = nil); true; end
  game.progress_begin_recovery
  captured = game.instance_variable_get(:@captured_recovery)
  restored = game.progress_parse_snapshot(captured[0])
  assert.equal! true, captured[1]
  assert.equal! :battle, restored[:screen]
  assert.equal! 9, restored[:fangs]
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
end

def test_signup_and_login_forms_and_success_transition args, assert
  game = new_game
  def game.sessions_read; []; end
  game.tick args
  # The choice screen is what a launch shows while the address probe is out.
  game.instance_variable_set(:@screen, :auth_choice)
  game.instance_variable_set(:@device_auth_settled, true)
  game.tick args
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  glyphs = args.outputs[:nest_auth_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length >= 'SIGN UPSIGN IN'.length
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_auth_text }
  assert.equal! false, labels.include?('CHOOSE ACCOUNT')
  game.instance_variable_set(:@in_tick, false)
  game.account_response(:register, { 'sent' => false })
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
  game.account_response(:register, { 'sent' => true })
  assert.equal! :account_login, game.instance_variable_get(:@screen)
  assert.equal! :username, game.instance_variable_get(:@account_focus)
  args.outputs[:nest_scene].primitives.clear
  game.tick args
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  glyphs = args.outputs[:nest_auth_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length >= 'Name:CHECK'.length
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_auth_text }
  assert.true! labels.include?("Don't have an account? Sign up")
end

def test_startup_does_not_resume_unverified_profile args, assert
  game = new_game
  def game.sessions_read; [{ 'id' => 'one', 'email' => 'e', 'username' => 'snake', 'refresh' => 'token' }]; end
  def game.session_resume(row); @resumed_test_row = row; end
  game.tick args
  assert.equal! nil, game.instance_variable_get(:@resumed_test_row)
  assert.true! [:auth_choice, :account_login, :account_register].include?(game.instance_variable_get(:@screen))
end

def test_login_opens_menu_and_preserves_suspended_run args, assert
  source = new_game
  source.tick args
  source.start_run
  source.instance_variable_set(:@screen, :map)
  source.instance_variable_set(:@transition, nil)
  saved = DR.parse_json(source.progress_snapshot_json)
  target = new_game
  target.tick args
  def target.progress_cache_read; nil; end
  target.instance_variable_set(:@progress_enter_menu, true)
  target.progress_cloud_response(:load, { 'revision' => 2, 'state' => saved })
  assert.equal! true, target.progress_apply_loaded
  assert.equal! :menu, target.instance_variable_get(:@screen)
  assert.equal! :map, target.instance_variable_get(:@resume_screen)
  assert.equal! source.instance_variable_get(:@run_deck), target.instance_variable_get(:@run_deck)
  restored = target.progress_parse_snapshot(DR.parse_json(target.progress_snapshot_json))
  assert.equal! :map, restored[:resume_screen]
end

def test_profile_menu_offers_requested_actions args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_get(:@account_fields)[:username] = 'snake_test'
  game.instance_variable_set(:@profile_menu_open, true)
  game.instance_variable_set(:@screen, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.tick args
  glyphs = args.outputs[:nest_profile_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length >= 'snake_testMY PROFILESWITCH PROFILE'.length
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_profile_text && p[:scale_quality_enum] == 0 }
end

def test_profile_dropdown_switches_only_after_save_and_refresh args, assert
  game = new_game
  game.tick args
  def game.sessions_read
    [{ 'id' => 'old', 'email' => 'old@example.test', 'username' => 'old', 'refresh' => 'old-token' },
     { 'id' => 'other', 'email' => 'new@example.test', 'username' => 'other', 'refresh' => 'other-token' }]
  end
  def game.profile_pixel_button(x, y, w, h, text, raw = false)
    (@profile_buttons ||= []) << [text, raw]
    false
  end
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, 'old')
  game.instance_variable_set(:@profile_menu_open, true)
  game.profile_menu
  # The drop only offers its two actions; a swap of the profile itself is asked
  # for on the accounts screen, and still saves before it resumes the session.
  assert.equal! [['MY PROFILE', false], ['SWITCH PROFILE', false]], game.instance_variable_get(:@profile_buttons)
  game.instance_variable_set(:@pending_profile_id, 'other')
  game.instance_variable_set(:@progress_pending_action, :switch_to_profile)
  def game.progress_snapshot_json; 'saved'; end
  def game.playtime_stop; @stopped_test_playtime = true; end
  def game.session_resume(row); @resumed_test_row = row; end
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@progress_saved_json, 'unsaved')
  game.instance_variable_set(:@progress_request, nil)
  game.instance_variable_set(:@progress_error, nil)
  game.instance_variable_set(:@progress_conflict, false)
  game.progress_finish_pending_action
  assert.equal! nil, game.instance_variable_get(:@resumed_test_row)
  game.instance_variable_set(:@progress_saved_json, 'saved')
  game.instance_variable_set(:@account_request, { complete: false })
  game.progress_finish_pending_action
  assert.equal! nil, game.instance_variable_get(:@resumed_test_row)
  game.instance_variable_set(:@account_request, nil)
  game.progress_finish_pending_action
  assert.equal! true, game.instance_variable_get(:@stopped_test_playtime)
  assert.equal! 'other', game.instance_variable_get(:@resumed_test_row)['id']
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
end

def test_the_profile_drop_is_two_equal_frames_on_the_right_margin args, assert
  game = new_game
  game.tick args
  def game.sessions_read
    (1..7).map { |i| { 'id' => i.to_s, 'username' => 'user' + i.to_s, 'email' => '', 'refresh' => 'token' } }
  end
  def game.profile_pixel_button(x, y, w, h, text, raw = false)
    (@profile_buttons ||= []) << [text, x, y, w, h]
    false
  end
  game.instance_variable_set(:@account_fields, { username: 'snake_test' })
  game.instance_variable_set(:@account_id, '1')
  game.instance_variable_set(:@profile_menu_open, true)
  game.profile_menu
  buttons = game.instance_variable_get(:@profile_buttons)
  # The accounts themselves are switched on the accounts screen: the drop keeps
  # the two actions of the badge, without a list, paging or an add button.
  assert.equal! ['MY PROFILE', 'SWITCH PROFILE'], buttons.map { |b| b[0] }
  # Both frames end on the right margin of the tag, on the same line as the name.
  assert.equal! [game.profile_label_right, game.profile_label_right], buttons.map { |b| b[1] + b[3] }
  assert.equal! 1, buttons.map { |b| [b[1], b[3]] }.uniq.length
  assert.equal! 198, buttons[0][3]
  assert.equal! 530, buttons[0][2]
  assert.equal! 470, buttons[1][2]
end

def test_profile_dropdown_add_preserves_current_session args, assert
  game = new_game
  game.tick args
  def game.sessions_read; []; end
  def game.profile_pixel_button(x, y, w, h, text, raw = false); false; end
  def game.progress_snapshot_json; 'saved'; end
  def game.playtime_stop; end
  game.instance_variable_set(:@account_id, 'old')
  game.instance_variable_set(:@profile_menu_open, true)
  game.profile_menu
  # Adding a profile is the action of the accounts screen, but it still saves the
  # session it leaves behind.
  game.instance_variable_set(:@progress_pending_action, :add_profile)
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@progress_saved_json, 'saved')
  game.instance_variable_set(:@progress_request, nil)
  game.instance_variable_set(:@account_request, nil)
  game.instance_variable_set(:@progress_error, nil)
  game.instance_variable_set(:@progress_conflict, false)
  game.progress_finish_pending_action
  assert.equal! 'old', game.instance_variable_get(:@previous_account_id)
  assert.equal! :account_login, game.instance_variable_get(:@screen)
end

def test_text_editor_clipboard_and_selection args, assert
  game = new_game
  game.account_setup
  def game.editor_clipboard_write(text); @test_clipboard = text; true; end
  def game.editor_clipboard_read; @test_clipboard; end
  game.instance_variable_get(:@account_fields)[:username] = 'snake_nest'
  value = game.editor_begin(:username)
  value = game.editor_command(value, :select_all, 32)
  value = game.editor_command(value, :copy, 32)
  assert.equal! 'snake_nest', game.instance_variable_get(:@test_clipboard)
  assert.equal! 'snake_nest', value
  value = game.editor_command(value, :cut, 32)
  assert.equal! '', value
  value = game.editor_command(value, :paste, 32)
  assert.equal! 'snake_nest', value
  value = game.editor_command(value, :left, 32, true)
  value = game.editor_command(value, :left, 32, true)
  value = game.editor_command(value, :cut, 32)
  assert.equal! 'st', game.instance_variable_get(:@test_clipboard)
  assert.equal! 'snake_ne', value
  value = game.editor_command(value, :home, 32)
  value = game.editor_command(value, :paste, 32)
  assert.equal! 'stsnake_ne', value
  value = game.editor_command(value, :delete, 32)
  assert.equal! 'stnake_ne', value
end

def test_text_editor_clipboard_limits_and_failure args, assert
  game = new_game
  game.account_setup
  game.instance_variable_get(:@account_fields)[:email] = 'abcdef'
  value = game.editor_begin(:email)
  game.editor_command(value, :select_all, 254)
  def game.editor_clipboard_write(text); false; end
  assert.equal! 'abcdef', game.editor_command(value, :cut, 254)
  assert.equal! [0, 6], game.editor_range
  def game.editor_clipboard_read; "hi\nthere"; end
  assert.equal! 'hit', game.editor_command(value, :paste, 3)
  assert.equal! [3, 3], game.editor_range
end

def test_text_editor_key_shortcuts args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@account_focus, :email)
  game.instance_variable_get(:@account_fields)[:email] = 'test@example.invalid'
  def game.editor_clipboard_write(text); @test_clipboard = text; true; end
  def game.editor_clipboard_read; @test_clipboard; end
  args.inputs.keyboard.key_down.control = true
  args.inputs.keyboard.key_down.a = true
  game.account_text_input
  args.inputs.keyboard.key_down.clear
  args.inputs.keyboard.key_held.control = true
  args.inputs.keyboard.key_down.x = true
  game.account_text_input
  assert.equal! '', game.instance_variable_get(:@account_fields)[:email]
  args.inputs.keyboard.key_down.clear
  args.inputs.keyboard.key_down.v = true
  game.account_text_input
  assert.equal! 'test@example.invalid', game.instance_variable_get(:@account_fields)[:email]
  args.inputs.keyboard.clear
end

def test_text_editor_unicode_and_selection_navigation args, assert
  game = new_game
  game.account_setup
  game.instance_variable_get(:@account_fields)[:password] = 'тест'
  value = game.editor_begin(:password)
  value = game.editor_command(value, :left, 128, true)
  value = game.editor_command(value, :left, 128, true)
  value = game.editor_replace(value, '💠', 128)
  assert.equal! 'те💠', value
  assert.equal! [3, 3], game.editor_range
  value = game.editor_command(value, :backspace, 128)
  assert.equal! 'те', value
end

def test_text_editor_scrolls_and_highlights_selection args, assert
  game = new_game
  game.tick args
  game.instance_variable_get(:@account_fields)[:email] = 'a' * 80
  game.instance_variable_set(:@account_focus, :email)
  game.editor_begin(:email)
  game.editor_command('a' * 80, :select_all, 254)
  args.outputs[:nest_scene].primitives.clear
  game.editor_draw(:email, 100, 100, 300, 56, 36)
  assert.true! game.instance_variable_get(:@editor_view_start) > 0
  glyphs = args.outputs[:nest_editor_email].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.length > 0 && glyphs.length < 80
  assert.true! glyphs.all? { |p| p[:w] == 12 && p[:h] == 16 }
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:g] == 95 && p[:b] == 95 }
end

def test_text_editor_uses_one_font_for_unsupported_unicode args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_focus, :username)
  game.instance_variable_get(:@account_fields)[:username] = 'тест💠abc'
  game.editor_begin(:username)
  args.outputs[:nest_scene].primitives.clear
  game.editor_draw(:username, 100, 100, 300, 56, 36)
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_editor_username }
  assert.equal! 'тест💠abc', game.instance_variable_get(:@account_fields)[:username]
  assert.equal! false, game.instance_variable_get(:@editor_pixel_mode)
end

def test_release_gate_and_banner args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@release_latest, nil)
  assert.equal! false, game.online_start
  current = SnakeNestRelease::CLIENT_VERSION
  newer = current + 1
  game.release_apply({ 'latest_version' => current, 'download_url' => nil }, false)
  assert.equal! false, game.release_outdated?
  assert.true! !!game.release_available?
  game.release_apply({ 'latest_version' => newer, 'download_url' => 'https://www.snake-nest.zevwax.com/' }, false)
  assert.equal! true, game.release_outdated?
  assert.equal! false, game.online_start
  game.instance_variable_set(:@screen, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.release_banner
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! labels.include?('NEW VERSION AVAILABLE')
  assert.true! labels.include?('DOWNLOAD THE LATEST')
  # The banner is a corner box under the menu buttons, never a bar over them.
  box = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:x] == Main::BANNER_X && p[:w] == Main::BANNER_W }
  assert.true! !!box
  assert.equal! Main::BANNER_Y, box[:y]
  assert.true! box[:x] > 640, 'the banner sits in the right corner'
  assert.equal! 'https://www.snake-nest.zevwax.com/', game.instance_variable_get(:@release_url)
  def game.release_apply(data, persist = true); super(data, false); end
  game.online_response('poll', { 'error' => 'Update required', 'latest_version' => newer })
  assert.equal! newer, game.instance_variable_get(:@release_latest)
  assert.equal! 'https://www.snake-nest.zevwax.com/', game.instance_variable_get(:@release_url)
end

def test_playtime_counts_and_checkpoints_per_account args, assert
  game = new_game
  game.tick args
  def game.playtime_read(id); []; end
  def game.playtime_checkpoint; @checkpoint = @playtime_rows.map { |row| row.dup } if @playtime_rows; end
  game.instance_variable_set(:@account_id, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')
  game.instance_variable_set(:@account_token, 'token')
  game.playtime_begin(game.instance_variable_get(:@account_id), 100)
  game.instance_variable_set(:@playtime_next_report, Kernel.tick_count + 10000)
  game.playtime_tick(101)
  game.playtime_tick(104)
  game.playtime_tick(200) # suspension is not counted
  assert.equal! 4, game.instance_variable_get(:@playtime_current)['elapsed']
  game.instance_variable_set(:@playtime_server_total, 50)
  assert.equal! 54, game.playtime_total
  game.playtime_stop
  assert.equal! 4, game.instance_variable_get(:@checkpoint)[0]['elapsed']
  assert.equal! nil, game.instance_variable_get(:@playtime_account)
end

def test_playtime_lost_response_is_retried_from_journal args, assert
  game = new_game
  game.tick args
  id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
  previous = { 'id' => 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'elapsed' => 20, 'ack' => 0 }
  game.instance_variable_set(:@test_time_rows, [previous])
  def game.playtime_read(id); @test_time_rows; end
  def game.playtime_checkpoint; end
  game.instance_variable_set(:@account_id, id)
  game.instance_variable_set(:@account_token, 'token')
  game.playtime_begin(id, 100)
  game.instance_variable_set(:@playtime_next_report, Kernel.tick_count + 1000)
  game.instance_variable_set(:@playtime_sent_id, previous['id'])
  game.instance_variable_set(:@playtime_request, { complete: true, http_response_code: 200, response_data: '{"total_seconds":20,"session_seconds":20}' })
  game.playtime_tick(100)
  assert.equal! 20, game.playtime_total
  assert.equal! 1, game.instance_variable_get(:@playtime_rows).length
  assert.equal! false, game.instance_variable_get(:@playtime_initial_report)
end

def test_playtime_journal_uuid_validation args, assert
  game = new_game
  assert.equal! 'snake_nest_playtime_aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.json', game.playtime_path('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')
  assert.equal! nil, game.playtime_path('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa----')
  assert.equal! 36, game.playtime_uuid.length
end

def test_playtime_journal_round_trip args, assert
  game = new_game
  id = game.playtime_uuid
  row = { 'id' => game.playtime_uuid, 'elapsed' => 37, 'ack' => 12 }
  game.instance_variable_set(:@playtime_account, id)
  game.instance_variable_set(:@playtime_rows, [row])
  game.playtime_checkpoint
  assert.equal! [row], game.playtime_read(id)
  DR.delete_file(game.playtime_path(id))
end

def test_build_stamp_is_last_even_over_transition args, assert
  game = new_game
  game.tick args
  version = SnakeNestRelease::CLIENT_VERSION.to_s.rjust(4, '0')
  assert.equal! "V #{version}  1970-01-01 00:00:00 UTC", game.build_stamp(Time.at(0))
  assert.equal! "V #{version}  1970-01-01 00:00:01 UTC", game.build_stamp(Time.at(1))
  args.outputs.primitives.clear
  args.outputs[:nest_build_stamp].primitives.clear
  game.instance_variable_set(:@transition, { to: :play, elapsed: 15 })
  game.present_scene
  output = args.outputs.primitives
  assert.equal! :nest_build_stamp, output[-1][:path]
  assert.equal! :solid, output[-2][:path]
  assert.equal! 255, output[-3][:a], 'stamp remains over transition'
  assert.equal! game.background_frame(Kernel.tick_count), output[-3][:path]
  assert.equal! game.background_frame(Kernel.tick_count), output[0][:path]
  glyphs = args.outputs[:nest_build_stamp].primitives
  assert.true! glyphs.length > 0 && glyphs.all? { |p| p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! SnakeNestRelease::CLIENT_VERSION.between?(1, 9999), 'any V NNNN the operator picks must be valid'
  game.release_apply({ 'latest_version' => SnakeNestRelease::CLIENT_VERSION, 'download_url' => nil }, false)
  assert.equal! false, game.release_outdated?, 'the build number and the gate agree'
end

def test_voucher_reward_gives_normal_card_and_is_staged args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_deck, [])
  game.instance_variable_set(:@run_earned_foils, [])
  game.instance_variable_set(:@bonus_type, :treasure)
  game.instance_variable_set(:@bonus_choices, ['snake', 'alpha'])
  game.instance_variable_set(:@bonus_return, :map)
  assert.true! game.choose_bonus_card(0)
  assert.equal! 'snake', game.card_id(game.instance_variable_get(:@run_deck)[0])
  assert.equal! ['snake'], game.instance_variable_get(:@run_earned_foils)
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@card_index, 0)
  game.card(100, 100, 'snake', true, false, 100, 180, nil, false)
  image = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 }
  assert.equal! [255, 255, 255], [image[:r], image[:g], image[:b]], 'voucher produces an ordinary card'
end

def test_username_input_and_paste_are_lowercase_ascii_only args, assert
  game = new_game
  game.account_setup
  game.editor_begin(:username)
  # A space turns into an underscore instead of vanishing.
  assert.equal! 'user_1234_', game.editor_replace('', 'User_1234 !Ж💠', 32)
  game.editor_command('user_1234', :select_all, 32)
  def game.editor_clipboard_read; 'NEW_Name-5'; end
  assert.equal! 'new_name5', game.editor_command('user_1234', :paste, 32)
  game.editor_begin(:password)
  assert.equal! 'Ab!Ж', game.editor_replace('', 'Ab!Ж', 128)
end

def test_double_click_in_a_textbox_selects_all_text args, assert
  game = new_game
  game.tick args
  game.account_setup
  game.instance_variable_set(:@screen, :account_password)
  game.instance_variable_set(:@account_focus, :password)
  game.instance_variable_get(:@account_fields)[:password] = 'retro_hat'
  args.inputs.mouse.x = 412
  args.inputs.mouse.y = 448
  # One press puts the caret at the pressed glyph boundary.
  game.instance_variable_set(:@click, TestClick.new(412, 448))
  game.auth_inline_field(420, 'Password:', :password, 460)
  game.instance_variable_set(:@click, nil)
  assert.equal! 0, game.instance_variable_get(:@editor_caret)
  assert.equal! 0, game.instance_variable_get(:@editor_anchor)
  # The second press inside the window takes the whole value.
  game.instance_variable_set(:@click, TestClick.new(412, 448))
  game.auth_inline_field(420, 'Password:', :password, 460)
  game.instance_variable_set(:@click, nil)
  assert.equal! 9, game.instance_variable_get(:@editor_caret)
  assert.equal! 0, game.instance_variable_get(:@editor_anchor)
  # Typing replaces the selection.
  assert.equal! 'z', game.editor_replace('retro_hat', 'z', 128)
end

def test_double_click_needs_one_field_and_a_short_pause args, assert
  game = new_game
  game.tick args
  game.account_setup
  game.instance_variable_set(:@screen, :account_login)
  game.instance_variable_set(:@account_focus, :username)
  fields = game.instance_variable_get(:@account_fields)
  fields[:username] = 'retro_hat'
  args.inputs.mouse.x = 412
  args.inputs.mouse.y = 448
  game.instance_variable_set(:@click, TestClick.new(412, 448))
  game.auth_inline_field(420, 'Name:', :username, 460)
  game.instance_variable_set(:@click, nil)
  # A pause longer than the window makes the next press a fresh single click.
  game.instance_variable_set(:@editor_press_tick,
    Kernel.tick_count - SnakeNestTextEditor::EDITOR_DOUBLE_CLICK_TICKS - 1)
  game.instance_variable_set(:@click, TestClick.new(412, 448))
  game.auth_inline_field(420, 'Name:', :username, 460)
  game.instance_variable_set(:@click, nil)
  assert.equal! 0, game.instance_variable_get(:@editor_caret)
  assert.equal! 0, game.instance_variable_get(:@editor_anchor)
  # A press in the password field does not pair with a press in the name field.
  game.instance_variable_set(:@account_focus, :password)
  game.instance_variable_get(:@account_fields)[:password] = 'secret'
  game.instance_variable_set(:@click, TestClick.new(412, 448))
  game.auth_inline_field(420, 'Password:', :password, 460)
  game.instance_variable_set(:@click, nil)
  assert.equal! 0, game.instance_variable_get(:@editor_caret)
end

def test_space_typed_in_a_password_leaves_an_underscore args, assert
  game = new_game
  game.account_setup
  game.editor_begin(:password)
  assert.equal! 'retro_hat_2', game.editor_replace('', 'retro hat 2', 128)
  game.editor_begin(:password)
  # A no-break space is a space too.
  assert.equal! 'a_b', game.editor_replace('', 'a' + 194.chr + 160.chr + 'b', 128)
  game.editor_begin(:username)
  assert.equal! 'user_1234', game.editor_replace('', 'user 1234', 32)
  game.editor_begin(:username)
  assert.equal! 'a_b', game.editor_replace('', 'a' + 194.chr + 160.chr + 'b', 32)
  game.instance_variable_set(:@editor_field, :email)
  assert.equal! 'a b@x.test', game.editor_replace('', 'a b@x.test', 254)
end

def test_password_with_a_space_is_never_sent args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_fields, { email: '', password: 'has space', username: 'snake' })
  game.account_send(:name_login)
  assert.equal! nil, game.instance_variable_get(:@account_request)
  assert.equal! true, game.instance_variable_get(:@account_message_error)
  assert.equal! 'Spaces are not allowed in the password. Use _ instead.', game.instance_variable_get(:@account_message)
  game.instance_variable_set(:@account_message_error, false)
  game.instance_variable_set(:@account_fields, { email: '', password: 'retro_hat', username: 'snake' })
  assert.equal! false, game.account_password_carries_space?(:name_login)
  assert.equal! false, game.account_password_carries_space?(:name_check)
end

def test_background_match_preserves_vouchers_during_transition args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@transition, { to: :map, elapsed: 4 })
  game.instance_variable_set(:@resume_screen, :battle)
  game.instance_variable_set(:@foils, ['snake', 'alpha'])
  game.instance_variable_set(:@equipped, [0])
  game.instance_variable_set(:@run_earned_foils, ['double', 'snake'])
  game.instance_variable_set(:@net_searching, true)
  game.instance_variable_set(:@net_leaving, false)
  game.online_response('join', { 'status' => 'matched', 'token' => 'a' * 64 })
  assert.equal! ['snake', 'alpha', 'double', 'snake'], game.instance_variable_get(:@foils)
  assert.equal! [], game.instance_variable_get(:@run_earned_foils)
  assert.equal! [0], game.instance_variable_get(:@equipped)
  assert.equal! nil, game.instance_variable_get(:@resume_screen)
  assert.equal! nil, game.instance_variable_get(:@transition)
  assert.equal! :online, game.instance_variable_get(:@screen)
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
  me = { 'hp' => 9, 'energy' => 2, 'hand' => [], 'board' => [nil, nil, nil, nil] }
  enemy = { 'hp' => 9, 'hand_count' => 0, 'board' => [nil, nil, nil, nil] }
  game.online_response('poll', { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'round' => 1, 'me' => me, 'enemy' => enemy })
  assert.equal! :online_battle, game.instance_variable_get(:@screen)
  assert.equal! false, game.instance_variable_get(:@net_searching)
  assert.equal! ['snake', 'alpha', 'double', 'snake'], game.instance_variable_get(:@foils)
end

def test_background_search_does_not_save_a_lost_run args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :result)
  game.instance_variable_set(:@run_earned_foils, ['double'])
  game.instance_variable_set(:@foils, ['snake'])
  game.instance_variable_set(:@net_searching, true)
  game.online_response('join', { 'status' => 'matched', 'token' => 'a' * 64 })
  assert.equal! ['snake'], game.instance_variable_get(:@foils)
end

def test_background_search_error_does_not_leave_fake_search args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@net_searching, true)
  game.online_response('join', { 'error' => 'Invalid deck' })
  assert.equal! :map, game.instance_variable_get(:@screen)
  assert.equal! false, game.instance_variable_get(:@net_searching)
  assert.equal! true, game.instance_variable_get(:@net_search_error)
  assert.equal! 'Invalid deck', game.instance_variable_get(:@net_message)
end

def test_voucher_events_are_queued_and_acknowledged_without_losing_new_events args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')
  game.instance_variable_set(:@account_token, 'token')
  def game.voucher_journal_read; @test_vouchers ||= []; end
  def game.voucher_journal_write(rows); @test_vouchers = rows; end
  assert.true! game.voucher_record('snake', 1000)
  first = game.voucher_journal_read[0]['id']
  assert.true! game.voucher_record('alpha', 1001)
  game.instance_variable_set(:@voucher_sent, [first])
  game.instance_variable_set(:@voucher_account, game.instance_variable_get(:@account_id))
  game.instance_variable_set(:@voucher_request, { complete: true, http_response_code: 200, response_data: '{"ok":true}' })
  game.voucher_tick
  rows = game.voucher_journal_read
  assert.equal! 1, rows.length
  assert.equal! 'alpha', rows[0]['card']
  assert.equal! 1001, rows[0]['time']
end

def test_voucher_report_is_not_acknowledged_for_another_account args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb')
  game.instance_variable_set(:@account_token, 'token')
  def game.voucher_journal_read; [{ 'id' => 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'card' => 'snake', 'time' => 1000 }]; end
  def game.voucher_journal_write(rows); @test_wrote = true; end
  game.instance_variable_set(:@voucher_sent, ['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'])
  game.instance_variable_set(:@voucher_account, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')
  game.instance_variable_set(:@voucher_request, { complete: true, http_response_code: 200, response_data: '{"ok":true}' })
  game.voucher_tick
  assert.equal! nil, game.instance_variable_get(:@test_wrote)
end

def test_voucher_top_screen_and_response_validation args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')
  game.instance_variable_set(:@voucher_top_account, game.instance_variable_get(:@account_id))
  game.instance_variable_set(:@voucher_top_request, { complete: true, http_response_code: 200, response_data: '[{"username":"user_1234","count":2}]' })
  game.voucher_top_tick
  assert.equal! 2, game.instance_variable_get(:@voucher_top_rows)[0]['count']
  args.outputs[:nest_scene].primitives.clear
  game.voucher_top_screen
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! labels.include?('user_1234')
end

def test_name_sign_in_prompts_for_password_only_when_required args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_login)
  game.instance_variable_get(:@account_fields)[:username] = 'user_1234'
  game.account_response(:name_check, { 'password_required' => true })
  assert.equal! :account_password, game.instance_variable_get(:@screen)
  assert.equal! :password, game.instance_variable_get(:@account_focus)
  assert.equal! 'user_1234', game.instance_variable_get(:@account_fields)[:username]
  args.outputs[:nest_scene].primitives.clear
  game.account_password_screen
  assert.true! args.outputs[:nest_auth_text].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
end

def test_name_registration_accepts_session_and_assigned_name args, assert
  game = new_game
  game.tick args
  def game.account_send(action, value = nil); @sent_action = action; end
  def game.device_claim_login; @sent_action = :claim; end
  game.account_response(:name_register, { 'username' => 'snake_1234', 'access_token' => 'token', 'refresh_token' => 'refresh', 'expires_in' => 3600 })
  assert.equal! 'snake_1234', game.instance_variable_get(:@account_fields)[:username]
  assert.equal! 'token', game.instance_variable_get(:@account_token)
  assert.equal! :claim, game.instance_variable_get(:@sent_action)
end

def test_email_reminder_requires_seven_minutes_and_no_email args, assert
  game = new_game
  game.tick args
  def game.playtime_total; @test_playtime; end
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@account_passwordless, true)
  game.instance_variable_set(:@completed_runs, 2)
  game.instance_variable_set(:@test_playtime, 419)
  args.outputs[:nest_scene].primitives.clear
  game.password_reminder
  assert.equal! 0, args.outputs[:nest_scene].primitives.length
  game.instance_variable_set(:@test_playtime, 420)
  game.password_reminder
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_menu_text }
  game.instance_variable_set(:@account_confirmed_email, 'test@example.com')
  args.outputs[:nest_scene].primitives.clear
  game.password_reminder
  assert.equal! 0, args.outputs[:nest_scene].primitives.length
end

def test_completed_run_counts_once_and_persists args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@completed_runs, 0)
  game.instance_variable_set(:@run_counted, false)
  game.count_completed_run
  game.count_completed_run
  assert.equal! 1, game.instance_variable_get(:@completed_runs)
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! 1, snapshot[:completed_runs]
  assert.equal! true, snapshot[:run_counted]
end

def test_online_match_completion_is_counted_once args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@completed_runs, 0)
  game.instance_variable_set(:@net_token, 'a' * 64)
  game.instance_variable_set(:@net_leaving, true)
  data = { 'status' => 'finished', 'winner' => 0, 'player' => 0 }
  game.online_response('poll', data)
  game.online_response('poll', data)
  assert.equal! 1, game.instance_variable_get(:@completed_runs)
end

def test_voucher_art_is_used_in_deck_and_treasure_but_not_regular_cards args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_voucher_0 }
  art = args.outputs[:nest_voucher_0].primitives
  assert.true! art.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_68567c3/cards/snake.png' }
  assert.true! art.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/voucher_frame.png' }
  game.instance_variable_set(:@screen, :bonus)
  game.instance_variable_set(:@bonus_type, :treasure)
  game.instance_variable_set(:@bonus_choices, ['snake'])
  game.instance_variable_set(:@bonus_message, 'Choose one of two vouchers.')
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_voucher_0 }
end

def test_loss_preserves_immortal_instances_and_removes_other_copies args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['snake', 'snake', 'double', 'alpha', 'snake', 'moon'])
  game.instance_variable_set(:@immortal_voucher_indices, [0, 1, 2, 3])
  game.instance_variable_set(:@equipped, [0, 4, 5])
  game.start_run
  game.instance_variable_set(:@run_earned_foils, ['moon'])
  game.lost_battle
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils)
  assert.equal! [0, 1, 2, 3], game.instance_variable_get(:@immortal_voucher_indices)
  assert.equal! [0], game.instance_variable_get(:@equipped)
  assert.equal! [], game.instance_variable_get(:@run_earned_foils)
  game.start_run
  assert.true! game.instance_variable_get(:@run_deck).length > 0
  game.lost_battle
  snapshot = game.progress_validate_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! Main::STARTER, snapshot[:foils]
  assert.equal! [0, 1, 2, 3], snapshot[:immortal_voucher_indices]
end

def test_resource_d6_uses_idle_all_frames_and_exact_result args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  [0, 30, 36, 78, 84].each { |elapsed| game.draw_d6(10, 10, 5, elapsed) }
  paths = args.outputs[:nest_scene].primitives.map { |p| p[:path] }
  assert.equal! 'sprites/nest/resources_13830/d6/idle_before_anim.png', paths[0]
  assert.equal! 'sprites/nest/resources_13830/d6/roll_00.png', paths[1]
  assert.equal! 'sprites/nest/resources_13830/d6/roll_01.png', paths[2]
  assert.equal! 'sprites/nest/resources_13830/d6/roll_08.png', paths[3]
  assert.equal! 'sprites/nest/resources_13830/d6/result/5.png', paths[4]
end

def test_duplicate_node_copies_run_card_without_creating_voucher args, assert
  game = new_game
  game.tick args
  game.start_run
  before = game.instance_variable_get(:@foils).dup
  game.begin_bonus(:duplicate, :map)
  original = game.instance_variable_get(:@run_deck)[0]
  assert.true! game.bonus_select_run_card(0)
  copy = game.instance_variable_get(:@run_deck)[-1]
  assert.equal! original[:id], copy[:id]
  assert.equal! false, copy[:foil]
  assert.equal! before, game.instance_variable_get(:@foils)
end

def test_sacrifice_without_sigils_is_allowed args, assert
  game = new_game
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }, { id: 'alpha' }])
  assert.true! game.sacrifice_run_card(0, 1)
  assert.equal! 1, game.instance_variable_get(:@run_deck).length
  assert.equal! ['ALPHA'], game.card_sigils(game.instance_variable_get(:@run_deck)[0])
end

def test_merge_encounter_drag_slots_and_same_name_gate args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_deck, [{ id: 'snake', dice: 1, attack_multiplier: 1, sigils: ['LEFT'] }, { id: 'alpha', sigils: ['ALPHA'] }, { id: 'snake', dice: 1, attack_multiplier: 1, sigils: ['RIGHT'] }])
  game.instance_variable_set(:@bonus_type, :merge)
  game.instance_variable_set(:@bonus_return, :map)
  game.instance_variable_set(:@bonus_slots, [nil, nil])
  flights = lambda { SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights } }
  left = game.bonus_slot_rect(0)
  right = game.bonus_slot_rect(1)
  left_center = TestClick.new(left[0] + left[2] / 2, left[1] + left[3] / 2)
  right_center = TestClick.new(right[0] + right[2] / 2, right[1] + right[3] / 2)
  assert.equal! '1', game.twins_sprite_name, 'both mouths start open'
  game.bonus_drop_card({ kind: :bonus_pool, index: 0, id: 'snake' }, left_center)
  assert.equal! [nil, nil], game.instance_variable_get(:@bonus_slots), 'the mouth waits for the card'
  flights.call
  assert.equal! '2A', game.twins_sprite_name, 'the left mouth closes on its card'
  assert.equal! false, game.bonus_drop_card({ kind: :bonus_pool, index: 2, id: 'snake' }, left_center), 'a fed mouth is shut'
  flights.call
  game.bonus_drop_card({ kind: :bonus_pool, index: 1, id: 'alpha' }, right_center)
  flights.call
  assert.equal! '3', game.twins_sprite_name, 'both mouths fed wears the closed frame'
  assert.equal! false, game.bonus_slots_ready?, 'different names do not stitch'
  assert.equal! false, game.bonus_confirm_slots
  # A fresh feeding of the same deck reaches the stitch: same names only.
  game.instance_variable_set(:@bonus_slots, [nil, nil])
  game.bonus_drop_card({ kind: :bonus_pool, index: 0, id: 'snake' }, left_center)
  flights.call
  game.bonus_drop_card({ kind: :bonus_pool, index: 2, id: 'snake' }, right_center)
  flights.call
  assert.true! game.bonus_slots_ready?
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! [0, 2], snapshot[:bonus_slots]
  assert.true! game.bonus_confirm_slots
  assert.equal! 3, game.instance_variable_get(:@run_deck).length, 'the parents are still in the mouths while the Twins stitch'
  assert.equal! [0, 2], game.instance_variable_get(:@bonus_slots)
  assert.equal! '3', game.twins_sprite_name, 'the heads stay closed through the stitch'
  game.twins_update_stitch
  assert.equal! nil, game.instance_variable_get(:@twins_result), 'the child is not ready at once'
  $shim_tick_count += Main::TWINS_STITCH_TICKS
  game.twins_update_stitch
  result = game.instance_variable_get(:@twins_result)
  assert.true! !!result, 'after one second the child blooms'
  assert.equal! '4', game.twins_sprite_name, 'the flower opens with the child'
  assert.equal! 2, result[:dice], 'the child rolls the parents\u2019 dice together'
  assert.equal! 2, result[:attack_multiplier], 'the child deals the parents\u2019 damage together'
  assert.equal! ['LEFT', 'RIGHT'], game.card_sigils(result)
  assert.equal! false, game.bonus_drop_card({ kind: :twins_result, index: 0, id: 'snake' }, TestClick.new(640, 100)), 'the child must be dragged into the deck'
  assert.true! game.bonus_drop_card({ kind: :twins_result, index: 0, id: 'snake' }, TestClick.new(640, Main::TWINS_POOL_Y + 40))
  flights.call
  deck = game.instance_variable_get(:@run_deck)
  assert.equal! 2, deck.length, 'the parents leave and the child joins the deck'
  assert.equal! 'alpha', deck[0][:id]
  assert.equal! 'snake', deck[1][:id]
  assert.equal! 2, deck[1][:dice]
  assert.equal! nil, game.instance_variable_get(:@bonus_slots), 'taking the child ends the encounter'
  $shim_tick_count -= Main::TWINS_STITCH_TICKS
end

def test_sacrifice_slots_swap_and_left_card_is_donor args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_deck, [{ id: 'alpha' }, { id: 'double' }])
  game.instance_variable_set(:@bonus_type, :sacrifice)
  game.instance_variable_set(:@bonus_return, :map)
  game.instance_variable_set(:@bonus_slots, [0, 1])
  game.bonus_drop_card({ kind: :bonus_slot, index: 0, id: 'alpha' }, TestClick.new(710, 450))
  assert.equal! [nil, nil], game.instance_variable_get(:@bonus_slots), 'both cards leave their slots'
  # The dragged card lands first, the card it displaced flies back after it.
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.equal! [nil, 0], game.instance_variable_get(:@bonus_slots)
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.equal! [1, 0], game.instance_variable_get(:@bonus_slots)
  assert.true! game.bonus_confirm_slots
  result = game.instance_variable_get(:@run_deck)
  assert.equal! 1, result.length
  assert.equal! 'alpha', result[0][:id]
  assert.equal! ['ALPHA', 'DIAGONAL'], game.card_sigils(result[0])
end

def test_internal_email_is_hidden_and_password_actions_match_account_state args, assert
  game = new_game
  game.tick args
  assert.equal! '', game.account_public_email('abc@snake-nest.invalid')
  assert.equal! 'player@example.com', game.account_public_email('player@example.com')
  game.instance_variable_set(:@in_tick, false)
  game.account_response(:profile, { 'id' => '123', 'username' => 'zw', 'email' => 'abc@snake-nest.invalid', 'passwordless' => true })
  assert.equal! '', game.instance_variable_get(:@account_fields)[:email]
  assert.equal! '', game.instance_variable_get(:@account_confirmed_email)
  def game.auth_submit_button(x, y, w, h, text, enabled, target = nil)
    (@captured_buttons ||= []) << [y, h, text]
    false
  end
  game.account_settings_screen
  assert.equal! [[492, 73, 'SAVE'], [372, 73, 'ADD']], game.instance_variable_get(:@captured_buttons)[0, 2]
  assert.true! !game.instance_variable_get(:@captured_buttons).any? { |v| v[0] == 252 }
  game.instance_variable_set(:@account_confirmed_email, 'person@example.com')
  game.instance_variable_set(:@account_passwordless, false)
  game.instance_variable_set(:@captured_buttons, [])
  game.account_settings_screen
  assert.equal! [[492, 73, 'SAVE'], [372, 73, 'SAVE'], [252, 73, 'SAVE']], game.instance_variable_get(:@captured_buttons)[0, 3]
end

def test_breadcrumbs_show_root_and_parents args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  assert.equal! [['SN', :auth_choice], ['MENU', :menu]], game.breadcrumb_path
  game.instance_variable_set(:@screen, :sound_settings)
  assert.equal! [:auth_choice, :menu, :settings, :sound_settings], game.breadcrumb_path.map { |e| e[1] }
  game.instance_variable_set(:@screen, :account_register)
  assert.equal! [:auth_choice, :account_register], game.breadcrumb_path.map { |e| e[1] }
  game.instance_variable_set(:@screen, :account_settings)
  game.instance_variable_set(:@profile_return, :settings)
  assert.equal! [:auth_choice, :menu, :settings, :account_settings], game.breadcrumb_path.map { |e| e[1] }
end

def test_legacy_vouchers_migrate_restore_missing_and_save args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['moon', 'snake', 'alpha'])
  game.instance_variable_set(:@equipped, [0, 1])
  game.instance_variable_set(:@immortal_voucher_indices, nil)
  decoded = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  decoded.delete(:immortal_voucher_indices)
  decoded.delete(:ambient_volume)
  old = DR.parse_json('{"format":1,"snapshot":' + game.progress_encode_value(decoded) + '}')
  def game.progress_cache_read; nil; end
  def game.progress_cache_write(snapshot, dirty); @written_cache = [snapshot, dirty]; end
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 4, 'state' => old })
  assert.true! game.progress_apply_loaded
  assert.equal! ['moon', 'snake', 'alpha', 'snake', 'double'], game.instance_variable_get(:@foils)
  assert.equal! [1, 3, 4, 2], game.instance_variable_get(:@immortal_voucher_indices)
  assert.equal! [1], game.instance_variable_get(:@equipped)
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
  assert.equal! true, game.instance_variable_get(:@written_cache)[1]
  assert.equal! false, game.migrate_starter_vouchers
end

def test_legacy_empty_collection_restores_playable_starters args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, [])
  game.instance_variable_set(:@equipped, [])
  game.instance_variable_set(:@immortal_voucher_indices, nil)
  assert.true! game.migrate_starter_vouchers
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils)
  assert.equal! [0, 1, 2, 3], game.instance_variable_get(:@equipped)
  game.start_run
  assert.true! game.instance_variable_get(:@run_deck).length > 0
  game.lost_battle
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils)
end

def test_immortal_indices_follow_collection_compaction args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['moon', 'snake', 'snake', 'double', 'alpha', 'snake'])
  game.instance_variable_set(:@immortal_voucher_indices, [1, 2, 3, 4])
  game.instance_variable_set(:@equipped, [0, 1, 5])
  game.start_run
  game.lost_battle
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils)
  assert.equal! [0, 1, 2, 3], game.instance_variable_get(:@immortal_voucher_indices)
  assert.equal! [0], game.instance_variable_get(:@equipped)
end

def test_immortality_appears_only_on_voucher_tooltip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@tooltip, { id: 'snake', x: 10, y: 300, immortal: true })
  args.outputs[:nest_scene].primitives.clear
  game.render_card_tooltip
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact.join(' ')
  assert.true! texts.include?('IMMORTAL')
  game.instance_variable_set(:@tooltip, { id: 'snake', x: 10, y: 300, immortal: false })
  args.outputs[:nest_scene].primitives.clear
  game.render_card_tooltip
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact.join(' ')
  assert.true! !texts.include?('IMMORTAL')
end

def test_legacy_active_run_migration_keeps_staked_starter_and_loses_reward args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['snake', 'moon'])
  game.instance_variable_set(:@equipped, [0, 1])
  game.instance_variable_set(:@run_staked_indices, [0, 1])
  game.instance_variable_set(:@immortal_voucher_indices, nil)
  game.migrate_starter_vouchers
  game.lost_battle
  assert.equal! ['snake', 'snake', 'double', 'alpha'], game.instance_variable_get(:@foils)
  assert.equal! [0], game.instance_variable_get(:@equipped)
  assert.equal! [0, 1, 2, 3], game.instance_variable_get(:@immortal_voucher_indices)
end

def test_invalid_immortal_markers_cannot_be_loaded args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@immortal_voucher_indices, [0, 0, 2, 3])
  invalid = DR.parse_json(game.progress_snapshot_json)
  rejected = false
  begin
    game.progress_validate_snapshot(invalid)
  rescue
    rejected = true
  end
  assert.true! rejected
end

def test_die_flight_pause_roll_and_landing args, assert
  game = new_game
  game.tick args
  samples = [0, 9, 18, 29, 30, 35, 36, 83, 84]
  samples.each do |elapsed|
    args.outputs[:nest_scene].primitives.clear
    game.render_rolling_dice(400, 205, [4], elapsed)
    die = args.outputs[:nest_scene].primitives[-1]
    assert.equal! 16 * Main::PIXEL_X, die[:w]
    assert.equal! 32 * Main::PIXEL_Y, die[:h]
    if elapsed < 30
      assert.equal! 'sprites/nest/resources_13830/d6/idle_before_anim.png', die[:path]
    elsif elapsed < 84
      assert.true! die[:path].include?('/roll_')
    else
      assert.equal! 'sprites/nest/resources_13830/d6/result/4.png', die[:path]
    end
    assert.equal! 0.0, die[:x] if elapsed == 0
    assert.equal! 205.0, die[:y] if elapsed == 0
    assert.equal! (400 + Main::CARD_W - 16 * Main::PIXEL_X) / 2.0, die[:x] if elapsed == 9
    assert.true! die[:y] > 205 if elapsed == 9
    assert.equal! 400 + Main::CARD_W - 16 * Main::PIXEL_X, die[:x] if elapsed >= 18
    assert.true! (die[:y] - 205).abs < 0.001 if elapsed >= 18
  end
end

def test_two_dice_values_stay_with_card_and_round_trip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake', dice: 2 }])
  game.instance_variable_set(:@selected, 0)
  game.instance_variable_set(:@energy, 2)
  game.play_card(0)
  30.times { game.update_battle_animation }
  unit = game.instance_variable_get(:@player)[0]
  rolls = unit[:dice_rolls]
  assert.equal! 2, rolls.length
  assert.equal! unit[:max_hp], rolls[0] + rolls[1]
  assert.true! game.dice_pending?(:player, 0)
  96.times { game.update_battle_animation }
  assert.equal! false, game.dice_pending?(:player, 0)
  snapshot = game.progress_validate_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! rolls, snapshot[:player][0][:dice_rolls]
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  card_target = args.outputs[:nest_card_player_lane_0].primitives
  dice = card_target.select { |p| p.is_a?(Hash) && p[:path].is_a?(String) && p[:path].include?('/d6/result/') }
  assert.equal! 2, dice.length
  assert.equal! rolls.map { |r| "sprites/nest/resources_13830/d6/result/#{r}.png" }, dice.map { |d| d[:path] }
  assert.equal! [11, 27], dice.map { |d| d[:x] }
  assert.equal! [0, 0], dice.map { |d| d[:y] }

end

def test_a_played_card_keeps_its_lane_target_from_flight_into_the_slot args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.start_run
  game.start_battle
  # Every lane target is opened at boot, like the numeric card targets.
  warm = game.instance_variable_get(:@card_targets_warm)
  assert.true! !!(warm && warm[:nest_card_player_lane_1]), 'the player lane target is warmed'
  assert.true! !!(warm && warm[:nest_card_enemy_lane_2]), 'the enemy lane target is warmed'
  # Mid-flight the played card already writes into its lane's own texture:
  # the engine shows a target a frame late, so the face is in the slot's
  # texture before the landing, and the slot cannot flash empty.
  game.instance_variable_set(:@animation, { type: :play, id: 'snake', foil: false, lane: 1,
                                            from_x: 300, from_y: Main::PLAYER_HAND_Y, elapsed: 10, duration: 32, entry: { id: 'snake' } })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_animation
  flight = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == :nest_card_player_lane_1 }
  assert.true! !flight.empty?, 'the flight draws through the lane target'
  assert.true! flight.any? { |p| p[:x].to_f > 300 && p[:x].to_f < game.board_lane_x(1) + Main::CARD_W }, 'still on its way to the lane'
  # The landed card in the slot is drawn through the very same target.
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_get(:@player)[1] = game.make_unit('snake', false, 3, { id: 'snake' })
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  landed = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == :nest_card_player_lane_1 }
  assert.true! !landed.empty?, 'the slot draws through the lane target'
  assert.true! landed.any? { |p| (p[:x].to_f - game.board_lane_x(1)).abs <= 2 }, 'at the lane itself'
  # The box stranger writes its face into its lane target underneath the
  # silhouette while it crosses, so the revealed face is already in the
  # texture the slot shows on the landing frame.
  game.instance_variable_set(:@animation, { type: :enemy_play, id: 'cobra', lane: 2, from_box: true,
                                            elapsed: SnakeNestNextBox::BONUS_FLY_TICKS / 2, duration: SnakeNestNextBox::BONUS_FLY_TICKS })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_animation
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  face = prims.index { |p| p[:path] == :nest_card_enemy_lane_2 }
  silhouette = prims.index { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH && p[:w] == Main::CARD_W }
  assert.true! !!face, 'the hidden face is written into the lane target'
  assert.true! !!silhouette && face < silhouette, 'and the silhouette covers it in the air'
end

def test_online_dice_use_authoritative_roll_and_follow_mirrored_board args, assert
  game = new_game
  game.tick args
  view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
    'me' => { 'hp' => 9, 'energy' => 2, 'hand' => [], 'deck' => [], 'discard' => [], 'board' => [{ 'id' => 'snake', 'hp' => 2, 'max_hp' => 5 }, nil, nil, nil] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'hand_count' => 0, 'deck_count' => 0, 'discard_top' => nil, 'board' => [nil, nil, nil, nil] } }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_animation, nil)
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_events, [])
  args.outputs[:nest_scene].primitives.clear
  game.online_battle_screen
  targets = (0...game.instance_variable_get(:@card_index)).map { |i| args.outputs["nest_card_#{i}".to_sym].primitives }
  (0..5).each do |lane_index|
    targets << args.outputs["nest_card_player_lane_#{lane_index}".to_sym].primitives
    targets << args.outputs["nest_card_enemy_lane_#{lane_index}".to_sym].primitives
  end
  die = targets.flatten.find { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_13830/d6/result/5.png' }
  assert.true! !!die
  assert.equal! 27, die[:x]
  assert.equal! 0, die[:y]
  game.instance_variable_set(:@net_animation, { type: :dice, owner: :me, lane: 0, value: 5, elapsed: 18, duration: Main::D6_TOTAL_TICKS })
  args.outputs[:nest_scene].primitives.clear
  game.online_battle_screen
  paths = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:path] : nil }
  assert.true! paths.include?('sprites/nest/resources_13830/d6/idle_before_anim.png')
  assert.true! !paths.include?('sprites/nest/resources_13830/d6/result/5.png')
end

def test_restored_roll_animation_retains_independent_results args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@player, [{ id: 'snake', hp: 9, max_hp: 9, entry: { id: 'snake', dice: 2 } }, nil, nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@animation, { type: :dice, owner: :player, lane: 0, rolls: [3, 6], elapsed: 40, duration: 72 })
  game.instance_variable_set(:@animation_queue, [])
  game.restore_dice_animations
  assert.equal! Main::D6_TOTAL_TICKS, game.instance_variable_get(:@animation)[:duration]
  assert.equal! [3, 6], game.dice_values(game.instance_variable_get(:@player)[0])
  assert.equal! [], game.dice_values({ id: 'snake', hp: 2, max_hp: 5, entry: { id: 'snake', dice: 2 } })
end

def test_error_notice_replacement_and_timing args, assert
  game = new_game
  game.instance_variable_set(:@language, 'en')
  game.error_notify('ABC', 0)
  game.error_advance(18)
  n = game.instance_variable_get(:@error_notice)
  assert.equal! :hold, n[:phase]
  game.error_notify('XY', 30)
  assert.equal! :erase, n[:phase]
  game.error_advance(32)
  assert.equal! 'AB', n[:text]
  game.error_advance(34)
  assert.equal! :type, n[:phase]
  game.error_advance(37)
  assert.equal! 'XY', n[:text]
  assert.equal! :hold, n[:phase]
  game.error_advance(276)
  assert.equal! :hold, n[:phase]
  game.error_advance(277)
  assert.equal! :exit, n[:phase]
  game.error_advance(295)
  assert.equal! nil, game.instance_variable_get(:@error_notice)
end

def test_error_notice_replaces_unicode_during_typing args, assert
  game = new_game
  game.instance_variable_set(:@language, 'en')
  game.error_notify('ёж', 0)
  game.error_advance(18)
  game.error_notify('abcd', 19)
  game.error_advance(22)
  game.error_advance(24)
  n = game.instance_variable_get(:@error_notice)
  assert.equal! 'a', n[:text]
  game.error_notify('new', 24)
  game.error_advance(26)
  assert.equal! :type, n[:phase]
  game.error_advance(30)
  assert.equal! 'new', n[:text]
end

def test_new_resource_frames_and_button_variants args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@card_index, 0)
  game.card(100, 100, 'snake')
  card = args.outputs[:nest_card_0].primitives
  assert.equal! 'sprites/nest/resources_01ed866/card/card_frame.png', card[0][:path]
  assert.equal! 'sprites/nest/resources_68567c3/cards/snake.png', card[1][:path]
  args.outputs[:nest_scene].primitives.clear
  game.ui_button_background(100, 100, 240, 40, 'CHECK', [0, 145, 145])
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_68567c3/ui/buttons/derived/button_from_5_to_8_chars_enabled.png' }
end

def test_failed_drag_returns_smoothly_without_moving_the_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@transition, nil)
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(300, 40)
  game.begin_card_drag(:offline_hand, 0, 'snake', 274, 0, Main::CARD_W, Main::CARD_H)
  assert.true! !!game.instance_variable_get(:@drag), 'drag begins'
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(600, 400)
  game.finish_card_drag
  d = game.instance_variable_get(:@return_drag)
  assert.true! !!d
  assert.true! game.drag_origin?(:offline_hand, 0)
  assert.equal! [574, 360], game.return_drag_position(d, d[:return_start])
  assert.equal! [424.0, 180.0], game.return_drag_position(d, d[:return_start] + 9)
  assert.equal! [274.0, 0.0], game.return_drag_position(d, d[:return_start] + 18)
  assert.equal! 'snake', game.card_id(game.instance_variable_get(:@hand)[0])
  mouse.buttons.left.up = nil
end

def test_dice_are_in_projected_card_texture args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  args.outputs[:nest_scene].primitives.clear
  unit = { id: 'snake', hp: 4, max_hp: 4, dice_rolls: [4] }
  game.card(300, 200, 'snake', false, false, Main::CARD_W, Main::CARD_H, 4, true, nil, unit)
  die = args.outputs[:nest_card_0].primitives.find { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_13830/d6/result/4.png' }
  assert.equal! [27, 0, 16, 32], [die[:x], die[:y], die[:w], die[:h]]
  assert.true! !args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/result/') }
  game.instance_variable_set(:@card_index, 0)
  game.instance_variable_set(:@card_tilts, { 'battle:300:200' => [0.5, 0.5, 1.0] })
  args.outputs[:nest_scene].primitives.clear
  game.card(300, 200, 'snake', false, false, Main::CARD_W, Main::CARD_H, 4, true, nil, unit)
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 && p[:x2] }
end

def test_small_stamp_leaves_error_text_unscaled args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@error_notice, nil)
  args.outputs.primitives.clear
  game.present_scene
  stamp = args.outputs.primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_build_stamp }
  assert.equal! [640, 360], [stamp[:w], stamp[:h]]
  glyph = args.outputs[:nest_build_stamp].primitives[-1]
  assert.equal! [85, 85, 85], [glyph[:r], glyph[:g], glyph[:b]]
  game.error_notify('Test error', Kernel.tick_count - 18)
  args.outputs.primitives.clear
  game.present_scene
  notice = args.outputs.primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_error_notice }
  assert.equal! [1280, 720], [notice[:w], notice[:h]]
end

def test_independent_asset_pixels_and_stamp_exception args, assert
  game = new_game
  game.tick args
  assert.equal! [1280, 720, 2.0, 2.0], [Main::LOGICAL_W, Main::LOGICAL_H, Main::PIXEL_X, Main::PIXEL_Y]
  samples = [{ x: 13.2, y: 23.7, w: 86, h: 134, path: :sprite },
             { x: 11.1, y: 25.3, x2: 33.4, y2: 44.2, x3: 55.6, y3: 66.7, path: :solid }]
  game.snap_scene_primitives(samples)
  assert.equal! [13, 24, 86, 134], [samples[0][:x], samples[0][:y], samples[0][:w], samples[0][:h]]
  assert.true! samples.all? { |p| [:x, :y, :x2, :y2, :x3, :y3, :w, :h].all? { |k| !p.key?(k) || p[k] == p[k].round } }
  args.outputs.primitives.clear
  args.outputs[:nest_build_stamp].primitives.clear
  game.instance_variable_set(:@error_notice, nil)
  game.present_scene
  scene = args.outputs.primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_scene }
  stamp = args.outputs.primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_build_stamp }
  assert.equal! [1280, 720], [scene[:w], scene[:h]]
  assert.equal! [640, 360], [stamp[:w], stamp[:h]]
  glyph = args.outputs[:nest_build_stamp].primitives[0]
  assert.equal! [6, 8], [glyph[:w], glyph[:h]]
end

def test_odd_logical_origins_and_independent_asset_pixels args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.label(101, 122, 'A')
  glyph = args.outputs[:nest_scene].primitives[-1]
  assert.equal! [101, 101, 12, 16], [glyph[:x], glyph[:y], glyph[:w], glyph[:h]]
  assert.equal! [6, 8], [glyph[:source_w], glyph[:source_h]]
  args.outputs[:nest_auth_text].primitives.clear
  game.pixel_grid_text(:nest_auth_text, 'A', 107, 101, 100, [255, 255, 255])
  glyph = args.outputs[:nest_auth_text].primitives[-1]
  assert.equal! [101, 101, 12, 16], [glyph[:x], glyph[:y], glyph[:w], glyph[:h]]
  scene = [{ x: 101.2, y: 101.2, w: 102, h: 20, path: 'sprites/nest/resources_68567c3/ui/buttons/derived/button_from_5_to_8_chars_enabled.png' }]
  game.snap_scene_primitives(scene)
  assert.equal! [101, 101, 102, 20], [scene[0][:x], scene[0][:y], scene[0][:w], scene[0][:h]]
  assert.equal! true, scene[0][:x].odd?
end

def test_card_and_perspective_snap_to_the_authoring_grid args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.card(101, 103, 'snake', false, false, Main::CARD_W, Main::CARD_H, nil, false)
  flat = args.outputs[:nest_scene].primitives[-1]
  game.snap_scene_primitives(args.outputs[:nest_scene].primitives)
  # One authored texel is two logical pixels, so the corner of a card sits on an
  # even pixel: 101/103 would put half a texel on the edge.
  assert.equal! [102, 104, 86, 134], [flat[:x], flat[:y], flat[:w], flat[:h]]
  assert.equal! 4, game.art_grid(3)
  assert.equal! 102, game.art_grid(101.4)
  game.instance_variable_set(:@card_index, 0)
  game.instance_variable_set(:@card_tilts, { 'battle:101:103' => [0.5, 0.5, 1.0] })
  args.outputs[:nest_scene].primitives.clear
  game.card(101, 103, 'snake', false, false, Main::CARD_W, Main::CARD_H, nil, true)
  game.snap_scene_primitives(args.outputs[:nest_scene].primitives)
  triangles = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:x2] }
  assert.true! triangles.length > 0
  assert.true! triangles.all? { |p| [:x, :y, :x2, :y2, :x3, :y3].all? { |key| p[key] == p[key].round } }
end

def test_every_card_of_a_battle_lands_on_the_authoring_grid args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  40.times { game.update_battle_animation }
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@args, args)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  blits = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(Symbol) && p[:path].to_s.start_with?('nest_card_') }
  assert.true! !blits.empty?
  blits.each do |p|
    assert.equal! 0, p[:x].round % 2, "card x #{p[:x]} is off the grid"
    assert.equal! 0, p[:y].round % 2, "card y #{p[:y]} is off the grid"
  end
end

def test_middle_voucher_drag_keeps_render_targets_stable args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@foils, ['snake', 'alpha', 'double', 'poison'])
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  before = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(Symbol) && p[:path].to_s.start_with?('nest_voucher_') }
  assert.equal! [:nest_voucher_0, :nest_voucher_1, :nest_voucher_2, :nest_voucher_3], before.map { |p| p[:path] }
  game.instance_variable_set(:@drag, { kind: :equipped, index: 1, id: 'alpha', x: 535, y: 115, w: Main::CARD_W, h: Main::CARD_H, dx: 10, dy: 10, start_x: 545, start_y: 125 })
  args.inputs.mouse.x = 545
  args.inputs.mouse.y = 125
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@card_index, 0)
  game.deck_screen
  game.render_dragged_card
  drawn = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(Symbol) && p[:path].to_s.start_with?('nest_voucher_') }
  assert.equal! [:nest_voucher_0, :nest_voucher_2, :nest_voucher_3, :nest_voucher_1], drawn.map { |p| p[:path] }
  assert.equal! [425, 645, 755, 535], drawn.map { |p| p[:x] }
  assert.equal! 4, game.instance_variable_get(:@card_index)
  game.instance_variable_set(:@return_drag, game.instance_variable_get(:@drag))
  game.instance_variable_set(:@drag, nil)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  assert.equal! 1, game.instance_variable_get(:@return_drag)[:render_index]
end

def test_drag_render_slot_is_reserved_for_each_card_context args, assert
  game = new_game
  game.tick args
  [:reserve, :equipped, :offline_hand, :online_hand, :bonus_pool, :bonus_slot].each do |kind|
    game.instance_variable_set(:@drag, { kind: kind, index: 1, id: 'alpha' })
    game.instance_variable_set(:@card_index, 5)
    assert.equal! false, game.reserve_drag_render_slot?(kind, 2)
    assert.equal! 5, game.instance_variable_get(:@card_index)
    assert.equal! true, game.reserve_drag_render_slot?(kind, 1)
    assert.equal! 5, game.instance_variable_get(:@drag)[:render_index]
    assert.equal! 6, game.instance_variable_get(:@card_index)
  end
  # A board lane draws into its own named target, so the drag reserves that
  # name and leaves the shared counter alone: taking one would shift every
  # card drawn after the lane (the whole hand) by one target for the drag.
  [:offline_board, :online_board].each do |kind|
    game.instance_variable_set(:@drag, { kind: kind, index: 1, id: 'alpha' })
    game.instance_variable_set(:@card_index, 5)
    assert.equal! false, game.reserve_drag_render_slot?(kind, 2)
    assert.equal! true, game.reserve_drag_render_slot?(kind, 1)
    assert.equal! :player_lane_1, game.instance_variable_get(:@drag)[:render_index]
    assert.equal! 5, game.instance_variable_get(:@card_index), 'a lane drag must not move the hand targets'
  end
  # Online passes the visual lane name itself: the reserved index is the
  # logical lane, the target is named for where the card stands.
  game.instance_variable_set(:@drag, { kind: :online_board, index: 2, id: 'alpha' })
  game.instance_variable_set(:@card_index, 5)
  assert.equal! true, game.reserve_drag_render_slot?(:online_board, 2, :player_lane_5)
  assert.equal! :player_lane_5, game.instance_variable_get(:@drag)[:render_index]
  assert.equal! 5, game.instance_variable_get(:@card_index)
end

def test_click_without_moving_draws_one_last_frame args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@drag, { kind: :equipped, index: 1, id: 'alpha', x: 300, y: 105, w: Main::CARD_W, h: Main::CARD_H, dx: 10, dy: 10, start_x: 310, start_y: 115, render_index: 1 })
  args.inputs.mouse.buttons.left.up = TestClick.new(310, 115)
  game.finish_card_drag
  args.inputs.mouse.buttons.left.up = nil
  assert.equal! true, game.instance_variable_get(:@return_drag)[:single_frame]
  args.outputs[:nest_scene].primitives.clear
  game.render_returning_card
  assert.equal! nil, game.instance_variable_get(:@return_drag)
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_voucher_1 && p[:x] == 300 && p[:y] == 105 }
end

def test_menu_puts_continue_above_play_only_with_a_save args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  def game.ui_button_background(x, y, w, h, text, color, raw = false)
    actual = super
    (@menu_audit ||= []) << [text, y, w]
    actual
  end
  labels = ['PLAY', 'GLOSSARY', 'DECK', 'SETTINGS', 'LEADERBOARD', 'CREDITS', 'EXIT', 'CONTINUE']
  game.instance_variable_set(:@resume_screen, nil)
  game.instance_variable_set(:@menu_audit, [])
  game.menu
  audit = game.instance_variable_get(:@menu_audit).select { |entry| labels.include?(entry[0]) }
  # No save: PLAY is the first button and CONTINUE does not exist at all.
  assert.equal! ['PLAY', 'GLOSSARY', 'DECK', 'SETTINGS', 'LEADERBOARD', 'CREDITS', 'EXIT'], audit.map(&:first)
  assert.equal! [338, 283, 228, 173, 118, 63, 8], audit.map { |entry| entry[1] }
  rest = audit.map { |entry| [entry[0], entry[1], entry[2]] }
  # A saved run adds CONTINUE above PLAY; PLAY and the buttons below stay put.
  game.instance_variable_set(:@resume_screen, :map)
  game.instance_variable_set(:@menu_audit, [])
  game.menu
  audit = game.instance_variable_get(:@menu_audit).select { |entry| labels.include?(entry[0]) }
  assert.equal! ['CONTINUE', 'PLAY', 'GLOSSARY', 'DECK', 'SETTINGS', 'LEADERBOARD', 'CREDITS', 'EXIT'], audit.map(&:first)
  assert.equal! 393, audit[0][1]
  assert.equal! rest, audit[1..-1].map { |entry| [entry[0], entry[1], entry[2]] }
  assert.equal! 1, audit.map { |entry| entry[2] }.uniq.length
end

# The credits screen of the drop (credits/lines.txt): four static lines in a
# centred column, the role ending at the screen middle and the linked name
# beginning there. The fourth line carries no link.
def test_credits_screen_links_the_names_at_the_centre args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :credits)
  game.instance_variable_set(:@click, nil)
  args.inputs.mouse.x = -10
  args.inputs.mouse.y = -10
  args.outputs[:nest_menu_text].primitives.clear
  game.credits_screen
  glyphs = args.outputs[:nest_menu_text].primitives.grep(Hash)
  # The jam headline, an empty row under it, then the four lines of the drop:
  # five drawn rows, the whole list centred on the screen (212..508).
  assert.equal! 5, glyphs.map { |p| p[:y] }.uniq.length, 'headline plus four lines'
  assert.equal! [492, 380, 324, 268, 212], glyphs.map { |p| p[:y] }.uniq.sort.reverse
  headline = glyphs.select { |p| p[:y] == 492 }
  assert.equal! 1280, headline.map { |p| p[:x] }.min + headline.map { |p| p[:x] + p[:w] }.max,
    'the headline is centred on the middle of the screen'
  # Every credits line is centred on the same point: roles end one cell left
  # of the middle, names begin one cell right of it.
  glyphs.map { |p| p[:y] }.uniq.sort.reverse.each do |y|
    next if y == 492
    row = glyphs.select { |p| p[:y] == y }
    left = row.select { |p| p[:x] + p[:w] <= 640 }
    right = row.select { |p| p[:x] >= 640 }
    assert.equal! 628, left.map { |p| p[:x] + p[:w] }.max, "line at #{y}: the role ends at the centre"
    assert.equal! 652, right.map { |p| p[:x] }.min, "line at #{y}: the name starts at the centre"
  end
  assert.equal! 'Made for Pixel Game Jam 2026', Main::CREDITS_HEADLINE
  expected = ['Sound Designer', 'Amon-she', 'https://amon-she.itch.io/',
              'Game Designer', 'spudiiman', 'https://spudiiman.itch.io/',
              'Artist, Programmer', 'Zev Wax', 'https://zevwax.itch.io/',
              'Player', 'You', nil]
  assert.equal! expected, Main::CREDITS_LINES.flatten
  # A click on a name opens its link; the player line has none to open.
  saved = $gtk
  opened = []
  fake = Object.new
  fake.define_singleton_method(:openurl) { |url| opened << url }
  $gtk = fake
  begin
    game.instance_variable_set(:@click, TestClick.new(700, 386))
    game.credits_screen
    assert.equal! ['https://amon-she.itch.io/'], opened
    game.instance_variable_set(:@click, TestClick.new(660, 218))
    game.credits_screen
    assert.equal! ['https://amon-she.itch.io/'], opened, 'the Player line opens nothing'
    game.instance_variable_set(:@click, TestClick.new(700, 274))
    game.credits_screen
    assert.equal! ['https://amon-she.itch.io/', 'https://zevwax.itch.io/'], opened
  ensure
    $gtk = saved
    game.instance_variable_set(:@click, nil)
  end
  # The screen hangs off the menu in the strip and walks back with < BACK.
  assert.equal! [['SN', :auth_choice], ['MENU', :menu], ['CREDITS', :credits]],
    game.breadcrumb_path
  assert.true! Main::BACK_SCREENS.include?(:credits)
  assert.true! SnakeNestMusic::MENU_MUSIC_SCREENS.include?(:credits)
end

def test_main_menu_buttons_match_longest_label_in_both_languages args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, nil)
  ['en', 'ru'].each do |lang|
    game.instance_variable_set(:@language, lang)
    [nil, :map].each do |resume|
      game.instance_variable_set(:@resume_screen, resume)
      args.outputs[:nest_scene].primitives.clear
      game.menu
      buttons = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(String) && p[:path].include?('/ui/buttons/derived/button_from_') }
      assert.equal! resume ? 8 : 7, buttons.length
      assert.equal! 1, buttons.map { |p| p[:w] }.uniq.length
      assert.equal! 1, buttons.map { |p| p[:path].split('_chars_')[0] }.uniq.length
      assert.equal! 1, buttons.map { |p| p[:x] }.uniq.length
      expected = game.ui_button_width('LEADERBOARD')
      assert.equal! expected, buttons[0][:w]
    end
  end
  assert.equal! nil, game.instance_variable_get(:@button_group_chars)
end

def test_vertical_button_groups_match_on_all_standard_screens args, assert
  game = new_game
  game.tick args
  def game.ui_button_background(x, y, w, h, text, color, raw = false)
    actual = super
    (@button_audit ||= []) << [text, actual]
    actual
  end
  def game.recorded_widths
    @button_audit || []
  end
  ['en', 'ru'].each do |lang|
    game.instance_variable_set(:@language, lang)
    game.instance_variable_set(:@button_audit, [])
    game.settings_menu
    a = game.recorded_widths.select { |v| ['AUDIO', 'VIDEO', 'ACCOUNT'].include?(v[0]) }
    assert.equal! 3, a.length
    assert.equal! a[0][1], a[1][1]
    assert.equal! a[1][1], a[2][1]
    game.instance_variable_set(:@button_audit, [])
    game.auth_choice_screen
    a = game.recorded_widths.select { |v| ['SIGN UP', 'SIGN IN'].include?(v[0]) }
    assert.equal! 2, a.length
    assert.equal! a[0][1], a[1][1]
    game.instance_variable_set(:@button_audit, [])
    game.play_menu
    a = game.recorded_widths.select { |v| ['OFFLINE', 'ONLINE'].include?(v[0]) }
    assert.equal! 2, a.length
    assert.equal! a[0][1], a[1][1]
    game.instance_variable_set(:@button_audit, [])
    game.instance_variable_set(:@net_token, nil)
    game.instance_variable_set(:@net_request, nil)
    game.instance_variable_set(:@net_leaving, false)
    game.online_screen
    a = game.recorded_widths.select { |v| ['RETRY', 'CANCEL'].include?(v[0]) }
    assert.equal! 2, a.length
    assert.equal! a[0][1], a[1][1]
    game.instance_variable_set(:@button_audit, [])
    game.run_victory_screen
    a = game.recorded_widths.select { |v| ['CONTINUE ENDLESS', 'FINISH HUNT'].include?(v[0]) }
    assert.equal! 2, a.length
    assert.equal! a[0][1], a[1][1]
    game.instance_variable_set(:@button_audit, [])
    game.instance_variable_set(:@bonus_type, :treasure)
    game.instance_variable_set(:@bonus_backpack, true)
    game.instance_variable_set(:@bonus_treasure_done, true)
    game.instance_variable_set(:@bonus_choices, nil)
    game.instance_variable_set(:@run_earned_foils, [])
    game.bonus_screen
    a = game.recorded_widths.select { |v| ['END HUNT AND SAVE VOUCHERS', 'CONTINUE HUNT'].include?(v[0]) }
    assert.equal! 2, a.length
    assert.equal! a[0][1], a[1][1]
  end
end

def test_profile_buttons_equal_and_flush_with_the_right_edge args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@profile_menu_open, true)
  game.instance_variable_set(:@click, nil)
  def game.ui_button_background(x, y, w, h, text, color, raw = false)
    actual = super
    (@button_audit ||= []) << [text, actual, x, w]
    actual
  end
  game.profile_menu
  audit = game.instance_variable_get(:@button_audit)
  # Two frames of one width, both ending on the right margin of the tag.
  assert.equal! 2, audit.length
  assert.equal! 1, audit.map { |entry| entry[1] }.uniq.length
  assert.true! audit.all? { |entry| entry[1] <= 360 }
  assert.equal! [game.profile_label_right, game.profile_label_right],
                audit.map { |entry| entry[2] + (entry[3] + entry[1]) / 2 }
end

def test_expanded_button_hit_area_and_group_scope args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_set(:@click, TestClick.new(1070, 410))
  clicked = false
  game.with_button_group(['END TURN', 'RETREAT']) do
    clicked = game.button(1100, 400, 125, 45, 'RETREAT')
    assert.true! game.ui_button_width('RETREAT') > 125
  end
  assert.equal! true, clicked
  assert.equal! nil, game.instance_variable_get(:@button_group_chars)
  assert.equal! 150, game.ui_button_width('RETREAT')
end

def test_deck_screen_centers_rows_and_paginates_reserve args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :deck)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@foils, ['snake'] * 14)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.instance_variable_set(:@deck_page, 1)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.deck_screen
  cards = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(Symbol) && p[:path].to_s.start_with?('nest_voucher_') }
  assert.equal! [535, 645], cards[0, 2].map { |p| p[:x] }
  assert.equal! [425, 535, 645, 755], cards[2, 4].map { |p| p[:x] }
  assert.equal! [420, 420, 115, 115, 115, 115], cards.map { |p| p[:y] }
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('2 / 2')
  assert.true! texts.include?('1 / 1')
  assert.true! !texts.any? { |text| text.include?('RESERVE PAGE') || text.include?('OF 8') }
  game.instance_variable_set(:@drag, { kind: :reserve, index: 12, start_x: 545, start_y: 430 })
  args.inputs.mouse.buttons.left.up = TestClick.new(640, 150)
  assert.equal! true, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.true! game.instance_variable_get(:@equipped).include?(12)
  game.instance_variable_set(:@drag, { kind: :equipped, index: 12, start_x: 640, start_y: 150 })
  args.inputs.mouse.buttons.left.up = TestClick.new(640, 450)
  assert.equal! true, game.perform_card_drop
  args.inputs.mouse.buttons.left.up = nil
  assert.true! !game.instance_variable_get(:@equipped).include?(12)
end

def test_leaderboard_is_in_main_menu_and_modes_are_short args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@screen, :play)
  game.instance_variable_set(:@click, nil)
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    args.outputs[:nest_scene].primitives.clear
    game.play_menu
    texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
    assert.true! texts.include?(language == 'ru' ? 'ОФЛАЙН' : 'OFFLINE')
    assert.true! texts.include?(language == 'ru' ? 'ОНЛАЙН' : 'ONLINE')
    assert.true! !texts.include?(language == 'ru' ? 'ТАБЛИЦА ЛИДЕРОВ' : 'LEADERBOARD')
  end
  def game.voucher_top_open; @top_opened = true; end
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@account_token, nil)
  game.instance_variable_set(:@click, TestClick.new(640, 140))
  game.menu
  assert.equal! nil, game.instance_variable_get(:@top_opened)
  game.instance_variable_set(:@account_token, 'token')
  game.menu
  assert.equal! true, game.instance_variable_get(:@top_opened)
  game.instance_variable_set(:@screen, :voucher_top)
  assert.equal! [['SN', :auth_choice], ['MENU', :menu], ['LEADERBOARD', :voucher_top]], game.breadcrumb_path
end

def test_merge_and_sacrifice_use_card_slot_sprites_without_rectangular_borders args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :bonus)
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }, { id: 'alpha' }])
  game.instance_variable_set(:@click, nil)
  # The sacrifice still stands on the two plain slot plates.
  [nil, 0].each do |occupied|
    game.instance_variable_set(:@bonus_type, :sacrifice)
    game.instance_variable_set(:@bonus_slots, [occupied, nil])
    game.instance_variable_set(:@twins_stitched_at, nil)
    game.instance_variable_set(:@twins_result, nil)
    game.instance_variable_set(:@card_index, 0)
    args.outputs[:nest_scene].primitives.clear
    game.bonus_two_slots_screen
    primitives = args.outputs[:nest_scene].primitives
    slots = primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_b3e8b69/card_slots/card_slot.png' }
    assert.equal! 2, slots.length
    assert.equal! Main::BONUS_SLOT_X, slots.map { |p| p[:x] }
    assert.true! slots.all? { |p| [p[:y], p[:w], p[:h], p[:scale_quality_enum]] == [Main::BONUS_SLOT_Y, Main::CARD_W, Main::CARD_H, 0] }
    borders = primitives.select { |p| p.is_a?(Hash) && p[:primitive_marker] == :border && Main::BONUS_SLOT_X.include?(p[:x]) && p[:y] == Main::BONUS_SLOT_Y }
    assert.equal! 0, borders.length
  end
  # The merge is the Twins itself: no plain plates, no rectangular mouth
  # borders, and the frame follows which mouths have been fed.
  { nil => '1', 0 => '2A' }.each do |occupied, frame_name|
    game.instance_variable_set(:@bonus_type, :merge)
    game.instance_variable_set(:@bonus_slots, [occupied, nil])
    game.instance_variable_set(:@twins_stitched_at, nil)
    game.instance_variable_set(:@twins_result, nil)
    game.instance_variable_set(:@card_index, 0)
    args.outputs[:nest_scene].primitives.clear
    game.bonus_two_slots_screen
    primitives = args.outputs[:nest_scene].primitives
    twins = primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('sprites/nest/screens/hunt/encounters/twins/art/') }
    assert.equal! 1, twins.length, 'the Twins serpent is drawn once'
    assert.equal! "#{Main::TWINS_ART}/#{frame_name}.png", twins[0][:path]
    assert.equal! Main::TWINS_RECT, [twins[0][:x], twins[0][:y], twins[0][:w], twins[0][:h]]
    slots = primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_b3e8b69/card_slots/card_slot.png' }
    assert.equal! 0, slots.length, 'the Twins replace the plain slot plates'
    mouths = [game.bonus_slot_rect(0), game.bonus_slot_rect(1)]
    borders = primitives.select { |p| p.is_a?(Hash) && p[:primitive_marker] == :border && mouths.any? { |r| p[:x] == r[0] && p[:y] == r[1] } }
    assert.equal! 0, borders.length, 'the mouths wear no rectangular borders'
  end
  # Both mouths fed is frame 3; once the child blooms it is frame 4 with
  # the merged card standing on the flower slot.
  game.instance_variable_set(:@bonus_type, :merge)
  game.instance_variable_set(:@bonus_slots, [0, 1])
  game.instance_variable_set(:@twins_stitched_at, nil)
  game.instance_variable_set(:@twins_result, nil)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_two_slots_screen
  twins = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('sprites/nest/screens/hunt/encounters/twins/art/') }
  assert.equal! "#{Main::TWINS_ART}/3.png", twins[0][:path]
  game.instance_variable_set(:@twins_result, { id: 'snake' })
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_two_slots_screen
  primitives = args.outputs[:nest_scene].primitives
  twins = primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('sprites/nest/screens/hunt/encounters/twins/art/') }
  assert.equal! "#{Main::TWINS_ART}/4.png", twins[0][:path]
  result_rect = game.twins_result_rect
  bloomed = primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('nest_card_') }
  assert.true! bloomed.any? { |p| (p[:x] - result_rect[0]).abs <= 2 && (p[:y] - result_rect[1]).abs <= 2 }, 'the child stands on the flower slot'
end

def test_card_choice_can_be_skipped_but_treasure_cannot args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, nil)
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }])
  game.instance_variable_set(:@run_earned_foils, ['alpha'])
  [:map, :shop].each do |destination|
    ['en', 'ru'].each do |language|
      game.instance_variable_set(:@language, language)
      game.instance_variable_set(:@click, nil)
      game.begin_bonus(:cards, destination)
      args.outputs[:nest_scene].primitives.clear
      game.bonus_screen
      texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
      # No CHOOSE buttons any more: a card is taken by dragging it into the
      # main deck at the foot of the screen.
      assert.equal! 0, texts.count { |text| text == game.translate('CHOOSE') }
      assert.true! texts.include?(game.translate('SKIP'))
      game.instance_variable_set(:@click, TestClick.new(1090, 95))
      game.bonus_screen
      assert.equal! destination, game.instance_variable_get(:@screen)
      assert.equal! [{ id: 'snake' }], game.instance_variable_get(:@run_deck)
      assert.equal! ['alpha'], game.instance_variable_get(:@run_earned_foils)
    end
  end
  game.instance_variable_set(:@click, nil)
  game.begin_bonus(:treasure, :map)
  game.instance_variable_set(:@click, TestClick.new(1090, 95))
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.equal! 2, texts.count { |text| text == game.translate('CHOOSE') }
  assert.true! !texts.include?(game.translate('SKIP'))
  assert.equal! :bonus, game.instance_variable_get(:@screen)
  assert.equal! ['alpha'], game.instance_variable_get(:@run_earned_foils)
  chosen = game.instance_variable_get(:@bonus_choices)[0]
  game.instance_variable_set(:@click, TestClick.new(455, 285))
  game.bonus_screen
  assert.equal! :map, game.instance_variable_get(:@screen)
  assert.equal! ['alpha', chosen], game.instance_variable_get(:@run_earned_foils)
end

def test_initial_deal_and_end_of_turn_draws_are_sequential args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@run_deck, Array.new(9) { { id: 'snake' } })
  game.instance_variable_set(:@encounter, 1)
  game.start_battle
  assert.equal! 0, game.instance_variable_get(:@hand).length
  348.times { game.update_battle_animation }
  assert.equal! 4, game.instance_variable_get(:@hand).length
  assert.equal! 4, game.instance_variable_get(:@enemy_hand).length
  game.instance_variable_set(:@enemy_draw, ['alpha', 'snake'])
  game.instance_variable_set(:@enemy_hand, ['alpha'] * 8)
  game.end_turn
  assert.equal! 4, game.instance_variable_get(:@hand).length
  assert.equal! 8, game.instance_variable_get(:@enemy_hand).length
  33.times { game.update_battle_animation }
  assert.equal! 5, game.instance_variable_get(:@hand).length
  assert.equal! 8, game.instance_variable_get(:@enemy_hand).length
  766.times { game.update_battle_animation }
  assert.equal! 2, game.instance_variable_get(:@turn)
  assert.equal! 2, game.instance_variable_get(:@energy)
  assert.equal! 5, game.instance_variable_get(:@hand).length
  # The bot may discard before playing; exactly one card left its draw pile.
  assert.equal! 1, game.instance_variable_get(:@enemy_draw).length
  assert.equal! 'snake', game.instance_variable_get(:@enemy_draw)[0]
end

def test_dealing_short_decks_and_drawing_past_seven args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }, { id: 'alpha' }])
  game.instance_variable_set(:@encounter, 1)
  game.start_battle
  400.times { game.update_battle_animation }
  # Three of the main deck or as many as it holds, plus the one side card.
  assert.equal! 3, game.instance_variable_get(:@hand).length
  assert.equal! 4, game.instance_variable_get(:@enemy_hand).length
  game.instance_variable_set(:@hand, Array.new(7) { { id: 'snake' } })
  game.instance_variable_set(:@draw, [{ id: 'alpha' }, { id: 'double' }])
  game.queue_draw
  30.times { game.update_battle_animation }
  assert.equal! 8, game.instance_variable_get(:@hand).length
  game.draw_card
  assert.equal! 9, game.instance_variable_get(:@hand).length
  assert.true! game.hand_card_x(8, 9) + Main::CARD_W <= Main::RIGHT_PILE_X
end

def test_online_replay_deals_to_ending_player args, assert
  game = new_game
  game.tick args
  before = { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'round' => 1, 'winner' => nil,
    'me' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, nil, nil, nil], 'hand' => ['snake'] * 4, 'deck' => ['alpha'], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, nil, nil, nil], 'hand_count' => 4, 'deck_count' => 1, 'discard_top' => nil } }
  after = game.copy_online_value(before)
  after['turn'] = 1
  after['me']['hand'] << 'alpha'
  after['me']['deck'] = []
  game.instance_variable_set(:@net_steps, [])
  game.prepare_online_event({ 'before' => before, 'after' => after })
  deals = game.instance_variable_get(:@net_steps).select { |step| step[:type] == :deal }
  assert.equal! 1, deals.length
  assert.equal! :me, deals[0][:owner]
  assert.equal! 'alpha', deals[0][:id]
  before = game.copy_online_value(after)
  after = game.copy_online_value(before)
  after['turn'] = 0
  after['enemy']['hand_count'] += 1
  after['enemy']['deck_count'] -= 1
  game.instance_variable_set(:@net_steps, [])
  game.prepare_online_event({ 'before' => before, 'after' => after })
  deals = game.instance_variable_get(:@net_steps).select { |step| step[:type] == :deal }
  assert.equal! 1, deals.length
  assert.equal! :enemy, deals[0][:owner]
end

def test_enemy_draws_even_with_seven_cards_in_hand args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@enemy_hand, ['snake'] * 7)
  game.instance_variable_set(:@enemy_draw, ['alpha'])
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_draw, duration: 30 }])
  30.times { game.update_battle_animation }
  assert.equal! 8, game.instance_variable_get(:@enemy_hand).length
  assert.equal! [], game.instance_variable_get(:@enemy_draw)
end

def test_overlapping_hand_selects_topmost_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@run_deck, Array.new(12) { { id: 'snake' } })
  game.instance_variable_set(:@encounter, 1)
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, Array.new(12) { { id: 'snake' } })
  game.instance_variable_set(:@drag, nil)
  game.instance_variable_set(:@return_drag, nil)
  x = game.hand_card_x(7, 12) + 3
  args.inputs.mouse.buttons.left.down = TestClick.new(x, Main::PLAYER_HAND_Y + 20)
  game.battle_screen
  args.inputs.mouse.buttons.left.down = nil
  assert.equal! 7, game.instance_variable_get(:@drag)[:index]
end

def test_password_field_requires_confirmed_email args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_settings)
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@account_focus, :password)
  def game.account_grid_label(text, x, bottom, align = 0, max_width = 800, color = [0, 220, 220]); (@labels_seen ||= []) << [text, x, bottom]; end
  def game.account_field(x, y, name, field, width = 580, masked = false); (@fields_seen ||= []) << field; end
  ['en', 'ru'].each do |lang|
    game.instance_variable_set(:@language, lang)
    game.instance_variable_set(:@labels_seen, [])
    game.instance_variable_set(:@fields_seen, [])
    game.account_settings_screen
    assert.true! game.instance_variable_get(:@labels_seen).any? { |v| v == ['LINK YOUR EMAIL TO SET A PASSWORD', 335, 278] }
    assert.true! !game.instance_variable_get(:@fields_seen).include?(:password)
    assert.equal! nil, game.instance_variable_get(:@account_focus)
    assert.equal! nil, game.account_send(:password, 'password123')
  end
  game.instance_variable_set(:@account_confirmed_email, 'player@example.test')
  game.instance_variable_set(:@fields_seen, [])
  game.account_settings_screen
  assert.true! game.instance_variable_get(:@fields_seen).include?(:password)
end

def test_textbox_padding_caret_selection_and_mouse_alignment args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_focus, :email)
  game.instance_variable_set(:@click, nil)
  game.instance_variable_get(:@account_fields)[:email] = 'abc'
  game.editor_begin(:email)
  game.instance_variable_set(:@editor_anchor, 0)
  game.instance_variable_set(:@editor_caret, 2)
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_editor_email].primitives.clear
  game.editor_draw(:email, 100, 100, 300, 56, 36)
  glyphs = args.outputs[:nest_editor_email].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.equal! [104, 120], [glyphs[0][:x], glyphs[0][:y]],
                'the text stands one game pixel inside the frame border'
  assert.equal! 2, (100 + (56 - 20) / 2 + 20) - (glyphs[0][:y] + glyphs[0][:h])
  selection = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path] == :solid && p[:g] == 95 }
  assert.equal! [104, 120, 24, 16], [selection[:x], selection[:y], selection[:w], selection[:h]]
  caret = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path] == :solid && p[:g] == 255 }
  assert.equal! [128, 122, 10, 12], [caret[:x], caret[:y], caret[:w], caret[:h]],
                'the caret is one glyph ink: 5x6 game pixels at 2x, left edge on the boundary at 128'
  args.inputs.mouse.x = 119
  args.inputs.mouse.y = 125
  game.instance_variable_set(:@click, TestClick.new(119, 125))
  game.editor_draw(:email, 100, 100, 300, 56, 36)
  assert.equal! 1, game.instance_variable_get(:@editor_caret)
  game.instance_variable_set(:@click, nil)
end

def test_login_and_register_placeholder_use_same_textbox_inset args, assert
  game = new_game
  game.tick args
  game.instance_variable_get(:@account_fields)[:username] = ''
  args.outputs[:nest_auth_text].primitives.clear
  game.auth_placeholder(:username, 420)
  glyphs = args.outputs[:nest_auth_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.equal! 9, glyphs.length
  assert.equal! [414, 440], [glyphs[0][:x], glyphs[0][:y]],
                'the hint text stands one game pixel inside the frame, like typed text'
  game.instance_variable_get(:@account_fields)[:username] = 'x'
  args.outputs[:nest_auth_text].primitives.clear
  game.auth_placeholder(:username, 420)
  assert.equal! 0, args.outputs[:nest_auth_text].primitives.length
end

def test_button_text_is_centered_by_its_ink_and_links_answer_the_hover args, assert
  game = new_game
  game.tick args
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  game.instance_variable_set(:@click, nil)
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_auth_text].primitives.clear
  game.auth_submit_button(925, 420, 180, 56, 'PLAY', true)
  frame = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('button_from_1_to_4') }
  glyphs = args.outputs[:nest_auth_text].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  # The ink of the last glyph ends 5 game pixels into its cell: 10 logical
  # pixels from the cell's left edge. Both paddings are measured to the
  # inside of the frame border, one game pixel wide on each side.
  left_pad = glyphs.first[:x] - (frame[:x] + 2)
  right_pad = (frame[:x] + frame[:w] - 2) - (glyphs.last[:x] + 10)
  assert.equal! left_pad, right_pad, 'the PLAY ink is centred in its frame'
  assert.equal! 2, left_pad
  # The plain button path centres the same way through label.
  args.outputs[:nest_scene].primitives.clear
  game.button(440, 300, 400, 55, 'SETTINGS')
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.equal! 593, labels.first[:x], 'SETTINGS ink starts centred on the button middle'
  # The sign-in line answers the hover with the documented bright colour,
  # handed to the palette like every other colour.
  args.outputs[:nest_scene].primitives.clear
  args.inputs.mouse.x = 640
  args.inputs.mouse.y = 360
  game.auth_link(640, 365, "Don't have an account? Sign up")
  glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.all? { |g| [g[:r], g[:g], g[:b]] == [0, 255, 255] }, 'the link lights under the pointer'
  args.outputs[:nest_scene].primitives.clear
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  game.auth_link(640, 365, "Don't have an account? Sign up")
  glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/fonts/dinowyde_wip.png' }
  assert.true! glyphs.all? { |g| [g[:r], g[:g], g[:b]] == [0, 145, 145] }, 'the link rests at its documented colour'
end

def test_account_error_localization_for_http_and_connection args, assert
  game = new_game
  game.tick args
  ['ru', 'en'].each do |lang|
    game.instance_variable_set(:@language, lang)
    [404, 401, 429, 503, 0].each do |code|
      game.instance_variable_set(:@error_notice, nil)
      game.instance_variable_set(:@account_action, :name_check)
      game.instance_variable_set(:@account_request, { complete: true, http_response_code: code })
      game.account_update
      text = game.instance_variable_get(:@error_notice)[:text]
      if lang == 'ru'
        assert.true! text.start_with?('Ошибка аккаунта')
        assert.true! text.include?("HTTP #{code}") if code > 0
        assert.true! text.include?('Проверь соединение') if code == 0
        assert.true! !text.include?('Please retry')
      else
        assert.true! text.start_with?('Account request failed')
        assert.true! text.include?("HTTP #{code}") if code > 0
        assert.true! text.include?('Check your connection') if code == 0
      end
    end
  end
end

def test_error_notices_are_translated_in_russian args, assert
  game = new_game
  game.tick args
  messages = [
    'Account request failed. Please retry.', 'Account request failed. Check your connection and retry.',
    'Invalid server response. Please retry.', 'Connection failed. Check your internet and retry.',
    'Connection timed out. Check your internet and retry.', 'Version check failed. Check connection.',
    'Invalid progress response.', 'Progress could not be saved or loaded.',
    'Progress request timed out. Reload before saving.', 'Progress changed on another device. Reload before saving.',
    'Progress changed on another device. Local changes are not overwritten.', 'Invalid saved progress. No data was overwritten.',
    'Progress could not be encoded. No data was overwritten.', 'Invalid server progress. Local data was kept.',
    'Search interrupted. Please retry.', 'Playtime could not be saved.', 'Voucher report could not be saved.',
    'Voucher report failed; will retry.', 'Voucher report timed out; will retry.', 'Voucher report could not be read.',
    'Ranking unavailable.', 'Lane blocked. An opposing SIREN can force a lane.', 'Not enough scales this turn.',
    'Those cards cannot be combined.', 'Update required', 'Invalid deck', 'Session expired'
  ]
  game.instance_variable_set(:@language, 'ru')
  messages.each do |message|
    game.instance_variable_set(:@error_notice, nil)
    game.error_notify(message, 0)
    text = game.instance_variable_get(:@error_notice)[:text]
    assert.true! text != message, message
    assert.true! !text.include?('?'), message
  end
  game.instance_variable_set(:@error_notice, nil)
  game.online_response('poll', { 'error' => 'Unrecognized server error' })
  assert.equal! game.translate('Unexpected server response.'), game.instance_variable_get(:@error_notice)[:text]
end

def test_button_resource_states_and_long_outlines args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  [[0, 145, 145, 'enabled'], [0, 255, 255, 'hover'], [0, 65, 65, 'disabled']].each do |r, g, b, state|
    ['PLAY', 'CHECK', 'SETTINGS', 'LEADERBOARD'].each do |text|
      args.outputs[:nest_scene].primitives.clear
      width = game.ui_button_background(100, 100, 240, 40, text, [r, g, b])
      p = args.outputs[:nest_scene].primitives[0]
      assert.true! p[:path].end_with?("_#{state}.png")
      assert.equal! [width, 20, 0], [p[:w], p[:h], p[:scale_quality_enum]]
    end
    args.outputs[:nest_scene].primitives.clear
    width = game.ui_button_background(100, 100, 400, 40, 'A VERY LONG BUTTON LABEL', [r, g, b])
    parts = args.outputs[:nest_scene].primitives
    assert.equal! 3, parts.length
    assert.true! parts.all? { |p| p[:path].end_with?("/border_color/#{state}.png") && p[:source_w] == 1 && p[:h] == 20 }
    assert.equal! [2, width - 4, 2], parts.map { |p| p[:w] }
    assert.equal! [0, 1, 26], parts.map { |p| p[:source_x] }
  end
end

def test_email_reminder_edits_inline_without_opening_settings args, assert
  game = new_game
  game.tick args
  def game.playtime_total; 901; end
  def game.account_send(action, value = nil); @sent_action = [action, value]; end
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@completed_runs, 2)
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_focus, nil)
  game.instance_variable_set(:@account_fields, { email: 'test@example.com', username: 'test', password: '' })
  game.instance_variable_set(:@click, { x: 320, y: 570 })
  game.password_reminder
  assert.equal! :menu, game.instance_variable_get(:@screen)
  assert.equal! :email, game.instance_variable_get(:@account_focus)
  game.instance_variable_set(:@click, { x: 740, y: 570 })
  game.password_reminder
  assert.equal! [:link_email, 'test@example.com'], game.instance_variable_get(:@sent_action)
  assert.equal! :menu, game.instance_variable_get(:@screen)
end

def test_started_battles_count_across_offline_and_online_once args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@started_battles, 0)
  game.count_started_battle
  game.count_started_battle('duel-token')
  game.count_started_battle('duel-token')
  assert.equal! 2, game.instance_variable_get(:@started_battles)
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! 2, snapshot[:started_battles]
  assert.equal! 'duel-token', snapshot[:counted_started_match_token]
  game.count_started_battle('another-duel')
  assert.equal! 3, game.instance_variable_get(:@started_battles)
end

def test_password_check_displays_sent_email_before_first_login args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.account_response(:name_check, { 'password_required' => true, 'password_sent_email' => 'player@example.com' })
  assert.equal! :account_password, game.instance_variable_get(:@screen)
  assert.equal! 'player@example.com', game.instance_variable_get(:@password_sent_email)
  args.outputs[:nest_scene].primitives.clear
  game.account_password_screen
  labels = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }.join(' ')
  assert.true! labels.include?('player@example.com')
end

def test_online_uses_account_identity_when_signed_in args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_token, nil)
  assert.equal! Main::ONLINE_KEY, game.online_authorization
  game.instance_variable_set(:@account_token, '')
  assert.equal! Main::ONLINE_KEY, game.online_authorization
  game.instance_variable_set(:@account_token, 'signed-in-token')
  assert.equal! 'signed-in-token', game.online_authorization
end

def test_first_email_link_response_updates_account args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@account_passwordless, true)
  game.account_response(:link_email, { 'linked' => true, 'email' => 'player@example.com' })
  assert.equal! 'player@example.com', game.instance_variable_get(:@account_confirmed_email)
  assert.equal! false, game.instance_variable_get(:@account_passwordless)
  assert.equal! 'Your login details were sent to your email.', game.instance_variable_get(:@account_message)
end

def test_hacker_offline_attempts_at_enemy_turn_and_waits_for_space args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@started_battles, 1)
  game.instance_variable_set(:@enemy, Array.new(4))
  game.instance_variable_set(:@hacker_autoplay_done, false)
  game.hacker_offline_begin_turn
  assert.equal! [nil, nil, nil, nil], game.instance_variable_get(:@enemy)
  game.instance_variable_set(:@started_battles, 2)
  game.instance_variable_set(:@enemy, Array.new(4) { game.make_unit('snake') })
  game.hacker_offline_begin_turn
  assert.equal! false, game.instance_variable_get(:@hacker_autoplay_done)
  game.instance_variable_get(:@enemy)[2] = nil
  game.hacker_offline_begin_turn
  unit = game.instance_variable_get(:@enemy)[2]
  assert.equal! ['hacker', 999, 999], [unit[:id], unit[:hp], unit[:max_hp]]
  assert.equal! ['GLITCH', 'HACKER', 'BALLAST'], game.card_sigils(unit)
  game.instance_variable_get(:@enemy)[2] = nil
  game.hacker_offline_begin_turn
  assert.equal! nil, game.instance_variable_get(:@enemy)[2]
end

def test_hacker_removed_when_email_linked args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@enemy, [game.make_unit('hacker'), game.make_unit('snake'), nil, nil])
  game.account_response(:link_email, { 'linked' => true, 'email' => 'player@example.com' })
  assert.equal! nil, game.instance_variable_get(:@enemy)[0]
  assert.equal! 'snake', game.instance_variable_get(:@enemy)[1][:id]
end

def test_device_claim_required_before_loading_account args, assert
  game = new_game
  game.tick args
  def game.account_send(action, value = nil); @sent_action = action; end
  game.instance_variable_set(:@device_trust_checked, false)
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@device_action, :claim)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 200, response_data: '{"claimed":true,"lease_token":"' + 'a' * 64 + '"}' })
  game.device_update
  assert.equal! 'a' * 64, game.instance_variable_get(:@device_lease)
  assert.equal! :get, game.instance_variable_get(:@sent_action)
  assert.true! game.account_headers('token').include?('x-snake-lease: ' + 'a' * 64)
end

def test_seen_address_keeps_the_choice_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :auth_choice)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 200, response_data: '{"seen":true}' })
  game.device_update
  assert.equal! :auth_choice, game.instance_variable_get(:@screen), 'the probe never claims the choice for a form'
end

def test_unseen_address_keeps_the_choice_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :auth_choice)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 200, response_data: '{"seen":false}' })
  game.device_update
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
end

def test_launch_asks_the_network_once args, assert
  game = new_game
  game.tick args
  assert.equal! :seen, game.instance_variable_get(:@device_action)
  assert.true! game.instance_variable_get(:@device_auth_asked)
  game.instance_variable_set(:@device_action, nil)
  game.tick args
  assert.equal! nil, game.instance_variable_get(:@device_action)
end

def test_launch_rests_on_the_choice_and_a_seen_address_moves_a_pristine_form args, assert
  game = new_game
  game.tick args
  # Launch rests on the SN choice at once; the probe never claims it.
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
  game.instance_variable_set(:@screen, :account_register)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_auth_settled, false)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 200, response_data: '{"seen":true}' })
  game.instance_variable_get(:@account_fields)[:username] = ''
  game.device_update
  assert.equal! :account_login, game.instance_variable_get(:@screen)
  # A name already typed into the launch form is not moved under the player.
  game.instance_variable_set(:@screen, :account_register)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_auth_settled, false)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 200, response_data: '{"seen":true}' })
  game.instance_variable_get(:@account_fields)[:username] = 'snake'
  game.device_update
  assert.equal! :account_register, game.instance_variable_get(:@screen)
end

def test_failed_probe_keeps_the_choice_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :auth_choice)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 503, response_data: '{"error":"Device service unavailable"}' })
  game.device_update
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
  assert.equal! '', game.instance_variable_get(:@account_message)
end

def test_probe_without_an_answer_keeps_the_choice_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :auth_choice)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@device_auth_settled, false)
  game.instance_variable_set(:@device_auth_asked, true)
  game.instance_variable_set(:@device_auth_requested_tick, Kernel.tick_count - 500)
  game.instance_variable_set(:@device_action, :seen)
  game.instance_variable_set(:@device_request, { complete: false })
  game.device_auth_start
  assert.equal! nil, game.instance_variable_get(:@device_request)
  assert.equal! :auth_choice, game.instance_variable_get(:@screen)
end

def test_device_busy_account_rejects_login args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@device_action, :claim)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 409, response_data: '{"error":"Someone is already playing on this account"}' })
  game.device_update
  assert.equal! nil, game.instance_variable_get(:@account_token)
  assert.equal! :account_login, game.instance_variable_get(:@screen)
  assert.equal! 'Someone is already playing on this account', game.instance_variable_get(:@account_message)
end

def test_login_trust_switch_uses_the_drop_checkbox args, assert
  game = new_game
  game.tick args
  render = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.account_login_screen
    args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:path].to_s : '' }
                     .find { |p| p.include?('ui/checkboxes/regular/') }
  end
  # Off by default: the empty box of the drop at 2x, not a hand-drawn square.
  path = render.call
  assert.true! path.to_s.include?('enabled_unchecked')
  box = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('enabled_unchecked') }
  assert.equal! 24, box[:w]
  assert.equal! 24, box[:h]
  # Ticked: the box carries the drop's check mark.
  game.instance_variable_set(:@device_trust_checked, true)
  assert.true! render.call.to_s.include?('enabled_checked')
  # While a request runs the box shows its disabled art.
  game.instance_variable_set(:@account_request, { complete: false })
  assert.true! render.call.to_s.include?('disabled_checked')
  # The caption clears the box instead of sitting on it.
  game.instance_variable_set(:@account_request, nil)
  render.call
  caption = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:semantic_text].to_s.include?('Trust') }
  assert.true! caption.nil? || caption[:x] >= box[:x] + box[:w] + 8
end

def test_trust_choice_survives_password_prompt args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@device_trust_checked, true)
  game.account_response(:name_check, { 'password_required' => true })
  assert.equal! :account_password, game.instance_variable_get(:@screen)
  assert.equal! true, game.instance_variable_get(:@device_trust_checked)
end

def test_trusted_device_view_renders_complete_combination args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_devices)
  game.instance_variable_set(:@device_rows, [{ 'id' => '12345678-1234-1234-1234-123456789abc', 'address' => '192.0.2.1', 'installation_id' => 'abcdefab-1234-1234-1234-123456789abc', 'installation_key' => 'a' * 64 }])
  args.outputs[:nest_scene].primitives.clear
  game.device_screen
  text = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! text.include?('IP: 192.0.2.1')
  assert.true! text.include?('ID: abcdefab-1234-1234-1234-123456789abc')
  assert.true! text.include?('KEY: ' + 'a' * 64)
end

def test_device_deadline_stops_game_and_preserves_progress args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@device_lease, 'a' * 64)
  game.instance_variable_set(:@device_deadline, Time.now.to_i - 1)
  game.instance_variable_set(:@progress_loaded, true)
  def game.progress_snapshot_json; '{"snapshot":true}'; end
  def game.progress_cache_write(snapshot, dirty); @captured_device_cache = [snapshot,dirty]; end
  def game.device_release; @device_lease = nil; end
  game.device_update
  assert.equal! ['{"snapshot":true}', true], game.instance_variable_get(:@captured_device_cache)
  assert.equal! :account_login, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@account_token)
end

def test_device_rejected_heartbeat_stops_play_immediately args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@device_lease, 'a' * 64)
  game.instance_variable_set(:@device_deadline, Time.now.to_i + 70)
  game.instance_variable_set(:@device_action, :heartbeat)
  game.instance_variable_set(:@device_sent_at, Time.now.to_i)
  game.instance_variable_set(:@device_request, { complete: true, http_response_code: 401, response_data: '{"error":"Session expired"}' })
  def game.device_release; @device_lease = nil; end
  game.device_update
  assert.equal! nil, game.instance_variable_get(:@account_token)
  assert.equal! :account_login, game.instance_variable_get(:@screen)
end

def test_device_tick_deadline_stops_play_even_if_clock_moves_back args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@device_lease, 'a' * 64)
  game.instance_variable_set(:@device_deadline, Time.now.to_i + 1000)
  game.instance_variable_set(:@device_deadline_tick, Kernel.tick_count)
  def game.device_release; @device_lease = nil; end
  game.device_update
  assert.equal! nil, game.instance_variable_get(:@account_token)
  assert.equal! :account_login, game.instance_variable_get(:@screen)
end

def test_enter_submits_the_focused_account_field_once args, assert
  game = new_game
  game.tick args
  def game.account_send(action, value = nil); (@test_submissions ||= []) << [action, value]; end
  game.instance_variable_set(:@click, nil)
  game.instance_variable_set(:@account_fields, { username: 'snake', password: 'secret', email: ' x@example.com ' })
  args.inputs.keyboard.key_down.enter = true
  [[:account_login, :username, :name_check], [:account_password, :password, :name_login],
   [:account_register, :username, :name_register]].each do |screen, focus, action|
    game.instance_variable_set(:@screen, screen)
    game.instance_variable_set(:@account_focus, focus)
    game.instance_variable_set(:@test_submissions, [])
    game.send("#{screen}_screen")
    assert.equal! [[action, nil]], game.instance_variable_get(:@test_submissions)
  end
  game.instance_variable_set(:@screen, :account_login)
  game.instance_variable_set(:@account_focus, :username)
  game.instance_variable_set(:@device_trust_checked, true)
  game.instance_variable_set(:@click, { x: 950, y: 440 })
  game.instance_variable_set(:@test_submissions, [])
  game.account_login_screen
  assert.equal! [[:name_check, nil]], game.instance_variable_get(:@test_submissions), 'click and Enter submit once'
  assert.equal! true, game.instance_variable_get(:@device_trust_checked)
  game.instance_variable_set(:@click, nil)
  game.instance_variable_set(:@screen, :account_settings)
  game.instance_variable_set(:@account_confirmed_email, 'x@example.com')
  [[:username, :username, 'snake'], [:email, :link_email, 'x@example.com'], [:password, :password, 'secret']].each do |focus, action, value|
    game.instance_variable_set(:@account_focus, focus)
    game.instance_variable_set(:@test_submissions, [])
    game.account_settings_screen
    assert.equal! [[action, value]], game.instance_variable_get(:@test_submissions)
  end
  game.instance_variable_set(:@account_request, {})
  game.instance_variable_set(:@test_submissions, [])
  game.account_settings_screen
  assert.equal! [], game.instance_variable_get(:@test_submissions)
  game.instance_variable_set(:@account_request, nil)
  game.instance_variable_set(:@account_focus, nil)
  game.account_settings_screen
  assert.equal! [], game.instance_variable_get(:@test_submissions)
  game.instance_variable_set(:@account_focus, :email)
  game.instance_variable_set(:@transition, { to: :menu, elapsed: 1 })
  game.account_settings_screen
  assert.equal! [], game.instance_variable_get(:@test_submissions)
  game.instance_variable_set(:@transition, nil)
  args.inputs.keyboard.key_down.clear
  args.inputs.keyboard.key_down.kp_enter = true
  game.account_settings_screen
  assert.equal! [[:link_email, 'x@example.com']], game.instance_variable_get(:@test_submissions)
  args.inputs.keyboard.clear
end

def test_enter_submits_inline_email_fields args, assert
  game = new_game
  game.tick args
  def game.playtime_total; 901; end
  def game.account_send(action, value = nil); (@test_submissions ||= []) << [action, value]; end
  game.instance_variable_set(:@click, nil)
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@completed_runs, 2)
  game.instance_variable_set(:@account_focus, :email)
  game.instance_variable_get(:@account_fields)[:email] = ' user@example.com '
  args.inputs.keyboard.key_down.enter = true
  game.instance_variable_set(:@screen, :menu)
  game.password_reminder
  assert.equal! [[:link_email, 'user@example.com']], game.instance_variable_get(:@test_submissions)
  game.instance_variable_set(:@test_submissions, [])
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@enemy, [game.make_unit('hacker'), nil, nil, nil])
  game.instance_variable_set(:@hacker_notice_card, { x: game.board_lane_x(0), y: Main::ENEMY_ROW_Y, w: Main::CARD_W, h: Main::CARD_H, screen: :battle })
  game.render_hacker_notice
  assert.equal! [[:link_email, 'user@example.com']], game.instance_variable_get(:@test_submissions)
  args.inputs.keyboard.clear
end

def test_side_deck_drag_draws_mouse_and_ends_turn args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.instance_variable_set(:@run_deck, Array.new(5) { { id: 'snake' } })
  game.instance_variable_set(:@encounter, 1)
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@enemy_draw, Array.new(20) { 'snake' })
  game.instance_variable_set(:@enemy_hand, Array.new(4) { 'snake' })
  game.instance_variable_set(:@draw, [{ id: 'alpha' }])
  game.instance_variable_set(:@hand, [])
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(Main::SIDE_PILE_X + 10, Main::PLAYER_HAND_Y + 10)
  game.begin_card_drag(:offline_side_deck, 0, 'mouse', Main::SIDE_PILE_X, Main::PLAYER_HAND_Y, Main::CARD_W, Main::CARD_H)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(500, Main::PLAYER_HAND_Y + 20)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.true! game.battle_busy?
  assert.equal! ['alpha'], game.instance_variable_get(:@draw).map { |card| game.card_id(card) }
  30.times { game.update_battle_animation }
  assert.equal! ['mouse'], game.instance_variable_get(:@hand).map { |card| game.card_id(card) }
  708.times { game.update_battle_animation }
  assert.equal! 2, game.instance_variable_get(:@turn)
  assert.equal! 0, Main::CARDS['mouse'][:cost]
  assert.equal! 0, Main::CARDS['mouse'][:atk]
  assert.equal! 1, Main::CARDS['mouse'][:hp]
  assert.true! game.end_turn(:side)
  30.times { game.update_battle_animation }
  assert.equal! ['mouse', 'mouse'], game.instance_variable_get(:@hand).map { |card| game.card_id(card) }
  708.times { game.update_battle_animation }
  game.instance_variable_set(:@selected, 0)
  game.play_card(0)
  30.times { game.update_battle_animation }
  unit = game.instance_variable_get(:@player)[0]
  assert.equal! 1, unit[:hp]
  assert.equal! [], game.dice_values(unit)
  assert.equal! 0, game.unit_attack(unit, game.instance_variable_get(:@player))
  assert.equal! false, game.battle_busy?
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'mouse', x: 274, y: 0, dx: 0, dy: 0, start_x: 274, start_y: 0 })
  mouse.buttons.left.up = TestClick.new(Main::RIGHT_PILE_X + 10, Main::PLAYER_HAND_Y + 20)
  assert.true! game.perform_card_drop
  mouse.buttons.left.up = nil
  assert.equal! 2, game.instance_variable_get(:@animation_queue).length
  original_energy = game.instance_variable_get(:@energy)
  30.times { game.update_battle_animation }
  assert.equal! original_energy + 1, game.instance_variable_get(:@energy)
  30.times { game.update_battle_animation }
  assert.equal! original_energy + 2, game.instance_variable_get(:@energy)
  game.instance_variable_set(:@draw, [])
  assert.equal! false, game.end_turn(:main)
  assert.true! game.end_turn(:side)
end

def test_online_side_draw_animation_keeps_main_deck args, assert
  game = new_game
  game.tick args
  before = { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'round' => 1, 'winner' => nil,
    'me' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, nil, nil, nil], 'hand' => ['snake'], 'deck' => ['alpha'], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'board' => [nil, nil, nil, nil], 'hand_count' => 1, 'deck_count' => 1, 'discard_top' => nil } }
  after = game.copy_online_value(before)
  after['turn'] = 1
  after['me']['hand'] << 'mouse'
  game.prepare_online_event({ 'before' => before, 'after' => after })
  assert.equal! :side, game.instance_variable_get(:@net_steps)[0][:source]
  60.times { game.update_online_animation }
  assert.equal! ['alpha'], game.instance_variable_get(:@net_visual)['me']['deck']
  assert.equal! ['snake', 'mouse'], game.instance_variable_get(:@net_visual)['me']['hand']
end

def test_online_deck_drag_sends_one_selected_operation args, assert
  game = new_game
  game.tick args
  def game.online_send(op, lane = nil, index = nil); (@test_ops ||= []) << [op, lane, index]; end
  view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
    'me' => { 'energy' => 2, 'hand' => [], 'deck' => ['alpha'], 'board' => [nil, nil, nil, nil] },
    'enemy' => { 'board' => [nil, nil, nil, nil] } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_view, view)
  game.instance_variable_set(:@net_request, nil)
  game.instance_variable_set(:@net_history_due, false)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_animation, nil)
  mouse = args.inputs.mouse
  [[:online_main_deck, 'alpha', 'end_main'], [:online_side_deck, 'mouse', 'end_side']].each do |kind, id, op|
    game.instance_variable_set(:@test_ops, [])
    game.instance_variable_set(:@drag, { kind: kind, index: 0, id: id, dx: 0, dy: 0, start_x: 100, start_y: 20 })
    mouse.buttons.left.up = TestClick.new(500, Main::PLAYER_HAND_Y + 10)
    assert.true! game.perform_card_drop
    assert.equal! [[op, nil, nil]], game.instance_variable_get(:@test_ops)
  end
  game.instance_variable_set(:@test_ops, [])
  game.instance_variable_set(:@drag, { kind: :online_side_deck, index: 0, id: 'mouse', dx: 0, dy: 0, start_x: 190, start_y: 20 })
  mouse.buttons.left.up = TestClick.new(500, 200)
  assert.equal! false, game.perform_card_drop
  assert.equal! [], game.instance_variable_get(:@test_ops)
  mouse.buttons.left.up = nil
end

def test_offline_opponent_uses_side_deck_after_main_runs_out args, assert
  game = new_game
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_draw, fallback_side: true, duration: 1 }])
  game.instance_variable_set(:@enemy_draw, [])
  game.instance_variable_set(:@enemy_hand, [])
  game.update_battle_animation
  assert.equal! ['mouse'], game.instance_variable_get(:@enemy_hand)
end

def test_new_battle_blueprint_uses_player_names_and_saved_rubies args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_get(:@account_fields)[:username] = 'my_username'
  args.outputs[:nest_scene].primitives.clear
  game.battle_table(8, 7, 2, 3, 0, 0, nil, 0, nil, false, 'rival_name', 4, 7)
  parts = args.outputs[:nest_scene].primitives
  texts = parts.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.any? { |text| text.to_s.start_with?('my_username [') }, 'the player carries a rank'
  assert.true! texts.include?('rival_name'), 'the offline opponent has no rank'
  assert.true! !texts.include?('7')
  assert.true! !texts.include?('4')
  assert.true! texts.include?('САЙД КОЛОДА')
  assert.true! texts.include?('СБРОС')
  table = parts.find { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/table_sprite.png') }
  assert.equal! [0, 0, 1280, 720], [table[:x], table[:y], table[:w], table[:h]]
  wounds = parts.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/wound_token.png') }
  assert.equal! [[500, 496], [756, 194], [724, 194]], wounds.map { |p| [p[:x], p[:y]] }
  plates = parts.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/scale_token.png') }
  assert.equal! 5, plates.length
  # Full canvases overlap by 4 pixels, but their visible art does not.
  assert.equal! 4, Main::PLAYER_ROW_Y + Main::CARD_H - Main::ENEMY_ROW_Y
  assert.true! Main::PLAYER_HAND_Y + Main::CARD_H <= 194
end

def test_blueprint_wounds_clamp_and_no_retreat_button args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.battle_table(-3, 9, 0, 0, 0, 0, nil, 0, nil, false, nil, 0, 0, 9, 9)
  parts = args.outputs[:nest_scene].primitives
  wounds = parts.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/wound_token.png') }
  assert.equal! 9, wounds.length
  assert.true! wounds.all? { |p| p[:y] == 496 }
  assert.equal! [240, 236], game.battle_wound_destination(true, 0, 9)
  assert.equal! [1012, 450], game.battle_wound_destination(false, 0, 9)
  assert.false! parts.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'RETREAT' }
end

def test_global_background_is_beneath_every_screen_and_transition args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  [:menu, :map, :battle, :online_battle, :auth_choice, :account_settings, :account_devices, :settings].each do |screen|
    game.instance_variable_set(:@screen, screen)
    game.instance_variable_set(:@transition, nil)
    args.outputs[:nest_scene].primitives.clear
    args.outputs.primitives.clear
    game.render_scene(false)
    game.present_scene
    assert.equal! game.background_frame(Kernel.tick_count), args.outputs.primitives[0][:path], screen.to_s
    # Snow is composited onto the background, so it sits between scenery and scene.
    flakes = game.snow_flakes || []
    snow_layer = args.outputs.primitives[1, flakes.length]
    assert.equal! flakes.length, snow_layer.length, screen.to_s
    assert.true! snow_layer.all? { |p| p[:path].to_s.include?('/snowflake') && p[:w] == 6 && p[:h] == 6 }, screen.to_s + ' snow layer'
    assert.equal! :nest_scene, args.outputs.primitives[1 + flakes.length][:path], screen.to_s
    parts = args.outputs[:nest_scene].primitives
    assert.false! parts.any? { |p| p.is_a?(Hash) && p[:primitive_marker] == :solid && p[:x] == 0 && p[:y] == 0 && p[:w] == 1280 && p[:h] == 720 && (p[:a] || 255) == 255 }, screen.to_s
  end
end

def test_fog_veils_every_palette_but_the_first args, assert
  game = new_game
  game.tick args
  # Palette #1 is the winter night: it snows and never fogs.
  assert.equal! Main::DEFAULT_SHIFT, game.hue_shift_degrees
  assert.equal! true, game.snow_visible?
  assert.equal! false, game.fog_visible?
  assert.equal! nil, game.fog_banks
  # Every other palette is veiled in fog instead.
  [-25, 20, -10].each do |shift|
    game.define_singleton_method(:hue_shift_degrees) { shift }
    assert.equal! false, game.snow_visible?, shift.to_s
    assert.equal! true, game.fog_visible?, shift.to_s
    banks = game.fog_banks(0)
    assert.equal! SnakeNestHue::FOG_LAYERS.length * SnakeNestHue::FOG_OFFSETS.length, banks.length
    color = game.fog_color
    assert.true! banks.all? { |bank| bank[:color] == color }, "the fog wears the palette of #{shift}"
    assert.true! banks.all? { |bank| bank[:w] > 0 && bank[:h] > 0 && bank[:alpha] > 0 }
  end
end

def test_fog_sits_between_the_scenery_and_the_scene_like_the_snow args, assert
  game = new_game
  game.tick args
  game.define_singleton_method(:hue_shift_degrees) { 20 }
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@transition, nil)
  args.outputs[:nest_scene].primitives.clear
  args.outputs.primitives.clear
  game.render_scene(false)
  game.present_scene
  fog = game.fog_primitives(Kernel.tick_count) || []
  assert.true! fog.length > 100
  assert.equal! game.background_frame(Kernel.tick_count), args.outputs.primitives[0][:path]
  layer = args.outputs.primitives[1, fog.length]
  assert.equal! fog.length, layer.length
  assert.true! layer.all? { |p| p[:path] == :solid && p[:h] == SnakeNestHue::FOG_ROW }, 'the fog veils the scenery'
  assert.equal! :nest_scene, args.outputs.primitives[1 + fog.length][:path], 'and the scene covers it'
  assert.false! args.outputs.primitives.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('snowflake') }, 'no snow on a fog palette'
end

def test_fog_drifts_right_very_slowly_and_loops args, assert
  game = new_game
  game.tick args
  game.define_singleton_method(:hue_shift_degrees) { -25 }
  now = game.fog_banks(600)
  later = game.fog_banks(660)
  # A bank that wrapped between the two ticks is measured across its own loop.
  moved = now.zip(later).map do |before, after|
    (after[:x] - before[:x]) % (1280 + before[:w])
  end
  assert.true! moved.all? { |step| step > 0 }, 'every bank drifts to the right'
  # A minute of ticks moves the fastest veil eight pixels at most.
  assert.true! moved.min <= 8 && moved.max <= 8, 'the drift is very slow'
  assert.true! moved.max > moved.min, 'the veils do not move as one'
  # A bank that leaves the frame on the right comes back on the left, and after
  # a full cycle it stands exactly where it stood, so the loop has no seam.
  first = now[0]
  speed = SnakeNestHue::FOG_LAYERS[0][:speed]
  cycle = ((1280 + first[:w]) / speed).round
  back = game.fog_banks(600 + cycle)[0]
  assert.true! (back[:x] - first[:x]).abs <= 2, 'one cycle brings the bank home'
  # No bank is ever drawn away from the frame for long.
  [0, 5_000, 100_000, 90_000_000].each do |tick|
    banks = game.fog_banks(tick)
    assert.true! banks.all? { |bank| bank[:x] >= -bank[:w] && bank[:x] <= 1280 }, tick.to_s
  end
end

def test_fog_is_composited_onto_the_background_like_the_snow args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@args, args)
  game.define_singleton_method(:hue_shift_degrees) { 20 }
  args.outputs.primitives.clear
  game.render_weather(0)
  drawn = args.outputs.primitives
  assert.true! drawn.length > 100, 'the fog covers the sky with rows'
  assert.false! drawn.any? { |p| p[:path].to_s.include?('snowflake') }, 'no snow on a fog palette'
  assert.true! drawn.all? { |p| p[:path] == :solid && p[:h] == SnakeNestHue::FOG_ROW && p[:a].to_i > 0 && p[:w] > 0 }
  assert.true! drawn.all? { |p| p[:y] >= 0 && p[:y] < 720 && p[:x] < 1280 }, 'the fog stays in the frame'
  # Palette #1 keeps its snow and draws no fog at all.
  game.define_singleton_method(:hue_shift_degrees) { Main::DEFAULT_SHIFT }
  args.outputs.primitives.clear
  game.render_weather(0)
  drawn = args.outputs.primitives
  assert.true! drawn.length > 0
  assert.true! drawn.all? { |p| p[:path].to_s.include?('snowflake') }, 'palette #1 keeps its snow'
end

def test_background_pauses_and_resumes_without_skipping_in_both_battles args, assert
  [:battle, :online_battle].each do |battle|
    game = new_game
    game.instance_variable_set(:@screen, :menu)
    assert.equal! 0, game.background_animation_tick(0)
    assert.equal! 6, game.background_animation_tick(6)
    game.instance_variable_set(:@transition, { to: battle, elapsed: 1 })
    assert.equal! 6, game.background_animation_tick(7)
    game.instance_variable_set(:@screen, battle)
    game.instance_variable_set(:@transition, nil)
    assert.equal! 6, game.background_animation_tick(500)
    game.instance_variable_set(:@transition, { to: battle == :battle ? :result : :online_result, elapsed: 1 })
    assert.equal! 6, game.background_animation_tick(501)
    assert.equal! 12, game.background_animation_tick(507)
    assert.equal! game.background_frame(12), game.background_frame(game.background_animation_tick(507))
  end
end

def test_ninth_direct_wound_defeats_player_on_every_difficulty args, assert
  [:easy, :normal, :hard, :master].each do |difficulty|
    game = new_game
    game.tick args
    game.instance_variable_set(:@in_tick, false)
    game.start_run
    game.instance_variable_set(:@run_difficulty, difficulty)
    game.start_battle
    348.times { game.update_battle_animation }
    # Every wound but the last heart: the deck of this run opens the battle,
    # and only the final heart ends it.
    (game.instance_variable_get(:@player_hp).to_i - 1).times do
      wound = { target: :player, lane: 0 }
      game.instance_variable_set(:@wounds, [wound])
      game.instance_variable_set(:@animation_queue, [{ type: :wound, wound: wound, duration: 1 }, { type: :resolve_wounds, duration: 1 }])
      2.times { game.update_battle_animation }
    end
    assert.equal! 1, game.instance_variable_get(:@player_hp), difficulty.to_s
    assert.equal! :battle, game.instance_variable_get(:@screen), difficulty.to_s
    wound = { target: :player, lane: 0 }
    game.instance_variable_set(:@wounds, [wound])
    game.instance_variable_set(:@animation_queue, [{ type: :wound, wound: wound, duration: 1 }, { type: :resolve_wounds, duration: 1 }])
    2.times { game.update_battle_animation }
    assert.equal! 0, game.instance_variable_get(:@player_hp), difficulty.to_s
    assert.equal! :result, game.instance_variable_get(:@screen), difficulty.to_s
    assert.equal! 'DEFEAT', game.instance_variable_get(:@result_title), difficulty.to_s
  end
end

def test_legacy_battle_health_migration_preserves_wounds_and_is_idempotent args, assert
  [[:easy, 12, 9], [:easy, 4, 1], [:easy, 3, 0], [:hard, 1, 2], [:master, 7, 9], [:normal, 5, 5]].each do |difficulty, old_hp, expected|
    game = new_game
    game.instance_variable_set(:@screen, :menu)
    game.instance_variable_set(:@resume_screen, :battle)
    game.instance_variable_set(:@run_difficulty, difficulty)
    game.instance_variable_set(:@player_hp, old_hp)
    assert.true! game.migrate_battle_player_health
    assert.equal! expected, game.instance_variable_get(:@player_hp)
    assert.equal! 20, game.instance_variable_get(:@battle_health_version)
    assert.false! game.migrate_battle_player_health
    assert.equal! expected, game.instance_variable_get(:@player_hp)
    if expected == 0
      assert.equal! :resolve_wounds, game.instance_variable_get(:@animation_queue)[0][:type]
    end
  end
  # A version 19 save already has the nine-heart player pool but the old enemy pool.
  game = new_game
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@run_difficulty, :easy)
  game.instance_variable_set(:@player_hp, 9)
  game.instance_variable_set(:@enemy_hp, 7)
  game.instance_variable_set(:@battle_health_version, 19)
  assert.true! game.migrate_battle_player_health
  assert.equal! 9, game.instance_variable_get(:@enemy_hp)
  assert.equal! 20, game.instance_variable_get(:@battle_health_version)
  assert.false! game.migrate_battle_player_health
  game.instance_variable_set(:@battle_health_version, 19)
  game.instance_variable_set(:@run_difficulty, :master)
  game.instance_variable_set(:@enemy_hp, 10)
  game.instance_variable_set(:@player_hp, 6)
  assert.true! game.migrate_battle_player_health
  assert.equal! 6, game.instance_variable_get(:@enemy_hp)
  assert.equal! 6, game.instance_variable_get(:@player_hp)
end

def test_migrated_nine_wounds_really_end_restored_battle args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.instance_variable_set(:@run_difficulty, :easy)
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@battle_health_version, nil)
  game.instance_variable_set(:@player_hp, 3)
  game.instance_variable_set(:@battle_outcome, nil)
  assert.true! game.migrate_battle_player_health
  game.update_battle_animation
  assert.equal! :result, game.instance_variable_get(:@screen)
  assert.equal! 'DEFEAT', game.instance_variable_get(:@result_title)
end

def test_battle_slot_canvas_stroke_and_card_have_identical_origins args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@player, [nil, nil, nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  targets = game.battle_drop_targets
  expected = [[468, 224], [554, 224], [640, 224], [726, 224], [942, 58]]
  assert.equal! expected, targets.map { |target| [target[:x], target[:y]] }
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_boxes
  strokes = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('/card_slots/frames/') }
  assert.equal! expected, strokes.map { |p| [p[:x], p[:y]] }
  assert.true! strokes.all? { |p| [p[:w], p[:h]] == [86, 134] }
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@drag, nil)
  game.instance_variable_set(:@card_index, 0)
  game.card(expected[0][0], expected[0][1], 'snake', false, false, 86, 134, nil, false)
  card = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 }
  assert.equal! [468, 224, 86, 134], [card[:x], card[:y], card[:w], card[:h]]
  frame = args.outputs[:nest_card_0].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/card_frame.png') }
  assert.equal! [0, 0, 43, 67], [frame[:x], frame[:y], frame[:w], frame[:h]]
  assert.equal! [252, 360, 942], [Main::SIDE_PILE_X, Main::LEFT_PILE_X, Main::RIGHT_PILE_X]
  assert.equal! [252, 834, 942], [Main::ENEMY_DISCARD_X, Main::ENEMY_MAIN_X, Main::ENEMY_SIDE_X]
  assert.equal! [224, 354, 58, 520], [Main::PLAYER_ROW_Y, Main::ENEMY_ROW_Y, Main::PLAYER_HAND_Y, Main::ENEMY_HAND_Y]
end

def test_battle_captions_read_from_each_players_side args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  args.outputs[:nest_scene].primitives.clear
  game.battle_vertical_label(240, 72, 'AB')
  player = args.outputs[:nest_scene].primitives.dup
  assert.equal! [72, 84], player.map { |p| p[:y] }
  assert.equal! [90, 90], player.map { |p| p[:angle] }
  assert.equal! ['A', 'B'].map { |c| game.card_glyph_position(c)[0] }, player.map { |p| p[:source_x] }
  args.outputs[:nest_scene].primitives.clear
  game.battle_vertical_label(1026, 634, 'AB', true)
  enemy = args.outputs[:nest_scene].primitives.dup
  assert.equal! [634, 622], enemy.map { |p| p[:y] }
  assert.equal! [270, 270], enemy.map { |p| p[:angle] }
  assert.equal! ['A', 'B'].map { |c| game.card_glyph_position(c)[0] }, enemy.map { |p| p[:source_x] }
  args.outputs[:nest_scene].primitives.clear
  game.battle_ruby_count(12)
  ruby_player = args.outputs[:nest_scene].primitives.dup
  assert.equal! [[274, 244], [286, 244]], ruby_player.map { |p| [p[:x], p[:y]] }
  args.outputs[:nest_scene].primitives.clear
  game.battle_ruby_count(12, true)
  ruby_count = args.outputs[:nest_scene].primitives
  assert.equal! [[982, 456], [994, 456]], ruby_count.map { |p| [p[:x], p[:y]] }
  assert.equal! [180, 180], ruby_count.map { |p| p[:angle] }
  assert.equal! ['2', '1'].map { |c| game.card_glyph_position(c)[0] }, ruby_count.map { |p| p[:source_x] }
end

def test_battle_wound_tokens_face_correct_sides args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.battle_blueprint_tokens(8, 7, 0, 0, 9, 9)
  wounds = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/wound_token.png') }
  assert.equal! [[500, 496, 180], [756, 194, 0], [724, 194, 0]], wounds.map { |p| [p[:x], p[:y], p[:angle]] }
  assert.true! wounds.all? { |p| [p[:w], p[:h], p[:scale_quality_enum]] == [26, 28, 0] }
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@wounds, [{ target: :enemy, lane: 0 }, { target: :player, lane: 1 }])
  game.instance_variable_set(:@animation, nil)
  game.render_wounds
  animated = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/wound_token.png') }
  assert.equal! [180, 0], animated.map { |p| p[:angle] }
end

def test_battle_usernames_are_not_translated_as_interface_labels args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_get(:@account_fields)[:username] = 'USERNAME'
  args.outputs[:nest_scene].primitives.clear
  game.battle_blueprint_captions('PLAYER', 0, 0)
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.any? { |text| text.to_s.start_with?('USERNAME [') }, 'the name keeps its own spelling'
  assert.true! texts.any? { |text| text.to_s.include?('[Новичок]') }, 'the rank rides in brackets'
  assert.true! texts.include?('PLAYER')
  assert.true! !texts.any? { |text| text.to_s.start_with?('ИМЯ ПОЛЬЗОВАТЕЛЯ') }
end

def test_online_wounds_use_opponent_orientation args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@net_animation, nil)
  game.instance_variable_set(:@net_wounds, [{ target: :enemy, lane: 0 }, { target: :me, lane: 1 }])
  args.outputs[:nest_scene].primitives.clear
  game.render_online_animation({ 'player' => 1 })
  wounds = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/wound_token.png') }
  assert.equal! [180, 0], wounds.map { |p| p[:angle] }
end

def test_hacker_hover_tooltip_closes_outside_card_and_panel args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@account_id, 'test-account')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@enemy, [game.make_unit('hacker'), nil, nil, nil])
  mouse = args.inputs.mouse
  mouse.x = game.board_lane_x(0) + 20
  mouse.y = Main::ENEMY_ROW_Y + 50
  game.instance_variable_set(:@click, nil)
  game.render_scene(true)
  assert.true! game.instance_variable_get(:@hacker_notice_open)
  card = game.instance_variable_get(:@hacker_notice_card)
  panel = game.hacker_notice_rect
  assert.equal! card[:x] + card[:w], panel[0], 'tooltip touches card with no hover gap'
  mouse.x = panel[0]
  mouse.y = Main::ENEMY_ROW_Y + 40
  game.update_hacker_notice(true)
  assert.true! game.instance_variable_get(:@hacker_notice_open)
  assert.true! game.hacker_notice_mouse_in_panel?
  game.instance_variable_set(:@account_focus, :email)
  game.instance_variable_get(:@account_fields)[:email] = 'test@example.com'
  mouse.x = 50
  mouse.y = 50
  game.update_hacker_notice(true)
  assert.false! game.instance_variable_get(:@hacker_notice_open)
  assert.equal! nil, game.instance_variable_get(:@account_focus)
  assert.equal! 'test@example.com', game.instance_variable_get(:@account_fields)[:email]
  assert.equal! nil, game.instance_variable_get(:@hacker_notice_card)
end

def test_hacker_tooltip_tracks_its_online_card_and_does_not_block_other_inputs args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@account_id, 'test-account')
  game.instance_variable_set(:@account_confirmed_email, '')
  view = { 'player' => 1, 'enemy' => { 'board' => [{ 'id' => 'hacker' }, nil, nil, nil] } }
  game.instance_variable_set(:@net_view, view)
  mouse = args.inputs.mouse
  x = game.board_lane_x(3)
  mouse.x = x + 20
  mouse.y = Main::ENEMY_ROW_Y + 30
  game.card(x, Main::ENEMY_ROW_Y, 'hacker', false, false, Main::CARD_W, Main::CARD_H, nil, true)
  assert.true! game.instance_variable_get(:@hacker_notice_open)
  panel = game.hacker_notice_rect
  assert.equal! x, panel[0] + panel[2], 'rightmost card has tooltip flush on its left'
  mouse.x = x - 1
  game.update_hacker_notice(true)
  assert.true! game.instance_variable_get(:@hacker_notice_open)
  assert.true! game.hacker_notice_mouse_in_panel?
  view['enemy']['board'][0] = nil
  game.update_hacker_notice(true)
  assert.false! game.instance_variable_get(:@hacker_notice_open)
  assert.false! game.hacker_notice_mouse_in_panel?
end

def test_side_decks_show_mouse_face_on_the_blueprint_canvas args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.battle_table(9, 9, 0, 0, 0, 0, nil, 0, nil)
  parts = args.outputs[:nest_scene].primitives
  player = parts.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_side_player }
  enemy = parts.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_side_enemy }
  assert.equal! [252, 58, 86, 134], [player[:x], player[:y], player[:w], player[:h]]
  assert.equal! [944, 526, 86, 134], [enemy[:x], enemy[:y], enemy[:w], enemy[:h]]
  [:nest_card_side_player, :nest_card_side_enemy].each do |target|
    parts = args.outputs[target].primitives
    assert.true! parts.any? { |p| p.is_a?(Hash) && p[:path] == game.card_art_path('mouse') }
    assert.true! parts.any? { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/card_frame.png') }
    assert.false! parts.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/') }
  end
  assert.equal! 0, game.instance_variable_get(:@card_index), 'side pile render targets do not shift other cards'
end

def test_hacker_hover_form_accepts_email_click_and_enter args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@account_id, 'test-account')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@enemy, [game.make_unit('hacker'), nil, nil, nil])
  def game.account_send(action, value = nil); (@hover_submissions ||= []) << [action, value]; end
  mouse = args.inputs.mouse
  mouse.x = game.board_lane_x(0) + 20
  mouse.y = Main::ENEMY_ROW_Y + 40
  game.instance_variable_set(:@click, nil)
  game.render_scene(true)
  panel = game.hacker_notice_rect
  mouse.x = panel[0] + 110
  mouse.y = panel[1] + 66
  game.instance_variable_set(:@click, TestClick.new(mouse.x, mouse.y))
  game.render_scene(true)
  assert.equal! :email, game.instance_variable_get(:@account_focus)
  game.instance_variable_get(:@account_fields)[:email] = 'test@example.com'
  game.instance_variable_set(:@click, nil)
  args.inputs.keyboard.key_down.enter = true
  game.render_scene(true)
  assert.equal! [[:link_email, 'test@example.com']], game.instance_variable_get(:@hover_submissions)
  args.inputs.keyboard.clear
end

def test_side_deck_drag_and_return_show_mouse_face_but_main_deck_stays_hidden args, assert
  game = new_game
  game.tick args
  [:offline_side_deck, :online_side_deck].each do |kind|
    game.instance_variable_set(:@card_index, 0)
    args.outputs[:nest_scene].primitives.clear
    args.outputs[:nest_card_0].primitives.clear
    game.render_drag_card_at({ kind: kind, id: 'mouse', w: Main::CARD_W, h: Main::CARD_H }, 200, 150)
    assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_card_0 }
    assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:path] == game.card_art_path('mouse') }
  end
  [:offline_main_deck, :online_main_deck].each do |kind|
    args.outputs[:nest_scene].primitives.clear
    game.render_drag_card_at({ kind: kind, id: 'snake', w: Main::CARD_W, h: Main::CARD_H }, 200, 150)
    assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/back.png' }
  end
end

def test_opponent_side_draw_shows_mouse_offline_and_online args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_card_0].primitives.clear
  game.instance_variable_set(:@animation, { type: :enemy_draw, id: 'mouse', source: :side, elapsed: 10, duration: 30 })
  game.render_battle_animation
  assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:path] == game.card_art_path('mouse') }
  assert.false! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/back.png' }
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  args.outputs[:nest_card_0].primitives.clear
  game.instance_variable_set(:@net_animation, { type: :deal, owner: :enemy, source: :side, elapsed: 10, duration: 30 })
  game.instance_variable_set(:@net_wounds, [])
  game.render_online_animation({ 'player' => 0 })
  assert.true! args.outputs[:nest_card_0].primitives.any? { |p| p.is_a?(Hash) && p[:path] == game.card_art_path('mouse') }
  assert.false! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/back.png' }
  [:offline, :online].each do |mode|
    args.outputs[:nest_scene].primitives.clear
    if mode == :offline
      game.instance_variable_set(:@animation, { type: :enemy_draw, id: 'snake', source: :main, elapsed: 10, duration: 30 })
      game.render_battle_animation
    else
      game.instance_variable_set(:@net_animation, { type: :deal, owner: :enemy, source: :main, elapsed: 10, duration: 30 })
      game.render_online_animation({ 'player' => 0 })
    end
    assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:path] == 'sprites/nest/resources_01ed866/card/back.png' }
  end
end

def test_menu_music_intro_then_seamless_loop args, assert
  game = new_game
  game.tick args
  audio = args.audio
  # Launch rests on the SN choice, a menu screen: the theme intro opens once.
  assert.equal! 'sounds/music/veron_main_menu_theme_intro.mp3', audio[:music][:input]
  assert.equal! false, !!audio[:music][:looping]
  # When the intro ends the loop track takes over at once, looping for ever.
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/veron_main_menu_theme_loop.mp3', audio[:music][:input]
  assert.equal! true, audio[:music][:looping]
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/veron_main_menu_theme_loop.mp3', audio[:music][:input], 'the loop restarts as itself, never the intro again'
  # Entering the hunt fades the menu theme out into the hunt playlist.
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@transition, nil)
  65.times { game.music_update }
  assert.equal! 'sounds/music/Campfire.mp3', audio[:music][:input]
  # Back in the main menu the intro plays again before the loop.
  game.instance_variable_set(:@screen, :menu)
  65.times { game.music_update }
  assert.equal! 'sounds/music/veron_main_menu_theme_intro.mp3', audio[:music][:input]
end

def test_music_playlist_boss_fades_and_resumes args, assert
  game = new_game
  game.tick args
  audio = args.audio
  # The playlist belongs to the hunt: put the game on the map first.
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@music_mode, nil)
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/Campfire.mp3', audio[:music][:input]
  assert.equal! false, !!audio[:music][:looping]
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/Rattlesnake.mp3', audio[:music][:input]
  assert.true! audio[:music][:gain] > 0, 'Rattlesnake is not silenced'
  assert.equal! game.volume_gain(:music) * 0.5, audio[:music][:gain], 'Rattlesnake plays at half the playlist loudness'
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/Jesse_Gallagher_Maestro_Tlakaelel.mp3', audio[:music][:input]
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/Campfire.mp3', audio[:music][:input], 'the three tracks loop'
  game.instance_variable_set(:@boss_battle, true)
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@transition, nil)
  game.music_update
  assert.true! audio[:music][:gain] < 0.25
  59.times { game.music_update }
  assert.true! ['sounds/music/The_Wick.mp3', 'sounds/music/Authentic.mp3'].include?(audio[:music][:input]), 'the boss plays one of its two tracks'
  assert.equal! true, audio[:music][:looping]
  game.instance_variable_set(:@transition, { to: :encounter_result, elapsed: 0 })
  60.times { game.music_update }
  assert.equal! 'sounds/music/Jesse_Gallagher_Maestro_Tlakaelel.mp3', audio[:music][:input], 'the playlist resumes after the boss'
  audio[:music] = nil
  game.music_update
  assert.equal! 'sounds/music/Campfire.mp3', audio[:music][:input]
  assert.equal! 'sounds/ambient/ambient.mp3', audio[:theme][:input]
end

def test_music_does_not_play_boss_in_online_or_shop args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@boss_battle, true)
  game.instance_variable_set(:@screen, :shop)
  game.instance_variable_set(:@transition, nil)
  65.times { game.music_update }
  assert.equal! 'sounds/music/Campfire.mp3', args.audio[:music][:input]
  game.instance_variable_set(:@screen, :online_battle)
  65.times { game.music_update }
  assert.equal! 'sounds/music/Campfire.mp3', args.audio[:music][:input]
end

def test_deck_drag_highlights_entire_valid_hand_offline args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@draw, [{ id: 'snake' }])
  [:offline_main_deck, :offline_side_deck].each do |kind|
    game.instance_variable_set(:@drag, { kind: kind, id: kind == :offline_side_deck ? 'mouse' : 'snake' })
    target = game.battle_drop_targets
    assert.equal! [{ x: 468, y: 58, w: 448, h: 134, kind: :hand, reason: nil }], target
    args.outputs[:nest_scene].primitives.clear
    game.render_battle_hand_targets
    outline = args.outputs[:nest_scene].primitives
    assert.equal! [[468, 58, 448, 2], [468, 190, 448, 2], [468, 58, 2, 134], [914, 58, 2, 134]], outline.map { |p| [p[:x], p[:y], p[:w], p[:h]] }
  end
  game.instance_variable_set(:@draw, [])
  game.instance_variable_set(:@drag, { kind: :offline_main_deck, id: 'snake' })
  assert.equal! [], game.battle_drop_targets
  game.instance_variable_set(:@drag, { kind: :offline_side_deck, id: 'mouse' })
  assert.equal! :hand, game.battle_drop_targets[0][:kind]
  game.instance_variable_set(:@transition, { to: :map })
  assert.equal! [], game.battle_drop_targets
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@animation, { type: :draw })
  assert.equal! [], game.battle_drop_targets
end

def test_deck_drag_highlights_hand_only_when_online_drop_allowed args, assert
  game = new_game
  game.tick args
  view = { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'me' => { 'deck' => ['snake'] } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@net_view, view)
  [:online_main_deck, :online_side_deck].each do |kind|
    game.instance_variable_set(:@drag, { kind: kind, id: kind == :online_side_deck ? 'mouse' : 'snake' })
    assert.equal! [:hand], game.battle_drop_targets.map { |t| t[:kind] }
    view['turn'] = 1
    assert.equal! [], game.battle_drop_targets
    view['turn'] = 0
    game.instance_variable_set(:@net_request, {})
    assert.equal! [], game.battle_drop_targets
    game.instance_variable_set(:@net_request, nil)
  end
  view['me']['deck'] = []
  game.instance_variable_set(:@drag, { kind: :online_main_deck, id: 'snake' })
  assert.equal! [], game.battle_drop_targets
  game.instance_variable_set(:@drag, nil)
  assert.equal! [], game.battle_drop_targets
end

def test_email_banner_preview_shows_the_glitch_voucher args, assert
  game = new_game
  game.tick args
  def game.playtime_total; 420; end
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@completed_runs, 0)
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@tooltip, nil)
  args.inputs.mouse.x = Main::REMINDER_X + 20
  args.inputs.mouse.y = Main::REMINDER_Y + 20
  args.outputs[:nest_scene].primitives.clear
  game.password_reminder
  assert.equal! nil, game.instance_variable_get(:@tooltip)
  preview = args.outputs[:nest_voucher_email_hacker_preview].primitives.map { |p| p.is_a?(Hash) ? p[:path].to_s : p.class.to_s }
  # The reward is a voucher: the frame of a voucher, not the foil frame of a card.
  assert.true! preview.any? { |path| path.include?('card/voucher_frame.png') }, preview.inspect
  assert.true! preview.any? { |path| path.include?('resources_68567c3/cards/glitch_hacker') }, preview.inspect
  assert.true! preview.none? { |path| path.include?('cards/frame') }, 'a card frame would make it a foil'
  scene = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:path].to_s : p.class.to_s }
  assert.true! scene.include?('nest_voucher_email_hacker_preview'), scene.inspect
  assert.equal! 'ПОЛУЧИТЬ ВАУЧЕР ХАКЕР', game.translate('GET HACKER VOUCHER') if game.instance_variable_get(:@language) == 'ru'
end

def test_email_banner_voucher_answers_the_cursor_without_a_tooltip args, assert
  game = new_game
  game.tick args
  def game.playtime_total; 420; end
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@tooltip, nil)
  card_x = Main::REMINDER_X + 12
  card_y = Main::REMINDER_Y + 4
  args.inputs.mouse.x = card_x + Main::CARD_W / 2
  args.inputs.mouse.y = card_y + Main::CARD_H / 2
  game.password_reminder
  tilt = game.instance_variable_get(:@card_tilts)["menu:#{card_x}:#{card_y}"]
  assert.true! !!tilt, 'the reward is drawn from the slot of a living card'
  assert.true! tilt[2] > 0, 'the voucher lifts under the cursor'
  assert.equal! nil, game.instance_variable_get(:@tooltip), 'its tooltip would cover the form'
  8.times { game.password_reminder }
  lifted = tilt[2]
  args.inputs.mouse.x = 1200
  args.inputs.mouse.y = 700
  8.times { game.password_reminder }
  assert.true! tilt[2] < lifted, 'the voucher settles back when the cursor leaves'
  assert.equal! nil, game.instance_variable_get(:@tooltip)
end

def test_blood_flows_only_when_the_blow_lands_on_a_card args, assert
  game = new_game
  game.tick args
  attacker = [game.make_unit('snake'), nil, nil, nil, nil, nil]
  game.instance_variable_set(:@enemy_hp, 20)
  game.clear_blood
  empty = [nil, nil, nil, nil, nil, nil]
  game.attack_one(attacker, empty, false, 0)
  assert.true! game.instance_variable_get(:@enemy_hp) < 20, 'the blow still lands on the player'
  assert.equal! [], game.instance_variable_get(:@blood_pending), 'an empty slot is not wounded'
  board = [game.make_unit('alpha'), nil, nil, nil, nil, nil]
  game.attack_one(attacker, board, false, 0)
  assert.true! game.instance_variable_get(:@blood_pending).to_a.length > 0, 'a struck card bleeds'
end

def test_glitch_noise_takes_a_float_seed args, assert
  game = new_game
  game.tick args
  # render_glitch_death derives the seed from a Float tick; & is integer only.
  assert.equal! game.glitch_noise(12), game.glitch_noise(12.5)
  assert.equal! game.glitch_noise(13), game.glitch_noise(13.99)
  assert.true! game.glitch_noise(7.5).is_a?(Integer)
  assert.true! game.glitch_noise(7.5) >= 0
end

def test_glitch_offline_two_extra_slots_and_direct_attacks args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@player, [nil, nil, nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@hand, [{ id: 'glitch_hacker', foil: true }, { id: 'glitch_hacker', foil: true }])
  game.instance_variable_set(:@energy, 9)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'glitch_hacker' })
  targets = game.battle_drop_targets
  assert.equal! [[364, 4, nil], [834, 5, nil]], targets.select { |t| [4, 5].include?(t[:lane]) }.map { |t| [t[:x], t[:lane], t[:reason]] }
  game.instance_variable_set(:@selected, 0)
  game.play_card(4)
  150.times { game.update_battle_animation }
  assert.equal! 'glitch_hacker', game.instance_variable_get(:@player)[4][:id]
  game.instance_variable_set(:@selected, 0)
  game.play_card(5)
  150.times { game.update_battle_animation }
  assert.equal! 'glitch_hacker', game.instance_variable_get(:@player)[5][:id]
  hp = game.instance_variable_get(:@enemy_hp)
  game.attack(game.instance_variable_get(:@player), game.instance_variable_get(:@enemy), false)
  assert.equal! hp - 2, game.instance_variable_get(:@enemy_hp)
  assert.equal! ['GLITCH'], game.card_sigils('glitch_hacker')
  assert.equal! ['GLITCH', 'HACKER', 'BALLAST'], game.card_sigils('hacker')
  assert.equal! 3, Main::CARDS['hacker'][:cost], 'the Hacker costs three scales'
  assert.equal! 3, Main::CARDS['glitch_hacker'][:cost], 'the Glitch Hacker costs three scales'
end

def test_hacker_email_reward_once_and_persisted args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@account_id, 'test')
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@glitch_reward_granted, false)
  game.instance_variable_set(:@account_confirmed_email, '')
  assert.equal! false, game.grant_hacker_email_voucher
  game.instance_variable_set(:@account_confirmed_email, 'a@example.com')
  assert.equal! true, game.grant_hacker_email_voucher
  assert.equal! false, game.grant_hacker_email_voucher
  assert.equal! 1, game.instance_variable_get(:@foils).count { |id| id == 'glitch_hacker' }
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal! true, snapshot[:glitch_reward_granted]
  assert.equal! 'glitch_hacker', snapshot[:foils][-1]
  game.instance_variable_get(:@foils).pop
  assert.equal! false, game.grant_hacker_email_voucher
end

def test_glitch_extra_slots_render_and_network_history args, assert
  game = new_game
  game.tick args
  view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
    'me' => { 'hp' => 9, 'energy' => 2, 'deck' => [], 'hand' => ['glitch_hacker'], 'discard' => [], 'board' => [nil, nil, nil, nil, nil, nil] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'hand_count' => 1, 'deck_count' => 0, 'board' => [nil, nil, nil, nil, nil, nil] } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_view, view)
  game.instance_variable_set(:@drag, { kind: :online_hand, index: 0, id: 'glitch_hacker' })
  assert.equal! [364, 834], game.battle_drop_targets.select { |t| [4, 5].include?(t[:lane]) }.map { |t| t[:x] }
  assert.equal! 5, game.online_lane(view, 4)
  assert.equal! 4, game.online_lane(view, 5)
  after = game.copy_online_value(view)
  after['me']['board'][5] = { 'id' => 'glitch_hacker', 'hp' => 3, 'max_hp' => 3 }
  after['me']['hand'] = []
  game.instance_variable_set(:@net_steps, [])
  game.prepare_online_event({ 'before' => view, 'after' => after })
  assert.true! game.instance_variable_get(:@net_steps).any? { |s| s[:type] == :place && s[:lane] == 5 }
  assert.equal! [4, 1], game.glitch_adjacent_lanes(0)
end

def test_hacker_reward_only_on_successful_email_response args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@account_id, 'example')
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@glitch_reward_granted, false)
  game.instance_variable_set(:@account_confirmed_email, '')
  def game.session_remember; end
  def game.error_notify(message); end
  game.account_response(:link_email, { 'linked' => false, 'email' => 'player@example.com' })
  assert.true! !game.instance_variable_get(:@foils).include?('glitch_hacker')
  game.account_response(:link_email, { 'linked' => true, 'email' => 'player@example.com' })
  assert.equal! 1, game.instance_variable_get(:@foils).count { |id| id == 'glitch_hacker' }
  game.account_response(:link_email, { 'linked' => true, 'email' => 'player@example.com' })
  assert.equal! 1, game.instance_variable_get(:@foils).count { |id| id == 'glitch_hacker' }
end

def test_glitch_drop_by_pointer_and_non_glitch_rejection args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake' }, { id: 'glitch_hacker' }])
  game.instance_variable_set(:@energy, 9)
  args.inputs.mouse.buttons.left.up = TestClick.new(844, Main::PLAYER_ROW_Y + 10)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake', start_x: 480, start_y: 60, dx: 10, dy: 10 })
  assert.equal! false, game.perform_card_drop
  assert.equal! 2, game.instance_variable_get(:@hand).length
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 1, id: 'glitch_hacker', start_x: 480, start_y: 60, dx: 10, dy: 10 })
  assert.equal! true, game.perform_card_drop
  assert.equal! 1, game.instance_variable_get(:@hand).length
  150.times { game.update_battle_animation }
  assert.equal! 'glitch_hacker', game.instance_variable_get(:@player)[5][:id]
end

def test_hacker_reward_recovers_after_lost_email_response args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@glitch_reward_granted, false)
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  snapshot = DR.parse_json(game.progress_snapshot_json)
  def game.progress_cache_read; nil; end
  def game.progress_cache_write(snapshot, dirty); end
  game.instance_variable_set(:@account_id, 'test')
  game.instance_variable_set(:@account_confirmed_email, 'linked@example.com')
  game.instance_variable_set(:@progress_revision, 1)
  game.instance_variable_set(:@progress_loaded_state, snapshot)
  assert.equal! true, game.progress_apply_loaded
  assert.equal! 1, game.instance_variable_get(:@foils).count { |id| id == 'glitch_hacker' }
  assert.equal! true, game.instance_variable_get(:@progress_dirty)
  assert.equal! true, game.instance_variable_get(:@glitch_reward_granted)
end

def test_enemy_cards_rotate_and_player_cards_stay_upright args, assert
  game = new_game
  game.tick args
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  args.outputs[:nest_scene].primitives.clear
  game.enemy_card(468, Main::ENEMY_ROW_Y, 'snake', false, false, Main::CARD_W, Main::CARD_H, 3, true, nil, { id: 'snake', max_hp: 3 }, :enemy_test)
  game.card(468, Main::PLAYER_ROW_Y, 'snake', false, false, Main::CARD_W, Main::CARD_H, 3, false, nil, { id: 'snake', max_hp: 3 }, :player_test)
  scene = args.outputs[:nest_scene].primitives
  enemy = scene.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_enemy_test }
  player = scene.find { |p| p.is_a?(Hash) && p[:path] == :nest_card_player_test }
  assert.equal! 180, enemy[:angle]
  assert.equal! [470, Main::ENEMY_ROW_Y + 6], [enemy[:x], enemy[:y]]
  assert.equal! 0, player[:angle]
  assert.true! args.outputs[:nest_card_enemy_test].primitives.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/result/3.png') }
  assert.equal! nil, game.instance_variable_get(:@render_enemy_card)
  args.outputs[:nest_scene].primitives.clear
  game.render_rolling_dice(468, Main::ENEMY_ROW_Y, [3], Main::D6_REVEAL_TICKS, true)
  dice = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/result/3.png') }
  assert.equal! 180, dice[:angle]
  assert.equal! 470, dice[:x]
  assert.equal! Main::ENEMY_ROW_Y + Main::CARD_H - 64 + 6, dice[:y]
end

def test_enemy_tilt_rotates_texture_coordinates args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@render_enemy_card, true)
  game.draw_card_perspective(:texture, 468, Main::ENEMY_ROW_Y, Main::CARD_W, Main::CARD_H, 0.2, 0.2, [255, 255, 255])
  triangle = args.outputs[:nest_scene].primitives[0]
  # The far corner stops one texel short of the texture edge (42, 66), so no
  # triangle ever samples outside the texture and wraps the opposite edge in.
  assert.equal! [42.0, 66.0], [triangle[:source_x], triangle[:source_y]]
  game.instance_variable_set(:@render_enemy_card, false)
  args.outputs[:nest_scene].primitives.clear
  game.draw_card_perspective(:texture, 468, Main::PLAYER_ROW_Y, Main::CARD_W, Main::CARD_H, 0.2, 0.2, [255, 255, 255])
  triangle = args.outputs[:nest_scene].primitives[0]
  assert.equal! [0.0, 0.0], [triangle[:source_x], triangle[:source_y]]
end

def test_opponents_view_mirrors_all_board_lanes args, assert
  game = new_game
  p1 = { 'player' => 0 }
  p2 = { 'player' => 1 }
  [0, 1, 2, 3, 4, 5].each do |visual|
    server_lane = game.online_lane(p1, visual)
    opposing_visual = [0, 1, 2, 3, 4, 5].find { |i| game.online_lane(p2, i) == server_lane }
    expected = visual < 4 ? 3 - visual : (visual == 4 ? 5 : 4)
    assert.equal! expected, opposing_visual
    reverse_server_lane = game.online_lane(p2, visual)
    reverse_visual = [0, 1, 2, 3, 4, 5].find { |i| game.online_lane(p1, i) == reverse_server_lane }
    assert.equal! expected, reverse_visual
  end
end

def test_tooltip_appearance_plays_the_tooltip_sound_once args, assert
  game = new_game
  game.tick args
  def game.play_sound(name); (@tip_sounds ||= []) << name; end
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@tooltip, { id: 'snake', key: 'battle:1:2' })
  game.tooltip_appearance_sound
  # Staying on the same tooltip is silent.
  game.tooltip_appearance_sound
  assert.equal! ['tooltip_appeared'], game.instance_variable_get(:@tip_sounds)
  # Another slot announces itself, even with the same card in it.
  game.instance_variable_set(:@tooltip, { id: 'snake', key: 'battle:3:4' })
  game.tooltip_appearance_sound
  assert.equal! 2, game.instance_variable_get(:@tip_sounds).length
  # Leaving and coming back is a new appearance.
  game.instance_variable_set(:@tooltip, nil)
  game.tooltip_appearance_sound
  game.instance_variable_set(:@tooltip, { id: 'snake', key: 'battle:1:2' })
  game.tooltip_appearance_sound
  assert.equal! 3, game.instance_variable_get(:@tip_sounds).length
  # A map node tooltip uses the same sound.
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@tooltip, nil)
  game.instance_variable_set(:@map_tooltip_key, 'skull1')
  game.tooltip_appearance_sound
  assert.equal! 4, game.instance_variable_get(:@tip_sounds).length
  game.tooltip_appearance_sound
  assert.equal! 4, game.instance_variable_get(:@tip_sounds).length
  game.instance_variable_set(:@map_tooltip_key, 'skull2')
  game.tooltip_appearance_sound
  assert.equal! 5, game.instance_variable_get(:@tip_sounds).length
  # A hidden tooltip is not on screen, so it makes no sound: a drag hides the
  # card tooltip, and a transition hides everything.
  game.instance_variable_set(:@map_tooltip_key, nil)
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@drag, { kind: :offline_hand })
  game.instance_variable_set(:@tooltip, { id: 'alpha', key: 'battle:9:9' })
  game.tooltip_appearance_sound
  assert.equal! 5, game.instance_variable_get(:@tip_sounds).length
  game.instance_variable_set(:@drag, nil)
  game.instance_variable_set(:@transition, { to: :map })
  game.tooltip_appearance_sound
  assert.equal! 5, game.instance_variable_get(:@tip_sounds).length
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@tooltip, { id: 'alpha', key: 'battle:9:9' })
  game.tooltip_appearance_sound
  assert.equal! 6, game.instance_variable_get(:@tip_sounds).length
end

def test_online_enemy_render_uses_mirrored_lane_for_each_viewer args, assert
  game = new_game
  game.tick args
  def game.battle_table(*args); end
  def game.enemy_card(*args); (@seen_enemy ||= []) << args; end
  def game.card(*args); end
  def game.render_online_animation(view); end
  def game.finish_card_drag; end
  unit = { 'id' => 'alpha', 'hp' => 3, 'max_hp' => 3 }
  [0, 1].each do |viewer|
    view = { 'status' => 'playing', 'player' => viewer, 'turn' => 1 - viewer,
      'me' => { 'hp' => 9, 'energy' => 2, 'deck' => [], 'hand' => [], 'discard' => [], 'board' => [nil, nil, nil, nil, nil, nil] },
      'enemy' => { 'hp' => 9, 'energy' => 2, 'hand_count' => 0, 'deck_count' => 0, 'board' => [unit, nil, nil, nil, nil, nil] } }
    game.instance_variable_set(:@seen_enemy, [])
    game.instance_variable_set(:@net_view, view)
    game.instance_variable_set(:@net_visual, view)
    game.instance_variable_set(:@screen, :online_battle)
    game.online_battle_screen
    calls = game.instance_variable_get(:@seen_enemy)
    assert.equal! 1, calls.length
    assert.equal! viewer == 0 ? 468 : 726, calls[0][0]
    assert.equal! Main::ENEMY_ROW_Y, calls[0][1]
  end
end

def test_battle_phase_finish_prompts_both_decks_and_blocks_play args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@phase_draw_choice, true)
  game.instance_variable_set(:@draw, [{ id: 'snake' }])
  assert.equal! 2, game.battle_phase_index
  game.instance_variable_set(:@selected, 0)
  hand = game.instance_variable_get(:@hand).length
  game.play_card(0)
  assert.equal! hand, game.instance_variable_get(:@hand).length
  args.inputs.mouse.x = 10
  args.inputs.mouse.y = 10
  args.outputs[:nest_scene].primitives.clear
  game.render_phase_deck_prompt
  frames = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('card_slots/frames/available_') }
  assert.equal! 2, frames.length
  args.inputs.mouse.x = Main::SIDE_PILE_X + 5
  args.inputs.mouse.y = Main::PLAYER_HAND_Y + 5
  args.outputs[:nest_scene].primitives.clear
  game.render_phase_deck_prompt
  assert.equal! 0, args.outputs[:nest_scene].primitives.length
  assert.true! game.end_turn(:side)
  queue = game.instance_variable_get(:@animation_queue)
  assert.true! queue[0][:turn_draw]
  assert.true! queue.any? { |e| e[:type] == :phase_burn && e[:owner] == :player }
end

def test_battle_phase_labels_and_burn_sequences args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@animation, { type: :attack, side: :enemy })
  assert.equal! 8, game.battle_phase_index
  game.instance_variable_set(:@animation, { type: :phase_burn, owner: :player, elapsed: 1 })
  assert.equal! 4, game.battle_phase_index
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@language, 'ru')
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.include?('Розыгрыш карт')
  assert.true! texts.include?('ХОД ВРАГА')
  view = { 'turn' => 1, 'player' => 0 }
  assert.equal! 6, game.battle_phase_index(true, view)
  game.instance_variable_set(:@net_animation, { type: :deal, owner: :enemy, source: :side })
  assert.equal! 7, game.battle_phase_index(true, view)
  game.instance_variable_set(:@net_animation, { type: :phase_burn, owner: :enemy })
  assert.equal! 9, game.battle_phase_index(true, view)
end

def test_enemy_phase_survives_the_animation_queue_gaps args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@animation, { type: :attack, side: :enemy })
  assert.equal! 8, game.battle_phase_index
  # A gap between two queued steps keeps the enemy step, not the player's. The
  # rules already know whose attack the wounds belong to.
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@phase_attack_enemy, true)
  game.instance_variable_set(:@animation_queue, [{ type: :wound, side: :enemy, duration: 1 }])
  assert.equal! 8, game.battle_phase_index
  game.instance_variable_set(:@animation, { type: :dice, owner: :enemy })
  game.instance_variable_set(:@animation_queue, [])
  assert.equal! 6, game.battle_phase_index
  game.instance_variable_set(:@animation, nil)
  assert.equal! 1, game.battle_phase_index
  # The same hold works for the online journal.
  game.instance_variable_set(:@net_animation, { type: :strike, owner: :enemy })
  view = { 'turn' => 1, 'player' => 0 }
  assert.equal! 8, game.battle_phase_index(true, view)
  game.instance_variable_set(:@net_animation, nil)
  game.instance_variable_set(:@net_steps, [{ type: :wound, owner: :enemy, duration: 1 }])
  assert.equal! 8, game.battle_phase_index(true, view)
end

def test_draw_phase_hand_drag_blinks_the_deck_slot_red args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@phase_draw_choice, true)
  game.instance_variable_set(:@draw, [{ id: 'snake' }])
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@hand, [{ id: 'creep' }, { id: 'alpha' }])
  hx = game.hand_card_x(0, 2) + 40
  args.inputs.mouse.x = hx
  args.inputs.mouse.y = Main::PLAYER_HAND_Y + 40
  args.inputs.mouse.down = TestClick.new(hx, Main::PLAYER_HAND_Y + 40)
  game.draw_deny_check
  args.inputs.mouse.down = nil
  assert.true! !!game.instance_variable_get(:@draw_deny_at)
  # Exactly four plain flashes inside the window, nothing after it.
  flashes = (0...(SnakeNestBattlePhases::DRAW_DENY_BLINKS * 2)).count do |step|
    game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - step * SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS)
    game.draw_deny_flash?
  end
  assert.equal! SnakeNestBattlePhases::DRAW_DENY_BLINKS, flashes
  game.instance_variable_set(:@draw_deny_at,
    Kernel.tick_count - 2 * SnakeNestBattlePhases::DRAW_DENY_BLINKS * SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS)
  assert.equal! false, game.draw_deny_flash?
  # The player build hands out tick_count as a Float: 4.5 ticks in, the flash
  # is on; a Float must not reach even? and stop the frame.
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - 4.5)
  assert.equal! true, game.draw_deny_flash?
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count - (4.5 + SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS))
  assert.equal! false, game.draw_deny_flash?
  # The slot frame and its caption turn red while the flash is on.
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@draw_deny_at, Kernel.tick_count)
  game.render_phase_deck_prompt
  prims = args.outputs[:nest_scene].primitives
  assert.true! prims.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('frames/unavailable_') }
  assert.true! prims.any? { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') && p[:r] == 255 }
  # A click that is not on the hand leaves the slot alone.
  game.instance_variable_set(:@draw_deny_at, nil)
  args.inputs.mouse.down = TestClick.new(5, 700)
  game.draw_deny_check
  args.inputs.mouse.down = nil
  game.draw_deny_check
  assert.equal! nil, game.instance_variable_get(:@draw_deny_at)
  # The online hand row feeds its own list into the same check.
  game.instance_variable_set(:@screen, :online_battle)
  ox = game.hand_card_x(0, 2) + 40
  args.inputs.mouse.down = TestClick.new(ox, Main::PLAYER_HAND_Y + 40)
  game.draw_deny_check(['snake', 'alpha'])
  args.inputs.mouse.down = nil
  assert.true! !!game.instance_variable_get(:@draw_deny_at)
end

def test_offline_duel_names_the_opponent_snake_nest args, assert
  game = new_game
  game.tick args
  assert.equal! 'Snake Nest', Main::ENEMY_NAME
  args.outputs[:nest_scene].primitives.clear
  game.battle_blueprint_captions(Main::ENEMY_NAME, 0, 0)
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.any? { |text| text.is_a?(String) && text.downcase == 'snake nest' }
end

def test_online_finish_phase_is_taken_from_journal_for_both_players args, assert
  game = new_game
  game.tick args
  me = { 'turn' => 0, 'player' => 0, 'draw_phase' => true }
  enemy = { 'turn' => 0, 'player' => 1, 'draw_phase' => true }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_visual, me)
  assert.true! game.phase_draw_choice?
  assert.equal! 2, game.battle_phase_index(true, me)
  game.instance_variable_set(:@net_visual, enemy)
  assert.equal! false, game.phase_draw_choice?
  assert.equal! 7, game.battle_phase_index(true, enemy)
  game.instance_variable_set(:@net_animation, { type: :phase_begin, owner: :enemy })
  assert.equal! 5, game.battle_phase_index(true, enemy)
end

def test_online_finish_button_sends_phase_action args, assert
  game = new_game
  game.tick args
  def game.online_send(op, *rest); @phase_test_sent = op; end
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@net_visual, { 'turn' => 0, 'player' => 0, 'draw_phase' => false })
  game.instance_variable_set(:@net_history_due, false)
  game.instance_variable_set(:@net_request, nil)
  game.instance_variable_set(:@net_animation, nil)
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@click, TestClick.new(348, 320))
  game.render_battle_phases(true, game.instance_variable_get(:@net_visual))
  assert.equal! 'finish_play', game.instance_variable_get(:@phase_test_sent)
end

def test_ambient_volume_is_independent_and_saved args, assert
  game = new_game
  game.tick args
  # The channel check runs at a fixed master so it does not pin the defaults.
  game.instance_variable_set(:@master_volume, 100)
  game.update_audio_background
  assert.equal! 0.01, args.audio[:theme][:gain], 'ambience opens at one percent'
  original_music = args.audio[:music][:gain]
  game.change_volume(:ambient, 35)
  assert.equal! 0.36, args.audio[:theme][:gain]
  assert.equal! original_music, args.audio[:music][:gain]
  game.change_volume(:music, 10)
  assert.equal! 0.36, args.audio[:theme][:gain]
  assert.equal! 0.35, args.audio[:music][:gain]
  game.change_volume(:effects, -50)
  assert.equal! 0.36, args.audio[:theme][:gain]
  saved = DR.parse_json(game.progress_snapshot_json)
  assert.equal! 36, game.progress_validate_snapshot(saved)[:ambient_volume]
  game.instance_variable_set(:@ambient_volume, 99)
  game.progress_defaults
  assert.equal! 1, game.instance_variable_get(:@ambient_volume)
  game.change_volume(:ambient, -1000)
  assert.equal! 0, game.instance_variable_get(:@ambient_volume)
  game.change_volume(:ambient, 1000)
  assert.equal! 100, game.instance_variable_get(:@ambient_volume)
end

def test_legacy_audio_progress_uses_old_music_for_ambient args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@master_volume, 100)
  game.instance_variable_set(:@music_volume, 70)
  data = game.progress_decode_value(DR.parse_json(game.progress_snapshot_json)['snapshot'])
  data.delete(:ambient_volume)
  legacy = { 'format' => 1, 'snapshot' => DR.parse_json(game.progress_encode_value(data)) }
  game.progress_cloud_reset
  game.progress_cloud_response(:load, { 'revision' => 0, 'state' => legacy })
  assert.equal! true, game.progress_apply_loaded
  assert.equal! 70, game.instance_variable_get(:@ambient_volume)
  game.update_audio_background
  assert.equal! 0.7, args.audio[:theme][:gain]
  game.instance_variable_set(:@ambient_volume, 101)
  rejected = false
  begin
    game.progress_validate_snapshot(DR.parse_json(game.progress_snapshot_json))
  rescue
    rejected = true
  end
  assert.true! rejected
end

def test_hacker_voucher_email_button_requires_address_shape args, assert
  game = new_game
  game.tick args
  def game.playtime_total; 420; end
  def game.account_send(action, value = nil); (@voucher_submits ||= []) << [action, value]; end
  def game.auth_submit_button(x, y, w, h, text, enabled, target = :nest_auth_text)
    @voucher_enabled = enabled
    enabled && hit?(x, y, w, h)
  end
  game.instance_variable_set(:@account_id, 'test')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_focus, :email)
  fields = game.instance_variable_get(:@account_fields)
  ['', 'a', 'a@', '@b.c', 'a@b', 'a@b.', 'a@.c', 'a@@b.c', 'a b@c.d'].each do |invalid|
    fields[:email] = invalid
    game.instance_variable_set(:@click, TestClick.new(Main::REMINDER_X + 130, Main::REMINDER_Y + 20))
    args.inputs.keyboard.key_down.enter = true
    game.password_reminder
    assert.equal! false, game.instance_variable_get(:@voucher_enabled), invalid
    assert.equal! nil, game.instance_variable_get(:@voucher_submits), invalid
    args.inputs.keyboard.clear
  end
  fields[:email] = 'a@b.c'
  game.instance_variable_set(:@click, TestClick.new(Main::REMINDER_X + 130, Main::REMINDER_Y + 20))
  game.password_reminder
  assert.equal! true, game.instance_variable_get(:@voucher_enabled)
  assert.equal! [[:link_email, 'a@b.c']], game.instance_variable_get(:@voucher_submits)
  game.instance_variable_set(:@voucher_submits, nil)
  game.instance_variable_set(:@click, nil)
  args.inputs.keyboard.key_down.enter = true
  game.password_reminder
  assert.equal! [[:link_email, 'a@b.c']], game.instance_variable_get(:@voucher_submits)
  args.inputs.keyboard.clear
  game.instance_variable_set(:@account_request, {})
  game.password_reminder
  assert.equal! false, game.instance_variable_get(:@voucher_enabled)
end

def test_enemy_card_backs_and_finish_use_resource_frames args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.card_back(200, 300, Main::CARD_W, Main::CARD_H, true)
  back = args.outputs[:nest_scene].primitives[-1]
  assert.equal! [202, 306, 180], [back[:x], back[:y], back[:angle]]
  game.card_back(200, 300, Main::CARD_W, Main::CARD_H, false)
  back = args.outputs[:nest_scene].primitives[-1]
  assert.equal! [200, 300, 0], [back[:x], back[:y], back[:angle]]
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  finish = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/finish_frame.png') }
  assert.true! !!finish
  assert.equal! [78, 20], [finish[:w], finish[:h]]
end

def test_two_plate_phase_flights_are_sequential_over_1800ms args, assert
  game = new_game
  game.tick args
  assert.equal! 108, SnakeNestBattlePhases::PLATE_PHASE_TICKS
  assert.equal! 54, SnakeNestBattlePhases::PLATE_FLIGHT_TICKS
  [:player, :enemy].each do |owner|
    event = { type: owner == :enemy ? :enemy_begin : :phase_begin, elapsed: 0, duration: 108 }
    game.instance_variable_set(:@animation, event)
    enemy = owner == :enemy
    dest = game.battle_scale_destination(enemy, 0)
    [0, 27, 53, 54, 81, 107].each do |elapsed|
      event[:elapsed] = elapsed
      expected = elapsed < 54 ? 0 : 1
      assert.equal! expected, game.phase_visible_energy(2, enemy, false)
      assert.equal! 2, game.phase_visible_energy(2, !enemy, false)
      args.outputs[:nest_scene].primitives.clear
      game.render_phase_plate_flight(false)
      sprites = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('scale_token.png') }
      assert.equal! 1, sprites.length
      assert.equal!(-30, sprites[0][:x]) if elapsed == 0 || elapsed == 54
      assert.true! sprites[0][:y] > dest[1] if elapsed == 27 || elapsed == 81
    end
  end
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :new_turn, duration: 108 }])
  assert.equal! 0, game.phase_visible_energy(2, false, false)
  game.instance_variable_set(:@net_animation, { type: :phase_begin, owner: :enemy, elapsed: 54, duration: 108 })
  assert.equal! 1, game.phase_visible_energy(2, true, true)
  assert.equal! 2, game.phase_visible_energy(2, false, true)
end

def test_plate_phase_duration_and_online_initial_sequence args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  queue = game.instance_variable_get(:@animation_queue)
  # Nothing on the table yet: the deal and the dice of the roll come first, and
  # only the winner puts the two scales of the first turn down.
  assert.equal! :deal_all, queue[0][:type]
  assert.equal! SnakeNestBattleOpening::OPENING_DEAL_TICKS, queue[0][:duration]
  assert.equal! :toss, queue[1][:type]
  assert.equal! SnakeNestBattleOpening::TOSS_TICKS, queue[1][:duration]
  guard = 0
  while guard < 2000
    anim = game.instance_variable_get(:@animation)
    break if anim && anim[:type] == :phase_begin
    game.update_battle_animation
    guard += 1
  end
  assert.equal! 108, game.instance_variable_get(:@animation)[:duration]
  assert.equal! 0, game.phase_visible_energy(2, false, false)
  guard = 0
  while guard < 200 && game.phase_visible_energy(2, false, false) < 1
    game.update_battle_animation
    guard += 1
  end
  assert.equal! 1, game.phase_visible_energy(2, false, false)
  guard = 0
  while guard < 200 && game.phase_visible_energy(2, false, false) < 2
    game.update_battle_animation
    guard += 1
  end
  assert.equal! 2, game.phase_visible_energy(2, false, false)
  view = { 'status' => 'playing', 'player' => 0, 'turn' => 0,
    'me' => { 'hand' => ['snake'], 'deck' => [], 'energy' => 2 },
    'enemy' => { 'hand_count' => 1, 'deck_count' => 0, 'energy' => 2 } }
  game.instance_variable_set(:@net_steps, [])
  game.prepare_online_event({ 'before' => nil, 'after' => view })
  steps = game.instance_variable_get(:@net_steps)
  assert.equal! :phase_begin, steps[0][:type]
  assert.equal! 108, steps[0][:duration]
  assert.equal! :deal, steps[1][:type]
end

def test_draw_phase_prompts_only_nonempty_main_deck args, assert
  game = new_game
  game.tick args
  args.inputs.mouse.x = 10
  args.inputs.mouse.y = 10
  [:battle, :online_battle].each do |screen|
    game.instance_variable_set(:@screen, screen)
    [[], ['snake']].each do |deck|
      if screen == :battle
        game.instance_variable_set(:@draw, deck)
      else
        game.instance_variable_set(:@net_visual, { 'me' => { 'deck' => deck } })
      end
      args.outputs[:nest_scene].primitives.clear
      game.render_phase_deck_prompt
      primitives = args.outputs[:nest_scene].primitives
      frames = primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('card_slots/frames/available_') }
      assert.equal! deck.empty? ? [Main::SIDE_PILE_X] : [Main::SIDE_PILE_X, Main::LEFT_PILE_X], frames.map { |p| p[:x] }
      draw_labels = primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] == 'DRAW' }
      assert.equal! deck.empty? ? 1 : 2, draw_labels.length
    end
  end
  args.inputs.mouse.x = Main::LEFT_PILE_X + 5
  args.inputs.mouse.y = Main::PLAYER_HAND_Y + 5
  args.outputs[:nest_scene].primitives.clear
  game.render_phase_deck_prompt
  assert.equal! 0, args.outputs[:nest_scene].primitives.length
end

def test_draw_prompts_hide_during_deck_drag_and_return_on_cancel args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@transition, nil)
  mouse = args.inputs.mouse
  [[:battle, :offline_main_deck], [:battle, :offline_side_deck], [:online_battle, :online_main_deck], [:online_battle, :online_side_deck]].each do |screen, kind|
    game.instance_variable_set(:@screen, screen)
    game.instance_variable_set(:@phase_draw_choice, true)
    game.instance_variable_set(:@draw, [{ id: 'snake' }])
    game.instance_variable_set(:@net_visual, { 'status' => 'playing', 'player' => 0, 'turn' => 0, 'draw_phase' => true, 'me' => { 'deck' => ['snake'] } })
    game.instance_variable_set(:@net_view, game.instance_variable_get(:@net_visual))
    game.instance_variable_set(:@drag, { kind: kind, x: 252, y: Main::PLAYER_HAND_Y, dx: 0, dy: 0, start_x: 260, start_y: 80 })
    mouse.x = 100
    mouse.y = 400
    args.outputs[:nest_scene].primitives.clear
    game.render_phase_deck_prompt
    assert.equal! 0, args.outputs[:nest_scene].primitives.length
    mouse.buttons.left.up = TestClick.new(100, 400)
    game.finish_card_drag
    assert.equal! nil, game.instance_variable_get(:@drag)
    assert.true! !!game.instance_variable_get(:@return_drag)
    assert.true! game.phase_draw_choice?
    args.outputs[:nest_scene].primitives.clear
    game.render_phase_deck_prompt
    frames = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('card_slots/frames/available_') }
    assert.equal! [Main::SIDE_PILE_X, Main::LEFT_PILE_X], frames.map { |p| p[:x] }
    mouse.x = Main::SIDE_PILE_X + 5
    mouse.y = Main::PLAYER_HAND_Y + 5
    args.outputs[:nest_scene].primitives.clear
    game.render_phase_deck_prompt
    assert.equal! 0, args.outputs[:nest_scene].primitives.length
    mouse.buttons.left.up = nil
    game.instance_variable_set(:@return_drag, nil)
  end
end

def test_burn_phase_follows_fire_gif_timeline_and_layers args, assert
  game = new_game
  game.tick args
  mod = SnakeNestBattlePhases
  assert.equal! 60, mod::BURN_FIRE_TICKS
  assert.equal! 84, mod::BURN_PHASE_TICKS
  assert.equal! 0.0, game.burn_darkness(0)
  assert.equal! 0.5, game.burn_darkness(3)
  assert.equal! 1.0, game.burn_darkness(6)
  assert.equal! 1.0, game.burn_darkness(78)
  assert.equal! 0.5, game.burn_darkness(81)
  assert.equal! 0.0, game.burn_darkness(84)
  assert.equal! nil, game.burn_fire_frame(11)
  assert.equal! 0, game.burn_fire_frame(12)
  assert.equal! 0, game.burn_fire_frame(17)
  assert.equal! 1, game.burn_fire_frame(18)
  assert.equal! 9, game.burn_fire_frame(71)
  assert.equal! nil, game.burn_fire_frame(72)
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@enemy_energy, 1)
  [:player, :enemy].each do |owner|
    game.instance_variable_set(:@animation, { type: :phase_burn, owner: owner, elapsed: 12, duration: 84 })
    args.outputs[:nest_scene].primitives.clear
    game.render_burn_effect(false, nil)
    parts = args.outputs[:nest_scene].primitives
    assert.true! parts[0][:path].to_s.end_with?(owner == :enemy ? 'burn_mask_enemy.png' : 'burn_mask_player.png')
    assert.equal! 255, parts[0][:a]
    assert.equal! owner == :enemy ? 1 : 2, parts.length - 1
    assert.true! parts[1][:path].to_s.end_with?('/fire/00.png')
    assert.equal! owner == :enemy ? 568 : 28, parts[1][:y]
    game.instance_variable_get(:@animation)[:elapsed] = 72
    args.outputs[:nest_scene].primitives.clear
    game.render_burn_effect(false, nil)
    assert.equal! 1, args.outputs[:nest_scene].primitives.length
  end
  view = { 'me' => { 'energy' => 2 }, 'enemy' => { 'energy' => 1 } }
  game.instance_variable_set(:@net_animation, { type: :phase_burn, owner: :enemy, elapsed: 18 })
  args.outputs[:nest_scene].primitives.clear
  game.render_burn_effect(true, view)
  assert.true! args.outputs[:nest_scene].primitives[1][:path].to_s.end_with?('/fire/01.png')
end

def test_dice_sound_starts_150ms_after_roll_begins args, assert
  game = new_game
  game.tick args
  def game.play_sound(name); (@sound_test ||= []) << name; end
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :dice, owner: :player, lane: 0, elapsed: 0, duration: Main::D6_TOTAL_TICKS })
  38.times { game.update_battle_animation }
  assert.equal! nil, game.instance_variable_get(:@sound_test)
  game.update_battle_animation
  assert.equal! ['on_die_rolling_animation_started'], game.instance_variable_get(:@sound_test)
  game.instance_variable_set(:@sound_test, nil)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_animation, { type: :dice, owner: :me, lane: 0, elapsed: 0, duration: Main::D6_TOTAL_TICKS })
  38.times { game.update_online_animation }
  assert.equal! nil, game.instance_variable_get(:@sound_test)
  game.update_online_animation
  assert.equal! ['on_die_rolling_animation_started'], game.instance_variable_get(:@sound_test)
end

def test_restored_burn_uses_gif_duration args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@net_visual, { 'me' => { 'energy' => 2 } })
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :phase_burn, owner: :player, elapsed: 29, duration: 30 })
  game.update_battle_animation
  assert.equal! 84, game.instance_variable_get(:@animation)[:duration]
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_animation, { type: :phase_burn, owner: :me, elapsed: 29, duration: 30 })
  game.update_online_animation
  assert.equal! 84, game.instance_variable_get(:@net_animation)[:duration]
end

def test_scale_audio_arrival_and_fire_timing args, assert
  game = new_game
  game.tick args
  def game.play_sound(name); (@scale_sounds ||= []) << name; end
  [:phase_begin, :enemy_begin, :new_turn].each do |type|
    game.instance_variable_set(:@scale_sounds, [])
    (1..108).each { |t| game.phase_sound({ type: type, elapsed: t, duration: 108 }, false) }
    assert.equal! ['sfx_on_scale_token_placed', 'sfx_on_scale_token_placed'], game.instance_variable_get(:@scale_sounds)
  end
  [:me, :enemy].each do |owner|
    game.instance_variable_set(:@scale_sounds, [])
    (1..108).each { |t| game.phase_sound({ type: :phase_begin, owner: owner, elapsed: t, duration: 108 }, true) }
    assert.equal! 2, game.instance_variable_get(:@scale_sounds).length
    (1..30).each { |t| game.phase_sound({ type: :plate, owner: owner, elapsed: t, duration: 30 }, true) }
    assert.equal! 3, game.instance_variable_get(:@scale_sounds).length
    (1..84).each { |t| game.phase_sound({ type: :phase_burn, owner: owner, elapsed: t, duration: 84 }, true) }
    assert.equal! 'sfx_scale_token_is_burning', game.instance_variable_get(:@scale_sounds)[3]
    assert.equal! 4, game.instance_variable_get(:@scale_sounds).length
  end
end

def test_transition_populates_scene_each_tick_including_final_frame args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_password)
  game.instance_variable_set(:@in_tick, true)
  game.switch_screen(:menu)
  game.instance_variable_set(:@in_tick, false)
  45.times do |i|
    args.outputs[:nest_scene].primitives.clear
    args.outputs.primitives.clear
    game.tick args
    assert.true! !args.outputs[:nest_scene].primitives.empty?, "transition frame #{i + 1} must populate render target"
    assert.true! args.outputs.primitives.any? { |p| p.is_a?(Hash) && p[:path] == :nest_scene }
  end
  assert.equal! :menu, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@transition)
end

def test_async_login_progress_fades_to_menu args, assert
  game = new_game
  game.tick args
  def game.progress_cache_read; nil; end
  def game.progress_cache_write(*args); end
  game.instance_variable_set(:@screen, :account_loading)
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@progress_enter_menu, true)
  game.instance_variable_set(:@progress_loaded_state, nil)
  assert.true! game.progress_apply_loaded
  assert.equal! :account_loading, game.instance_variable_get(:@screen)
  assert.equal! :menu, game.instance_variable_get(:@transition)[:to]
  assert.equal! 0, game.transition_alpha
  30.times { game.advance_transition }
  assert.equal! :menu, game.instance_variable_get(:@screen)
  assert.equal! 255, game.transition_alpha
  game.instance_variable_set(:@in_tick, false)
end

def test_old_saved_plate_flights_keep_progress_and_new_timing args, assert
  game = new_game
  game.tick args
  [:phase_begin, :enemy_begin, :new_turn].each do |type|
    event = { type: type, duration: 54, elapsed: 27 }
    game.normalize_plate_phase(event, false)
    assert.equal! [108, 54], [event[:duration], event[:elapsed]]
    game.normalize_plate_phase(event, false)
    assert.equal! [108, 54], [event[:duration], event[:elapsed]]
  end
  [:me, :enemy].each do |owner|
    event = { type: :phase_begin, owner: owner, duration: 54, elapsed: 13 }
    game.normalize_plate_phase(event, true)
    assert.equal! [108, 26], [event[:duration], event[:elapsed]]
  end
end

def test_card_health_label_never_changes_and_damage_tokens_follow_card args, assert
  game = new_game
  game.tick args
  [nil, 5, 2].each do |hp|
    args.outputs[:nest_card_0].primitives.clear
    game.instance_variable_set(:@card_index, 0)
    unit = hp ? { id: 'alpha', hp: hp, max_hp: 5, dice_rolls: [5] } : nil
    game.card(100, 100, 'alpha', false, false, 86, 134, hp, false, nil, unit)
    p = args.outputs[:nest_card_0].primitives
    hp_glyphs = p.select { |v| v.is_a?(Hash) && v[:path] == 'sprites/nest/fonts/dinowyde_wip.png' && v[:y] == 3 && v[:x] >= 25 }
    assert.equal! ['D', '6'].map { |c| game.card_glyph_position(c)[0] }, hp_glyphs.map { |v| v[:source_x] }
    wounds = p.select { |v| v.is_a?(Hash) && v[:path].to_s.end_with?('wound_token.png') }
    assert.equal! (hp ? 5 - hp : 0), wounds.length
  end
  args.outputs[:nest_card_0].primitives.clear
  game.instance_variable_set(:@card_index, 0)
  game.enemy_card(100, 100, 'snake', false, false, 86, 134, 2, false, nil, { 'id' => 'snake', 'hp' => 2, 'max_hp' => 4 })
  assert.equal! 2, args.outputs[:nest_card_0].primitives.count { |v| v.is_a?(Hash) && v[:path].to_s.end_with?('wound_token.png') }
  assert.equal! 180, args.outputs[:nest_scene].primitives[-1][:angle]
end

def test_last_main_card_disappears_from_stack_while_dragged_and_returned args, assert
  game = new_game
  game.tick args
  [:offline_main_deck, :online_main_deck].each do |kind|
    online = kind == :online_main_deck
    game.instance_variable_set(:@net_animation, nil)
    game.instance_variable_set(:@screen, online ? :online_battle : :battle)
    game.instance_variable_set(:@drag, { kind: kind, index: 0 })
    assert.equal! 0, game.visible_main_deck_count(1, online)
    assert.equal! 1, game.visible_main_deck_count(2, online)
    game.instance_variable_set(:@return_drag, game.instance_variable_get(:@drag))
    game.instance_variable_set(:@drag, nil)
    assert.equal! 0, game.visible_main_deck_count(1, online)
    game.instance_variable_set(:@return_drag, nil)
    assert.equal! 1, game.visible_main_deck_count(1, online)
  end
  game.instance_variable_set(:@net_animation, { type: :deal, owner: :me, source: :main })
  assert.equal! 0, game.visible_main_deck_count(1, true)
  assert.equal! 1, game.visible_main_deck_count(1, true, true)
end

def test_main_deck_flip_has_stable_prewarmed_target args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@animation, nil)
  args.outputs[:nest_card_draw_preview].primitives.clear
  game.warm_main_deck_card({ id: 'alpha' })
  assert.true! args.outputs[:nest_card_draw_preview].primitives.any? { |v| v.is_a?(Hash) && v[:path] == 'sprites/nest/resources_01ed866/card/card_frame.png' }
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@hand, [])
  game.instance_variable_set(:@animation, { type: :draw, source: :main, id: 'alpha', entry: { id: 'alpha' }, elapsed: 1, duration: 30 })
  game.render_battle_animation
  assert.true! args.outputs[:nest_scene].primitives.any? { |v| v.is_a?(Hash) && v[:path] == :nest_card_draw_preview }
end

def test_empty_burn_keeps_its_phase_row_and_is_marked_skipped args, assert
  game = new_game
  game.tick args
  def game.play_sound(name); (@burn_test_sounds ||= []) << name; end
  # The row is not jumped over any more: the burn becomes the current phase,
  # flagged, and only the caption timing is left of it.
  [:player, :enemy].each do |owner|
    game.instance_variable_set(:@energy, owner == :player ? 0 : 2)
    game.instance_variable_set(:@enemy_energy, owner == :enemy ? 0 : 2)
    game.instance_variable_set(:@animation, nil)
    game.instance_variable_set(:@animation_queue, [{ type: :phase_burn, owner: owner, duration: 84 }, { type: :phase_begin, duration: 108 }])
    game.update_battle_animation
    burn = game.instance_variable_get(:@animation)
    assert.equal! :phase_burn, burn[:type]
    assert.equal! true, burn[:skipped]
    assert.equal! SnakeNestBattlePhases::PHASE_SKIP_TICKS, burn[:duration]
    assert.equal! 1, burn[:elapsed]
    assert.equal! 4, game.battle_phase_index if owner == :player
    assert.equal! 9, game.battle_phase_index if owner == :enemy
    # Nothing burns: no mask and no fire, and no burn sound.
    args.outputs[:nest_scene].primitives.clear
    game.render_burn_effect(false, nil)
    assert.equal! 0, args.outputs[:nest_scene].primitives.length
  end
  [:me, :enemy].each do |owner|
    game.instance_variable_set(:@net_visual, { 'me' => { 'energy' => owner == :me ? 0 : 2 }, 'enemy' => { 'energy' => owner == :enemy ? 0 : 2 } })
    game.instance_variable_set(:@net_events, [])
    game.instance_variable_set(:@net_animation, nil)
    game.instance_variable_set(:@net_steps, [{ type: :phase_burn, owner: owner, duration: 84 }, { type: :phase_begin, owner: owner, duration: 108 }])
    game.update_online_animation
    step = game.instance_variable_get(:@net_animation)
    assert.equal! :phase_burn, step[:type]
    assert.equal! true, step[:skipped]
    assert.equal! SnakeNestBattlePhases::PHASE_SKIP_TICKS, step[:duration]
  end
  assert.equal! nil, game.instance_variable_get(:@burn_test_sounds)
  # A burn with plates on the table keeps the whole phase.
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :phase_burn, owner: :player, duration: 84 }])
  game.update_battle_animation
  burn = game.instance_variable_get(:@animation)
  assert.equal! nil, burn[:skipped]
  assert.equal! 84, burn[:duration]
  # The skipped burn ends on its own and the queue moves on to the next phase.
  game.instance_variable_set(:@energy, 0)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@phase_anim, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :phase_burn, owner: :player, duration: 84 }, { type: :phase_begin, duration: 108 }])
  SnakeNestBattlePhases::PHASE_SKIP_TICKS.times { game.update_battle_animation }
  assert.equal! nil, game.instance_variable_get(:@animation)
  game.update_battle_animation
  nxt = game.instance_variable_get(:@animation)
  assert.equal! :phase_begin, nxt[:type]
  # The skipped burn ends by itself exactly when the caption has gone away.
  assert.equal! SnakeNestBattlePhases::PHASE_SKIP_TICKS, SnakeNestBattlePhases::PHASE_SKIP_FADE_TICKS * 2 + SnakeNestBattlePhases::PHASE_SKIP_HOLD_TICKS
end

def test_skipped_burn_shows_its_caption_on_the_phase_row args, assert
  [
    ['en', 'Scales burn', 'skipped'],
    ['ru', 'Сгорание пластин', 'пропускается']
  ].each do |language, name, word|
    game = new_game
    game.tick args
    game.instance_variable_set(:@language, language)
    game.instance_variable_set(:@screen, :battle)
    # Both rows say "Scales burn", so the row is found by its own y.
    [:player, :enemy].each do |owner|
      row = owner == :player ? 9 : 4
      row_top = 464 - row * 22 + 7 - 21
      game.instance_variable_set(:@phase_anim, nil)
      game.instance_variable_set(:@animation, { type: :phase_burn, owner: owner, skipped: true, elapsed: 20, duration: SnakeNestBattlePhases::PHASE_SKIP_TICKS })
      args.outputs[:nest_scene].primitives.clear
      game.render_battle_phases
      prims = args.outputs[:nest_scene].primitives
      row_text = prims.find { |p| p.is_a?(Hash) && p[:semantic_text] == name && p[:y] == row_top }
      assert.true! row_text, "phase row #{row} is not drawn"
      caption = prims.find { |p| p.is_a?(Hash) && p[:semantic_text] == word }
      assert.true! caption, "#{word} is missing on row #{row}"
      # Same row as the phase name, to the right of it, and never over the name.
      assert.equal! row_top, caption[:y]
      assert.equal! 188 + game.editor_chars(name).length * 12 + 12, caption[:x]
      assert.true! caption[:x] > row_text[:x] + game.editor_chars(name).length * 12
      # In the hold it is fully lit; it is the ink colour that carries the fade.
      assert.equal! [0, 220, 220], [caption[:r], caption[:g], caption[:b]]
      # The first frame has no caption at all, and the tail of the skip is dim.
      game.instance_variable_get(:@animation)[:elapsed] = 0
      args.outputs[:nest_scene].primitives.clear
      game.render_battle_phases
      assert.equal! nil, args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:semantic_text] == word }
      game.instance_variable_get(:@animation)[:elapsed] = SnakeNestBattlePhases::PHASE_SKIP_TICKS - 1
      args.outputs[:nest_scene].primitives.clear
      game.render_battle_phases
      tail = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:semantic_text] == word }
      assert.true! tail && tail[:g] < 40
      # A burn with plates on the table is not skipped, so there is no caption.
      game.instance_variable_set(:@animation, { type: :phase_burn, owner: :player, elapsed: 20, duration: 84 })
      args.outputs[:nest_scene].primitives.clear
      game.render_battle_phases
      assert.equal! nil, args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:semantic_text] == word }
    end
  end
end

def test_phase_transition_beat_is_twice_as_slow args, assert
  mod = SnakeNestBattlePhases
  # The blueprint timing, doubled: no step of the beat may keep the old speed.
  assert.equal! 12, mod::PHASE_DIM_IN_TICKS
  assert.equal! 14, mod::PHASE_DELAY_TICKS
  assert.equal! 36, mod::PHASE_SLIDE_TICKS
  assert.equal! 12, mod::PHASE_SLIDE_LINE_TICKS
  assert.equal! 72, mod::PHASE_SLIDE_MAX_TICKS
  assert.equal! 32, mod::PHASE_SETTLE_TICKS
  assert.equal! 12, mod::PHASE_DIM_OUT_TICKS
  game = new_game
  game.tick args
  assert.equal! 82, game.phase_beat_ticks({ span: 36 })
  assert.equal! 36, game.phase_slide_span(1)
  assert.equal! 72, game.phase_slide_span(9)
  # The highlight waits out the doubled pause, then travels the doubled slide.
  game.instance_variable_set(:@phase_anim, nil)
  game.phase_highlight(0)
  position, = game.phase_highlight(6)
  assert.equal! 0.0, position
  9.times { position, = game.phase_highlight(6) }
  assert.equal! 0.0, position
  40.times { position, = game.phase_highlight(6) }
  assert.true! position > 0.0 && position < 6.0
  40.times { position, = game.phase_highlight(6) }
  assert.equal! 6.0, position
end

def test_tutorial_run_starts_directly_in_the_lesson args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  key = ->(card) { card.is_a?(Hash) ? card[:id] : card }
  assert.equal! :tutorial, game.instance_variable_get(:@run_difficulty)
  assert.equal! :battle, game.instance_variable_get(:@screen)
  assert.equal! [{ id: 'alpha', foil: false }], game.instance_variable_get(:@run_deck)
  assert.equal! %w[snake snake mouse double], game.instance_variable_get(:@hand).map { |c| key.call(c) }, 'dealt creep, creep, mouse, doublet, as the scenario deals them'
  assert.equal! :intro_bg, game.instance_variable_get(:@tutorial_step), 'the lesson opens on the black field'
  assert.equal! 0, game.instance_variable_get(:@energy), 'no scale is at hand before the Mouse is pitched'
  assert.equal! [], game.instance_variable_get(:@enemy_draw), 'the opponent has no main deck in the lesson'
  assert.equal! false, game.instance_variable_get(:@battle_first_turn), 'the lesson fights from the first turn'
  assert.equal! [{ id: 'alpha', foil: false }], game.instance_variable_get(:@draw)
  assert.equal! 9, game.instance_variable_get(:@player_hp)
  assert.equal! 3, game.instance_variable_get(:@enemy_hp)
  assert.equal! 'alpha', key.call(game.instance_variable_get(:@draw)[0]), 'the deck of the lesson holds its single Alpha'
  assert.equal! Main::DIFFICULTY_ORDER, [:tutorial, :novice, :senior, :expert]
  assert.equal! :tutorial, Main::DIFFICULTY_ALIASES[:easy]
  assert.equal! :tutorial, Main::DIFFICULTY_ALIASES[:basics]
end

def test_tutorial_reveals_zones_and_gates_the_hand args, assert
  game = new_game
  game.tick args
  now = Kernel.tick_count
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.instance_variable_set(:@tutorial_step, :deal)
  game.instance_variable_set(:@tutorial_at, now)
  game.instance_variable_set(:@selected, 0)
  game.play_card(0)
  assert.equal! 4, game.instance_variable_get(:@hand).length, 'no card can be played during the deal'
  game.tutorial_battle_screen
  game.instance_variable_set(:@tutorial_step, :deal)
  game.instance_variable_set(:@tutorial_at, now - 1000)
  game.update_tutorial
  assert.equal! :discard, game.instance_variable_get(:@tutorial_step), 'the deal hands straight over to the discard slot'
  game.tutorial_battle_screen
  assert.true! game.tutorial_hand_drag_allowed?(2), 'the Mouse may be pitched now'
  assert.true! game.tutorial_hand_drag_allowed?(0), 'every card may be pitched at the discard slot'
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  targets = game.battle_drop_targets
  assert.true! targets.all? { |t| t[:kind] == :discard }, 'the discard slot is the only destination'
  game.tutorial_after_discard({ id: 'snake', foil: false })
  assert.equal! :discard, game.instance_variable_get(:@tutorial_step), 'a Creep pitched first does not carry the lesson'
  game.instance_variable_set(:@animation_queue, [{ type: :plate, duration: 30 }])
  game.instance_variable_set(:@discard, [{ id: 'mouse', foil: false }])
  game.tutorial_after_discard({ id: 'mouse', foil: false })
  assert.equal! :scales, game.instance_variable_get(:@tutorial_step), 'the Mouse opens the scales row'
  assert.true! game.instance_variable_get(:@energy) >= 1, 'one scale is at hand before the payout lands'
  game.instance_variable_set(:@animation_queue, [])
  game.update_tutorial
  assert.equal! :scales, game.instance_variable_get(:@tutorial_step), 'the table waits out its breath after the payout'
  game.instance_variable_set(:@tutorial_scales_done_at, Kernel.tick_count - 1000)
  game.update_tutorial
  assert.equal! :table, game.instance_variable_get(:@tutorial_step), 'with the payout spent the table follows the scales'
  assert.true! game.tutorial_step_at_least?(:scales), 'the row of scales belongs to this step'
  assert.false! game.tutorial_step_at_least?(:play), 'the decks are not shown yet'
  game.tutorial_battle_screen
  game.tutorial_after_play
  assert.equal! :play, game.instance_variable_get(:@tutorial_step)
  assert.false! game.instance_variable_get(:@phase_draw_choice), 'the draw waits for the Finish button, as the scenario says'
  assert.true! game.instance_variable_get(:@tutorial_revealed)[1], 'Play cards opens with the list'
  assert.false! game.instance_variable_get(:@tutorial_revealed)[2], 'Draw 1 card stays covered until Finish'
  game.tutorial_battle_screen
  game.instance_variable_set(:@phase_draw_choice, true)
  game.tutorial_after_draw
  assert.equal! :free, game.instance_variable_get(:@tutorial_step)
  assert.equal! ['snake'], game.instance_variable_get(:@enemy_hand), 'the scripted Creep waits for the walkthrough turn'
  assert.equal! [], game.instance_variable_get(:@enemy_draw), 'the opponent has no main deck to draw from'
  game.instance_variable_set(:@tutorial_enemy_at, Kernel.tick_count)
  game.tutorial_battle_screen
end


# The lesson's hand and discard zones are pieces cut from the battle table
# sprite, drawn at the very places they hold on the full table - not frames
# the lesson invents for itself.
def test_tutorial_hand_and_discard_zones_are_cut_from_the_table_sprite args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.instance_variable_set(:@tutorial_step, :deal)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count)
  prims = args.outputs[:nest_scene].primitives
  zone = lambda do |name|
    prims.find { |p| p.is_a?(Hash) && p[:path].to_s.end_with?(name) }
  end
  args.outputs[:nest_scene].primitives.clear
  game.tutorial_battle_screen
  hand = zone.call('/table_hand_zone.png')
  assert.true! !hand.nil?, 'the hand zone is the cut from the table sprite'
  assert.equal! [470, 68, 450, 120], [hand[:x], hand[:y], hand[:w], hand[:h]]
  assert.equal! nil, zone.call('/table_discard_zone.png'), 'no discard slot before its step'
  assert.true! prims.none? { |p| p.is_a?(Hash) && p[:primitive_marker] == :border && p[:x] == 462 },
               'the hand is no hand-drawn frame any more'
  game.instance_variable_set(:@tutorial_step, :discard)
  args.outputs[:nest_scene].primitives.clear
  game.tutorial_battle_screen
  discard = zone.call('/table_discard_zone.png')
  assert.true! !discard.nil?, 'the discard zone is the cut from the table sprite'
  assert.equal! [944, 68, 86, 120], [discard[:x], discard[:y], discard[:w], discard[:h]]
  assert.true! prims.none? { |p| p.is_a?(Hash) && p[:primitive_marker] == :border && p[:x] == 936 },
               'the discard slot is no hand-drawn frame any more'
  game.instance_variable_set(:@tutorial_step, :free)
  game.instance_variable_set(:@tutorial_enemy_at, Kernel.tick_count)
  game.instance_variable_set(:@tutorial_hearts_at, Kernel.tick_count)
  args.outputs[:nest_scene].primitives.clear
  game.tutorial_battle_screen
  enemy_discard = zone.call('/table_enemy_discard_zone.png')
  enemy_hand = zone.call('/table_enemy_hand_zone.png')
  assert.true! !enemy_discard.nil? && !enemy_hand.nil?, 'the opponent zones are cuts too'
  assert.equal! [252, 530, 86, 120], [enemy_discard[:x], enemy_discard[:y], enemy_discard[:w], enemy_discard[:h]]
  assert.equal! [362, 530, 450, 120], [enemy_hand[:x], enemy_hand[:y], enemy_hand[:w], enemy_hand[:h]]
  # The hearts are never the nine printed on the table: each side's hearts
  # are drawn one by one from the drop's heart, as many as the side has -
  # nine for the lesson's player, three for its opponent.
  assert.equal! nil, zone.call('/table_player_hearts_zone.png'), 'no printed row of nine hearts in the lesson'
  assert.equal! nil, zone.call('/table_enemy_hearts_zone.png')
  drawn_hearts = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/battle/heart.png') }
  player_hearts = drawn_hearts.select { |pp| pp[:y] == 194 }
  enemy_hearts = drawn_hearts.select { |pp| pp[:y] == 496 }
  assert.equal! 9, player_hearts.length, 'the player hearts are drawn one by one'
  assert.equal! 3, enemy_hearts.length, 'the opponent hearts are drawn one by one, three of them'
  assert.equal! [596, 628, 660], enemy_hearts.map { |pp| pp[:x] }, 'the three hearts stand centred in their slots'
  # Every other zone of the field is a cut of the same sprite too, drawn at
  # the very place it holds on the ordinary battle table: the two tables,
  # the two rows of scale slots and every deck slot of both sides.
  player_table = zone.call('/table_player_table_zone.png')
  enemy_table = zone.call('/table_enemy_table_zone.png')
  player_scales = zone.call('/table_player_scales_zone.png')
  enemy_scales = zone.call('/table_enemy_scales_zone.png')
  enemy_main = zone.call('/table_enemy_main_deck_zone.png')
  enemy_side = zone.call('/table_enemy_side_deck_zone.png')
  assert.true! !player_table.nil? && !enemy_table.nil? && !player_scales.nil? && !enemy_scales.nil? && !enemy_main.nil? && !enemy_side.nil?,
               'the tables, the scale rows and the opponent decks are cuts too'
  assert.equal! [468, 218, 346, 136], [player_table[:x], player_table[:y], player_table[:w], player_table[:h]]
  assert.equal! [468, 364, 346, 126], [enemy_table[:x], enemy_table[:y], enemy_table[:w], enemy_table[:h]]
  assert.equal! [494, 28, 296, 40], [player_scales[:x], player_scales[:y], player_scales[:w], player_scales[:h]]
  assert.equal! [494, 650, 296, 40], [enemy_scales[:x], enemy_scales[:y], enemy_scales[:w], enemy_scales[:h]]
  assert.equal! [834, 530, 88, 120], [enemy_main[:x], enemy_main[:y], enemy_main[:w], enemy_main[:h]]
  assert.equal! [942, 530, 88, 120], [enemy_side[:x], enemy_side[:y], enemy_side[:w], enemy_side[:h]]
  game.instance_variable_set(:@tutorial_decks_at, Kernel.tick_count - 1000)
  args.outputs[:nest_scene].primitives.clear
  game.tutorial_battle_screen
  side_deck = zone.call('/table_player_side_deck_zone.png')
  main_deck = zone.call('/table_player_main_deck_zone.png')
  assert.true! !side_deck.nil? && !main_deck.nil?, 'the lesson decks are cuts too'
  assert.equal! [252, 68, 90, 120], [side_deck[:x], side_deck[:y], side_deck[:w], side_deck[:h]]
  assert.equal! [360, 68, 90, 120], [main_deck[:x], main_deck[:y], main_deck[:w], main_deck[:h]]
  assert.true! prims.none? { |pp| pp.is_a?(Hash) && pp[:primitive_marker] == :border && pp[:w] == Main::CARD_W + 6 },
               'no zone of the lesson is a hand-drawn frame'
end

def test_tutorial_rock_fallback_and_finish_blink args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  # An empty hand when the Creep is due: four red lines, then the ROCK.
  game.instance_variable_set(:@tutorial_step, :table)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count)
  game.instance_variable_set(:@hand, [])
  game.update_tutorial
  assert.equal! 0, game.instance_variable_get(:@tutorial_rock_messages), 'an empty hand opens the scolding'
  game.instance_variable_set(:@tutorial_msg_at, Kernel.tick_count - 1000)
  game.update_tutorial
  assert.equal! 1, game.instance_variable_get(:@tutorial_rock_messages), 'the lines change on their six seconds'
  game.instance_variable_set(:@tutorial_rock_messages, 3)
  game.instance_variable_set(:@tutorial_msg_at, Kernel.tick_count - 1000)
  game.update_tutorial
  assert.equal! nil, game.instance_variable_get(:@tutorial_rock_messages), 'the scolding ends'
  assert.equal! ['rock'], game.instance_variable_get(:@hand).map { |c| c[:id] }, 'the ROCK is handed over instead'
  assert.equal! 1, game.sigil_count(game.instance_variable_get(:@hand)[0], 'BALLAST'), 'the ROCK carries the sigil that cannot be pitched'
  # The discard slot refuses it, from the hand and (by the same sigil) the table.
  game.instance_variable_set(:@tutorial_step, :free)
  game.instance_variable_set(:@energy, 9)
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'rock' })
  discard = game.battle_drop_targets.find { |t| t[:kind] == :discard }
  assert.equal! :discard, discard[:reason], 'the slot says the ROCK cannot be discarded'
  # Finish blinks red four times after a second of hesitation, not before.
  game.instance_variable_set(:@tutorial_step, :play)
  game.instance_variable_set(:@phase_draw_choice, false)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 70)
  assert.true! game.tutorial_finish_red?, 'Finish blinks red for the hesitant'
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 10)
  assert.false! game.tutorial_finish_red?, 'and not before the second passes'
end

def test_tutorial_phases_uncover_as_the_battle_walks args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.tutorial_after_play
  revealed = game.instance_variable_get(:@tutorial_revealed)
  assert.true! revealed[1] && !revealed[0] && !revealed[2] && !revealed[5], 'only Play cards is open when the list appears'
  game.instance_variable_set(:@phase_draw_choice, true)
  game.update_tutorial
  assert.true! revealed[2], 'Draw 1 card uncovers with the draw'
  game.instance_variable_set(:@phase_draw_choice, false)
  game.instance_variable_set(:@animation, { type: :attack, side: :player, lane: 1, duration: 32 })
  game.update_tutorial
  assert.true! revealed[3], 'Cards attack uncovers'
  assert.true! !game.instance_variable_get(:@tutorial_hearts_at).nil?, 'the hearts fade in with the first attack'
  game.instance_variable_set(:@animation, { type: :enemy_begin, duration: 90 })
  game.update_tutorial
  assert.true! revealed[5], 'the enemy Scales uncover'
  assert.true! game.tutorial_enemy_shown?, 'the enemy side begins its fade with its turn'
  assert.equal! 0.0, game.tutorial_enemy_header_alpha, 'the ENEMY TURN header starts dark and fades in'
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [])
  game.tutorial_battle_screen
end

def test_tutorial_opponent_ever_after_draws_from_its_side_deck args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.instance_variable_set(:@tutorial_step, :play)
  game.tutorial_after_draw
  assert.equal! ['snake'], game.instance_variable_get(:@enemy_hand), 'the one scripted Creep of the walkthrough'
  game.instance_variable_set(:@enemy_hand, [])
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_draw, fallback_side: true, duration: 30 }])
  game.update_battle_animation
  anim = game.instance_variable_get(:@animation)
  assert.equal! 'mouse', anim[:id], 'the side deck lends its Mouse'
  assert.equal! :side, anim[:source], 'drawn from the side deck, never a main deck'
end

def test_tutorial_hint_lines_run_under_their_objects args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  prims = args.outputs[:nest_scene].primitives
  dash_indexes = lambda do
    prims.each_with_index.select { |pp, _i| pp.is_a?(Hash) && pp[:path].to_s.include?('/line/active/') }.map { |_pp, idx| idx }
  end
  # The Mouse hint: black conduit under the dashes, then the joined objects
  # redrawn over the line, exactly as a battle tooltip closes over its line.
  game.instance_variable_set(:@tutorial_step, :discard)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  game.instance_variable_set(:@discard, [{ id: 'mouse', foil: false }])
  prims.clear
  game.tutorial_battle_screen
  dashes = dash_indexes.call
  conduit = prims.index { |pp| pp.is_a?(Hash) && pp[:path] == :solid && pp[:h] == 50 }
  assert.true! dashes.any?, 'the discard hint line is drawn'
  assert.true! conduit && conduit < dashes.min, 'the black line runs directly under the dashes'
  mouse_x = game.tutorial_hand_x(2)
  assert.true! (prims[conduit][:w] - (Main::RIGHT_PILE_X - mouse_x)).abs < 0.01, 'the black line joins the centres of its objects'
  card_prims = prims.each_with_index.select { |pp, _i| pp.is_a?(Hash) && pp[:path].to_s.start_with?('nest_card_') }.map { |_pp, idx| idx }
  assert.true! card_prims.any? { |idx| idx > dashes.max }, 'the joined cards close over the line'
  # The Creep hint: the table zone itself closes over its line too - the
  # cut of the battle table, never a frame the lesson invents.
  game.instance_variable_set(:@tutorial_step, :table)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  prims.clear
  game.tutorial_battle_screen
  dashes = dash_indexes.call
  table_tiles = prims.each_with_index.select { |pp, _i| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/table_player_table_zone.png') }.map { |_pp, idx| idx }
  assert.true! dashes.any?, 'the table hint line is drawn'
  assert.true! table_tiles.any? { |idx| idx > dashes.max }, 'the table zone closes over the line'
  assert.true! prims.none? { |pp| pp.is_a?(Hash) && pp[:primitive_marker] == :border && pp[:w] == Main::CARD_W + 6 },
               'no hand-drawn slot frame anywhere in the lesson'
  # The Finish line: the button itself stands over the dashes.
  game.instance_variable_set(:@tutorial_step, :play)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count)
  game.instance_variable_set(:@phase_draw_choice, false)
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  prims.clear
  game.tutorial_battle_screen
  dashes = dash_indexes.call
  finish_indexes = prims.each_with_index.select { |pp, _i| pp.is_a?(Hash) && pp[:path].to_s.end_with?('finish_frame.png') }.map { |_pp, idx| idx }
  assert.true! dashes.any? && finish_indexes.any? { |idx| idx > dashes.max }, 'Finish stands over the line to the pointer'
end

def test_tutorial_hint_hides_while_the_mouse_flies_back args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.instance_variable_set(:@tutorial_step, :discard)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  game.instance_variable_set(:@discard, [{ id: 'mouse', foil: false }])
  prims = args.outputs[:nest_scene].primitives
  mouse = args.inputs.mouse
  mx = game.tutorial_hand_x(2)
  mouse.buttons.left.down = TestClick.new(mx + 10, Main::PLAYER_HAND_Y + 10)
  prims.clear
  game.tutorial_battle_screen
  assert.true! !!game.instance_variable_get(:@drag), 'the Mouse is picked up out of the tutorial hand'
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(200, 200)
  prims.clear
  game.tutorial_battle_screen
  assert.true! !!game.instance_variable_get(:@return_drag), 'let go away from the discard, the Mouse flies back'
  prims.clear
  game.tutorial_battle_screen
  phantom = prims.any? { |pp| pp.is_a?(Hash) && pp[:path].to_s.start_with?('nest_card_') && pp[:x] == mx && pp[:y] == Main::PLAYER_HAND_Y }
  dashes = prims.any? { |pp| pp.is_a?(Hash) && pp[:path].to_s.include?('/line/active/') }
  assert.equal! false, phantom, 'no phantom Mouse waits in the hand while the real one flies back'
  assert.equal! false, dashes, 'the hint line rests while the card flies back'
  mouse.buttons.left.up = nil
end

# The first Mouse payout waits for its zone: the row of scale slots fades
# in slowly and hangs whole for 300 ms, and only then does the plate fly
# into the zone that has just appeared.
def test_tutorial_first_payout_waits_for_the_scale_row args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  game.instance_variable_set(:@animation_queue, [{ type: :plate, duration: 30 }])
  game.instance_variable_set(:@animation, nil)
  game.tutorial_after_discard({ id: 'mouse', foil: false })
  assert.equal! :scales, game.instance_variable_get(:@tutorial_step)
  scales_at = game.instance_variable_get(:@tutorial_scales_at)
  assert.true! !scales_at.nil?, 'the scale row starts fading when the Mouse is pitched'
  assert.true! game.tutorial_payout_waiting?(game.instance_variable_get(:@animation_queue).first),
               'the payout is held while the row fades in'
  game.update_battle_animation
  assert.equal! nil, game.instance_variable_get(:@animation), 'no plate flies into a zone that is not there yet'
  assert.equal! 1, game.instance_variable_get(:@animation_queue).length, 'the plate waits in the queue'
  $shim_tick_count += Main::TUTORIAL_ZONE_FADE + Main::TUTORIAL_SCALES_HANG - 1
  assert.true! game.tutorial_payout_waiting?(game.instance_variable_get(:@animation_queue).first),
               'the payout is still held through the hang'
  game.update_battle_animation
  assert.equal! nil, game.instance_variable_get(:@animation)
  $shim_tick_count += 1
  assert.equal! false, game.tutorial_payout_waiting?(game.instance_variable_get(:@animation_queue).first),
               'the payout is released once the row has hung its 300 ms'
  game.update_battle_animation
  assert.equal! :plate, game.instance_variable_get(:@animation)[:type], 'the plate flies into the appeared zone'
  $shim_tick_count -= Main::TUTORIAL_ZONE_FADE + Main::TUTORIAL_SCALES_HANG
end

def test_tutorial_opening_lines_are_written_letter_by_letter args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@tutorial, true)
  game.instance_variable_set(:@tutorial_step, :intro_bg)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  game.update_tutorial
  assert.equal! :intro_text, game.instance_variable_get(:@tutorial_step)
  assert.equal! 0, game.instance_variable_get(:@tutorial_intro_messages)
  # The line is written into the field letter by letter, and each landed
  # letter sounds.
  prims = args.outputs[:nest_scene].primitives
  prims.clear
  game.tutorial_red_message
  texts = prims.select { |pp| pp.is_a?(Hash) && pp[:semantic_text] }.map { |pp| pp[:semantic_text] }
  assert.true! texts.any? { |t| t.length <= 'If your opponent has one heart left...'.length }, 'the opening line is still being written'
  sounds = args.audio.values.map { |s| s[:input].to_s }
  assert.true! sounds.any? { |s| s.include?('letter_sound') }, 'each landed letter sounds'
  # Each letter sounds three times louder, its random throw around the
  # doc's own 0.75-1.25 kept whole.
  effects_gain = game.volume_gain(:effects)
  letter_gains = args.audio.values.select { |s| s[:input].to_s.include?('letter_sound') }.map { |s| s[:gain] }
  assert.true! letter_gains.any? && letter_gains.all? { |g| g >= effects_gain * 2.25 && g <= effects_gain * 3.75 },
               'the letters sound three times louder'
  # One click finishes the writing; the next moves the narrator on.
  game.instance_variable_set(:@click, TestClick.new(1, 1))
  $shim_tick_count += 1
  game.update_tutorial
  assert.equal! 0, game.instance_variable_get(:@tutorial_intro_messages), 'the first click only finishes the line'
  $shim_tick_count += 1
  game.instance_variable_set(:@click, TestClick.new(1, 1))
  game.update_tutorial
  assert.equal! 1, game.instance_variable_get(:@tutorial_intro_messages), 'the next click speaks the next line'
  game.instance_variable_set(:@click, nil)
  $shim_tick_count -= 2
end

# The narrator's line stands in the middle of the screen from its first
# letter, in both tongues: the letters landed so far are centred, counted
# in characters - never the whole line in the engine's byte lengths, which
# put a Russian line out at the side of the field while it was written.
def test_tutorial_red_line_is_centered_while_it_is_written args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@tutorial, true)
  game.instance_variable_set(:@tutorial_step, :intro_text)
  game.instance_variable_set(:@tutorial_intro_messages, 0)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  prims = args.outputs[:nest_scene].primitives
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    game.instance_variable_set(:@tutorial_type_text, nil)
    prims.clear
    game.tutorial_red_message
    glyphs = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.include?('dinowyde') }
    assert.true! !glyphs.empty?, "the #{language} line starts being written"
    assert.true! ((glyphs.first[:x] + glyphs.last[:x] + 12) / 2.0 - 640).abs <= 6,
                 "the letters being written stand in the centre (#{language})"
    # Written out whole, the line is centred too, segment after segment.
    plain = game.tutorial_plain_text(game.translate(Main::TUTORIAL_INTRO_MESSAGES[0].to_s))
    game.tutorial_typewriter_skip(plain)
    prims.clear
    game.tutorial_red_message
    glyphs = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.include?('dinowyde') }
    assert.true! ((glyphs.first[:x] + glyphs.last[:x] + 12) / 2.0 - 640).abs <= 6,
                 "the finished #{language} line is centred"
    # The segments follow one another without a gap torn by byte lengths.
    glyphs.each_cons(2) { |a, b| assert.equal! 12, b[:x] - a[:x], 'the letters stand shoulder to shoulder' }
  end
  # A click that finishes the writing restarts the line's six seconds: the
  # timer must not swallow the line one tick after the click that saved it.
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@tutorial_type_text, nil)
  game.instance_variable_set(:@tutorial_intro_messages, 0)
  game.instance_variable_set(:@tutorial_msg_at, Kernel.tick_count - Main::TUTORIAL_MESSAGE_TICKS + 1)
  game.instance_variable_set(:@click, TestClick.new(1, 1))
  game.update_tutorial
  assert.equal! 0, game.instance_variable_get(:@tutorial_intro_messages), 'the click only finishes the line'
  assert.equal! nil, game.instance_variable_get(:@click), 'the click the narrator answered is spent'
  $shim_tick_count += 2
  game.update_tutorial
  assert.equal! 0, game.instance_variable_get(:@tutorial_intro_messages), 'the finished line keeps its own six seconds'
  game.instance_variable_set(:@click, TestClick.new(1, 1))
  $shim_tick_count += 1
  game.update_tutorial
  assert.equal! 1, game.instance_variable_get(:@tutorial_intro_messages), 'the next click speaks the next line'
  game.instance_variable_set(:@click, nil)
  $shim_tick_count -= 3
end

# A click away from both decks finishes the deck words; a click on a deck
# still draws from it and leaves the words being written.
def test_tutorial_deck_words_are_finished_by_a_click_away_from_the_decks args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@tutorial, true)
  game.instance_variable_set(:@tutorial_step, :play)
  game.instance_variable_set(:@tutorial_at, Kernel.tick_count - 1000)
  game.instance_variable_set(:@phase_draw_choice, true)
  game.instance_variable_set(:@hand, [])
  game.instance_variable_set(:@player, Array.new(Main::LANES))
  game.instance_variable_set(:@enemy, Array.new(Main::LANES))
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@draw, [{ id: 'alpha', foil: false }])
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@screen, :battle)
  deck_text = Main::TUTORIAL_DECK_LINES.map { |line| game.translate(line) }.join("\n")
  game.instance_variable_set(:@click, TestClick.new(Main::SIDE_PILE_X + 10, Main::PLAYER_HAND_Y + 10))
  game.update_tutorial
  assert.equal! false, game.tutorial_typewriter_done?(deck_text), 'a click on the side deck does not finish the words'
  game.instance_variable_set(:@tutorial_type_text, nil)
  game.instance_variable_set(:@click, TestClick.new(10, 700))
  game.update_tutorial
  assert.equal! true, game.tutorial_typewriter_done?(deck_text), 'a click away from the decks finishes the words'
  assert.equal! nil, game.instance_variable_get(:@click), 'the answering click is spent'
end

# The error line stands in the middle of the screen when it fits there clear
# of the build stamp, and its full-screen target was opened at boot.
def test_error_text_is_centered_on_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@error_notice, nil)
  target = args.outputs[:nest_error_notice]
  assert.equal! [1280, 720], [target.w, target.h], 'the error target stands open from boot'
  game.error_notify('Not enough scales this turn.')
  args.outputs.primitives.clear
  game.present_scene
  glyphs = target.primitives.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.include?('dinowyde') }
  assert.true! !glyphs.empty?, 'the error is written'
  assert.true! ((glyphs.first[:x] + glyphs.last[:x] + 12) / 2.0 - 640).abs <= 6,
               'a short error stands in the centre of the screen'
end

# The red marks are folded out by hand: the engine's mruby has no Regexp
# constant, so a regex literal in the tutorial text path stops the frame on
# the first line after choosing Tutorial — the headless CRuby never notices.
def test_tutorial_plain_text_strips_red_marks_without_regexp args, assert
  game = new_game
  game.tick args
  assert.equal! 'If your opponent has one heart left...',
    game.tutorial_plain_text('If your opponent has <red>one heart left</red>...')
  assert.equal! 'abc', game.tutorial_plain_text('<red>a</red>b<red>c</red>')
  assert.equal! 'plain', game.tutorial_plain_text('plain')
  source = DR.read_file('app/main_part3.rb').to_s
  assert.true! !source.include?('gsub(/') && !source.include?('split(/') &&
               !source.include?('Regexp::') && !source.include?('Regexp.new'),
    'no regex literal may reach the engine mruby'
  # rand(Range) is the same trap in the typewriter loop: mruby tries to
  # convert the range to an integer and stops the frame on the first letter.
  assert.true! source.lines.none? { |line| line.match?(/rand\([^)]*\.\./) },
    'no rand(Range) may reach the engine mruby'
end

def test_tutorial_winning_ends_the_hunt args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@equipped, [])
  game.start_run
  before = game.instance_variable_get(:@completed_runs).to_i
  game.instance_variable_set(:@run_earned_foils, [])
  game.won_battle
  assert.equal! false, game.instance_variable_get(:@tutorial)
  assert.equal! :result, game.instance_variable_get(:@screen)
  assert.equal! before + 1, game.instance_variable_get(:@completed_runs).to_i
  assert.equal! 0, game.instance_variable_get(:@battle_rubies).to_i, 'the lesson pays no rubies'
  assert.equal! 'Tutorial complete.', game.instance_variable_get(:@result_text), 'win or lose, the lesson closes with the same words'
end


def test_hunt_deck_size_and_campfire_hearts_are_player_health args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@player_hp), 'four hunt cards are four hearts'
  assert.equal! 4, game.instance_variable_get(:@battle_player_base_hp)
  assert.equal! 0, game.instance_variable_get(:@battle_player_perm_hp)
  # The campfire: burning one card shrinks the deck to three hearts but
  # grants one permanent heart on top of whatever the deck holds.
  game.instance_variable_set(:@bonus_type, :remove)
  game.instance_variable_set(:@bonus_slots, [0])
  game.instance_variable_set(:@bonus_return, :map)
  game.instance_variable_set(:@screen, :bonus)
  assert.true! game.bonus_confirm_remove
  assert.equal! 3, game.instance_variable_get(:@run_deck).length
  assert.equal! 1, game.instance_variable_get(:@run_permanent_hearts)
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@player_hp), 'three deck hearts plus the permanent one'
  assert.equal! 3, game.instance_variable_get(:@battle_player_base_hp)
  assert.equal! 1, game.instance_variable_get(:@battle_player_perm_hp)
end

def test_enemy_deck_grows_each_battle_and_the_boss_brings_two_more args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@enemy_draw).length, 'the computer deck opens at four cards'
  assert.equal! 4, game.instance_variable_get(:@battle_enemy_base_hp)
  assert.equal! 0, game.instance_variable_get(:@battle_enemy_perm_hp), 'no campfire ever feeds the computer'
  assert.equal! 4, game.instance_variable_get(:@enemy_hp)
  game.start_battle
  assert.equal! 5, game.instance_variable_get(:@enemy_draw).length, 'one more card from battle to battle'
  assert.equal! 5, game.instance_variable_get(:@enemy_hp)
  game.instance_variable_set(:@boss_battle, true)
  game.start_battle
  assert.equal! 8, game.instance_variable_get(:@enemy_draw).length, 'a location boss brings two bonus cards on top of the growth'
  assert.equal! 8, game.instance_variable_get(:@battle_enemy_base_hp)
  assert.equal! 2, game.instance_variable_get(:@battle_enemy_perm_hp), 'the boss alone carries two permanent hearts'
  assert.equal! 10, game.instance_variable_get(:@enemy_hp)
  game.start_run
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@enemy_draw).length, 'a new hunt starts the computer deck over at four'
end

def test_battle_start_shows_exactly_the_deck_hearts_and_no_wounds args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  assert.equal! 4, game.instance_variable_get(:@player_hp), 'four hunt cards are four hearts'
  prims = args.outputs[:nest_scene].primitives
  player_wounds = lambda do
    prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('wound_token.png') && pp[:y] == 194 }
  end
  prims.clear
  game.battle_screen
  assert.equal! 0, player_wounds.call.length, 'a fresh battle opens with no wounds beyond the deck'
  game.instance_variable_set(:@player_hp, 3)
  prims.clear
  game.battle_screen
  wounds = player_wounds.call
  assert.equal! 1, wounds.length, 'one lost heart is one wound'
  assert.equal! 676, wounds[0][:x], 'the wound sits on the rightmost of the four centred hearts'
end

def test_surgery_scars_chance_table_and_growth args, assert
  game = new_game
  game.tick args
  assert.equal! [0, 40, 55, 65, 70, 70], (0..5).map { |n| game.surgery_failure_chance(n) }
  game.instance_variable_set(:@run_deck, [{ id: 'snake', foil: false }, { id: 'snake', foil: false }, { id: 'alpha', foil: false }])
  assert.true! game.surgery_succeeds?(0, 1, 0), 'clean cards never fail, even on a zero roll'
  assert.true! game.merge_run_cards(0, 1)
  merged = game.instance_variable_get(:@run_deck)[0]
  assert.equal! 1, game.scar_count(merged), 'the result of a stitching is sewn once'
  assert.equal! 40, game.surgery_chance_for(0, 1), 'one scar between the members risks forty'
  prims = []
  game.card_scar_blots(prims, merged)
  assert.equal! 1, prims.length, 'the scar is drawn into the card texture'
  assert.true! prims[0][:path].to_s.include?('scar.png')
  assert.true! prims[0][:angle] >= 0 && prims[0][:angle] < 360
  # A scarred card stitched again carries its scars over and gains one more.
  game.instance_variable_set(:@run_deck, [merged, merged])
  assert.true! game.merge_run_cards(0, 1)
  regrown = game.instance_variable_get(:@run_deck)[0]
  assert.equal! 3, game.scar_count(regrown), 'two single scars carried over, plus the new one'
  # Sacrifice also sews its recipient.
  game.instance_variable_set(:@run_deck, [{ id: 'alpha', foil: false }, { id: 'snake', foil: false }])
  assert.true! game.sacrifice_run_card(0, 1)
  assert.equal! 1, game.scar_count(game.instance_variable_get(:@run_deck)[0])
end

def test_surgery_failure_mors_removes_both_members args, assert
  game = new_game
  game.tick args
  deck = [{ id: 'snake', foil: false }, { id: 'alpha', foil: false }, { id: 'double', foil: false }]
  game.card_add_scar(deck[0])
  game.instance_variable_set(:@run_deck, deck)
  game.instance_variable_set(:@bonus_type, :sacrifice)
  game.instance_variable_set(:@bonus_slots, [0, 1])
  game.instance_variable_set(:@bonus_return, :map)
  game.instance_variable_set(:@screen, :bonus)
  assert.false! game.bonus_confirm_slots(0), 'a zero roll against a forty risk fails'
  assert.false! game.instance_variable_get(:@bonus_mors).nil?, 'the mors begins'
  assert.equal! 3, game.instance_variable_get(:@run_deck).length, 'nobody leaves while the blood is flying'
  mors = game.instance_variable_get(:@bonus_mors)
  mors[:at] = mors[:at] - 500
  game.update_bonus_mors
  assert.equal! 1, game.instance_variable_get(:@run_deck).length, 'both members leave the deck'
  assert.equal! 'double', game.card_id(game.instance_variable_get(:@run_deck)[0])
  assert.equal! :map, game.instance_variable_get(:@screen), 'the encounter ends with the mors'
  assert.true! game.instance_variable_get(:@bonus_mors).nil?
end

# There is no humiliation any more: a defender left standing on one heart
# fights on, and a battle is won only by bringing the opponent to zero.
def test_battle_is_won_only_when_the_opponent_reaches_zero args, assert
  game = new_game
  game.tick args
  assert.false! game.respond_to?(:humiliation_winner), 'no humiliation verdict remains'
  assert.false! game.respond_to?(:humiliation_begin), 'no humiliation opening remains'
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@enemy_hp, 1)
  game.instance_variable_set(:@player_hp, 5)
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :resolve_wounds, side: :player, elapsed: 1, duration: 1 })
  game.update_battle_animation
  assert.equal! :battle, game.instance_variable_get(:@screen), 'the battle goes on with the opponent on one heart'
  assert.equal! false, !!game.instance_variable_get(:@battle_rubies_paid), 'no victory was paid at one heart'
  game.instance_variable_set(:@enemy_hp, 0)
  game.instance_variable_set(:@animation, { type: :resolve_wounds, side: :player, elapsed: 1, duration: 1 })
  game.update_battle_animation
  assert.true! !!game.instance_variable_get(:@battle_rubies_paid), 'zero hearts pays the victory'
end

def test_health_over_nine_hearts_draws_the_count_indicator args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@battle_player_base_hp, 11)
  game.instance_variable_set(:@battle_player_perm_hp, 2)
  prims = args.outputs[:nest_scene].primitives
  prims.clear
  game.battle_blueprint_tokens(9, 13, 0, 0, 9, 13)
  heart = prims.find { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/battle/heart.png') && pp[:y] == 194 }
  assert.true! !heart.nil? && heart[:x] == 558, 'a heart stands before the centred count over nine hearts'
  texts = prims.select { |pp| pp.is_a?(Hash) && pp[:semantic_text] }.map { |pp| pp[:semantic_text] }
  assert.true! texts.include?('13 / 11 + 2'), 'the count reads current health over the opening deck plus the permanent hearts'
end

def test_enemy_health_over_nine_hearts_draws_the_count_indicator args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@battle_enemy_base_hp, 11)
  game.instance_variable_set(:@battle_enemy_perm_hp, 2)
  prims = args.outputs[:nest_scene].primitives
  prims.clear
  game.battle_blueprint_tokens(13, 9, 0, 0, 13, 9)
  heart = prims.find { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/battle/heart.png') && pp[:y] == 496 }
  assert.true! !heart.nil? && heart[:x] == 558, 'a heart stands before the centred enemy count over nine hearts'
  texts = prims.select { |pp| pp.is_a?(Hash) && pp[:semantic_text] }.map { |pp| pp[:semantic_text] }
  assert.true! texts.include?('13 / 11 + 2'), 'the enemy count reads current health over its opening deck plus the permanent hearts'
end

def test_hearts_are_drawn_one_by_one_for_the_actual_health args, assert
  game = new_game
  game.tick args
  prims = args.outputs[:nest_scene].primitives
  prims.clear
  game.battle_blueprint_tokens(9, 2, 0, 0, 9, 4)
  hearts = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/battle/heart.png') }
  assert.equal! 4, hearts.count { |pp| pp[:y] == 194 }, 'four hearts for four health, not the printed nine'
  assert.equal! 9, hearts.count { |pp| pp[:y] == 496 }
  assert.equal! 580, hearts.select { |pp| pp[:y] == 194 }.map { |pp| pp[:x] }.min, 'four hearts are centred on the row middle, not pushed to its left edge'
  assert.equal! 500, hearts.select { |pp| pp[:y] == 496 }.map { |pp| pp[:x] }.min, 'a full row of nine keeps the old slots'
  wounds = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('/battle/wound_token.png') && pp[:y] == 194 }
  assert.equal! 2, wounds.length, 'a wound token covers each heart already lost'
end

def test_alpha_effect_tracks_source_target_and_delays_attack_increase args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  snake = game.make_unit('snake', false, 5)
  alpha = game.make_unit('alpha', false, 5)
  board = [snake, alpha, nil, nil]
  game.instance_variable_set(:@player, board)
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, nil)
  game.queue_alpha_after_placement(:player, 1, false)
  queue = game.instance_variable_get(:@animation_queue)
  assert.equal! 1, queue.length
  assert.equal! [1, 0, 120], [queue[0][:source_lane], queue[0][:lane], queue[0][:duration]]
  assert.equal! 1, game.card_board_attack(snake)
  game.instance_variable_set(:@animation, queue.shift)
  event = game.instance_variable_get(:@animation)
  [1, 34, 35, 60, 79, 80, 119].each do |t|
    event[:elapsed] = t
    args.outputs[:nest_scene].primitives.clear
    game.render_alpha_buff(false)
    assert.true! args.outputs[:nest_scene].primitives.length > 0
    assert.equal! t < 80 ? 1 : 2, game.card_board_attack(snake)
  end
  game.instance_variable_set(:@animation, nil)
  assert.equal! 2, game.card_board_attack(snake)
  board[1] = nil
  assert.equal! 1, game.card_board_attack(snake)
end

def test_alpha_buff_online_mirrors_lanes_and_multiple_sources args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :online_battle)
  alpha1 = { 'id' => 'alpha', 'hp' => 4, 'max_hp' => 4 }
  alpha2 = { 'id' => 'alpha', 'hp' => 3, 'max_hp' => 3 }
  snake = { 'id' => 'snake', 'hp' => 5, 'max_hp' => 5 }
  view = { 'player' => 1, 'me' => { 'board' => [alpha1, snake, alpha2, nil] }, 'enemy' => { 'board' => [nil, nil, nil, nil] } }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_animation, nil)
  game.queue_alpha_after_placement(:me, 1, true)
  queue = game.instance_variable_get(:@net_steps)
  assert.equal! 2, queue.length
  assert.equal! 1, game.card_board_attack(snake)
  game.instance_variable_set(:@net_animation, queue.shift)
  event = game.instance_variable_get(:@net_animation)
  event[:elapsed] = 40
  args.outputs[:nest_scene].primitives.clear
  game.render_alpha_buff(true, view)
  assert.true! args.outputs[:nest_scene].primitives.length > 0
  event[:elapsed] = 80
  assert.equal! 2, game.card_board_attack(snake)
  game.instance_variable_set(:@net_animation, queue.shift)
  game.instance_variable_get(:@net_animation)[:elapsed] = 80
  assert.equal! 3, game.card_board_attack(snake)
end

def test_alpha_effect_enqueued_by_actual_placement args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@player, [game.make_unit('snake', false, 4), nil, nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@battle_outcome, nil)
  game.instance_variable_set(:@animation, { type: :play, id: 'alpha', lane: 1, entry: { id: 'alpha' }, duration: 1, elapsed: 0 })
  game.update_battle_animation
  assert.equal! :alpha_buff, game.instance_variable_get(:@animation_queue)[0][:type]
  assert.equal! :dice, game.instance_variable_get(:@animation_queue)[1][:type]
  assert.equal! 1, game.card_board_attack(game.instance_variable_get(:@player)[0])
  game.instance_variable_set(:@screen, :online_battle)
  view = { 'me' => { 'board' => [{ 'id' => 'snake', 'hp' => 4, 'max_hp' => 4 }, nil, nil, nil], 'energy' => 4 }, 'enemy' => { 'board' => [nil, nil, nil, nil] } }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_steps, [])
  game.instance_variable_set(:@net_animation, { type: :place, owner: :me, lane: 1, unit: { 'id' => 'alpha', 'hp' => 4, 'max_hp' => 4 }, energy: 0, duration: 1, elapsed: 0 })
  game.update_online_animation
  assert.equal! :alpha_buff, game.instance_variable_get(:@net_steps)[0][:type]
  assert.equal! 1, game.card_board_attack(view['me']['board'][0])
end

def test_burn_with_plates_still_runs_full_effect args, assert
  game = new_game
  game.tick args
  def game.play_sound(name); (@burn_positive_sounds ||= []) << name; end
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :phase_burn, owner: :player, duration: 84, elapsed: 0 })
  12.times { game.update_battle_animation }
  assert.equal! 12, game.instance_variable_get(:@animation)[:elapsed]
  assert.equal! ['sfx_scale_token_is_burning'], game.instance_variable_get(:@burn_positive_sounds)
  72.times { game.update_battle_animation }
  assert.equal! nil, game.instance_variable_get(:@animation)
  assert.equal! 0, game.instance_variable_get(:@energy)
end

# One art pixel is two screen pixels, everywhere and without exception. The
# table is the size of each sprite on disk and the size it must be drawn at; the
# only sprites that are drawn at 1:1 live inside the 43x67 card targets, which are
# themselves drawn at 2x.
def test_every_sprite_is_drawn_at_two_screen_pixels_per_art_pixel args, assert
  game = new_game
  game.tick args
  find = lambda do |prims, needle|
    prims.find { |p| p.is_a?(Hash) && p[:path].to_s.include?(needle) }
  end
  check = lambda do |prim, art_w, art_h, name|
    assert.true! !!prim, "#{name} is drawn"
    assert.equal! [art_w * 2, art_h * 2], [prim[:w], prim[:h]], "#{name} is twice its art"
  end

  # The pause: the campfire of the drop is a 48x72 canvas.
  game.start_run
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@hunt_pause, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.hunt_pause_overlay
  scene = args.outputs[:nest_scene].primitives
  check.call(find.call(scene, 'campfire/'), 48, 72, 'the campfire')

  # The remove encounter: the same fire, the card slot of the drop and the card.
  game.instance_variable_set(:@hunt_pause, nil)
  game.begin_bonus(:remove, :map)
  game.bonus_select_run_card(0)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_remove_screen
  scene = args.outputs[:nest_scene].primitives
  check.call(find.call(scene, 'campfire/'), 48, 72, 'the fire of the remove screen')
  check.call(find.call(scene, 'card_slots/card_slot.png'), 43, 67, 'the slot frame')
  target = find.call(scene, 'nest_card_')
  assert.equal! [Main::CARD_W, Main::CARD_H], [target[:w], target[:h]]
  assert.equal! [43 * 2, 67 * 2], [Main::CARD_W, Main::CARD_H]

  # The map: the plate, the symbols, the route dash and the pawn.
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  args.outputs[:nest_scene].primitives.clear
  game.render_scene(false)
  scene = args.outputs[:nest_scene].primitives
  check.call(find.call(scene, 'node/bg/box/'), 128, 96, 'the plate of a node')
  check.call(find.call(scene, 'fg/nodes/Door/mask.png'), 49, 49, 'the door symbol')
  check.call(find.call(scene, 'other/line/'), 24, 16, 'the route dash')
  check.call(find.call(scene, 'map/pawn/'), 34, 16, 'the pawn')
  # A route tile repeats the dash instead of stretching it: every tile is the
  # same size, whatever the distance between two nodes.
  tiles = scene.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('other/line/') }
  assert.true! tiles.length > 5
  assert.equal! 1, tiles.map { |t| [t[:w], t[:h]] }.uniq.length
  # The symbols of the map are as wide as their own art, the skull and the boss
  # carrying the shop badge being wider than a single glyph.
  assert.equal! [200, 98], Main::MAP_ART_SIZE['Cardbattle']
  assert.equal! [200, 98], Main::MAP_ART_SIZE['Bossbattle']
  assert.equal! [98, 98], Main::MAP_ART_SIZE_DEFAULT

  # The checkbox of the drop is a 12x12 glyph and the snowflake a 3x3 one.
  assert.equal! [24, 24], [game.checkbox_size, game.checkbox_size]
  assert.equal! 6, SnakeNestHue::SNOW_SIZE
  assert.equal! 6, game.snow_flakes[0][:w]
  assert.equal! 6, game.snow_flakes[0][:h]
end

def test_remove_card_slot_stands_on_the_campfire args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:remove, :map)
  assert.equal! true, game.bonus_select_run_card(0)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_remove_screen
  prims = args.outputs[:nest_scene].primitives.grep(Hash)
  fires = prims.select { |p| p[:path].to_s.include?('campfire/') }
  assert.equal! 1, fires.length
  fire = fires[0]
  slot = prims.find { |p| p[:path].to_s.include?('card_slot') }
  # The fire is under the slot, and both stand in the middle of the screen: the
  # card is painted over the flames.
  assert.true! prims.index(fire) < prims.index(slot), 'the slot is painted over the fire'
  assert.equal! Main::LOGICAL_W / 2, fire[:x] + fire[:w] / 2, 'the fire is centred across'
  assert.equal! Main::LOGICAL_H / 2, fire[:y] + SnakeNestCampfire::CAMPFIRE_VISUAL_MIDDLE, 'the flames of the fire are centred up the screen'
  assert.equal! Main::LOGICAL_W / 2, slot[:x] + slot[:w] / 2, 'the slot is centred across'
  assert.equal! Main::LOGICAL_H / 2, slot[:y] + slot[:h] / 2, 'the slot is centred up the screen'
  assert.equal! [Main::CARD_W, Main::CARD_H], [slot[:w], slot[:h]]
  # The chosen card is painted exactly in the slot, on top of the fire.
  cards = prims.select { |p| p[:path].to_s.start_with?('nest_card_') }
  # The blit of a card snaps to the art grid, so a centred slot may sit one
  # pixel off the frame it fills.
  assert.true! cards.any? { |c| (c[:x] - slot[:x]).abs <= 2 && (c[:y] - slot[:y]).abs <= 2 }, 'the chosen card lies in the slot on the fire'
  # Clicking the slot itself selects nothing new, and the burn leaves the deck
  # without the card.
  deck_before = game.instance_variable_get(:@run_deck).length
  assert.equal! true, game.bonus_confirm_remove
  assert.equal! deck_before - 1, game.instance_variable_get(:@run_deck).length
end

def test_victory_duplicate_and_remove_screens_omit_requested_labels args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@encounter, 1)
  game.instance_variable_set(:@fangs, 3)
  game.instance_variable_set(:@click, nil)
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    args.outputs[:nest_scene].primitives.clear
    game.encounter_result_screen
    texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
    assert.true! !texts.include?(game.translate('The shop awaits.'))
    assert.true! texts.include?(game.translate('YOU WIN'))
    assert.true! texts.include?(game.translate('CONTINUE'))
  end
  game.instance_variable_set(:@run_deck, [{ id: 'snake' }, { id: 'alpha', attack_multiplier: 2, dice: 2 }])
  game.instance_variable_set(:@bonus_page, 0)
  game.instance_variable_set(:@bonus_message, '')
  game.instance_variable_set(:@bonus_message_error, false)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@bonus_type, :duplicate)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! !texts.include?('1x / 1D6')
  assert.true! !texts.include?('2x / 2D6')
  assert.equal! 2, texts.count { |t| t == 'SELECT' }
  game.instance_variable_set(:@bonus_type, :remove)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! !texts.include?('1x / 1D6')
  assert.true! !texts.include?('2x / 2D6')
end

def test_slot_captions_use_black_glyph_cells args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.glyph_cell_text(400, 200, 'Draw card', [0, 220, 220])
  prims = args.outputs[:nest_scene].primitives
  # One black plate behind the whole line, not one box per glyph: boxes leave
  # the frame colour between the letters, which reads as a broken background.
  plates = prims.select { |p| p.is_a?(Hash) && p[:path] == :solid }
  assert.equal! 1, plates.length
  plate = plates[0]
  assert.equal! [346, 179, 108, 16], [plate[:x], plate[:y], plate[:w], plate[:h]]
  # Fully black and fully opaque, so nothing of the slot frame shows through.
  assert.equal! [0, 0, 0, 255], [plate[:r], plate[:g], plate[:b], plate[:a]]
  glyphs = prims.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') }
  assert.equal! 8, glyphs.length
  assert.equal! 'Draw card', glyphs[0][:semantic_text]
  # Every glyph sits on the plate, and the plate is laid down before them.
  assert.true! glyphs.all? { |g| g[:x] >= plate[:x] && g[:x] + g[:w] <= plate[:x] + plate[:w] && g[:y] == plate[:y] }
  assert.equal! plate[:y], glyphs[0][:y]
  # A space keeps the grid going inside one plate instead of splitting it.
  args.outputs[:nest_scene].primitives.clear
  game.glyph_cell_text(400, 200, 'a b', [255, 0, 0])
  spaces = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == :solid }
  assert.equal! 1, spaces.length
  assert.equal! 36, spaces[0][:w]
  text = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') }
  assert.equal! 2, text.length
  assert.equal! 24, text[1][:x] - text[0][:x]
  assert.true! text[0][:r] > text[0][:g]
end

def test_battle_phase_labels_and_finish_fit_blueprint_frames args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@drag, nil)
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    game.instance_variable_set(:@click, nil)
    args.outputs[:nest_scene].primitives.clear
    game.render_battle_phases
    p = args.outputs[:nest_scene].primitives
    braces = p.find { |v| v.is_a?(Hash) && v[:path].to_s.end_with?('/phase_braces.png') }
    assert.equal! [162, 250, 18, 218], [braces[:x], braces[:y], braces[:w], braces[:h]]
    title = language == 'ru' ? 'Розыгрыш карт' : 'Play cards'
    text_index = p.index { |v| v.is_a?(Hash) && v[:semantic_text] == title && v[:r] == 0 && v[:g] == 0 }
    first = p[text_index]
    fill = p[text_index - 1]
    assert.equal! [184, 316, game.editor_chars(title).length * 12 + 6, 20], [fill[:x], fill[:y], fill[:w], fill[:h]]
    assert.equal! [fill[:x] + 4, fill[:y] + 2], [first[:x], first[:y]]
    frame_index = p.index { |v| v.is_a?(Hash) && v[:path].to_s.end_with?('/finish_frame.png') }
    frame = p[frame_index]
    black = p[frame_index - 1]
    assert.equal! [frame[:x] + 2, frame[:y] + 2, frame[:w] - 4, frame[:h] - 4, 0, 0, 0], [black[:x], black[:y], black[:w], black[:h], black[:r], black[:g], black[:b]]
    name = language == 'ru' ? 'ГОТОВО' : 'Finish'
    text_index = p.index { |v| v.is_a?(Hash) && v[:semantic_text] == name }
    glyphs = p[text_index, game.editor_chars(name).length]
    assert.true! glyphs.all? { |v| v[:x] >= frame[:x] + 2 && v[:x] + v[:w] <= frame[:x] + frame[:w] - 2 && v[:y] >= frame[:y] + 2 && v[:y] + v[:h] <= frame[:y] + frame[:h] - 2 }
    assert.true! fill[:x] + fill[:w] < frame[:x]
  end
end

def test_glossary_defaults_unlocks_and_account_snapshot args, assert
  game = new_game
  game.tick args
  assert.equal! ['snake', 'double', 'alpha', 'mouse'], game.glossary_seen
  assert.true! game.glossary_discover('poison')
  assert.equal! false, game.glossary_discover('poison')
  assert.equal! false, game.glossary_discover('not_a_card')
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.true! snapshot[:glossary_seen].include?('poison')
  game.progress_defaults
  assert.equal! ['snake', 'double', 'alpha', 'mouse'], game.glossary_seen
  assert.true! !game.glossary_seen.include?('poison')
end

def test_glossary_unknown_card_is_black_only_and_known_card_has_tooltip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :glossary)
  game.instance_variable_set(:@glossary_page, 0)
  args.inputs.mouse.x = 222
  args.inputs.mouse.y = 460
  game.instance_variable_set(:@tooltip, nil)
  args.outputs[:nest_scene].primitives.clear
  game.glossary_screen
  hidden = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('/glossary/unknown.png') }
  assert.equal! SnakeNestResourceCards::ACTIVE_CARDS.length - 4, hidden.length
  assert.equal! 'mouse', game.instance_variable_get(:@tooltip)[:id]
  # Hacker is the second card; its opaque silhouette must not reveal a tooltip.
  args.inputs.mouse.x = 352
  args.inputs.mouse.y = 460
  game.instance_variable_set(:@tooltip, nil)
  args.outputs[:nest_scene].primitives.clear
  game.glossary_screen
  assert.equal! nil, game.instance_variable_get(:@tooltip)
  game.glossary_discover('hacker')
  game.glossary_screen
  assert.equal! 'hacker', game.instance_variable_get(:@tooltip)[:id]
end

def test_glossary_card_choices_never_mix_in_an_unknown_card args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  # A choice outside the next box holds only researched cards: the stranger
  # of the player arrives through the box alone, never mixed in here.
  100.times do
    options = game.glossary_choice_cards
    assert.equal! 3, options.length
    assert.equal! 3, options.uniq.length
    assert.equal! 0, options.count { |id| !game.glossary_seen.include?(id) }
    assert.true! (options & SnakeNestGlossary::GLOSSARY_SPECIAL).empty?
  end
  game.begin_bonus(:cards, :map)
  options = game.instance_variable_get(:@bonus_choices)
  assert.true! options.all? { |id| game.glossary_seen.include?(id) }
  game.instance_variable_set(:@transition, { to: :bonus, elapsed: 15 })
  game.glossary_reveal_choices
  game.instance_variable_set(:@transition, nil)
  game.glossary_reveal_choices
  assert.true! (game.instance_variable_get(:@bonus_new_ids) || []).empty?
  game.instance_variable_set(:@glossary_seen, Main::CARDS.keys.dup)
  assert.equal! 3, game.glossary_choice_cards.length
  assert.equal! 0, game.glossary_choice_cards.count { |id| !game.glossary_seen.include?(id) }
end

def test_glossary_offline_enemy_deck_holds_no_ordinary_stranger args, assert
  game = new_game
  game.tick args
  # A stranger comes through the next box of the run, never out of the draw.
  100.times do
    deck = game.glossary_offline_enemy_deck
    unknown = deck.select { |id| !game.glossary_seen.include?(id) }
    assert.equal! 0, unknown.length
  end
  game.instance_variable_set(:@glossary_seen, Main::CARDS.keys.dup)
  assert.equal! 0, game.glossary_offline_enemy_deck.count { |id| !game.glossary_seen.include?(id) }
end

def test_glossary_new_badge_follows_first_enemy_play_online_and_offline args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@run_difficulty, :tutorial)
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@player, [nil, nil, nil, nil])
  game.instance_variable_set(:@enemy_energy, 5)
  game.instance_variable_set(:@enemy_hand, ['poison'])
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_play, duration: 2 }])
  game.update_battle_animation
  event = game.instance_variable_get(:@animation)
  assert.equal! 'poison', event[:id]
  assert.equal! true, event[:glossary_new]
  assert.true! game.glossary_seen.include?('poison')
  game.update_battle_animation
  assert.equal! true, game.instance_variable_get(:@enemy)[event[:lane]][:glossary_new]
  game.instance_variable_set(:@screen, :online_battle)
  view = { 'player' => 0, 'turn' => 1, 'me' => { 'board' => [nil, nil, nil, nil], 'energy' => 2 }, 'enemy' => { 'board' => [nil, nil, nil, nil], 'energy' => 3, 'hand_count' => 1 } }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_animation, nil)
  game.instance_variable_set(:@net_steps, [{ type: :place, owner: :enemy, lane: 1, id: 'armor', unit: { 'id' => 'armor', 'hp' => 5, 'max_hp' => 5 }, energy: 1, duration: 2 }])
  game.update_online_animation
  assert.true! game.glossary_seen.include?('armor')
  assert.equal! true, game.instance_variable_get(:@net_animation)[:glossary_new]
  game.glossary_online_board(view)
  assert.equal! 'armor', game.instance_variable_get(:@glossary_online_new)[1]
  game.update_online_animation
  game.glossary_online_board(view)
  assert.equal! 'armor', game.instance_variable_get(:@glossary_online_new)[1]
  view['enemy']['board'][1] = nil
  game.glossary_online_board(view)
  assert.equal! nil, game.instance_variable_get(:@glossary_online_new)[1]
end

def test_glossary_legacy_migration_and_special_rewards args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, ['snake', 'snake', 'double', 'alpha', 'poison'])
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@enemy, [{ id: 'hacker' }, nil, nil, nil])
  game.instance_variable_set(:@enemy_hand, ['armor', 'cobra', 'flyer'])
  game.instance_variable_set(:@enemy_draw, ['armor', 'cobra', 'moon', 'snake'])
  game.glossary_migrate_legacy
  assert.true! game.glossary_seen.include?('poison')
  assert.true! game.glossary_seen.include?('hacker')
  remaining = game.instance_variable_get(:@enemy_hand) + game.instance_variable_get(:@enemy_draw)
  assert.true! remaining.count { |id| !game.glossary_seen.include?(id) } <= 1
  game.instance_variable_set(:@progress_loaded, true)
  game.instance_variable_set(:@account_id, 'example')
  game.instance_variable_set(:@account_confirmed_email, 'a@example.com')
  game.instance_variable_set(:@glitch_reward_granted, false)
  assert.true! game.grant_hacker_email_voucher
  assert.true! game.glossary_seen.include?('glitch_hacker')
end

def test_glossary_treasure_vouchers_do_not_reveal_unseen_cards args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  30.times do
    game.begin_bonus(:treasure, :map)
    choices = game.instance_variable_get(:@bonus_choices)
    assert.equal! 2, choices.length
    assert.true! choices.all? { |id| game.glossary_seen.include?(id) }
  end
end

def test_glossary_online_badge_snapshot_roundtrip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@glossary_online_new, { 1 => 'poison' })
  snapshot = game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))
  assert.equal!({ 1 => 'poison' }, snapshot[:glossary_online_new])
  game.progress_validate_snapshot(DR.parse_json(game.progress_snapshot_json))
end

def test_resource_eight_cards_and_selection_pool args, assert
  game = new_game
  game.tick args
  active = SnakeNestResourceCards::ACTIVE_CARDS
  assert.equal! ['mouse', 'hacker', 'snake', 'double', 'alpha', 'flyer', 'siren', 'glitch_hacker'], active
  assert.equal! ['snake', 'double', 'alpha', 'flyer', 'siren'], game.glossary_regular_cards
  100.times do
    assert.true! game.glossary_choice_cards.all? { |id| active.include?(id) }
    assert.true! game.glossary_offline_enemy_deck.all? { |id| active.include?(id) }
  end
  game.instance_variable_set(:@glossary_seen, active.dup)
  game.instance_variable_set(:@screen, :glossary)
  game.instance_variable_set(:@tooltip, nil)
  args.outputs[:nest_scene].primitives.clear
  game.glossary_screen
  assert.equal! 8, game.instance_variable_get(:@card_index)
end

def test_tooltip_plate_is_the_nine_slice_of_the_drop args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.tooltip_plate(100, 500, 430, 300)
  prims = args.outputs[:nest_scene].primitives
  sheet = SnakeNestResourceCards::TOOLTIP_SHEET
  assert.equal! 'sprites/nest/resources_c1f3ec3/ui/tooltips/box_spritesheet.png', sheet
  slices = prims.select { |p| p[:path] == sheet }
  assert.equal! 9, slices.length
  # The sheet is 69x81 and the artist cut it at columns 31 and 37 and at rows 42
  # and 49: three columns of 30, 5 and 30 art pixels and three bands of 41, 6
  # and 30, so only the 5x6 middle of the container stretches.
  assert.equal! [[1, 30], [32, 5], [38, 30]], slices.map { |p| [p[:source_x], p[:source_w]] }.uniq
  assert.equal! [[100, 60], [160, 310], [470, 60]], slices.first(3).map { |p| [p[:x], p[:w]] }
  head = slices[0, 3]
  body = slices[3, 3]
  foot = slices[6, 3]
  assert.equal! [[418, 82, 39, 41]], head.map { |p| [p[:y], p[:h], p[:source_y], p[:source_h]] }.uniq
  assert.equal! [[260, 158, 32, 6]], body.map { |p| [p[:y], p[:h], p[:source_y], p[:source_h]] }.uniq
  assert.equal! [[200, 60, 1, 30]], foot.map { |p| [p[:y], p[:h], p[:source_y], p[:source_h]] }.uniq
  # The sheet brings its own black fill, so the plate adds no rectangle of its
  # own: the 1-pixel gaps of the art have to stay gaps.
  assert.equal! 0, prims.count { |p| p[:path] == :solid }
  # A plate is never thinner than the container of the drop, 81 art rows.
  args.outputs[:nest_scene].primitives.clear
  game.tooltip_plate(0, 100, 430, 10)
  foot = args.outputs[:nest_scene].primitives.find { |p| p[:source_y] == 1 && p[:source_h] == 30 }
  assert.equal! 100 - SnakeNestResourceCards::TOOLTIP_MIN_H, foot[:y]
  assert.equal! SnakeNestResourceCards::TOOLTIP_MIN_H - 82 - 60,
                args.outputs[:nest_scene].primitives.find { |p| p[:source_y] == 32 }[:h]
end

def test_the_tooltip_plate_stretches_only_its_sides_and_its_centre args, assert
  game = new_game
  game.tick args
  sheet = SnakeNestResourceCards::TOOLTIP_SHEET
  # The nine pieces of one plate, as [source_x, source_y, w, h].
  pieces = lambda do |width, height|
    args.outputs[:nest_scene].primitives.clear
    game.tooltip_plate(0, height + 20, width, height)
    args.outputs[:nest_scene].primitives
        .select { |p| p.is_a?(Hash) && p[:path] == sheet }
        .map { |p| [p[:source_x], p[:source_y], p[:w], p[:h]] }
  end
  pick = ->(list, sx, sy) { list.find { |p| p[0] == sx && p[1] == sy } }
  narrow = pieces.call(200, 300)
  wide = pieces.call(400, 500)
  assert.equal! 9, narrow.length
  # A corner is used exactly as the artist drew it, at any size of the box.
  [[1, 39], [38, 39], [1, 1], [38, 1]].each do |sx, sy|
    a = pick.call(narrow, sx, sy)
    b = pick.call(wide, sx, sy)
    assert.true! !!a && !!b, "corner #{sx},#{sy} is drawn"
    assert.equal! [a[2], a[3]], [b[2], b[3]], "the corner at #{sx},#{sy} never changes"
  end
  # The top and the bottom stretch along the top and the bottom only.
  [39, 1].each do |sy|
    a = pick.call(narrow, 32, sy)
    b = pick.call(wide, 32, sy)
    assert.equal! a[3], b[3], "the band at #{sy} keeps its height"
    assert.true! b[2] > a[2], "the band at #{sy} grows along its own side"
  end
  # The left and the right stretch along the left and the right only.
  [1, 38].each do |sx|
    a = pick.call(narrow, sx, 32)
    b = pick.call(wide, sx, 32)
    assert.equal! a[2], b[2], "the side at #{sx} keeps its width"
    assert.true! b[3] > a[3], "the side at #{sx} grows along its own side"
  end
  # Only the centre takes both directions, and that is how the content fits.
  a = pick.call(narrow, 32, 32)
  b = pick.call(wide, 32, 32)
  assert.true! b[2] > a[2] && b[3] > a[3], 'the centre stretches both ways'
  # The box is the artist's own 67x79 art pixels at the smallest size, so the
  # pieces reassemble into the picture without a single pixel being cut.
  assert.equal! [SnakeNestResourceCards::TOOLTIP_SCALE * 65, SnakeNestResourceCards::TOOLTIP_SCALE * 77],
                [SnakeNestResourceCards::TOOLTIP_MIN_W, SnakeNestResourceCards::TOOLTIP_MIN_H]
end

def test_map_node_tooltip_hangs_its_text_under_the_divider args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@map, { node: :door_in, bonuses: Main::MAP_BONUSES })
  sheet = SnakeNestResourceCards::TOOLTIP_SHEET
  checked = 0
  Main::MAP_NODES.each_key do |key|
    args.outputs[:nest_scene].primitives.clear
    game.map_node_tooltip(key)
    prims = args.outputs[:nest_scene].primitives
    plate = prims.select { |p| p.is_a?(Hash) && p[:path] == sheet }
    next if plate.empty?
    top = plate.map { |p| p[:y] + p[:h] }.max
    height = top - plate.map { |p| p[:y] }.min
    body = prims.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') && p[:b] == 190 }
    lines = body.map { |p| p[:y] }.uniq.length
    # The content of the body is centred in the cell the artist drew for it: the
    # inside of that cell starts 54 pixels under the top of the plate and ends 32
    # pixels over its bottom, and the air above the first row and under the last
    # one is the same.
    # The first row of the body opens the pink band of the plate, and the plate is
    # the content plus the head over it and the foot under it.
    first = top - body.map { |p| p[:y] + p[:h] }.max
    assert.equal! SnakeNestResourceCards::TOOLTIP_BODY_INK, first, "#{key}: first line"
    content = SnakeNestResourceCards::TOOLTIP_TEXT_H + ((lines - 1) * SnakeNestResourceCards::TOOLTIP_LINE)
    wanted = SnakeNestResourceCards::TOOLTIP_BODY_INK + content + SnakeNestResourceCards::TOOLTIP_TAIL
    assert.equal! [SnakeNestResourceCards::TOOLTIP_MIN_H, wanted].max, height, "#{key}: the plate fits its content"
    last = top - body.map { |p| p[:y] }.min
    assert.true! last - 2 <= height - SnakeNestResourceCards::TOOLTIP_PINK_BOTTOM,
                 "#{key}: the ink of the last line stays in the pink band"
    # The plate of every node stays inside the frame, the doors at the ends of
    # the map included.
    assert.true! plate.all? { |p| p[:x] >= 0 && p[:x] + p[:w] <= 1280 }, key.to_s
    assert.true! plate.all? { |p| p[:y] >= 0 && p[:y] + p[:h] <= 720 }, key.to_s
    checked += 1
  end
  assert.true! checked > 4
end

# The blueprint marks the container the text lives in: the plate is as wide as
# the content plus that container, its title and body are centred in it, and only
# the description of a card keeps its lines on the left.
# info.txt of the drop: the size of a tooltip is what the content of its pink
# area needs. So a plate is fitted to its content: the glyph cells of the widest
# line are the pink column, the ink of the body is the pink band, and the plate is
# exactly the caps, the head and the foot plus that content - no more, no less.
def test_the_plate_is_fitted_to_the_content_of_its_pink_area args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  cap = SnakeNestResourceCards::TOOLTIP_INSET
  head = SnakeNestResourceCards::TOOLTIP_BODY_INK
  tail = SnakeNestResourceCards::TOOLTIP_TAIL
  grown = []
  # A row of growing widths, then a row of growing heights.
  cases = [[1, 1], [2, 1], [4, 1], [10, 1], [25, 1], [34, 1]]
  cases += [[10, 2], [10, 3], [10, 5], [10, 7]]
  cases.each do |chars, rows|
    title = 'T' * [chars, 5].min
    lines = (0...rows).map { 'X' * chars }
    blocks = lines.map { |line| { lines: [line] } }
    widest = [blocks.map { |b| b[:lines].first.length }.max, title.length].max
    wanted_w = [Main::TOOLTIP_MIN_W, (12 * widest) + (2 * cap)].max
    wanted_h = [Main::TOOLTIP_MIN_H,
                head + SnakeNestResourceCards::TOOLTIP_TEXT_H +
                  ((rows - 1) * SnakeNestResourceCards::TOOLTIP_LINE) + tail].max
    args.outputs[:nest_scene].primitives.clear
    width = game.tooltip_width(title, blocks)
    height = game.tooltip_content_height(blocks)
    assert.equal! wanted_w, width, "#{chars}x#{rows}: the plate is the content plus the caps"
    assert.equal! wanted_h, height, "#{chars}x#{rows}: the plate is the content plus the head and the foot"
    game.tooltip_plate(0, height, width, height)
    game.tooltip_title(0, height, title, width)
    game.tooltip_body(0, height, blocks, width, true, height)
    prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
    glyphs = prims.select { |p| p[:path].to_s.include?('dinowyde_wip') }
    # The glyph cells of the widest line are the pink column, to the pixel.
    left = glyphs.map { |p| p[:x] }.min
    right = glyphs.map { |p| p[:x] + p[:w] }.max
    assert.equal! cap, left, "#{chars}x#{rows}: the content does not start in the pink column"
    assert.equal! width - cap, right, "#{chars}x#{rows}: the content does not end in the pink column"
    # The title opens the pink row of the head band, the body opens the pink band
    # of the middle one, and the ink of the last row closes it: the plate ends 58
    # pixels under that ink, the foot of the sheet plus the two rows of the cell.
    tops = glyphs.map { |p| height - (p[:y] + p[:h]) }.uniq.sort
    assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK, tops.first,
                  "#{chars}x#{rows}: the title is not in its pink row"
    assert.equal! SnakeNestResourceCards::TOOLTIP_PINK_TOP, tops[1] + 2,
                  "#{chars}x#{rows}: the body does not open the pink band"
    assert.equal! height - SnakeNestResourceCards::TOOLTIP_PINK_BOTTOM, tops.last + 14,
                  "#{chars}x#{rows}: the last line does not close the pink band"
    assert.equal! rows + 1, tops.length, "#{chars}x#{rows}: every row of the content is drawn"
    grown << [chars, rows, width, height]
  end
  # Wider lines make a wider plate and leave its height alone, more rows make a
  # taller plate and leave its width alone, and the box of the drop is the floor.
  # One glyph cell is twelve pixels, so the smallest plate with a content is a
  # cell wider than that floor: its pink column is exactly the cell.
  assert.equal! [1, 1, 12 + (2 * cap), Main::TOOLTIP_MIN_H], grown.first
  assert.true! grown.first[2] >= Main::TOOLTIP_MIN_W, 'the box of the drop is the floor'
  wide = grown.first(6)
  tall = grown.last(4)
  assert.true! wide.each_cons(2).all? { |a, b| b[2] > a[2] }, 'a wider line does not widen the plate'
  assert.equal! 1, wide.map { |c| c[3] }.uniq.length, 'a wider line changes the height'
  assert.true! tall.each_cons(2).all? { |a, b| b[3] > a[3] }, 'another row does not heighten the plate'
  assert.equal! 1, tall.map { |c| c[2] }.uniq.length, 'another row changes the width'
end

# The example of the drop ("тултип пример 1 символ") is a tooltip with one
# character in its title and one in its body: the smallest plate there is. Its
# measurements are the ones the whole layout is built from, so they are pinned
# here in the words of the picture: 67 x 79 art pixels of the sheet at two
# screen pixels each, the cells 16 art pixels in from the edge, the title in its
# one glyph row, the body centred in its cell, and the one character of the body
# exactly on the pink cell of content_container.png, rows 84-96, centred on 67.
def test_the_smallest_tooltip_is_the_example_of_the_drop args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  game.tooltip_plate(0, 154, 132, 154)
  game.tooltip_title(0, 154, 'M', 132)
  game.tooltip_body(0, 154, [{ lines: ['M'] }], 132, true, 154)
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  slices = prims.select { |p| p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
  assert.equal! 9, slices.length
  assert.equal! 132, slices.map { |p| p[:x] + p[:w] }.max - slices.map { |p| p[:x] }.min
  assert.equal! 154, slices.map { |p| p[:y] + p[:h] }.max - slices.map { |p| p[:y] }.min
  glyphs = prims.select { |p| p[:path].to_s.include?('dinowyde_wip') }
  assert.equal! 2, glyphs.length
  title = glyphs.max_by { |p| p[:y] }
  body = glyphs.min_by { |p| p[:y] }
  # The title fills its cell: one glyph row, 32 pixels under the top of the plate.
  assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK, 154 - (title[:y] + title[:h])
  assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK + SnakeNestResourceCards::TOOLTIP_TEXT_H,
                154 - title[:y]
  # The body's glyph row is 80..96, so its ink - two pixels inside the row - is
  # the pink band of the drop, 82..94.
  assert.equal! SnakeNestResourceCards::TOOLTIP_BODY_INK, 154 - (body[:y] + body[:h])
  assert.equal! SnakeNestResourceCards::TOOLTIP_BODY_INK + SnakeNestResourceCards::TOOLTIP_TEXT_H,
                154 - body[:y]
  assert.equal! SnakeNestResourceCards::TOOLTIP_PINK_TOP, (154 - (body[:y] + body[:h])) + 2,
                'the ink of the body is on the pink rows'
  assert.equal! 94, 154 - SnakeNestResourceCards::TOOLTIP_PINK_BOTTOM + 0, 'the pink band ends here'
  # Both are centred on the plate, which is where the pink cell of the drop is.
  [title, body].each do |glyph|
    assert.equal! 132 / 2, glyph[:x] + (glyph[:w] / 2), 'a glyph of the example is not centred'
  end
  # The one glyph cell of each row is the pink column of the plate, 60 .. 72.
  assert.equal! SnakeNestResourceCards::TOOLTIP_INSET, title[:x]
  assert.equal! 132 - SnakeNestResourceCards::TOOLTIP_INSET, title[:x] + title[:w]
  assert.equal! title[:x], body[:x]
end

# info.txt of the drop: the pink cell of content_container.png is the area the
# text and the content go into, and the size of a tooltip is what that content
# needs. So every glyph and every sigil icon of every tooltip sits inside the
# pink area of its own plate, and the plate is exactly that area plus the caps,
# the head and the foot that the nine slice never stretches.
def test_nothing_of_a_tooltip_leaves_the_pink_area_of_its_plate args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  sheet = SnakeNestResourceCards::TOOLTIP_SHEET
  checked = 0
  visits = Main::CARDS.keys.map { |id| [:card, id] }
  game.instance_variable_set(:@map, { node: :door_in, bonuses: Main::MAP_BONUSES })
  visits += Main::MAP_NODES.each_key.map { |key| [:node, key] }
  visits.each do |kind, id|
    args.outputs[:nest_scene].primitives.clear
    if kind == :card
      game.resource_render_tooltip({ id: id, x: 400, y: 300 })
      title = game.translate(Main::CARDS[id][:name].to_s)
    else
      game.map_node_tooltip(id)
      title = game.translate(game.map_node_title(id))
    end
    prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
    plate = prims.select { |p| p[:path] == sheet }
    next if plate.empty?
    left = plate.map { |p| p[:x] }.min
    right = plate.map { |p| p[:x] + p[:w] }.max
    top = plate.map { |p| p[:y] + p[:h] }.max
    bottom = plate.map { |p| p[:y] }.min
    height = top - bottom
    cap = SnakeNestResourceCards::TOOLTIP_INSET
    pink_left = left + cap
    pink_right = right - cap
    pink_top = SnakeNestResourceCards::TOOLTIP_PINK_TOP
    pink_bottom = height - SnakeNestResourceCards::TOOLTIP_PINK_BOTTOM
    assert.true! pink_right > pink_left, "#{id}: the container has a width"
    assert.true! pink_bottom >= pink_top, "#{id}: the container has a height"
    title_row = prims.find do |p|
      p[:path].to_s.include?('dinowyde_wip') && !title.empty? && p[:semantic_text].to_s == title
    end
    assert.true! !!title_row, "#{id}: the plate carries its title"
    carried = prims.select do |p|
      path = p[:path].to_s
      path.include?('dinowyde_wip') || path.include?('/sigils/')
    end
    carried.each do |p|
      # A glyph cell keeps a pixel free on each side and two rows at the top and
      # the bottom: that transparent margin may hang over, the ink may not.
      icon = p[:path].to_s.include?('/sigils/')
      pad_x = 0
      pad_y = icon ? 0 : 2
      ink_top = top - (p[:y] + p[:h]) + pad_y
      ink_bottom = top - p[:y] - pad_y
      ink_left = p[:x] + pad_x
      ink_right = p[:x] + p[:w] - pad_x
      what = "#{id}: #{p[:semantic_text] || p[:path]}"
      assert.true! ink_left >= pink_left && ink_right <= pink_right,
                   "#{what} leaves the pink column (#{ink_left}..#{ink_right} of #{pink_left}..#{pink_right})"
      if title_row && p[:y] == title_row[:y]
        # The title is the pink row of the head band, one glyph row high.
        assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK, ink_top - pad_y,
                     "#{what} is not in the title cell"
        assert.equal! SnakeNestResourceCards::TOOLTIP_TITLE_INK + SnakeNestResourceCards::TOOLTIP_TEXT_H,
                     ink_bottom + pad_y, "#{what} is not in the title cell"
      else
        assert.true! ink_top >= pink_top,
                     "#{what} starts above the container (#{ink_top} < #{pink_top})"
        assert.true! ink_bottom <= pink_bottom,
                     "#{what} runs past the container (#{ink_bottom} > #{pink_bottom} of #{height})"
      end
    end
    checked += 1
  end
  assert.true! checked > 20, "checked #{checked} tooltips"
end

def test_the_tooltip_takes_the_size_of_the_content_in_its_container args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  sheet = SnakeNestResourceCards::TOOLTIP_SHEET

  def tooltip_box(game, args, sheet)
    prims = args.outputs[:nest_scene].primitives
    slices = prims.select { |p| p.is_a?(Hash) && p[:path] == sheet }
    left = slices.map { |p| p[:x] }.min
    right = slices.map { |p| p[:x] + p[:w] }.max
    [left, right - left, prims]
  end

  args.outputs[:nest_scene].primitives.clear
  game.resource_render_tooltip({ id: 'snake', x: 400, y: 300 })
  plain = tooltip_box(game, args, sheet)
  args.outputs[:nest_scene].primitives.clear
  game.resource_render_tooltip({ id: 'hacker', x: 400, y: 300 })
  rich = tooltip_box(game, args, sheet)
  assert.true! plain[1] >= Main::TOOLTIP_MIN_W, 'a plate is never narrower than the container of the drop'
  assert.true! rich[1] >= plain[1], 'the longer description takes the wider plate'
  assert.true! rich[1] <= Main::TOOLTIP_MAX_W
  # The plate is the content plus the two caps of the pink area, and the
  # narrowest plate is the container of the drop itself.
  assert.equal! [SnakeNestResourceCards::TOOLTIP_MIN_W, 2 * SnakeNestResourceCards::TOOLTIP_INSET].max,
                game.tooltip_width('', [])
  assert.equal! [24 + (2 * SnakeNestResourceCards::TOOLTIP_INSET), SnakeNestResourceCards::TOOLTIP_MIN_W].max,
                game.tooltip_width('X', [{ lines: ['hi'] }])
  assert.true! game.tooltip_width('X', [{ lines: ['a much longer line of text'] }]) > Main::TOOLTIP_MIN_W
  # The description of a card stays on the left, its title is centred.
  head = rich[2].find { |p| p.is_a?(Hash) && p[:semantic_text].to_s == 'HACKER' }
  assert.equal! true, head[:x] > rich[0] + 100
  icon = rich[2].find { |p| p.is_a?(Hash) && p[:path].to_s.include?('/sigils/') }
  assert.equal! rich[0] + SnakeNestResourceCards::TOOLTIP_INSET, icon[:x]
  rule = rich[2].select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') && p[:b] == 190 }
  assert.true! rule.any? { |p| p[:x] >= icon[:x] + Main::TOOLTIP_ICON + 8 }, 'a rule of a sigil keeps its icon clear'

  # A node tooltip centres every line of its body in the container of the plate.
  game.instance_variable_set(:@map, { node: :door_in, bonuses: Main::MAP_BONUSES })
  args.outputs[:nest_scene].primitives.clear
  game.map_node_tooltip(:skull1)
  map = tooltip_box(game, args, sheet)
  lines = map[2].select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') }
  assert.true! lines.length > 8
  assert.true! lines.all? { |p| p[:x] >= map[0] + Main::TOOLTIP_INSET && p[:x] + p[:w] <= map[0] + map[1] - Main::TOOLTIP_INSET },
    'a line of the tooltip leaves the container'
  lines.group_by { |p| p[:y] }.each_value do |line|
    edges = line.map { |p| p[:x] + (p[:w] / 2.0) }.minmax
    assert.true! ((edges[0] + edges[1]) / 2.0 - (map[0] + (map[1] / 2.0))).abs <= 6, 'a line is not centred'
  end
  # The title of the node is centred as well, inside its own container.
  title = map[2].find { |p| p.is_a?(Hash) && p[:semantic_text].to_s == 'CARD BATTLE' }
  assert.true! (title[:x] - ((map[0] + (map[1] / 2.0)) - (10 * Main::GLYPH_CELL_W / 2))).abs <= 12
end

def test_resource_tooltip_paragraphs_follow_effective_sigils args, assert
  game = new_game
  game.tick args
  args.outputs[:nest_scene].primitives.clear
  tip = { id: 'double', x: 30, y: 250, entry: { sigils: ['ALPHA', 'ALPHA', 'GLITCH', 'BALLAST'] } }
  game.resource_render_tooltip(tip)
  plates = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
  assert.equal! 9, plates.length
  assert.equal! 0, args.outputs[:nest_scene].primitives.count { |p| p.is_a?(Hash) && p[:primitive_marker] == :border }
  paths = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].is_a?(String) && p[:path].include?('/sigils/') }.map { |p| p[:path] }
  assert.equal! ['001.png', '001.png', '004.png'], paths.map { |path| path.split('/').last }
  assert.equal! ['GLITCH', 'HACKER'], game.resource_tooltip_sigils({ id: 'hacker' })
  assert.equal! ['NUTRITIOUS'], game.resource_tooltip_sigils({ id: 'mouse' })
  assert.equal! [], game.resource_tooltip_sigils({ id: 'snake' })
end

def test_resource_card_art_and_names args, assert
  game = new_game
  game.tick args
  assert.equal! ['CREEP', 'DOUBLET', 'DRAGON'], ['snake', 'double', 'flyer'].map { |id| Main::CARDS[id][:name] }
  SnakeNestResourceCards::RESOURCE_ART.each do |id|
    primitives = []
    game.resource_card_art(primitives, id)
    expected = SnakeNestResourceCards::CARD_ART_PACK[id] || "sprites/nest/resources_68567c3/cards/#{id}.png"
    assert.equal! expected, primitives[0][:path]
    assert.equal! [26, 42], [primitives[0][:w], primitives[0][:h]]
  end
end

def test_breadcrumbs_stay_above_the_transition_fade args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :settings)
  game.instance_variable_set(:@in_tick, true)
  game.switch_screen(:sound_settings)
  assert.true! game.instance_variable_get(:@transition)
  game.tick args
  before = args.outputs.primitives.length
  game.present_scene
  primitives = args.outputs.primitives[before..-1]
  fade = primitives.index { |p| p.is_a?(Hash) && p[:a].is_a?(Numeric) && p[:path].to_s.include?('background/frames') }
  crumb = primitives.index { |p| p.is_a?(Hash) && p[:angle] == 90 }
  assert.true! fade
  assert.true! crumb
  assert.true! crumb > fade
  # The strip is not duplicated inside the scene that the fade covers.
  scene_glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:angle] == 90 }
  assert.equal! 0, scene_glyphs.length
  overlay = game.instance_variable_get(:@breadcrumb_primitives)
  assert.true! overlay.any? { |p| p.is_a?(Hash) && [p[:x], p[:y], p[:w], p[:h]] == [0, 16, 30, 704] }
  assert.true! overlay.select { |p| p.is_a?(Hash) && p[:angle] == 90 }.length > 10
  # The strip never disappears, not even over a fight; a hunt keeps its own
  # path there instead of a play path.
  game.instance_variable_set(:@screen, :battle)
  assert.true! game.breadcrumb_overlay(false).length > 10
  assert.equal! ['SN', 'PAUSE MENU', 'HUNT'], game.breadcrumb_path.map { |crumb| crumb[0] }
end

def test_vertical_breadcrumbs_rotate_and_link_from_bottom args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :sound_settings)
  game.instance_variable_set(:@language, 'en')
  def game.breadcrumb_navigate(destination); @breadcrumb_selected = destination; end
  args.inputs.mouse.x = 12
  args.inputs.mouse.y = 19
  game.instance_variable_set(:@click, args.inputs.mouse)
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(true)
  assert.equal! :auth_choice, game.instance_variable_get(:@breadcrumb_selected)
  glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:angle] == 90 && p[:path].to_s.include?('dinowyde_wip') }
  assert.true! glyphs.length > 10
  assert.equal! [9, 16], [glyphs[0][:x], glyphs[0][:y]]
  assert.equal! 12, glyphs[1][:y] - glyphs[0][:y]
  assert.equal! 'SN', glyphs[0][:semantic_text]
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && [p[:x], p[:y], p[:w], p[:h]] == [0, 16, 30, 704] }
  # Second crumb starts after SN and separator; the current crumb is not a link.
  game.instance_variable_set(:@breadcrumb_selected, nil)
  args.inputs.mouse.y = 18 + 24 + 36 + 1
  game.breadcrumbs(true)
  assert.equal! :menu, game.instance_variable_get(:@breadcrumb_selected)
  game.instance_variable_set(:@breadcrumb_selected, nil)
  args.inputs.mouse.y = 18 + 24 + 36 + 48 + 36 + 96 + 36 + 1
  game.breadcrumbs(true)
  assert.equal! nil, game.instance_variable_get(:@breadcrumb_selected)
  game.instance_variable_set(:@language, 'ru')
  assert.equal! 'ЗВУК', game.translate('SOUND')
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(false)
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'ЗВУК' && p[:angle] == 90 }
end

# The drop ships the strip's palette as three swatches and an arrow swatch:
# ui/text/breadcrumbs/text_color/{can_be_chosen,cant_be_chosen,hover}.png and
# ui/text/breadcrumbs/arrow.png. A crumb that leads somewhere is painted with
# the first, the one under the cursor with the third, and a crumb that leads
# nowhere - the current screen, and both crumbs of an open pause - with the
# second. Arrows never change colour.
def test_breadcrumbs_use_the_palette_of_the_drop args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :sound_settings)
  assert.equal! [0, 170, 170], SnakeNestBreadcrumbs::CRUMB_CAN
  assert.equal! [0, 85, 85], SnakeNestBreadcrumbs::CRUMB_CANT
  assert.equal! [0, 255, 255], SnakeNestBreadcrumbs::CRUMB_HOVER
  assert.equal! [0, 85, 85], SnakeNestBreadcrumbs::CRUMB_ARROW
  colours = lambda do
    args.outputs[:nest_scene].primitives.grep(Hash)
        .select { |p| p[:angle] == 90 && p[:path].to_s.include?('dinowyde_wip') }
        .map { |p| [[p[:r], p[:g], p[:b]], p[:semantic_text]] }
  end
  args.inputs.mouse.x = -10
  args.inputs.mouse.y = -10
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(false)
  glyphs = colours.call
  # SN is a link, AUDIO is the screen the player is on, and both arrows are dim.
  first = glyphs.find { |colour, text| text == 'SN' }
  last = glyphs.find { |colour, text| text == 'AUDIO' }
  assert.equal! SnakeNestBreadcrumbs::CRUMB_CAN, first[0]
  assert.equal! SnakeNestBreadcrumbs::CRUMB_CANT, last[0]
  arrows = glyphs.select { |colour, text| text == ' > ' }.map { |colour, _| colour }
  assert.equal! 3, arrows.length
  assert.equal! [SnakeNestBreadcrumbs::CRUMB_ARROW], arrows.uniq
  # The crumb under the cursor takes the hover colour, arrows included.
  args.inputs.mouse.x = 12
  args.inputs.mouse.y = 19
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(false)
  glyphs = colours.call
  assert.equal! SnakeNestBreadcrumbs::CRUMB_HOVER, glyphs.find { |_, text| text == 'SN' }[0]
  assert.equal! [SnakeNestBreadcrumbs::CRUMB_ARROW],
               glyphs.select { |_, text| text == ' > ' }.map { |colour, _| colour }.uniq
  # The current screen never answers the cursor.
  args.inputs.mouse.y = 18 + 24 + 36 + 48 + 36 + 96 + 36 + 1
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(false)
  assert.equal! SnakeNestBreadcrumbs::CRUMB_CANT, colours.call.find { |_, text| text == 'AUDIO' }[0]
end

# The pause of a hunt is a state of its own: while it stands, neither SN nor
# PAUSE MENU can be chosen, so both are painted as "cant be chosen" and neither
# answers a click.
def test_breadcrumbs_of_the_pause_menu_are_not_choosable args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@hunt_pause, :menu)
  def game.breadcrumb_navigate(destination); (@crumb_clicks ||= []) << destination; end
  args.inputs.mouse.x = 12
  args.inputs.mouse.y = 19
  game.instance_variable_set(:@click, args.inputs.mouse)
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(true)
  assert.equal! nil, game.instance_variable_get(:@crumb_clicks)
  glyphs = args.outputs[:nest_scene].primitives.grep(Hash)
              .select { |p| p[:angle] == 90 && p[:path].to_s.include?('dinowyde_wip') }
  colours = glyphs.map { |p| [[p[:r], p[:g], p[:b]], p[:semantic_text]] }
  assert.equal! SnakeNestBreadcrumbs::CRUMB_CANT, colours.find { |_, text| text == 'SN' }[0]
  assert.equal! SnakeNestBreadcrumbs::CRUMB_CANT, colours.find { |_, text| text == 'PAUSE MENU' }[0]
  # Without the pause the same crumb is a link again.
  game.instance_variable_set(:@hunt_pause, nil)
  game.instance_variable_set(:@screen, :battle)
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(true)
  assert.equal! [:auth_choice], game.instance_variable_get(:@crumb_clicks)
end

# The drop deleted the Removecard symbol altogether and wrote "remove 1 card"
# into the Campfire node: the node that takes a card out of the hunt is the fire.
def test_the_removal_node_is_the_campfire_of_the_drop args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  assert.equal! 'Campfire', Main::BONUS_ART[:remove]
  game.instance_variable_set(:@map, { bonuses: [:cards, :remove] })
  assert.equal! 'CAMPFIRE', game.map_node_title(:bonus2)
  assert.true! game.map_node_text(:bonus2).to_s.downcase.include?('burn a card')
  # The deleted symbol is not a symbol of the game any more: it left the hue
  # table with its art, and the campfire took its place there.
  assert.true! !Main::BONUS_ART.values.include?('Removecard')
  tables = SnakeNestHueAssets.constants.map { |name| SnakeNestHueAssets.const_get(name) }
                               .select { |value| value.is_a?(Hash) }
  assert.true! tables.any? { |table| table.key?('map/nodes/Campfire.png') }, 'the fire is a symbol of the drop'
  assert.true! tables.none? { |table| table.key?('map/nodes/Removecard.png') }, 'the deleted symbol left with its art'
  # Every symbol of the map still has its art, and the set is the drop's set:
  # three battle symbols and the six encounters, no orphan, and no egress.
  symbols = (Main::MAP_NODES.values.map { |node| node[:art] }.compact + Main::BONUS_ART.values).uniq.sort
  assert.equal! %w[Backpack Bossbattle Campfire Cardbattle Cardchoice Cardmerge Door
                   Duplicatecard Twins].sort, symbols
end

def test_01ed866_card_and_voucher_use_exact_new_layers_and_palette_text args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'snake', false, false, Main::CARD_W, Main::CARD_H, nil, false)
  layers = args.outputs[:nest_card_0].primitives
  assert.equal! 'sprites/nest/resources_01ed866/card/card_frame.png', layers[0][:path]
  assert.equal! 'sprites/nest/resources_68567c3/cards/snake.png', layers[1][:path]
  assert.true! !layers.any? { |v| v.is_a?(Hash) && v[:path].to_s.include?('card_layout/frame_') }
  glyphs = layers.select { |v| v.is_a?(Hash) && v[:path] == 'sprites/nest/fonts/dinowyde_vertical.png' }
  assert.equal! 5, glyphs.length
  # The name is part of the card's texture, which is built before the scene
  # pass, so it carries the colour of the palette already: the documented cyan
  # turned by the shift of the screen it is drawn on.
  named = game.hue_shift_color([0, 255, 255])
  assert.true! glyphs.all? { |v| [v[:r], v[:g], v[:b]] == named && v[:angle].nil? }
  assert.true! glyphs.all? { |v| v[:source_w] == 8 && v[:source_h] == 6 && v[:w] == 8 && v[:h] == 6 }
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_voucher_0].primitives.clear
  game.voucher(100, 100, 'snake', Main::CARD_W, Main::CARD_H, false)
  voucher = args.outputs[:nest_voucher_0].primitives
  assert.equal! 'sprites/nest/resources_01ed866/card/voucher_frame.png', voucher[0][:path]
  assert.true! !voucher.any? { |v| v.is_a?(Hash) && v[:path].to_s.include?('card_layout/frame_') }
  assert.true! voucher.select { |v| v.is_a?(Hash) && v[:path] == 'sprites/nest/fonts/dinowyde_vertical.png' }.all? { |v| [v[:r], v[:g], v[:b]] == named }
  args.outputs[:nest_scene].primitives.clear
  game.card_back(100, 100, Main::CARD_W, Main::CARD_H)
  assert.true! args.outputs[:nest_scene].primitives.any? { |v| v.is_a?(Hash) && v[:path] == 'sprites/nest/resources_01ed866/card/back.png' }
end

def test_card_names_match_reference_plate_and_never_overflow args, assert
  game = new_game
  game.tick args
  # Five letter names keep the six pixel pitch of card_example_en.png.
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'mouse', false, false, Main::CARD_W, Main::CARD_H, nil, false)
  glyphs = args.outputs[:nest_card_0].primitives.select { |v| v.is_a?(Hash) && v[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 5, glyphs.length
  assert.equal! 18, glyphs[0][:y]
  assert.equal! 6, glyphs[1][:y] - glyphs[0][:y]
  assert.true! glyphs.all? { |v| v[:x] == 0 && v[:y] >= 14 && v[:y] + v[:h] <= 49 }
  # Six letter names keep the same bottom slot and grow into the top one.
  args.outputs[:nest_card_1].primitives.clear
  game.card(100, 100, 'double', false, false, Main::CARD_W, Main::CARD_H, nil, false)
  glyphs = args.outputs[:nest_card_1].primitives.select { |v| v.is_a?(Hash) && v[:path] == SnakeNestResourceCards::VERTICAL_FONT }
  assert.equal! 6, glyphs.length
  assert.equal! 18, glyphs[0][:y]
  assert.equal! 48, glyphs[5][:y]
  assert.equal! 6, glyphs[1][:y] - glyphs[0][:y]
  assert.true! glyphs.all? { |v| v[:y] >= 18 && v[:y] + v[:h] <= 54 }
  # Unknown characters still fall back to a glyph instead of a gap.
  assert.true! game.vertical_glyph_source('?').is_a?(Array)
  assert.equal! nil, game.vertical_glyph_source(nil)
end

def test_pixel_perfect_toggle_is_local_and_caps_to_whole_steps args, assert
  game = new_game
  game.tick args
  assert.equal! [[4.0, 400], [3.0, 300], [2.0, 200], [1.5, 150], [1.0, 100]], SnakeNestDisplay::PIXEL_PERFECT_STEPS
  assert.equal! true, game.pixel_perfect_enabled?, 'pixel perfect is the default'
  assert.equal! 100, game.pixel_perfect_enum_for(1.4977)
  assert.equal! 150, game.pixel_perfect_enum_for(1.5)
  assert.equal! 200, game.pixel_perfect_enum_for(2.0)
  assert.equal! 400, game.pixel_perfect_enum_for(9.0)
  assert.equal! 100, game.pixel_perfect_enum_for(1.0)
  assert.equal! 0, game.pixel_perfect_enum_for(0.75), 'small windows fall back to stretch'
  assert.equal! false, game.toggle_pixel_perfect(args)
  assert.equal! false, game.pixel_perfect_enabled?
  assert.equal! true, game.toggle_pixel_perfect(args)
  assert.equal! true, game.pixel_perfect_enabled?
  game.instance_variable_set(:@pixel_perfect, true)
  payload = game.display_payload
  assert.equal! true, DR.parse_json(payload)['pixel_perfect']
  assert.true! !payload.include?(92.chr), 'no escaped quotes in the saved json'
  game.instance_variable_set(:@pixel_perfect, false)
  assert.equal! false, DR.parse_json(game.display_payload)['pixel_perfect']
end

def test_leaderboard_screen_shows_the_renamed_title args, assert
  game = new_game
  game.tick args
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    game.instance_variable_set(:@voucher_top_rows, [])
    game.instance_variable_set(:@voucher_top_error, nil)
    args.outputs[:nest_scene].primitives.clear
    game.voucher_top_screen
    texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
    assert.true! texts.include?(language == 'ru' ? 'ТАБЛИЦА ЛИДЕРОВ' : 'LEADERBOARD'), language
    assert.true! !texts.include?('ONLINE TOP') && !texts.include?('ОНЛАЙН ТОП'), language
  end
end

def test_menu_screens_show_the_snake_nest_wordmark args, assert
  ['menu', 'sn_menu', 'auth_choice'].each do |screen|
    game = new_game
    game.tick args
    game.instance_variable_set(:@screen, screen.to_sym)
    game.instance_variable_set(:@transition, nil)
    args.outputs[:nest_scene].primitives.clear
    case screen
    when 'menu' then game.menu
    when 'sn_menu' then game.sn_menu_screen
    else game.auth_choice_screen
    end
    logo = args.outputs[:nest_scene].primitives.find do |p|
      p.is_a?(Hash) && p[:path].to_s.include?('/logo/snake_nest_logo_')
    end
    assert.true! logo, screen
    assert.equal! [473, 452, 334, 176], [logo[:x], logo[:y], logo[:w], logo[:h]], screen
  end
end

def test_the_email_reminder_keeps_to_its_corner args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  game.instance_variable_set(:@account_confirmed_email, '')
  game.instance_variable_set(:@playtime_server_total, 500)
  game.instance_variable_set(:@playtime_rows, [])
  game.instance_variable_set(:@account_focus, nil)
  assert.equal! true, game.password_reminder_active?
  args.outputs[:nest_scene].primitives.clear
  game.menu
  box = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:x] == Main::REMINDER_X && p[:w] == Main::REMINDER_W }
  assert.true! !!box, 'the reminder is a corner box'
  assert.true! box[:x] < 640 && box[:y] < 360, 'the reminder sits in the lower-left corner'
  # It leaves the top of the menu alone, so the wordmark is drawn again.
  assert.true! box[:y] + box[:h] < 452, 'the reminder stays under the wordmark'
  assert.true! box[:x] + box[:w] <= Main::MENU_BUTTON_X, 'the reminder stops short of the buttons'
end

def test_sn_crumb_opens_the_account_hub_for_a_signed_in_player args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  game.instance_variable_set(:@progress_loaded, true)
  game.breadcrumb_navigate(:auth_choice)
  assert.equal! :sn_menu, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@progress_pending_action)
  assert.equal! '12345678-1234-1234-1234-123456789abc', game.instance_variable_get(:@account_id)
  # Without a signed-in account the crumb still leads to the sign-in screen.
  guest = new_game
  guest.tick args
  guest.instance_variable_set(:@screen, :menu)
  guest.instance_variable_set(:@transition, nil)
  guest.breadcrumb_navigate(:auth_choice)
  assert.equal! :auth_choice, guest.instance_variable_get(:@screen)
end

def test_sn_menu_reads_as_the_root_crumb args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  game.instance_variable_set(:@progress_loaded, true)
  assert.equal! [['SN', :auth_choice], ['MENU', :menu]], game.breadcrumb_path
  game.breadcrumb_navigate(:auth_choice)
  assert.equal! :sn_menu, game.instance_variable_get(:@screen), 'the SN crumb opens the hub'
  # In the hub the strip is the root alone: no MENU hangs under it.
  assert.equal! [['SN', :auth_choice]], game.breadcrumb_path
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumbs(false)
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.equal! ['SN'], texts
  # The hub is the last crumb, so clicking it again does nothing.
  game.instance_variable_set(:@click, TestClick.new(15, 24))
  game.breadcrumbs(true)
  game.instance_variable_set(:@click, nil)
  assert.equal! :sn_menu, game.instance_variable_get(:@screen)
end

def test_sn_menu_lists_play_settings_then_the_profile_actions args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :sn_menu)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  drawn = []
  def game.menu_nav_button(x, y, w, h, text, enabled = true)
    (@drawn_buttons ||= []) << [text, y, w, h]
    false
  end
  game.sn_menu_screen
  buttons = game.instance_variable_get(:@drawn_buttons)
  assert.equal! ['PLAY', 'SETTINGS', 'MY PROFILE', 'SWITCH PROFILE', 'SIGN OUT'], buttons.map(&:first)
  assert.true! buttons.all? { |button| button[2] == Main::SN_MENU_W && button[3] == Main::SN_MENU_H }
  # One pitch for every gap, and the block centred on the lower half of the
  # screen (y 0..360): the wordmark above can never cover a button.
  tops = buttons.map { |button| button[1] }
  gaps = tops.each_cons(2).map { |upper, lower| upper - lower }
  assert.equal! [Main::SN_MENU_PITCH] * 4, gaps
  block_bottom = tops.last
  block_top = tops.first + Main::SN_MENU_H
  assert.true! ((block_bottom + block_top) / 2.0 - 180).abs <= 1, 'the block is centred in the lower half'
  assert.true! block_top < 360, 'and it stays inside that half'
  assert.true! block_top < 452, 'the logo ends at 452, so it clears the buttons'

  # A second instance keeps the drawing audit above out of the click checks.
  clicker = new_game
  clicker.tick args
  clicker.instance_variable_set(:@screen, :sn_menu)
  clicker.instance_variable_set(:@transition, nil)
  clicker.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  click = lambda do |y|
    clicker.instance_variable_set(:@click, TestClick.new(640, y))
    clicker.sn_menu_screen
    clicker.instance_variable_set(:@click, nil)
  end
  # PLAY of the hub opens the menu of the game, not a hunt. The centred
  # five-button block puts its centres at 290, 235, 180, 125 and 70.
  click.call(290)
  assert.equal! :menu, clicker.instance_variable_get(:@screen)
  clicker.instance_variable_set(:@screen, :sn_menu)
  clicker.instance_variable_set(:@transition, nil)
  click.call(235)
  assert.equal! :settings, clicker.instance_variable_get(:@screen)
  clicker.instance_variable_set(:@screen, :sn_menu)
  clicker.instance_variable_set(:@transition, nil)
  click.call(180)
  assert.equal! :account_settings, clicker.instance_variable_get(:@screen)
  clicker.instance_variable_set(:@screen, :sn_menu)
  clicker.instance_variable_set(:@transition, nil)
  click.call(125)
  assert.equal! :switch_account, clicker.instance_variable_get(:@progress_pending_action)
  clicker.instance_variable_set(:@progress_pending_action, nil)
  clicker.instance_variable_set(:@progress_dirty, false)
  click.call(70)
  assert.equal! :sign_out, clicker.instance_variable_get(:@progress_pending_action)
  assert.equal! true, clicker.instance_variable_get(:@progress_dirty)
end

def test_leaderboard_header_names_the_columns args, assert
  game = new_game
  game.tick args
  rows = []
  9.times { |i| rows << { 'username' => "user_#{i}", 'count' => 20 - i } }
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    game.instance_variable_set(:@voucher_top_rows, rows)
    game.instance_variable_set(:@voucher_top_error, nil)
    game.instance_variable_set(:@voucher_top_page, 0)
    args.outputs[:nest_scene].primitives.clear
    game.voucher_top_screen
    texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
    expected = language == 'ru' ? ['#', 'ИМЯ ИГРОКА', 'ЗАРАБОТАНО ВАУЧЕРОВ'] : ['#', 'PLAYER NAME', 'EARNED VOUCHERS']
    expected.each { |text| assert.true! texts.include?(text), text }
    # The page still shows eight numbered rows under the header.
    assert.true! texts.include?('8.'), 'eighth row'
    assert.true! !texts.include?('9.'), 'second page stays hidden'
    divider = args.outputs[:nest_scene].primitives.any? do |p|
      p.is_a?(Hash) && p[:path] == :solid && p[:y] == 606 && p[:w] == 780 && p[:g] == 90
    end
    assert.true! divider, 'divider under the header'
  end
  # Empty and loading states keep the header out of the way.
  game.instance_variable_set(:@voucher_top_rows, [])
  args.outputs[:nest_scene].primitives.clear
  game.voucher_top_screen
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! !texts.include?('PLAYER NAME')
  assert.true! !texts.include?('#')
end

def test_account_fields_rearm_text_input_every_frame args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :account_settings)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  $shim_text_input_starts = 0
  game.account_text_input
  game.account_text_input
  assert.equal! 2, $shim_text_input_starts
end

# The settings screen is three buttons and nothing else: audio, video, account.
# The old pixel perfect row is gone, it lives in the video screen as a mode now.
def test_settings_screen_offers_audio_video_and_account args, assert
  game = new_game
  game.tick args
  ['en', 'ru'].each do |language|
    game.instance_variable_set(:@language, language)
    args.outputs[:nest_scene].primitives.clear
    game.settings_menu
    texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
    assert.true! texts.include?(language == 'ru' ? 'ЗВУК' : 'AUDIO'), language
    assert.true! texts.include?(language == 'ru' ? 'ВИДЕО' : 'VIDEO'), language
    assert.true! texts.include?(language == 'ru' ? 'АККАУНТ' : 'ACCOUNT'), language
    assert.true! texts.none? { |t| t.to_s.include?('PIXEL') || t.to_s.include?('ПИКСЕЛ') }, 'no pixel perfect row on settings'
  end
end



# The blood is part of the table: it may only stain the art itself, never the
# background behind it, so the mask of the art is what clips every drop.
def test_blood_stains_only_the_opaque_pixels_of_the_table args, assert
  game = new_game
  mask = game.table_blood_mask
  assert.equal! SnakeNestBlood::SPRITE_H, mask.length
  assert.equal! [], mask[0], 'the first row of the art is empty'
  opaque = mask.inject(0) { |sum, row| sum + row.inject(0) { |row_sum, run| row_sum + run[1] } }
  assert.equal! 106_239, opaque, 'the mask is the art and nothing else'
  assert.true! mask[52].any? { |start, length| start <= 186 && 186 < start + length }, 'the art is solid in its middle band'
  assert.equal! [], game.blood_drop_rects(5, 5, 2, 4), 'a drop over the empty corner leaves nothing'
  rects = game.blood_drop_rects(200, 60, 2, 4)
  assert.true! !rects.empty?, 'a drop over the art leaves a stain'
  rects.each do |x, y, width|
    inside = mask[y].any? { |start, length| x >= start && x + width <= start + length }
    assert.true! inside, "a drop leaves the art at #{x},#{y}"
  end
end

def test_blood_drops_are_small_vertical_ellipses args, assert
  game = new_game
  rects = game.blood_drop_rects(200, 60, SnakeNestBlood::DOT_RX, SnakeNestBlood::DOT_RY)
  rows = rects.map { |_x, y, _width| y }.uniq
  assert.true! rows.length >= 7, "the drop spans #{rows.length} rows"
  assert.true! rows.length > rects.map { |_x, _y, width| width }.max, 'the drop is taller than it is wide'
end

def test_blood_splashes_four_times_further_past_the_victim args, assert
  game = new_game
  game.clear_blood
  queued = game.blood_from_slots(1, Main::PLAYER_ROW_Y, 1, Main::ENEMY_ROW_Y, 100)
  assert.equal! SnakeNestBlood::SPLASHES, queued.length
  assert.equal! [100, 107, 114, 121], queued.map { |splash| splash[:at] }
  centre_x, centre_y = game.blood_slot_centre(1, Main::ENEMY_ROW_Y)
  distances = queued.map { |splash| Math.sqrt((((splash[:x] - centre_x) ** 2) + ((splash[:y] - centre_y) ** 2)).to_f) }
  assert.true! distances.each_cons(2).all? { |a, b| b > a }, 'each splash lands further than the previous one'
  assert.true! distances.first > Main::CARD_H / 4.0, 'the first splash clears the slot'
  # A head-on blow throws them straight up the board, past the victim.
  assert.true! queued.all? { |splash| (splash[:x] - centre_x).abs < 1.0 && splash[:y] < centre_y }
  # They land one beat apart, and none of them before its own beat.
  assert.equal! 0, game.update_blood(99).length
  game.update_blood(100)
  assert.equal! 1, game.instance_variable_get(:@blood_stains).length
  game.update_blood(121)
  assert.equal! SnakeNestBlood::SPLASHES, game.instance_variable_get(:@blood_stains).length
end

def test_a_blow_leaves_blood_past_the_slot_it_hits args, assert
  game = new_game
  game.clear_blood
  player = [nil, game.make_unit('snake'), nil, nil]
  enemy = [nil, game.make_unit('snake'), nil, nil]
  game.instance_variable_set(:@player, player)
  game.instance_variable_set(:@enemy, enemy)
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@enemy_discard, [])
  game.attack_one(player, enemy, false, 1, 1)
  queued = game.instance_variable_get(:@blood_pending)
  assert.equal! SnakeNestBlood::SPLASHES, queued.length
  centre_x, centre_y = game.blood_slot_centre(1, Main::ENEMY_ROW_Y)
  assert.true! queued.all? { |splash| splash[:y] < centre_y && (splash[:x] - centre_x).abs < 1.0 },
              'the blood flies past the slot that was hit'
end

def test_a_blow_sprays_half_as_far_as_the_card_it_hits args, assert
  game = new_game
  game.clear_blood
  queued = game.blood_from_slots(1, Main::PLAYER_ROW_Y, 1, Main::ENEMY_ROW_Y, 0)
  centre_x, centre_y = game.blood_slot_centre(1, Main::ENEMY_ROW_Y)
  # Past the edge of the slot the spray travels 6, 12, 18 and 24 sprite pixels:
  # half of the 12 to 48 it covered before, so it stays near the card it hit.
  distances = queued.map { |splash| (splash[:y] - centre_y).abs }
  edge = Main::CARD_H / (2.0 * SnakeNestBlood::SCALE)
  assert.equal! [6, 12, 18, 24], distances.map { |distance| (distance - edge).round }
  assert.equal! (1..4).map { |step| edge + (SnakeNestBlood::SPLASH_STEP * step) },
                distances
  assert.equal! 6, SnakeNestBlood::SPLASH_STEP
end

def test_a_wound_token_leaves_a_blot_on_the_card args, assert
  game = new_game
  game.tick args
  entry = { id: 'snake', foil: false }
  victim = game.make_unit('snake', false, 5, entry)
  player = [nil, game.make_unit('snake'), nil, nil, nil, nil]
  enemy = [nil, victim, nil, nil, nil, nil]
  game.instance_variable_set(:@player, player)
  game.instance_variable_set(:@enemy, enemy)
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@enemy_discard, [])
  game.clear_blood
  assert.equal! nil, victim[:wounds]
  game.attack_one(player, enemy, false, 1, 1)
  damage = 5 - victim[:hp]
  assert.true! damage > 0
  marks = victim[:wounds]
  assert.equal! damage, marks.length
  # One blot per wound token, each at its own spot and its own angle.
  assert.equal! marks, victim[:entry][:wounds]
  assert.true! marks.all? { |mark| mark[:angle].is_a?(Integer) && mark[:angle] >= 0 && mark[:angle] < 360 }
  # The spot is random inside the card's own 43x67 texture: the blot hangs over
  # the edge by half of itself at most, on both axes.
  wound_w = SnakeNestBattleUI::CARD_WOUND_W / 2
  wound_h = SnakeNestBattleUI::CARD_WOUND_H / 2
  assert.true! marks.all? { |mark| mark[:x] >= -wound_w && mark[:x] <= Main::CARD_TARGET_W - 1 - wound_w }
  assert.true! marks.all? { |mark| mark[:y] >= -wound_h && mark[:y] <= Main::CARD_TARGET_H - 1 - wound_h }
  # A card that is hit twice keeps both blots.
  game.attack_one(player, enemy, false, 1, 1) while enemy[1] && victim[:hp] > 0
  assert.true! victim[:wounds].length >= marks.length
end

def test_a_card_keeps_its_blots_wherever_it_goes args, assert
  game = new_game
  game.tick args
  entry = { id: 'snake', foil: false }
  unit = game.make_unit('snake', false, 5, entry)
  game.card_add_wounds(unit, 2)
  marks = unit[:wounds]
  assert.equal! 2, marks.length
  # The blots are drawn into the card's own 43x67 texture, so the card is the
  # mask: what hangs over its edge is cut off, and the marks turn with it.
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.card(100, 100, 'snake', false, false, 101, 141, 5, true, unit[:entry], unit)
  blots = args.outputs[:nest_card_0].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('card_wound.png') }
  assert.equal! 2, blots.length
  assert.equal! marks.map { |mark| [mark[:x], mark[:y], mark[:angle]] },
                blots.map { |blot| [blot[:x], blot[:y], blot[:angle]] }
  assert.equal! [22, 16], [blots[0][:w], blots[0][:h]]
  # The blots live on the card data, so the discard pile draws them too.
  discard = game.copy_run_card(unit[:entry])
  assert.equal! 2, discard[:wounds].length
  assert.true! !discard[:wounds][0].equal?(marks[0]), 'the discard owns its copy of the marks'
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_card_0].primitives.clear
  game.pile(Main::RIGHT_PILE_X, Main::PLAYER_HAND_Y, 'DISCARD', 1, 'snake', false, false, discard)
  assert.equal! 2, args.outputs[:nest_card_0].primitives.count { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('card_wound.png') }
end

def test_an_online_duel_hands_the_blots_back_to_its_lane args, assert
  game = new_game
  marks = game.net_remember_wounds('enemy', 1, { 'id' => 'snake' }, 2)
  assert.equal! 2, marks.length
  board = [{ 'id' => 'mouse' }, { 'id' => 'snake' }]
  game.net_attach_wounds('enemy', board)
  assert.equal! nil, board[0][:wounds]
  assert.equal! marks, board[1][:wounds]
  # The server replaces the unit, so the marks come back from the lane.
  board[1] = { 'id' => 'snake', 'hp' => 2 }
  game.net_attach_wounds('enemy', board)
  assert.equal! marks, board[1][:wounds]
  # A different card in the same lane starts clean.
  board[1] = { 'id' => 'cobra' }
  game.net_attach_wounds('enemy', board)
  assert.equal! nil, board[1][:wounds]
end

def test_a_new_match_starts_without_blots args, assert
  game = new_game
  game.tick args
  wounded = { id: 'snake', foil: false, wounds: [{ x: 1, y: 2, angle: 3 }] }
  game.instance_variable_set(:@run_deck, [wounded, { id: 'mouse', foil: false }])
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_battle
  assert.equal! nil, wounded[:wounds]
  # The next blow marks the card again.
  unit = game.make_unit('snake', false, 5, wounded)
  game.card_add_wounds(unit, 1)
  assert.equal! 1, unit[:wounds].length
end

def test_blood_starts_clean_with_every_match args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.blood_from_slots(1, Main::PLAYER_ROW_Y, 1, Main::ENEMY_ROW_Y, 0)
  game.update_blood(0)
  assert.true! !game.instance_variable_get(:@blood_stains).empty?
  assert.true! !game.instance_variable_get(:@blood_pending).empty?
  game.start_battle
  assert.equal! [], game.instance_variable_get(:@blood_stains)
  assert.equal! [], game.instance_variable_get(:@blood_pending)
  # An online duel starts clean too, and only a new match wipes the table.
  view = { 'status' => 'playing', 'player' => 1, 'turn' => 1,
    'me' => { 'hp' => 9, 'energy' => 2, 'hand' => [], 'deck' => [], 'discard' => [], 'board' => [nil, nil, nil, nil] },
    'enemy' => { 'hp' => 9, 'energy' => 2, 'hand_count' => 0, 'deck_count' => 0, 'discard_top' => nil, 'board' => [nil, nil, nil, nil] } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@args, args)
  game.instance_variable_set(:@net_token, 'duel-one')
  game.instance_variable_set(:@net_view, view)
  game.instance_variable_set(:@net_visual, view)
  args.outputs[:nest_scene].primitives.clear
  game.online_battle_screen
  game.blood_from_slots(1, Main::PLAYER_ROW_Y, 1, Main::ENEMY_ROW_Y, 0)
  game.update_blood(0)
  args.outputs[:nest_scene].primitives.clear
  game.online_battle_screen
  assert.true! !game.instance_variable_get(:@blood_stains).empty?, 'a running duel keeps its stains'
  game.instance_variable_set(:@net_token, 'duel-two')
  args.outputs[:nest_scene].primitives.clear
  game.online_battle_screen
  assert.equal! [], game.instance_variable_get(:@blood_stains), 'a new duel wipes the table'
end

def test_blood_is_on_the_table_under_the_boxes_and_the_cards args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  # The blood of a blow lies under real tokens: the opening deals, rolls the
  # dice and only then puts the two scales of the first turn on the table.
  400.times { game.update_battle_animation }
  game.blood_from_slots(1, Main::PLAYER_ROW_Y, 1, Main::ENEMY_ROW_Y, 0)
  game.update_blood(0)
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@args, args)
  game.instance_variable_set(:@card_index, 0)
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  prims = args.outputs[:nest_scene].primitives
  table = prims.index { |p| p.is_a?(Hash) && p[:path].to_s.end_with?('table_sprite.png') }
  blood = (0...prims.length).select { |i| p = prims[i]; p.is_a?(Hash) && p[:path] == :solid && p[:r] == 85 && p[:g] == 0 && p[:b] == 0 }
  cards = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.start_with?('nest_card_') }
  tokens = (0...prims.length).select { |i| prims[i].is_a?(Hash) && prims[i][:path].to_s.include?('screens/battle/') }
  assert.true! !!table && !blood.empty?, 'the table wears the blood of the last blow'
  assert.true! blood.min > table, 'the blood is drawn on the table art'
  assert.true! blood.max < cards.min, 'the blood is under the cards'
  assert.true! blood.max < tokens.min, 'the blood is under the table tokens'
end

def test_blood_wears_the_documented_red_of_its_palette args, assert
  game = new_game
  # Documented as RGB(85,0,0); the hue pass turns it like every other colour.
  assert.equal! [85, 0, 0], SnakeNestBlood::BLOOD_RGB
  assert.equal! [85, 7, 0], game.hue_shift_color(SnakeNestBlood::BLOOD_RGB), 'palette #1'
  game.instance_variable_set(:@map, {})
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@location_number, 3)
  assert.equal! [85, 28, 0], game.hue_shift_color(SnakeNestBlood::BLOOD_RGB), 'palette #3'
end

def test_difficulty_levels_stand_in_one_vertical_list args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :difficulty)
  game.instance_variable_set(:@rank, :senior)
  game.instance_variable_set(:@equipped, ['snake'])
  game.instance_variable_set(:@args, args)
  args.outputs[:nest_scene].primitives.clear
  game.difficulty_screen
  prims = args.outputs[:nest_scene].primitives
  labels = prims.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  %w[TUTORIAL NOVICE SENIOR EXPERT].each do |name|
    assert.true! labels.any? { |p| p[:semantic_text].to_s.start_with?(name) }, "no #{name} button"
  end
  # One column, like the other menus: the same x and width, and every button
  # under the previous one, the hardest level on top and the lowest level
  # closing the list at the bottom.
  tops = Main::DIFFICULTY_BUTTON_Y
  assert.equal! 4, tops.length
  assert.true! tops.each_cons(2).all? { |a, b| a > b }, 'the list runs downwards'
  assert.equal! tops.uniq.length, tops.length
  rows = %w[EXPERT SENIOR NOVICE TUTORIAL].map do |name|
    glyph = labels.find { |p| p[:semantic_text].to_s.start_with?(name) }
    [glyph[:y], name]
  end
  assert.true! rows.each_cons(2).all? { |a, b| a[0] > b[0] }, 'the labels follow the buttons'
  assert.equal! 'EXPERT', rows.first[1], 'the hardest level stands on top'
  assert.equal! 'TUTORIAL', rows.last[1], 'the lowest level stands at the bottom'
  # The menu beside it uses 340x60 buttons in the same column.
  assert.equal! Main::DIFFICULTY_BUTTON_X, 470
  assert.equal! Main::DIFFICULTY_BUTTON_W, 340
  assert.equal! Main::DIFFICULTY_BUTTON_H, 60
  assert.equal! 80, tops[0] - tops[1]
  # The list is all the screen carries: no selection mark, no rank line and no
  # hint about the locked level under the buttons.
  texts = labels.map { |p| p[:semantic_text].to_s }
  assert.true! texts.none? { |text| text.include?('*') }, 'no level carries a selection mark'
  assert.true! texts.none? { |text| text.include?('SENIOR rank') }, 'no unlock hint under the list'
  assert.true! texts.none? { |text| text.include?('[') }, 'no rank line under the list'
  assert.true! texts.none? { |text| text.start_with?('BEGIN HUNT') }, 'nothing left to confirm'
end

def test_a_difficulty_press_starts_the_hunt_at_once args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@args, args)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :difficulty)
  game.instance_variable_set(:@rank, :senior)
  game.instance_variable_set(:@difficulty, :novice)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.instance_variable_set(:@click, TestClick.new(Main::DIFFICULTY_BUTTON_X + 10, Main::DIFFICULTY_BUTTON_Y[0] + 10))
  game.difficulty_screen
  assert.equal! :expert, game.instance_variable_get(:@difficulty), 'the pressed level is the one played'
  assert.equal! :expert, game.instance_variable_get(:@run_difficulty)
  assert.equal! :map, game.instance_variable_get(:@screen), 'the hunt opens without a second press'
  assert.equal! :senior, game.instance_variable_get(:@rank), 'starting a hunt never moves the rank'
end

def test_the_menu_badge_prints_the_rank_after_the_name args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@rank, :novice)
  game.instance_variable_get(:@account_fields)[:username] = 'snake_test'
  assert.equal! 'snake_test [Novice]', game.profile_label
  game.instance_variable_get(:@account_fields)[:username] = 'a_very_long_player_name'
  label = game.profile_label
  assert.equal! true, label.end_with?(' [Novice]'), 'the rank survives a long name'
  assert.true! label.length <= Main::PROFILE_LABEL_MAX, 'the label stays inside the badge'
  game.instance_variable_get(:@account_fields)[:username] = ''
  assert.equal! '', game.profile_label, 'no name, no label'
end

# The corner badge is one block: the tag hangs on the right margin and the icon
# is centred over the tag, so a longer name pulls both of them inward together.
def test_the_menu_badge_hangs_on_the_right_margin_with_the_icon_over_it args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@rank, :novice)
  game.instance_variable_set(:@account_id, '12345678-1234-1234-1234-123456789abc')
  names = ['Zev', 'snake_test', 'a_very_long_player_name']
  widths = names.map do |name|
    game.instance_variable_get(:@account_fields)[:username] = name
    label = game.profile_label
    width = label.length * 12
    icon = game.profile_icon_rect
    args.inputs.mouse.x = -10
    args.inputs.mouse.y = -10
    args.outputs.clear
    game.instance_variable_set(:@profile_menu_open, false)
    game.profile_menu
    prims = args.outputs[:nest_profile_text].primitives.grep(Hash)
    assert.equal! label.length, prims.length, name
    left = prims.map { |p| p[:x] }.min
    right = prims.map { |p| p[:x] + p[:w] }.max
    # The right edge of the tag is the same margin from the screen for every name.
    assert.equal! Main::PROFILE_MARGIN, Main::LOGICAL_W - right, name
    # The icon is centred over the tag, whatever the tag turned out to be.
    tag_centre = left + ((right - left) / 2)
    assert.equal! tag_centre, icon[0] + (Main::PROFILE_ICON / 2), name
    assert.equal! Main::PROFILE_ICON, icon[2], name
    # The silhouette of the drop's picture is drawn at twice its 48x48 author
    # size in the colour of the badge, and it is the only thing in the badge box:
    # no hand-drawn frame is left.
    picture = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:path] == Main::PROFILE_MASK }
    assert.equal! [0, 170, 170], [picture && picture[:r], picture && picture[:g], picture && picture[:b]], name
    assert.true! !!picture, name
    assert.equal! [icon[0], icon[1], Main::PROFILE_ICON, Main::PROFILE_ICON],
                 [picture[:x], picture[:y], picture[:w], picture[:h]], name
    assert.equal! 96, Main::PROFILE_ICON
    width
  end
  assert.equal! true, widths[0] < widths[1] && widths[1] < widths[2], 'the block follows the name'
  # A long name still leaves the icon on the screen.
  icon = game.profile_icon_rect
  assert.true! icon[0] > 0 && icon[0] + icon[2] <= Main::LOGICAL_W, 'the icon stays on the screen'
end

def test_rank_rises_only_forward_and_prints_in_brackets args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  assert.equal! :novice, game.player_rank
  assert.equal! 'Zev [Novice]', game.rank_tagged('Zev', game.player_rank)
  assert.equal! 'snake_nest', game.rank_tagged('snake_nest', nil), 'the offline opponent carries no rank'
  assert.equal! nil, game.rank_raise(:novice)
  assert.equal! :senior, game.rank_raise(:senior)
  assert.equal! nil, game.rank_raise(:novice), 'a rank never falls'
  assert.equal! :senior, game.player_rank
  assert.equal! true, game.expert_difficulty_unlocked?
  assert.equal! 'Zev [Старший]', (game.instance_variable_set(:@language, 'ru'); game.rank_tagged('Zev', game.player_rank))
end

def test_rank_follows_a_finished_hunt_and_an_expert_duel args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  assert.equal! nil, game.rank_after_hunt(:tutorial), 'the training partner promotes nobody'
  assert.equal! nil, game.rank_after_hunt(:novice)
  assert.equal! :senior, game.rank_after_hunt(:senior)
  assert.equal! nil, game.rank_after_duel(false, :master), 'a lost duel promotes nobody'
  assert.equal! nil, game.rank_after_duel(true, :senior), 'only an Expert or a Master foe makes a Master'
  assert.equal! :expert, game.rank_after_hunt(:expert)
  game.instance_variable_set(:@rank, :expert)
  assert.equal! :master, game.rank_after_duel(true, :expert)
  assert.equal! nil, game.rank_after_duel(true, :master), 'the ladder stops at Master'
  assert.equal! 'Zev [Master]', game.rank_tagged('Zev', game.player_rank)
end

def test_rank_survives_the_snapshot_and_old_saves_climb_to_senior args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@rank, :expert)
  assert.equal! :expert, game.progress_parse_snapshot(DR.parse_json(game.progress_snapshot_json))[:rank]
  # A save written before the ladder: the old MASTER unlock means a Senior rank,
  # and the old level names turn into the new ones.
  wrapper = DR.parse_json(game.progress_snapshot_json)
  pairs = wrapper['snapshot'][1]
  set_field = lambda do |name, value|
    index = pairs.index { |key, _value| key == ['y', name] }
    if index
      pairs[index] = [['y', name], value]
    else
      pairs << [['y', name], value]
    end
  end
  pairs.reject! { |key, _value| key == ['y', 'rank'] }
  set_field.call('difficulty', ['y', 'easy'])
  set_field.call('run_difficulty', ['y', 'hard'])
  set_field.call('master_unlocked', ['b', true])
  decoded = game.progress_validate_snapshot(wrapper)
  assert.equal! :senior, decoded[:rank]
  assert.equal! :tutorial, decoded[:difficulty]
  assert.equal! :senior, decoded[:run_difficulty]
  # A rank the ladder never heard of is refused.
  set_field.call('rank', ['y', 'warlord'])
  rejected = begin
    game.progress_validate_snapshot(wrapper)
    false
  rescue StandardError
    true
  end
  assert.equal! true, rejected
end

def test_enemy_ai_novice_blunders_where_senior_does_not args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_difficulty, :novice)
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
  game.instance_variable_set(:@player, [nil, nil, nil, nil])
  game.instance_variable_set(:@enemy_energy, 5)
  game.instance_variable_set(:@enemy_hand, ['double'])
  def game.rand; 0.0; end
  assert.equal! [0, 0], game.enemy_pick_play(:novice), 'a novice doubles into the wall'
  def game.rand; 1.0; end
  game.instance_variable_set(:@enemy_hand, ['double'])
  assert.true! [1, 2].include?(game.enemy_pick_play(:senior)[1]), 'a senior keeps its doublet in the middle'
  game.instance_variable_set(:@enemy_hand, ['double'])
  assert.true! [1, 2].include?(game.enemy_pick_play(:expert)[1]), 'an expert does the same'
end

def test_enemy_ai_expert_plays_the_doublet_alpha_combination args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_difficulty, :expert)
  game.instance_variable_set(:@enemy, [{ id: 'double', hp: 3, max_hp: 3 }, nil, nil, nil])
  game.instance_variable_set(:@player, [{ id: 'snake', hp: 2, max_hp: 2 }, { id: 'snake', hp: 2, max_hp: 2 }])
  game.instance_variable_set(:@enemy_energy, 5)
  game.instance_variable_set(:@enemy_hand, ['alpha'])
  def game.rand; 1.0; end
  # The ALPHA lands beside the DOUBLET so both of its diagonal hits grow by one.
  assert.equal! [0, 1], game.enemy_pick_play(:expert)
  assert.equal! 2.0, game.enemy_alpha_gain('alpha', 1)
  assert.equal! 0.0, game.enemy_alpha_gain('alpha', 2)
  # The wall swallows the far diagonal of an edge DOUBLET: two hits become one.
  # The card still in hand already counts the ALPHA standing beside its lane.
  game.instance_variable_set(:@enemy, [{ id: 'alpha', hp: 3, max_hp: 3 }, nil, nil, nil])
  assert.equal! 1, game.enemy_lane_alpha(game.instance_variable_get(:@enemy), 1)
  assert.true! game.enemy_move_value('double', 1, :expert) > game.enemy_move_value('double', 2, :expert),
               'a DOUBLET beside an ALPHA hits harder'
  assert.equal! 2, game.enemy_attack_lanes('double', 1).length
  assert.equal! 1, game.enemy_attack_lanes('double', 0).length
  assert.equal! 1, game.enemy_attack_lanes('double', 3).length
end

def test_enemy_ai_never_wastes_a_play_it_can_make args, assert
  game = new_game
  game.tick args
  [:tutorial, :novice, :senior, :expert].each do |level|
    game.instance_variable_set(:@run_difficulty, level)
    game.instance_variable_set(:@enemy, [nil, nil, nil, nil])
    game.instance_variable_set(:@player, [nil, nil, nil, nil])
    game.instance_variable_set(:@enemy_energy, 2)
    game.instance_variable_set(:@enemy_hand, ['snake'])
    def game.rand; 1.0; end
    play = game.enemy_pick_play(level)
    assert.true! play.is_a?(Array), "#{level} keeps a play it can make"
    assert.equal! 0, play[0]
    assert.true! play[1].between?(0, 3)
  end
  # Without the plates for a single card the turn is spent on nothing.
  game.instance_variable_set(:@enemy_energy, 0)
  game.instance_variable_set(:@enemy_hand, ['snake'])
  assert.equal! nil, game.enemy_pick_play(:expert)
end

def test_hunt_pause_names_the_difficulty args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'ru')
  game.instance_variable_set(:@run_difficulty, :senior)
  game.instance_variable_set(:@screen, :hunt_pause)
  args.outputs[:nest_scene].primitives.clear
  game.hunt_pause_panel
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.any? { |text| text.to_s.include?('СЛОЖНОСТЬ') && text.to_s.include?('СТАРШИЙ') }, 'the pause names the level'
  # The level is a footnote on the bottom edge, under the buttons, not a title
  # between the fire and them.
  level = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:semantic_text].to_s.include?('СЛОЖНОСТЬ') }
  assert.true! level[:y] < Main::HUNT_PAUSE_DIFFICULTY_Y, 'the level hangs on the bottom edge'
  assert.true! level[:y] < Main::HUNT_PAUSE_Y[2], 'the level sits under the buttons'
  assert.true! texts.none? { |text| text.to_s.include?('охоту') || text.to_s.include?('ждёт') }, 'no filler line on the pause'
end

def test_the_hunt_pause_shows_the_campfire_above_its_text args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@hunt_pause, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.hunt_pause_overlay
  prims = args.outputs[:nest_scene].primitives.grep(Hash)
  fires = prims.select { |p| p[:path].to_s.include?('campfire/') }
  assert.equal! 1, fires.length
  fire = fires[0]
  # Drawn over the black field of the pause, so it cannot be swallowed by it.
  assert.equal! [0, 0, 0, 255], [prims[0][:r], prims[0][:g], prims[0][:b], prims[0][:a]]
  assert.true! prims.index(fire) > 0
  # Above every label and button of the panel.
  texts = prims.select { |p| p[:semantic_text] }
  assert.true! !texts.empty?
  assert.true! texts.all? { |t| t[:y] <= fire[:y] }, 'the fire stands above the panel text'
  # The animation walks the twenty frames of the GIF, three ticks each.
  frames = (0..59).map { |t| game.campfire_frame_name_for(t) }.uniq
  assert.equal! 20, frames.length
  assert.equal! '00', game.campfire_frame_name_for(0)
  assert.equal! '01', game.campfire_frame_name_for(3)
  assert.equal! '00', game.campfire_frame_name_for(60)
  # Every frame is a path the build can serve, and the engine is asked which of
  # them it can load: the palette copy of the frame first, the plain frame of the
  # drop second, the flame of the token when neither loads. The headless run has
  # no engine to ask, so the palette copy is the one it names.
  assert.equal! nil, fire[:hue_locked]
  assert.true! fire[:path].end_with?('campfire/' + game.campfire_frame_name + '.png'), fire[:path]
  assert.true! fire[:path].include?('hue'), fire[:path]
  assert.true! game.campfire_frame_path(0).end_with?('campfire/00.png')
  assert.equal! game.campfire_frame_path(0), game.campfire_frame_path(0)
end

def test_expert_button_needs_the_senior_rank args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :difficulty)
  game.instance_variable_set(:@difficulty, :novice)
  game.instance_variable_set(:@rank, :novice)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  assert.equal! true, game.difficulty_locked?(:expert)
  click = TestClick.new(Main::DIFFICULTY_BUTTON_X + 10, Main::DIFFICULTY_BUTTON_Y[0] + 10)
  game.instance_variable_set(:@click, click)
  game.instance_variable_set(:@args, args)
  game.difficulty_screen
  assert.equal! :novice, game.instance_variable_get(:@difficulty), 'a locked EXPERT cannot be chosen'
  assert.equal! :difficulty, game.instance_variable_get(:@screen), 'a locked level starts nothing'
  game.instance_variable_set(:@rank, :senior)
  assert.equal! false, game.difficulty_locked?(:expert)
  game.instance_variable_set(:@click, click)
  game.difficulty_screen
  assert.equal! :expert, game.instance_variable_get(:@difficulty)
  assert.equal! :map, game.instance_variable_get(:@screen), 'an unlocked level starts the hunt at once'
end

# A locked EXPERT carries its explanation on hover and nowhere else.
def test_locked_expert_explains_itself_on_hover args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :difficulty)
  game.instance_variable_set(:@rank, :novice)
  game.instance_variable_set(:@equipped, [0])
  game.instance_variable_set(:@args, args)
  prims = args.outputs[:nest_scene].primitives
  plate = lambda do
    prims.find { |pp| pp.is_a?(Hash) && pp[:primitive_marker] == :border && pp[:x] == 380 && pp[:w] == 520 }
  end
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  prims.clear
  game.difficulty_screen
  assert.equal! nil, plate.call, 'no explanation away from the button'
  args.inputs.mouse.x = Main::DIFFICULTY_BUTTON_X + 10
  args.inputs.mouse.y = Main::DIFFICULTY_BUTTON_Y[0] + 10
  prims.clear
  game.difficulty_screen
  found = plate.call
  assert.true! !found.nil?, 'the explanation plate stands over the locked level'
  assert.true! found[:y] >= Main::DIFFICULTY_BUTTON_Y[0] + Main::DIFFICULTY_BUTTON_H, 'the plate hangs under the button'
  ink = prims.select { |pp| pp.is_a?(Hash) && pp[:path].to_s.end_with?('dinowyde_wip.png') && pp[:x] >= 380 && pp[:x] < 900 && pp[:y] >= found[:y] }
  assert.true! ink.length > 20, 'the explanation is written inside the plate'
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
end

def test_online_duel_brings_the_foe_rank_and_makes_a_master args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_get(:@account_fields)[:username] = 'Zev'
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_opponent_rank, 'expert')
  args.outputs[:nest_scene].primitives.clear
  game.battle_blueprint_captions('rival', 0, 0)
  texts = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.true! texts.include?('Zev [Novice]'), 'the player always carries a rank'
  assert.true! texts.include?('rival [Expert]'), 'the server sends the rank of the foe as text'
  # A duel won against an Expert or a Master makes a Master, and nothing else does.
  assert.equal! nil, game.rank_after_duel(false, 'master')
  assert.equal! nil, game.rank_after_duel(true, 'novice')
  assert.equal! nil, game.rank_after_duel(true, 'senior')
  assert.equal! :master, game.rank_after_duel(true, 'expert')
  assert.equal! :master, game.player_rank
end

def test_expert_opponent_keeps_cards_lower_levels_never_play args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  [:tutorial, :novice, :senior].each do |level|
    plain = 40.times.map { game.glossary_offline_enemy_deck(level) }.flatten
    assert.true! plain.none? { |id| Main::EXPERT_ENEMY_CARDS.include?(id) }, "#{level} never brings them"
  end
  expert = 40.times.map { game.glossary_offline_enemy_deck(:expert) }.flatten
  assert.true! expert.any? { |id| Main::EXPERT_ENEMY_CARDS.include?(id) }, 'the expert brings its own'
  # The pages of the glossary grow by the cards the Expert opponent showed.
  game.instance_variable_set(:@glossary_seen, SnakeNestGlossary::GLOSSARY_STARTER.dup)
  assert.equal! SnakeNestResourceCards::ACTIVE_CARDS.length, game.glossary_page_ids.length
  game.instance_variable_set(:@glossary_seen, SnakeNestGlossary::GLOSSARY_STARTER.dup + ['poison'])
  assert.equal! SnakeNestResourceCards::ACTIVE_CARDS.length + 1, game.glossary_page_ids.length,
                'a card the Expert opponent showed earns a page'
  assert.equal! 'poison', game.glossary_page_ids.last
  # A reload keeps them: they are not an unknown card of the regular pool.
  game.instance_variable_set(:@run_difficulty, :expert)
  assert.equal! true, game.expert_enemy_card?('poison')
  game.instance_variable_set(:@run_difficulty, :senior)
  assert.equal! false, game.expert_enemy_card?('poison')
end

def test_pixel_perfect_never_claims_a_scale_the_engine_did_not_render args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@pixel_perfect, true)
  game.instance_variable_set(:@args, args)
  # The ceiling now comes from the window mode: 3x asks for a 1920x1080 window,
  # which is a render scale of 1.5.
  game.instance_variable_set(:@video_mode, :window_3x)
  assert.equal! 150, game.video_desired_scale
  args.grid.native_scale = 1.5
  # The engine picked 1.4977 for a 1917 px wide window: the 150 ceiling does not
  # reach it, so the game lowers the ceiling itself instead of lying about it.
  args.grid.render_scale = 1.4977
  game.instance_variable_set(:@pixel_perfect_applied, nil)
  game.display_update(args)
  assert.equal! 100, game.instance_variable_get(:@pixel_perfect_cap)
  assert.equal! '1.498x', game.pixel_perfect_scale_label(args)
  # A window the ceiling does reach stays on its step.
  args.grid.render_scale = 1.5
  game.instance_variable_set(:@pixel_perfect_applied, nil)
  game.display_update(args)
  assert.equal! 150, game.instance_variable_get(:@pixel_perfect_cap)
  assert.equal! '1.5x', game.pixel_perfect_scale_label(args)
  assert.equal! 100, game.pixel_perfect_step_for(1.0)
  assert.equal! nil, game.pixel_perfect_step_for(1.4977)
end

# The video screen is two segmented controls: the window mode and, under
# it, the speed of the animations - four equal segments each that share
# their edges, one caption per control. A click on a segment chooses it.
def test_the_video_screen_is_one_segmented_control args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :video_settings)
  game.instance_variable_set(:@video_mode, :window_2x)
  args.inputs.mouse.x = -10
  args.inputs.mouse.y = -10
  game.instance_variable_set(:@click, nil)
  args.outputs[:nest_scene].primitives.clear
  game.video_settings_screen
  texts = args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:semantic_text] }.map { |p| p[:semantic_text] }
  assert.equal! ['Fullscreen', 'Windowed, Pixel-Perfect 1x', 'Windowed, Pixel-Perfect 2x',
                 'Windowed, Pixel-Perfect 3x', 'Video', '0.25', '0.5', '0.75', '1', 'Animation speed'], texts
  # One segment per mode, all of one width, stacked without a gap. A frame is
  # three pieces of the button art: two 2 px caps and a stretched middle.
  frames = args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:path].to_s.include?('ui/buttons') }
  rows = frames.map { |p| p[:y] }.uniq.sort
  assert.equal! 8, rows.length, 'four segments per control'
  spans = rows.map do |row|
    pieces = frames.select { |p| p[:y] == row }
    [pieces.map { |p| p[:x] }.min, pieces.map { |p| p[:x] + p[:w] }.max]
  end
  assert.equal! 1, spans[0, 4].map { |a, b| b - a }.uniq.length, 'every speed segment is as wide as the others'
  assert.equal! 1, spans[4, 4].map { |a, b| b - a }.uniq.length, 'every video segment is as wide as the others'
  padding = Main::VIDEO_SEGMENT_PADDING
  assert.equal! ('Windowed, Pixel-Perfect 2x'.length * 12) + (2 * padding), spans[4][1] - spans[4][0],
                'the widest option fits with room to spare on both sides'
  assert.equal! [game.video_control_x, game.video_control_x + game.video_segment_width], spans[4]
  rows[0, 4].each_cons(2) { |a, b| assert.equal! game.video_segment_height, b - a, 'the speed segments share their edges' }
  rows[4, 4].each_cons(2) { |a, b| assert.equal! game.video_segment_height, b - a, 'the video segments share their edges' }
  assert.equal! game.animation_control_bottom, rows.first, 'the speed control stands under the video one'
  assert.equal! game.video_control_bottom, rows[4]
  # Every glyph of every option is inside the frame of its own segment: the
  # words never spill over the border or into the next segment.
  glyphs = args.outputs[:nest_scene].primitives.grep(Hash)
             .select { |p| p[:path].to_s.include?('fonts/dinowyde') }
  SnakeNestDisplay::VIDEO_MODES.each_with_index do |mode, index|
    text = SnakeNestDisplay::VIDEO_MODE_LABELS[mode]
    height = game.video_segment_height
    top = game.video_segment_y(index) # index 0 sits at the top of the stack
    own = glyphs.select { |p| p[:y] >= top && p[:y] < top + height }
    assert.equal! text.length, own.length, "#{text}: all of its glyphs belong to its own segment"
    assert.true! own.map { |p| p[:x] }.min >= spans[4][0] + 2, "#{text} keeps clear of the left border"
    assert.true! own.map { |p| p[:x] + p[:w] }.max <= spans[4][1] - 2, "#{text} keeps clear of the right border"
    assert.true! own.map { |p| p[:y] }.min > top, "#{text} keeps a margin above"
    assert.true! own.map { |p| p[:y] + p[:h] }.max < top + height, "#{text} keeps a margin below"
  end
  # A click on the third segment chooses it and nothing else.
  height = game.video_segment_height
  game.instance_variable_set(:@video_mode, :window_2x)
  args.inputs.mouse.x = game.video_control_x + 10
  args.inputs.mouse.y = game.video_segment_y(3) + (height / 2)
  game.instance_variable_set(:@click, args.inputs.mouse)
  game.video_settings_screen
  assert.equal! :window_3x, game.video_mode
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@click, nil)
  args.inputs.mouse.x = -10
  args.inputs.mouse.y = -10
  game.video_settings_screen
  bright = args.outputs[:nest_scene].primitives.grep(Hash)
             .select { |p| p[:semantic_text] && [p[:r], p[:g], p[:b]] == [0, 255, 255] }
             .map { |p| p[:semantic_text] }
  assert.equal! ['Windowed, Pixel-Perfect 3x', '1'], bright.uniq, 'the chosen video mode and the chosen speed stay lit'
  # The chosen mode survives the screen and is written to the local file.
  assert.equal! 'window_3x', DR.parse_json(game.display_payload)['video']
  # A click on a speed segment chooses it the same way, and the choice is
  # stored beside the mode: a quarter speed, then the ordinary pace back.
  args.inputs.mouse.x = game.video_control_x + 10
  args.inputs.mouse.y = game.animation_segment_y(0) + (height / 2)
  game.instance_variable_set(:@click, args.inputs.mouse)
  game.video_settings_screen
  assert.equal! 0.25, game.animation_speed
  assert.equal! 0.25, DR.parse_json(game.display_payload)['animation_speed']
  game.instance_variable_set(:@click, args.inputs.mouse)
  args.inputs.mouse.y = game.animation_segment_y(3) + (height / 2)
  game.video_settings_screen
  assert.equal! 1.0, game.animation_speed, 'the ordinary pace is one of the choices'
  # At a quarter speed one game tick lands in four frames, and the elapsed
  # still passes through every whole tick on its way.
  game.set_animation_speed(0.25)
  state = { elapsed: 0 }
  3.times { state[:elapsed] += game.animation_ticks(state) }
  assert.equal! 0, state[:elapsed], 'a quarter speed does not hurry'
  state[:elapsed] += game.animation_ticks(state)
  assert.equal! 1, state[:elapsed]
  game.set_animation_speed(1.0)
  # Put the device back the way it was found: the file is shared by the suite.
  game.instance_variable_set(:@video_mode, :window_2x)
  game.instance_variable_set(:@video_applied_mode, :window_2x)
  game.display_write
end

# The mode drives both the window and the render ceiling, so one art pixel is
# one, two or three physical pixels exactly.
# The whole way from a click to the stored mode, through a real tick of the
# game: this is what the player does on the video screen.
def test_a_click_on_a_segment_switches_the_video_mode args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@screen, :video_settings)
  game.instance_variable_set(:@video_mode, :window_2x)
  game.instance_variable_set(:@video_applied_mode, :window_2x)
  [1, 3].each do |index|
    expected = SnakeNestDisplay::VIDEO_MODES[index]
    args.inputs.mouse.x = game.video_control_x + 10
    args.inputs.mouse.y = game.video_segment_y(index) + (game.video_segment_height / 2)
    args.inputs.mouse.click = TestClick.new(args.inputs.mouse.x, args.inputs.mouse.y)
    game.tick args
    args.inputs.mouse.click = nil
    assert.equal! expected, game.video_mode, "a click on segment #{index}"
    assert.equal! expected.to_s, DR.parse_json(game.display_payload)['video']
  end
  # A click on the segment that is already chosen changes nothing.
  game.instance_variable_set(:@video_mode, :window_2x)
  args.inputs.mouse.x = game.video_control_x + 10
  args.inputs.mouse.y = game.video_segment_y(2) + (game.video_segment_height / 2)
  args.inputs.mouse.click = TestClick.new(args.inputs.mouse.x, args.inputs.mouse.y)
  game.tick args
  args.inputs.mouse.click = nil
  assert.equal! :window_2x, game.video_mode
  # Leave the device as it was found.
  game.instance_variable_set(:@video_mode, :window_2x)
  game.instance_variable_set(:@video_applied_mode, :window_2x)
  game.display_write
end

def test_video_modes_pick_window_size_and_render_scale args, assert
  game = new_game
  game.tick args
  assert.equal! [:fullscreen, :window_1x, :window_2x, :window_3x], SnakeNestDisplay::VIDEO_MODES
  assert.equal! 0.5, SnakeNestDisplay::VIDEO_MODE_SCALES[:window_1x]
  assert.equal! 1.0, SnakeNestDisplay::VIDEO_MODE_SCALES[:window_2x]
  assert.equal! 1.5, SnakeNestDisplay::VIDEO_MODE_SCALES[:window_3x]
  assert.equal! true, SnakeNestDisplay::VIDEO_MODES.include?(game.video_mode), 'a fresh device opens on a real mode'
  assert.equal! :window_2x, game.video_mode, 'a fresh device opens windowed at 2x'
  assert.equal! 100, game.video_desired_scale
  calls = []
  dr = Object.const_get(:DR)
  def dr.record_video_calls calls
    @video_calls = calls
  end
  def dr.video_calls
    @video_calls
  end
  def dr.set_window_size w, h
    video_calls << [:size, w, h]
  end
  def dr.set_window_fullscreen on
    video_calls << [:fullscreen, on]
  end
  dr.record_video_calls calls
  game.instance_variable_set(:@args, args)
  assert.equal! true, game.apply_video_mode(:window_3x, args)
  assert.equal! [[:fullscreen, false], [:size, 1920, 1080]], calls
  assert.equal! :window_3x, game.video_mode
  assert.equal! 150, game.video_desired_scale
  calls.clear
  assert.equal! true, game.apply_video_mode(:window_1x, args)
  assert.equal! [[:fullscreen, false], [:size, 640, 360]], calls
  assert.equal! 50, game.video_desired_scale
  calls.clear
  assert.equal! true, game.apply_video_mode(:fullscreen, args)
  assert.equal! [[:fullscreen, true]], calls, 'fullscreen leaves the size to the window manager'
  assert.equal! 0, game.video_desired_scale, 'fullscreen takes no ceiling'
  assert.equal! false, game.apply_video_mode(:window_7x, args)
  assert.equal! :fullscreen, game.video_mode
  # The mode is a per-device preference, so it is written to the local file.
  payload = DR.parse_json(game.display_payload)
  assert.equal! 'fullscreen', payload['video']
  assert.equal! true, payload['pixel_perfect']
  # A saved mode is put back on the first frame, a device without one keeps the
  # window it was given.
  assert.equal! :fullscreen, game.instance_variable_get(:@video_applied_mode)
  game.instance_variable_set(:@video_applied_mode, nil)
  game.instance_variable_set(:@video_mode, nil)
  game.define_singleton_method(:display_data) { {} }
  game.display_update(args)
  assert.equal! :window_2x, game.video_mode, 'no saved mode means the default'
  assert.equal! 100, game.video_desired_scale
end

# The drop has two route lines: the bright one joins the node the pawn stands on
# with a node the player can walk to, the dim one is every other route.
def test_open_routes_take_the_bright_line_of_the_drop args, assert
  game = new_game
  game.tick args
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  args.outputs[:nest_scene].primitives.clear
  game.render_scene(false)
  tiles = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('other/line/') }
  assert.true! tiles.any? { |tile| tile[:path].to_s.include?('/active/') }, 'no bright route on the map'
  assert.true! tiles.any? { |tile| tile[:path].to_s.include?('/inactive/') }, 'no dim route on the map'
  node = game.instance_variable_get(:@map)[:node]
  open = game.map_available
  assert.equal! [:skull1, :bonus1], open
  drawn = 0
  Main::MAP_EDGES.each do |from, destinations|
    destinations.each do |to|
      next unless from.to_s < to.to_s
      args.outputs[:nest_scene].primitives.clear
      game.map_route(from, to)
      route = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('other/line/') }
      next if route.empty?
      drawn += 1
      bright = route.all? { |tile| tile[:path].to_s.include?('/active/') }
      expected = (from == node && open.include?(to)) || (to == node && open.include?(from))
      assert.equal! expected, bright, "route #{from} -> #{to}"
    end
  end
  assert.true! drawn >= 7
end

# Picking a node freezes the colours of the map: neither the walk nor the arrival
# repaints a route or a node. They change only when the map is entered again.
def test_walking_to_a_node_keeps_the_map_colours args, assert
  game = new_game
  game.tick args
  game.new_location
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@map_sprites_warm, true)
  capture = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.render_scene(false)
    prims = args.outputs[:nest_scene].primitives
    routes = prims.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('other/line/') }
                  .map { |p| p[:path].to_s.include?('/active/') }
    nodes = prims.select do |p|
      p.is_a?(Hash) && p[:path].to_s.include?('/node/fg/nodes/') && p[:path].to_s.end_with?('mask.png') && !p[:path].to_s.include?('Backpack')
    end.map { |p| [p[:r], p[:g], p[:b]] }
    [routes, nodes]
  end
  before = capture.call
  assert.true! before[0].any?, 'the map has routes before the walk'
  target = game.map_available.first
  assert.equal! true, game.map_choose(target)
  # Halfway to the node: no route and no symbol has changed colour.
  20.times { game.update_map_motion }
  during = capture.call
  assert.equal! before[0], during[0], 'a route was recoloured during the walk'
  assert.equal! before[1], during[1], 'a node was recoloured during the walk'
  # Arriving changes nothing either: the pawn stands on the node it picked while
  # the screen still paints the colours the click was made in.
  45.times { game.update_map_motion }
  assert.equal! target, game.take_map_arrival
  arrived = capture.call
  assert.equal! before[0], arrived[0], 'a route was recoloured on arrival'
  assert.equal! before[1], arrived[1], 'a node was recoloured on arrival'
  assert.true! game.map_shown_node != game.instance_variable_get(:@map)[:node],
    'the screen still names the node of the click'
  # Entering the map again is the only moment the colours move on.
  game.map_resolve_blood
  assert.equal! nil, game.instance_variable_get(:@map)[:shown]
  assert.equal! game.instance_variable_get(:@map)[:node], game.map_shown_node
end

def test_the_hunt_keeps_its_breadcrumbs_on_every_screen args, assert
  game = new_game
  game.tick args
  [:map, :battle, :shop, :bonus, :encounter_result, :run_victory, :result].each do |screen|
    game.instance_variable_set(:@screen, screen)
    assert.equal! ['SN', 'PAUSE MENU', 'HUNT'], game.breadcrumb_path.map { |crumb| crumb[0] }
    assert.true! game.breadcrumb_overlay(false).length > 10, "no strip on #{screen}"
  end
  game.instance_variable_set(:@screen, :online_battle)
  assert.true! game.breadcrumb_overlay(false).length > 10
end

def test_sn_and_menu_pause_the_hunt_instead_of_leaving_it args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.breadcrumb_navigate(:menu)
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause)
  assert.equal! :battle, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@transition)
  game.instance_variable_set(:@hunt_pause, nil)
  game.breadcrumb_navigate(:auth_choice)
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause)
  assert.equal! :battle, game.instance_variable_get(:@screen)
  # A paused hunt stands still: the strip is the only live thing left.
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@hunt_pause, :menu)
  before = game.instance_variable_get(:@map).inspect
  game.tick args
  assert.equal! before, game.instance_variable_get(:@map).inspect
end

def test_the_hunt_pause_has_continue_settings_and_surrender args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@run_deck, ['alpha'])
  pause = ->(x, y) { game.instance_variable_set(:@click, TestClick.new(x, y)); game.hunt_pause_overlay }
  button_center = ->(i) { Main::HUNT_PAUSE_Y[i] + Main::HUNT_PAUSE_H / 2 }

  # CONTINUE closes the panel and the hunt goes on.
  game.instance_variable_set(:@hunt_pause, :menu)
  pause.call(640, button_center.call(0))
  assert.equal! nil, game.instance_variable_get(:@hunt_pause)

  # SURRENDER is the third button; it asks first, and NO returns to the three buttons.
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@hunt_pause, :menu)
  pause.call(640, button_center.call(2))
  assert.equal! :surrender, game.instance_variable_get(:@hunt_pause)
  assert.equal! :map, game.instance_variable_get(:@screen)
  pause.call(640, 298)
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause)
  assert.equal! :map, game.instance_variable_get(:@screen)
  pause.call(640, button_center.call(2))
  pause.call(640, 368)
  assert.equal! nil, game.instance_variable_get(:@hunt_pause)
  assert.equal! :result, game.instance_variable_get(:@transition)[:to]

  # SETTINGS are the second button; they are the settings of the main menu,
  # and lead back into the hunt.
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@hunt_pause, :menu)
  pause.call(640, button_center.call(1))
  assert.equal! nil, game.instance_variable_get(:@hunt_pause)
  assert.equal! :map, game.instance_variable_get(:@hunt_resume_screen)
  assert.equal! :settings, game.instance_variable_get(:@transition)[:to]
  game.instance_variable_set(:@screen, :settings)
  assert.equal! ['SN', 'PAUSE MENU', 'SETTINGS'], game.breadcrumb_path.map { |crumb| crumb[0] }
  game.breadcrumb_navigate(:map)
  assert.equal! nil, game.instance_variable_get(:@hunt_resume_screen)
end

def test_tutorial_difficulty_surrender_keeps_every_voucher args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1])
  game.instance_variable_set(:@run_staked_indices, [0, 1])
  game.instance_variable_set(:@run_earned_foils, ['moon'])
  game.instance_variable_set(:@difficulty, :tutorial)
  game.instance_variable_set(:@run_difficulty, :tutorial)
  game.instance_variable_set(:@tutorial, false)
  game.instance_variable_set(:@click, nil)
  game.instance_variable_set(:@hunt_pause, :surrender)
  args.outputs[:nest_scene].primitives.clear
  game.hunt_pause_overlay
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text].to_s : '' }.join(' ')
  assert.true! texts.include?('No vouchers are lost.'), 'the panel promises no voucher loss on the tutorial difficulty'
  assert.true! !texts.include?('vouchers you staked are lost'), 'the panel does not threaten the staked vouchers'
  game.lost_battle
  assert.equal! Main::STARTER, game.instance_variable_get(:@foils), 'tutorial surrender takes no vouchers'
  assert.equal! [0, 1], game.instance_variable_get(:@equipped)
  assert.equal! ['moon'], game.instance_variable_get(:@run_earned_foils)
end

def test_the_settings_of_a_paused_hunt_lead_back_into_it args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@screen, :settings)
  game.instance_variable_set(:@hunt_resume_screen, :battle)
  assert.equal! ['SN', 'PAUSE MENU', 'SETTINGS'], game.breadcrumb_path.map { |crumb| crumb[0] }
  # The wide button that used to sit at the bottom of the screen is gone: the
  # corner button is the way back now.
  assert.false! game.respond_to?(:hunt_settings_back)
  def game.label(x, y, text, size = 18, color = [0, 220, 220], align = 0, ink_centered: false); (@test_labels ||= []) << text.to_s; end
  game.instance_variable_set(:@test_labels, [])
  game.instance_variable_set(:@transition, nil)
  game.settings_menu
  assert.true! !game.instance_variable_get(:@test_labels).include?('BACK TO THE HUNT')
  game.singleton_class.send(:remove_method, :label)
  # Walking back from the settings of a paused hunt lands in that pause.
  game.instance_variable_set(:@screen_history, [:battle])
  game.instance_variable_set(:@transition, nil)
  game.screen_back
  assert.equal! :battle, game.instance_variable_get(:@transition)[:to]
  assert.equal! nil, game.instance_variable_get(:@hunt_resume_screen)
  assert.true! game.instance_variable_get(:@hunt_pause_on_arrival)
  # The pause paints a black field, not the hunt, and its own buttons on top.
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@hunt_pause, :menu)
  scene = []
  game.instance_variable_set(:@scene_primitive_target, scene)
  game.hunt_pause_overlay
  assert.true! scene.length > 10
  assert.true! scene.any? { |p| p.is_a?(Hash) && [p[:x], p[:y], p[:w], p[:h], p[:a]] == [0, 0, 1280, 720, 255] }
end

def test_the_back_button_walks_the_players_own_path args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@screen_history, [])
  game.switch_screen(:play)
  assert.equal! [:menu], game.instance_variable_get(:@screen_history)
  game.instance_variable_set(:@screen, :play)
  game.instance_variable_set(:@transition, nil)
  game.switch_screen(:difficulty)
  assert.equal! [:menu, :play], game.instance_variable_get(:@screen_history)
  # Back undoes the move instead of recording another one.
  game.instance_variable_set(:@screen, :difficulty)
  game.instance_variable_set(:@transition, nil)
  assert.true! game.screen_back
  assert.equal! :play, game.instance_variable_get(:@transition)[:to]
  assert.equal! [:menu], game.instance_variable_get(:@screen_history)
  game.instance_variable_set(:@screen, :play)
  game.instance_variable_set(:@transition, nil)
  game.screen_back
  assert.equal! :menu, game.instance_variable_get(:@transition)[:to]
  assert.equal! [], game.instance_variable_get(:@screen_history)
  game.instance_variable_set(:@screen, :menu)
  assert.false! game.screen_back_available?
end

def test_the_back_button_stands_in_the_corner_of_every_menu args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen_history, [:menu])
  [:play, :difficulty, :settings, :sound_settings, :account_settings,
   :account_devices, :accounts, :deck, :glossary, :voucher_top].each do |screen|
    game.instance_variable_set(:@screen, screen)
    assert.true! game.screen_back_available?, "#{screen} shows the back button"
  end
  # The two roots - the main menu and the hub of a signed-in player - have no
  # way back above them, and the hunt itself and the way in are not menus at all.
  [:menu, :sn_menu, :map, :battle, :shop, :bonus, :auth_choice, :account_login, :account_register].each do |screen|
    game.instance_variable_set(:@screen, screen)
    assert.false! game.screen_back_available?, "#{screen} has no back button"
  end
  assert.equal! [24, 648], [Main::BACK_BUTTON[:x], Main::BACK_BUTTON[:y]]
end

def test_the_map_forks_from_the_first_battle_and_the_first_bonus args, assert
  game = new_game
  game.tick args
  game.new_location
  game.map_choose(:skull1)
  60.times { game.update_map_motion }
  game.take_map_arrival
  assert.equal! [:skull2, :bonus2], game.map_available, 'the first battle forks to the second bonus'
  game.new_location
  game.map_choose(:bonus1)
  60.times { game.update_map_motion }
  game.take_map_arrival
  assert.equal! [:bonus2, :skull2], game.map_available, 'the first bonus forks to the second battle'
  # Both crossroads are dashed routes of their own, drawn over the lens.
  game.instance_variable_set(:@screen, :map)
  scene = []
  game.instance_variable_set(:@scene_primitive_target, scene)
  game.map_route(:skull1, :bonus2)
  assert.true! scene.length > 2
  scene.clear
  game.map_route(:bonus1, :skull2)
  assert.true! scene.length > 2
end

def test_the_pause_menu_is_its_own_crumb args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, true)
  game.instance_variable_set(:@screen, :map)
  assert.equal! ['SN', 'PAUSE MENU', 'HUNT'], game.breadcrumb_path.map { |crumb| crumb[0] }
  [:menu, :surrender].each do |state|
    game.instance_variable_set(:@hunt_pause, state)
    assert.equal! ['SN', 'PAUSE MENU'], game.breadcrumb_path.map { |crumb| crumb[0] }
  end
  game.instance_variable_set(:@hunt_pause, nil)
  # The settings hang off the pause, and the pause crumb returns into it.
  game.instance_variable_set(:@screen, :settings)
  game.instance_variable_set(:@hunt_resume_screen, :map)
  assert.equal! ['SN', 'PAUSE MENU', 'SETTINGS'], game.breadcrumb_path.map { |crumb| crumb[0] }
  game.breadcrumb_navigate(:menu)
  assert.equal! :map, game.instance_variable_get(:@transition)[:to]
  32.times { game.advance_transition }
  assert.equal! :map, game.instance_variable_get(:@screen)
  assert.equal! :menu, game.instance_variable_get(:@hunt_pause), 'the crumb lands back in the pause'
  # Everywhere else the same crumb is the main menu.
  game.instance_variable_set(:@hunt_pause, nil)
  game.instance_variable_set(:@hunt_resume_screen, nil)
  game.instance_variable_set(:@screen, :deck)
  assert.equal! ['SN', 'MENU', 'DECK'], game.breadcrumb_path.map { |crumb| crumb[0] }
end

# The fire of the drop and of the remove screen draws a plain sprite path and
# reads the files on the disk to pick it. It never asks the engine about a
# sprite: get_sprite_rect loads the picture and reset_sprite unloads it, and the
# answer of either lands in the sprite cache, which is how the pause and the
# remove encounter kept drawing the missing-sprite checkerboard while the frames
# sat on the disk. The wordmark of the menu is drawn the same way - stat_file and
# a plain path - and it is on the screen.
class FakeFireGtk
  attr_reader :calls

  def initialize(present)
    @present = present
    @calls = []
  end

  def stat_file(path)
    @calls << [:stat_file, path]
    return nil unless @present.any? { |root| path.to_s.start_with?(root) }
    { file_type: :regular }
  end

  def method_missing(name, *args)
    @calls << [name, args]
    raise NoMethodError, "#{$gtk.class} has no #{name}"
  end

  def respond_to_missing?(*)
    true
  end
end

def test_the_fire_is_chosen_from_the_disk_and_never_from_the_sprite_cache args, assert
  game = new_game
  game.tick args
  saved = $gtk
  fake = nil
  begin
    drawn = lambda do |present, index|
      fake = FakeFireGtk.new(present)
      $gtk = fake
      game.instance_variable_set(:@campfire_frame_paths, {})
      game.instance_variable_set(:@campfire_reported, nil)
      args.outputs[:nest_scene].primitives.clear
      game.campfire(592, 576)
      prim = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('.png') && p[:w] == 96 }
      [prim, fake.calls]
    end

    # The palette copy of the drop's frame is what a build with the hue tool run
    # draws, and it is not locked: the path is already the palette's.
    prim, calls = drawn.call(['sprites/nest/hue5/', 'sprites/nest/campfire/',
                              'sprites/nest/resources_0e32418/fire/'], 0)
    assert.equal! 'sprites/nest/hue5/campfire/00.png', prim[:path]
    assert.equal! nil, prim[:hue_locked]
    assert.equal! [96, 144], [prim[:w], prim[:h]]
    assert.true! calls.select { |name, _| name == :stat_file }.all? { |_, path| path.to_s.end_with?('.png') }
    assert.equal! 0, calls.count { |name, _| [:get_sprite_rect, :calcspritebox, :reset_sprite, :reset_sprites].include?(name) },
                  'the sprite cache is never touched'

    # A build whose palette folder lacks the frame draws the drop's own red art
    # in its documented colours, which the sprite pass must leave alone.
    $gtk = FakeFireGtk.new(['sprites/nest/campfire/', 'sprites/nest/resources_0e32418/fire/'])
    game.instance_variable_set(:@campfire_frame_paths, {})
    assert.equal! 'sprites/nest/campfire/03.png', game.campfire_frame_path(3)
    assert.equal! true, game.campfire_frame_locked?(3)

    # A build without the campfire art at all burns the flame of the token, the
    # art the battle draws on every burn.
    $gtk = FakeFireGtk.new(['sprites/nest/resources_0e32418/fire/'])
    game.instance_variable_set(:@campfire_frame_paths, {})
    assert.equal! 'sprites/nest/resources_0e32418/fire/03.png', game.campfire_frame_path(13)
    assert.equal! false, game.campfire_frame_locked?(13)
    assert.equal! [], $gtk.calls.map(&:first).select { |n| [:get_sprite_rect, :calcspritebox, :reset_sprite].include?(n) }
  ensure
    $gtk = saved
  end
end

# A frame is a whole number and a two digit name: tick_count is a Float in the
# player build, and "5.0.png" is a missing sprite.
def test_every_fire_frame_is_a_two_digit_name args, assert
  game = new_game
  (0..59).each do |tick|
    name = game.campfire_frame_name_for(tick)
    assert.equal! 2, name.length, "frame of tick #{tick}"
    assert.true! name.to_i.between?(0, 19)
  end
  assert.equal! '00', game.campfire_frame_name_for(0)
  assert.equal! '01', game.campfire_frame_name_for(3)
  assert.equal! '19', game.campfire_frame_name_for(57)
  assert.equal! '00', game.campfire_frame_name_for(60)
  # A float tick is cut to a whole frame before it becomes a name: "4.0.png" is a
  # missing sprite, and that was the bug of the wordmark of the menu.
  assert.equal! '04', game.campfire_frame_name_for(12.9)
end

# The corner badge is one colour: the picture of the profile and the name with
# its rank are the same RGB(0, 170, 170), and both go RGB(0, 255, 255) under the
# cursor. The picture itself is a flat RGB(0, 85, 85) art of the drop, so it is
# painted through the white mask of its silhouette instead of being shown as it
# is.
def test_the_badge_of_the_profile_is_one_colour_and_lights_under_the_cursor args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  game.instance_variable_set(:@account_id, 'id')
  game.instance_variable_get(:@account_fields)[:username] = 'snake_test'
  dim = [0, 170, 170]
  bright = [0, 255, 255]
  drawn = lambda do
    args.outputs[:nest_scene].primitives.clear
    args.outputs[:nest_profile_text].primitives.clear
    game.profile_menu
    icon = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('profile_picture_mask') }
    tag = args.outputs[:nest_profile_text].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') }
    [icon, tag]
  end

  # Nowhere near the badge: the dim colour, on the picture and on every glyph of
  # the tag.
  args.inputs.mouse.x = 0
  args.inputs.mouse.y = 0
  icon, tag = drawn.call
  assert.true! !!icon, 'the picture of the profile is drawn'
  assert.equal! [96, 96], [icon[:w], icon[:h]]
  assert.equal! dim, [icon[:r], icon[:g], icon[:b]]
  assert.true! !tag.empty?, 'the tag of the name and the rank is drawn'
  assert.equal! [dim], tag.map { |p| [p[:r], p[:g], p[:b]] }.uniq, 'picture and tag are one colour'

  # The cursor over the badge lights both of them.
  x, y, w, h = game.profile_badge_rect
  args.inputs.mouse.x = x + (w / 2)
  args.inputs.mouse.y = y + (h / 2)
  icon, tag = drawn.call
  assert.equal! bright, [icon[:r], icon[:g], icon[:b]], 'the picture lights up'
  assert.equal! [bright], tag.map { |p| [p[:r], p[:g], p[:b]] }.uniq, 'the tag lights up with it'

  # Leaving the badge puts it back.
  args.inputs.mouse.x = [x - 30, 0].max
  args.inputs.mouse.y = y + (h / 2)
  icon, = drawn.call
  assert.equal! dim, [icon[:r], icon[:g], icon[:b]]
end

def test_the_enemy_play_waits_for_the_phase_list_to_land args, assert
  game = new_game
  game.tick args
  def game.enemy_pick_play(*); [0, 0]; end
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@run_difficulty, :tutorial)
  game.instance_variable_set(:@enemy, Array.new(Main::LANES))
  game.instance_variable_set(:@player, Array.new(Main::LANES))
  game.instance_variable_set(:@enemy_hand, ['alpha'])
  game.instance_variable_set(:@enemy_energy, 2)
  game.instance_variable_set(:@record_wounds, false)
  game.instance_variable_set(:@animation, { type: :enemy_plan, duration: 1, elapsed: 0 })
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_play, duration: 36 }])
  # The list still points at "+2 Scales" and its dim is up: the transition to
  # "Play cards" has not been drawn yet.
  game.instance_variable_set(:@phase_anim, { index: 5, position: 5.0, from: 5.0, target: 5.0,
                                             elapsed: 0, span: SnakeNestBattlePhases::PHASE_SLIDE_TICKS,
                                             dark: 1.0 })
  played = false
  early = 0
  400.times do
    game.update_battle_animation
    event = game.instance_variable_get(:@animation)
    if event && event[:type] == :enemy_play
      played = true
      early += 1 if game.phase_beat_running?
    end
    game.render_battle_phases
  end
  assert.equal! true, played, 'the opponent still plays its card'
  assert.equal! 0, early, 'no card is revealed while the list is still travelling'
end

def test_the_enemy_scales_leave_their_plate_when_it_plays args, assert
  game = new_game
  game.tick args
  def game.enemy_pick_play(*); [0, 0]; end
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@enemy, Array.new(Main::LANES))
  game.instance_variable_set(:@enemy_hand, ['snake'])
  game.instance_variable_set(:@enemy_energy, 2)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_play, duration: 36 }])
  flights = nil
  # The step waits for the list of phases to reach "Play cards" first.
  300.times do
    game.update_battle_animation
    game.render_battle_phases
    flights = game.instance_variable_get(:@scale_flights)
    break if flights
  end
  assert.equal! 2, flights.to_a.length, 'both scales of the cost leave the plate'
  assert.equal! true, flights[0][:enemy]
  assert.equal! 0, game.instance_variable_get(:@enemy_energy)
  # The plate row of the opponent sits at the top of the table.
  assert.equal! 662 + SnakeNestBattleFx::SCALE_TOKEN_H / 2, flights[0][:from_y]
end

def test_online_placed_card_pays_its_scales_with_a_flight args, assert
  game = new_game
  game.tick args
  view = { 'status' => 'playing', 'player' => 0, 'turn' => 0,
           'me' => { 'hp' => 9, 'energy' => 3, 'board' => Array.new(6), 'hand' => ['snake'],
                     'deck' => ['snake'], 'discard' => [] },
           'enemy' => { 'hp' => 9, 'energy' => 0, 'board' => Array.new(6), 'hand_count' => 0,
                        'deck_count' => 0, 'discard_top' => nil } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_steps, [{ type: :place, owner: :me, lane: 0, id: 'snake',
                                             unit: { 'id' => 'snake', 'hp' => 4, 'max_hp' => 4 },
                                             energy: 1, hand_index: 0, duration: 30 }])
  flights = nil
  300.times do
    game.update_online_animation
    game.render_battle_phases(true, view)
    flights = game.instance_variable_get(:@scale_flights)
    break if flights
  end
  assert.equal! 2, flights.to_a.length, 'the online card pays the same way'
  assert.equal! false, flights[0][:enemy]
end

def test_a_discarded_board_card_flies_and_its_die_leaves_the_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  lane = 2
  unit = game.make_unit('alpha', true, 4)
  unit[:dice_rolls] = [4]
  game.instance_variable_get(:@player)[lane] = unit
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(game.board_lane_x(lane) + 25, Main::PLAYER_ROW_Y + 40)
  game.begin_card_drag(:offline_board, lane, 'alpha', game.board_lane_x(lane) + 19,
                       Main::PLAYER_ROW_Y + 28, 82, 120, true)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(Main::RIGHT_PILE_X + 10, Main::PLAYER_HAND_Y + 30)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  assert.equal! nil, game.instance_variable_get(:@player)[lane]
  dying = game.instance_variable_get(:@dying).to_a
  assert.equal! 1, dying.length, 'the card flies to the discard'
  assert.equal! :player, dying[0][:target]
  dice = game.instance_variable_get(:@die_exits).to_a
  assert.equal! 1, dice.length, 'the health die leaves the board on its own'
  assert.equal! 4, dice[0][:value]
  # The card carries on from where the player let go of it: the drag drew it
  # under the cursor, so the flight and the die both start there.
  release = [Main::RIGHT_PILE_X + 10 - 6, Main::PLAYER_HAND_Y + 30 - 12]
  assert.equal! release[0], dying[0][:from_x], 'the flight starts where the card was let go'
  assert.equal! release[0] + 27 * Main::PIXEL_X, dice[0][:x],
                'the die starts in the card face, at the release point'
  # The flying card no longer carries the die.
  args.outputs[:nest_scene].primitives.clear
  game.render_card_exits
  flying = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('nest_card_') }
  assert.true! !!flying, 'the flying card is drawn'
  art = args.outputs[flying[:path]].primitives.map { |p| p.is_a?(Hash) ? p[:path].to_s : '' }
  assert.equal! 0, art.count { |path| path.include?('/d6/') }, 'the die is no longer part of the card'
  assert.equal! [], game.instance_variable_get(:@discard), 'the pile waits for the flight'
  far_x = 0.0
  SnakeNestBoardExit::DIE_EXIT_TICKS.times do
    args.outputs[:nest_scene].primitives.clear
    game.render_die_exits
    die = args.outputs[:nest_scene].primitives[-1]
    far_x = [far_x, die ? die[:x].to_f : 0.0].max
    game.update_battle_animation
  end
  assert.equal! 'alpha', game.instance_variable_get(:@discard)[-1][:id], 'the card lands in the pile'
  assert.true! far_x > Main::LOGICAL_W, 'the die ends past the right edge'
end

def test_a_dying_enemy_card_sends_its_die_off_the_screen args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@enemy_discard, [])
  game.instance_variable_set(:@record_wounds, true)
  enemy = Array.new(Main::LANES)
  victim = game.make_unit('alpha', false, 1)
  victim[:dice_rolls] = [1]
  enemy[0] = victim
  game.attack_one([game.make_unit('snake'), nil, nil, nil, nil, nil], enemy, false, 0)
  assert.equal! nil, enemy[0]
  assert.equal! 1, game.instance_variable_get(:@dying).to_a.length
  dice = game.instance_variable_get(:@die_exits).to_a
  assert.equal! 1, dice.length
  assert.equal! true, dice[0][:enemy]
end

def test_online_discard_sends_the_die_of_a_board_card_away args, assert
  game = new_game
  game.tick args
  unit = { 'id' => 'alpha', 'hp' => 3, 'max_hp' => 3 }
  view = { 'status' => 'playing', 'player' => 0, 'turn' => 0,
           'me' => { 'hp' => 9, 'energy' => 0, 'board' => [unit] + Array.new(5), 'hand' => [],
                     'deck' => [], 'discard' => [] },
           'enemy' => { 'hp' => 9, 'energy' => 0, 'board' => Array.new(6), 'hand_count' => 0,
                        'deck_count' => 0, 'discard_top' => nil } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@net_steps, [{ type: :discard, owner: :me, lane: 0, id: 'alpha',
                                             unit: unit, duration: 24 }])
  game.update_online_animation
  assert.equal! nil, view['me']['board'][0]
  dice = game.instance_variable_get(:@die_exits).to_a
  assert.equal! 1, dice.length
  assert.equal! 3, dice[0][:value]
  assert.equal! false, dice[0][:enemy]
  args.outputs[:nest_scene].primitives.clear
  game.render_online_animation(view)
  flying = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.start_with?('nest_card_') }
  assert.true! !!flying, 'the online card flies to its discard'
  art = args.outputs[flying[:path]].primitives.map { |p| p.is_a?(Hash) ? p[:path].to_s : '' }
  assert.equal! 0, art.count { |path| path.include?('/d6/') }, 'its die left the card already'
end

def test_an_online_enemy_card_flies_to_the_enemy_pile args, assert
  game = new_game
  game.tick args
  victim = { 'id' => 'mouse', 'hp' => 1, 'max_hp' => 1 }
  attacker = { 'id' => 'snake', 'hp' => 3, 'max_hp' => 3 }
  view = { 'status' => 'playing', 'player' => 0, 'turn' => 0,
           'me' => { 'hp' => 9, 'energy' => 0, 'board' => [attacker] + Array.new(5), 'hand' => [],
                     'deck' => [], 'discard' => [] },
           'enemy' => { 'hp' => 9, 'energy' => 0, 'board' => [victim] + Array.new(5), 'hand_count' => 0,
                        'deck_count' => 0, 'discard_top' => nil } }
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_view, view)
  game.online_strike({ type: :strike, owner: :me, lane: 0 })
  deaths = game.instance_variable_get(:@dying).to_a
  assert.equal! 1, deaths.length
  assert.equal! :enemy, deaths[0][:target], 'the card flies to the pile of the side that lost it'
  assert.equal! true, deaths[0][:online], 'the authoritative view already holds the discard'
  assert.equal! 'mouse', view['enemy']['discard_top']
end

def test_the_hunt_pause_has_no_title_and_one_gap_between_its_buttons args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@grey_numbers, nil)
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@run_difficulty, :senior)
  game.instance_variable_set(:@hunt_pause, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.hunt_pause_overlay
  prims = args.outputs[:nest_scene].primitives.grep(Hash)
  texts = prims.map { |p| p[:semantic_text].to_s }
  # The fire is the head of the screen now: no title stands over it.
  assert.equal! 0, texts.count { |text| text.include?('HUNT PAUSED') || text.include?('ОХОТА НА ПАУЗЕ') }
  assert.equal! 0, texts.count { |text| text.include?('ПАУЗЕ') }
  # The flames sit in the middle of the screen, not in its top corner.
  fire = prims.find { |p| p[:path].to_s.include?('campfire/') }
  assert.equal! Main::LOGICAL_W / 2, fire[:x] + fire[:w] / 2
  assert.equal! Main::LOGICAL_H / 2, fire[:y] + SnakeNestCampfire::CAMPFIRE_VISUAL_MIDDLE
  # The list is one block: the same gap between the buttons and between the last
  # of them and the level, centred between the middle of the screen and its edge.
  frame = Main::HUNT_PAUSE_FRAME_H
  bottom = ->(i) { Main::HUNT_PAUSE_Y[i] + (Main::HUNT_PAUSE_H - frame) / 2 }
  assert.equal! 25, bottom.call(0) - (bottom.call(1) + frame)
  assert.equal! 25, bottom.call(1) - (bottom.call(2) + frame)
  assert.equal! 25, bottom.call(2) - (Main::HUNT_PAUSE_DIFFICULTY_Y - 5)
  top = bottom.call(0) + frame
  level_bottom = Main::HUNT_PAUSE_DIFFICULTY_Y - 21
  assert.equal! Main::LOGICAL_H / 4, (top + level_bottom) / 2
  assert.equal! 180, (top + level_bottom) / 2
  # And the fire stands clear of the block.
  assert.true! fire[:y] + SnakeNestCampfire::CAMPFIRE_VISUAL_MIDDLE - 98 / 2 >= top
end

def test_the_finish_button_answers_the_pointer_like_a_menu_button args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@drag, nil)
  game.instance_variable_set(:@language, 'en')
  args.inputs.mouse.x = 1000
  args.inputs.mouse.y = 600
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  quiet = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:semantic_text] == 'Finish' }
  assert.equal! [0, 145, 145], [quiet[:r], quiet[:g], quiet[:b]]
  # The pointer lights the letters, the way every button of the menus does.
  args.inputs.mouse.x = 344 + 39
  args.inputs.mouse.y = 316 + 10
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  prims = args.outputs[:nest_scene].primitives.grep(Hash)
  lit = prims.find { |p| p[:semantic_text] == 'Finish' }
  assert.equal! [0, 255, 255], [lit[:r], lit[:g], lit[:b]]
  # The frame is still the pixels of the drop, hover or not.
  frames = prims.select { |p| p[:path].to_s.end_with?('/finish_frame.png') }
  assert.equal! 1, frames.length
  assert.true! lit[:x] >= frames[0][:x] + 2 && lit[:x] + lit[:w] <= frames[0][:x] + frames[0][:w] - 2,
                'the letters stay inside the frame of the drop'
  # The frame is transparent inside, and the black plate under the letters stays.
  fill = prims.find { |p| p[:w] == frames[0][:w] - 4 && p[:h] == 16 && p[:r] == 0 && p[:g] == 0 && p[:b] == 0 }
  assert.true! !!fill, 'the black plate of the letters is still drawn'
end

def test_a_click_on_the_open_map_flashes_the_nodes_the_pawn_may_reach args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.instance_variable_set(:@screen, :map)
  targets = game.map_available
  assert.equal! 2, targets.length, 'the left door offers two nodes'
  # The rhythm is the one of the deck slot of the table, which turns red when a
  # card may not be dragged: four flashes of nine ticks.
  assert.equal! SnakeNestBattlePhases::DRAW_DENY_BLINKS, SnakeNestMapScreen::MAP_BLINK_BLINKS
  assert.equal! SnakeNestBattlePhases::DRAW_DENY_HALF_TICKS, SnakeNestMapScreen::MAP_BLINK_HALF_TICKS
  args.inputs.mouse.x = 5
  args.inputs.mouse.y = 700
  red = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.map_screen
    args.outputs[:nest_scene].primitives.grep(Hash).count { |p| p[:r] == 255 && p[:g] == 0 && p[:b] == 0 }
  end
  # Nothing flashes while nobody has asked anything.
  assert.equal! 0, red.call
  # A click on the empty night asks where the pawn may go.
  game.instance_variable_set(:@click, TestClick.new(900, 660))
  assert.equal! 2, red.call, 'both nodes the pawn may walk to turn red'
  blink_at = game.instance_variable_get(:@map_blink_at)
  assert.equal! 0, blink_at
  game.instance_variable_set(:@click, nil)
  # Nine ticks on, nine off, and the whole nudge is over after four of them.
  game.instance_variable_set(:@map_blink_at, blink_at - 5)
  assert.equal! 2, red.call
  game.instance_variable_set(:@map_blink_at, blink_at - 9)
  assert.equal! 0, red.call
  game.instance_variable_set(:@map_blink_at, blink_at - 18)
  assert.equal! 2, red.call
  game.instance_variable_set(:@map_blink_at, blink_at - 27)
  assert.equal! 0, red.call
  game.instance_variable_set(:@map_blink_at, blink_at - 5)
  # A click on a node the pawn may enter walks there and starts no nudge.
  node = Main::MAP_NODES[targets[0]]
  game.instance_variable_set(:@map_blink_at, nil)
  args.inputs.mouse.x = node[:x]
  args.inputs.mouse.y = node[:y]
  game.instance_variable_set(:@click, TestClick.new(node[:x], node[:y]))
  assert.equal! 0, red.call
  assert.equal! nil, game.instance_variable_get(:@map_blink_at)
  assert.equal! targets[0], game.instance_variable_get(:@map)[:motion][:to]
  # The strip of crumbs on the left edge has its own business with a click.
  game.instance_variable_get(:@map)[:motion] = nil
  args.inputs.mouse.x = 5
  args.inputs.mouse.y = 400
  game.instance_variable_set(:@click, TestClick.new(10, 400))
  assert.equal! 0, red.call
  assert.equal! nil, game.instance_variable_get(:@map_blink_at)
  # A node that is not on offer does not flash either: the nudge names the way,
  # never the whole map.
  assert.equal! 0, red.call
end

def test_a_card_dropped_on_a_slot_of_an_encounter_flies_there args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_deck, [{ id: 'snake', dice: 1 }, { id: 'double', dice: 2 }])
  game.instance_variable_set(:@bonus_type, :merge)
  game.instance_variable_set(:@bonus_slots, [nil, nil])
  game.instance_variable_set(:@bonus_page, 0)
  args.inputs.mouse.x = 5
  args.inputs.mouse.y = 700
  slot_rect = game.bonus_slot_rect(0)
  slot = slot_rect[0]
  # Let go over the first mouth, with the card's corner under the cursor exactly
  # where the drag drew it.
  release = TestClick.new(slot + Main::CARD_W / 2, slot_rect[1] + Main::CARD_H / 2)
  drag = { kind: :bonus_pool, index: 0, id: 'snake', dx: 0, dy: 0 }
  assert.true! game.bonus_drop_card(drag, release)
  # The mouth waits for the card: it flies there and the mouth takes it on landing.
  assert.equal! [nil, nil], game.instance_variable_get(:@bonus_slots)
  flights = game.instance_variable_get(:@card_flights).to_a
  assert.equal! 1, flights.length
  assert.equal! [release.x, release.y], [flights[0][:from_x], flights[0][:from_y]]
  assert.equal! [slot, slot_rect[1]], [flights[0][:to_x], flights[0][:to_y]]
  assert.true! game.card_in_flight?(:bonus_pool, 0), 'the pool does not print the card in the air'
  # It is drawn in the air, between the two places, and never in the mouth before
  # it has arrived.
  (SnakeNestBoardExit::CARD_FLIGHT_TICKS / 2).times { game.update_card_flights }
  args.outputs[:nest_scene].primitives.clear
  game.render_card_flights
  flying = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:path].to_s.start_with?('nest_card_') }
  assert.true! !!flying, 'the card is drawn on its way'
  assert.true! flying[:x] > slot && flying[:x] < release.x, "in the air, not on the slot yet: #{flying[:x]}"
  assert.true! flying[:y] < release.y && flying[:y] > slot_rect[1], "and lower than it was: #{flying[:y]}"
  assert.equal! [nil, nil], game.instance_variable_get(:@bonus_slots)
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.equal! nil, game.instance_variable_get(:@card_flights)
  assert.equal! [0, nil], game.instance_variable_get(:@bonus_slots)
  assert.equal! false, game.card_in_flight?(:bonus_pool, 0)
end

def test_the_online_discard_of_a_dragged_card_leaves_from_the_cursor args, assert
  game = new_game
  game.tick args
  unit = { 'id' => 'alpha', 'hp' => 3, 'max_hp' => 3 }
  base = { 'status' => 'playing', 'player' => 0, 'turn' => 0,
           'me' => { 'hp' => 9, 'energy' => 2, 'board' => [unit] + Array.new(5), 'hand' => [],
                     'deck' => [], 'discard' => [] },
           'enemy' => { 'hp' => 9, 'energy' => 0, 'board' => Array.new(6), 'hand_count' => 0,
                        'deck_count' => 0, 'discard_top' => nil } }
  view = game.copy_online_value(base)
  game.instance_variable_set(:@screen, :online_battle)
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_view, view)
  game.instance_variable_set(:@net_request, nil)
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(game.board_lane_x(0) + 25, Main::PLAYER_ROW_Y + 30)
  game.begin_card_drag(:online_board, 0, 'alpha', game.board_lane_x(0) + 19, Main::PLAYER_ROW_Y + 22, 82, 120, true)
  mouse.buttons.left.down = nil
  mouse.buttons.left.up = TestClick.new(Main::RIGHT_PILE_X + 10, Main::PLAYER_HAND_Y + 30)
  game.finish_card_drag
  mouse.buttons.left.up = nil
  release = [Main::RIGHT_PILE_X + 10 - 6, Main::PLAYER_HAND_Y + 30 - 8]
  assert.equal! release, game.instance_variable_get(:@net_drop_from)
  # The journal of the server carries that point into its own step.
  after = game.copy_online_value(base)
  after['me']['board'][0] = nil
  after['me']['energy'] = 3
  after['me']['discard'] = ['alpha']
  game.instance_variable_set(:@net_steps, [])
  game.prepare_online_event({ 'before' => base, 'after' => after })
  steps = game.instance_variable_get(:@net_steps).to_a
  discard = steps.find { |step| step[:type] == :discard }
  assert.true! !!discard, 'the journal knows a card left the board'
  assert.equal! release, discard[:from]
  assert.equal! nil, game.instance_variable_get(:@net_drop_from), 'the point is used once'
  # And the flight of the journal starts there instead of in the slot.
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@net_visual, game.copy_online_value(base))
  game.instance_variable_set(:@net_animation, discard)
  discard[:elapsed] = 0
  game.render_online_animation(game.instance_variable_get(:@net_visual))
  flying = args.outputs[:nest_scene].primitives.grep(Hash).find { |p| p[:path].to_s.start_with?('nest_card_') }
  assert.true! !!flying, 'the card leaves the board'
  assert.equal! release, [flying[:x], flying[:y]]
end

# The opening of a battle: nothing is on the table, both hands are dealt at
# once, and the two tossed dice decide who starts on the +2 Scales.
def opening_game(args)
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.tick args
  game.start_run
  game.start_battle
  game
end

def tick_until_opening(game, type)
  guard = 0
  while guard < 4000
    anim = game.instance_variable_get(:@animation)
    return anim if anim && anim[:type] == type
    game.update_battle_animation
    guard += 1
  end
  nil
end

def test_the_opening_starts_with_empty_hands_and_no_phase args, assert
  game = opening_game(args)
  assert.equal! [], game.instance_variable_get(:@hand)
  assert.equal! [], game.instance_variable_get(:@enemy_hand)
  assert.equal! 0, game.instance_variable_get(:@energy), 'no plate before the roll'
  assert.equal! 0, game.instance_variable_get(:@enemy_energy)
  assert.true! game.opening_intro?, 'no phase is selected while the intro runs'
  queue = game.instance_variable_get(:@animation_queue)
  assert.equal! [:deal_all, :toss], [queue[0][:type], queue[1][:type]]
  assert.equal! SnakeNestBattleOpening::OPENING_DEAL_TICKS, queue[0][:duration]
  assert.equal! SnakeNestBattleOpening::TOSS_TICKS, queue[1][:duration]
  assert.true! game.battle_busy?, 'the intro owns the board'
  assert.equal! :battle, game.instance_variable_get(:@screen)
end

def test_the_opening_deals_three_main_cards_and_one_side_card_to_both_hands args, assert
  game = opening_game(args)
  deck = game.instance_variable_get(:@draw).length
  SnakeNestBattleOpening::OPENING_DEAL_TICKS.times { game.update_battle_animation }
  hand = game.instance_variable_get(:@hand)
  enemy = game.instance_variable_get(:@enemy_hand)
  assert.equal! 4, hand.length
  # The side deck always answers with its one mouse; the main deck gives three.
  assert.equal! 'mouse', game.card_id(hand[3])
  assert.equal! deck - 3, game.instance_variable_get(:@draw).length
  assert.equal! 4, enemy.length
  assert.equal! 'mouse', enemy[3]
  # The hands fill on the landing, before a die is tossed.
  assert.equal! 0, game.instance_variable_get(:@energy)
  assert.equal! :toss, game.instance_variable_get(:@animation_queue)[0][:type]
end

def test_the_toss_rolls_two_different_faces_and_the_higher_one_starts args, assert
  game = new_game
  40.times do
    game.instance_variable_set(:@opening_toss_values, nil)
    game.instance_variable_set(:@opening_first, nil)
    event = { type: :toss }
    game.opening_toss(event)
    toss = event[:toss]
    assert.true! toss[:player] != toss[:enemy], 'the two dice never show the same face'
    assert.true! [:player, :enemy].include?(toss[:winner])
    assert.equal! [toss[:player], toss[:enemy]].max, toss[toss[:winner]], 'the winner rolled higher'
    assert.equal! [toss[:player], toss[:enemy]].min, toss[toss[:winner] == :player ? :enemy : :player]
    assert.true! toss[:player].between?(1, 6) && toss[:enemy].between?(1, 6)
  end
end

def test_the_opening_dice_stand_in_the_middle_of_the_four_slots args, assert
  game = new_game
  width = SnakeNestBoardExit::DIE_ART_W * Main::PIXEL_X
  height = SnakeNestBoardExit::DIE_ART_H * Main::PIXEL_Y
  middle = (game.board_lane_x(0) + game.board_lane_x(Main::LANES - 1) + Main::CARD_W) / 2
  assert.equal! 640, middle, 'the slots of a side are centred on the screen'
  assert.equal! middle - width / 2, game.opening_toss_die_x
  assert.equal! Main::PLAYER_ROW_Y + (Main::CARD_H - height) / 2, game.opening_toss_die_y(false)
  assert.equal! Main::ENEMY_ROW_Y + (Main::CARD_H - height) / 2, game.opening_toss_die_y(true)
  # The caption blinks between the die of a side and the hearts of that side.
  player_die = game.opening_toss_die_y(false)
  enemy_die = game.opening_toss_die_y(true)
  assert.true! game.opening_caption_y(false) < player_die, 'the caption sits under the die'
  assert.true! game.opening_caption_y(false) > SnakeNestBattleOpening::PLAYER_HEARTS_Y, 'and over the hearts'
  assert.true! game.opening_caption_y(true) > enemy_die + height, 'the enemy caption sits over its die'
  assert.true! game.opening_caption_y(true) < SnakeNestBattleOpening::ENEMY_HEARTS_Y, 'and under the enemy hearts'
end

def test_the_first_player_caption_blinks_four_times_in_red args, assert
  game = new_game
  game.instance_variable_set(:@args, args)
  toss = { winner: :player, player: 5, enemy: 3, exited: false }
  event = { type: :toss, duration: SnakeNestBattleOpening::TOSS_TICKS, elapsed: 0, toss: toss }
  caption = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.render_opening_toss(event)
    args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:semantic_text] == 'FIRST PLAYER' }
  end
  half = SnakeNestBattleOpening::TOSS_BLINK_HALF
  roll = SnakeNestBattleOpening::TOSS_ROLL_TICKS
  # The roll runs first: the faces are still turning and nothing is written yet.
  event[:elapsed] = roll - 1
  assert.equal! [], caption.call
  on = 0
  8.times do |step|
    event[:elapsed] = roll + step * half
    glyphs = caption.call
    expected = step.even? ? true : false
    assert.equal! expected, !glyphs.empty?, "blink half #{step}"
    next unless expected
    on += 1
    assert.equal! [255, 0, 0], [glyphs[0][:r], glyphs[0][:g], glyphs[0][:b]], 'the caption is red'
  end
  assert.equal! 4, on, 'four flashes, half a blink each'
  event[:elapsed] = roll + SnakeNestBattleOpening::TOSS_CAPTION_TICKS
  assert.equal! [], caption.call, 'the caption is gone when the dice start to move'
  # It hangs on the side of the winner.
  event[:elapsed] = roll
  toss[:winner] = :enemy
  glyph = caption.call[0]
  assert.equal! game.opening_caption_y(true), glyph[:y] + 21
end

def test_the_dice_leave_the_table_after_the_caption args, assert
  game = new_game
  toss = { winner: :player, player: 5, enemy: 3, exited: false }
  event = { type: :toss, duration: SnakeNestBattleOpening::TOSS_TICKS, elapsed: 0, toss: toss }
  game.update_opening_toss(event)
  assert.equal! nil, game.instance_variable_get(:@die_exits), 'the dice rest while the caption blinks'
  event[:elapsed] = SnakeNestBattleOpening::TOSS_ROLL_TICKS + SnakeNestBattleOpening::TOSS_CAPTION_TICKS
  game.update_opening_toss(event)
  dice = game.instance_variable_get(:@die_exits)
  assert.equal! 2, dice.length
  assert.equal! [5, 3], [dice[0][:value], dice[1][:value]]
  assert.equal! [false, true], [dice[0][:enemy], dice[1][:enemy]]
  assert.equal! SnakeNestBattleOpening::TOSS_EXIT_TICKS, dice[0][:ticks]
  assert.equal! [game.opening_toss_die_x, game.opening_toss_die_y(false)], [dice[0][:x], dice[0][:y]]
  SnakeNestBattleOpening::TOSS_EXIT_TICKS.times { game.update_die_exits }
  assert.equal! nil, game.instance_variable_get(:@die_exits), 'both dice are past the right edge'
end

def test_the_winner_of_the_roll_gets_the_first_scales_phase args, assert
  game = opening_game(args)
  game.instance_variable_set(:@opening_toss_values, [2, 6])
  game.instance_variable_set(:@opening_first, :player)
  event = tick_until_opening(game, :toss)
  toss = event[:toss]
  assert.equal! :player, toss[:winner]
  assert.equal! 6, toss[:player]
  assert.equal! 2, toss[:enemy]
  guard = 0
  while guard < 400 && (game.instance_variable_get(:@animation) || game.instance_variable_get(:@animation_queue)[0])
    break if (game.instance_variable_get(:@animation_queue)[0] || {})[:type] == :phase_begin
    game.update_battle_animation
    guard += 1
  end
  queue = game.instance_variable_get(:@animation_queue)
  assert.equal! :phase_begin, queue[0][:type]
  assert.equal! :player, queue[0][:owner]
  assert.equal! 2, game.instance_variable_get(:@energy), 'the winner starts on two scales'
  assert.equal! 0, game.instance_variable_get(:@enemy_energy)
  game.update_battle_animation
  # The list lights the +2 Scales of the first player, and the board dims.
  assert.equal! 0, game.battle_phase_index, 'the +2 Scales row of the local player'
  assert.equal! false, game.opening_intro?
  args.outputs[:nest_scene].primitives.clear
  game.instance_variable_set(:@args, args)
  game.render_battle_phases
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  anim = game.instance_variable_get(:@phase_anim)
  assert.equal! 5, anim[:index], 'the drawn row of the local +2 Scales'
  assert.equal! 5.0, anim[:position], 'the highlight sits on it instead of travelling in'
  assert.true! anim[:dark] > 0, 'the screen darkens on the win'
  SnakeNestBattlePhases::PLATE_FLIGHT_TICKS.times { game.update_battle_animation }
  assert.equal! 0, game.battle_phase_index, 'the list keeps the +2 Scales of the winner'
end

def test_the_loser_of_the_roll_waits_one_enemy_turn args, assert
  game = opening_game(args)
  game.instance_variable_set(:@opening_toss_values, [4, 1])
  game.instance_variable_set(:@opening_first, :enemy)
  event = tick_until_opening(game, :toss)
  assert.equal! :enemy, event[:toss][:winner]
  assert.equal! 4, event[:toss][:enemy]
  guard = 0
  while guard < 400 && (game.instance_variable_get(:@animation) || game.instance_variable_get(:@animation_queue)[0])
    break if (game.instance_variable_get(:@animation_queue)[0] || {})[:type] == :enemy_begin
    game.update_battle_animation
    guard += 1
  end
  queue = game.instance_variable_get(:@animation_queue)
  assert.equal! [:enemy_begin, :enemy_plan, :enemy_play, :enemy_phase], queue.map { |step| step[:type] }
  assert.equal! 2, game.instance_variable_get(:@enemy_energy), 'the opponent starts on two scales'
  assert.equal! 0, game.instance_variable_get(:@energy)
  assert.equal! 4, game.instance_variable_get(:@hand).length, 'the player keeps the hand it was dealt'
end

# The campfire encounter: the old screen is gone (no description, no hint, no
# REMOVE, no pages, no picture of itself), the deck stands on a ring around the
# fire and a card dropped on it goes up in sparks.
def test_the_fire_encounter_keeps_no_old_ui args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:remove, :map)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  prims = args.outputs[:nest_scene].primitives
  texts = prims.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! !texts.include?(game.translate('Burn a card to increase your health.')), 'no description'
  assert.true! !texts.include?('Drag a card onto the fire.'), 'no hint over the fire'
  assert.true! !texts.include?('REMOVE'), 'no REMOVE button'
  assert.true! !texts.include?('PREV') && !texts.include?('NEXT'), 'no pages'
  assert.true! !texts.any? { |text| text.to_s.start_with?('PAGE ') }, 'no page caption'
  assert.true! texts.include?('SKIP'), 'the way out stays'
  # The picture of the encounter in the corner is gone with them.
  assert.true! !prims.grep(Hash).any? { |p| p[:path].to_s.include?("nodes/#{Main::BONUS_ART[:remove]}/art.png") }
  # And the other encounters still carry their description.
  game.begin_bonus(:duplicate, :map)
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.include?(game.translate('Create a clone of any card.'))
end

def test_the_deck_of_the_fire_stands_on_a_ring_around_it args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@run_deck, Array.new(8) { |i| { id: i.even? ? 'snake' : 'alpha' } })
  game.begin_bonus(:remove, :map)
  assert.equal! 180, Main::LOGICAL_H / 4, 'a quarter of the screen height'
  centres = (0...8).map do |index|
    rect = game.remove_circle_rect(index)
    [rect[0] + rect[2] / 2, rect[1] + rect[3] / 2]
  end
  # Every card sits on the ring: the middle of the screen is the centre and a
  # quarter of the height is the radius.
  centres.each do |x, y|
    distance = Math.sqrt(((x - 640) * (x - 640)) + ((y - 360) * (y - 360)))
    assert.true! (distance - 180).abs < 2, "the card is on the ring (#{distance.round(1)})"
  end
  # Evenly spread: every pair of neighbours is the same chord apart.
  chords = (0...8).map do |index|
    ax, ay = centres[index]
    bx, by = centres[(index + 1) % 8]
    Math.sqrt(((ax - bx) * (ax - bx)) + ((ay - by) * (ay - by))).round(1)
  end
  assert.equal! 1, chords.uniq.length, 'the cards are evenly distributed'
  # The whole deck is on the ring, without pages.
  args.outputs[:nest_scene].primitives.clear
  game.bonus_remove_screen
  cards = args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:path].to_s.start_with?('nest_card_') }
  assert.equal! 8, cards.length
  cards.each do |card|
    cx = card[:x] + (card[:w] / 2)
    cy = card[:y] + (card[:h] / 2)
    distance = Math.sqrt(((cx - 640) * (cx - 640)) + ((cy - 360) * (cy - 360)))
    assert.true! (distance - 180).abs < 4, "the drawn card is on the ring (#{distance.round(1)})"
  end
end

def test_a_card_dropped_on_the_fire_goes_up_in_sparks args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:remove, :map)
  deck_before = game.instance_variable_get(:@run_deck).length
  # The card is dragged out of the ring and let go over the fire.
  rect = game.remove_circle_rect(0)
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(rect[0] + 40, rect[1] + 60)
  game.tick args
  assert.true! !!game.instance_variable_get(:@drag), 'the card left the ring'
  mouse.buttons.left.up = TestClick.new(Main::REMOVE_SLOT_X + 40, Main::REMOVE_SLOT_Y + 60)
  game.tick args
  flights = game.instance_variable_get(:@card_flights)
  assert.true! flights.is_a?(Array) && flights.length == 1, 'the drop starts the flight to the slot'
  mouse.buttons.left.up = nil
  # It flies there as always and burns only on the landing.
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.equal! true, game.campfire_burn_active?, 'the burst starts when the card lands'
  assert.equal! [0], game.instance_variable_get(:@bonus_slots)
  # The card is under the burst for the first ticks and gone after them.
  assert.equal! true, game.campfire_card_visible?
  sparks = game.instance_variable_get(:@campfire_burn)[:sparks]
  assert.equal! SnakeNestCampfire::CAMPFIRE_SPARK_COUNT, sparks.length
  assert.true! sparks.all? { |spark| spark[:colour][0] == 255 && spark[:colour][2] < 100 }, 'every spark is red'
  # They fly out in every direction and climb: the mean height rises, and two
  # neighbours never travel the same line.
  args.outputs[:nest_scene].primitives.clear
  game.bonus_remove_screen
  first = args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:path] == :solid && p[:r] == 255 }
  assert.true! first.length > 40, 'the burst is on the screen'
  heights = []
  30.times do
    game.update_campfire_burn
    heights << game.instance_variable_get(:@campfire_burn)[:sparks].map { |spark| spark[:y] }.inject(0) { |sum, v| sum + v } / sparks.length
  end
  assert.true! heights[-1] > heights[0] + 20, 'the sparks climb like sparks'
  assert.true! heights.each_cons(2).all? { |a, b| (b - a) > 0.5 }, 'the climb never stops'
  # The card stood under the burst for a moment and is the fire's after that.
  assert.equal! false, game.campfire_card_visible?, 'the card has burned away'
  # When the burst is over the card is gone from the deck and the encounter
  # closes by itself: there is no REMOVE button to press.
  remaining = SnakeNestCampfire::CAMPFIRE_BURN_TICKS
  remaining.times { game.update_campfire_burn }
  assert.equal! false, game.campfire_burn_active?
  assert.equal! deck_before - 1, game.instance_variable_get(:@run_deck).length
  assert.equal! :map, game.instance_variable_get(:@screen)
end

def test_the_fire_slot_wears_the_dashed_box_while_a_card_is_dragged args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:remove, :map)
  dashed = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.bonus_remove_screen
    args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:path].to_s.include?('card_slots/frames/') }
  end
  assert.true! dashed.call.empty?, 'no box while nothing is dragged'
  # The card leaves the ring: the fire slot wears the dashed box of a battle
  # lane, animated on the drop's six frames.
  rect = game.remove_circle_rect(0)
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(rect[0] + 40, rect[1] + 60)
  game.tick args
  assert.true! !!game.instance_variable_get(:@drag), 'the card left the ring'
  boxes = dashed.call
  assert.equal! 1, boxes.length, 'the slot is boxed while the card is dragged'
  box = boxes[0]
  assert.equal! [Main::REMOVE_SLOT_X, Main::REMOVE_SLOT_Y, Main::CARD_W, Main::CARD_H], [box[:x], box[:y], box[:w], box[:h]]
  frame = ((Kernel.tick_count / 6).to_i % 6).to_s.rjust(2, '0')
  assert.equal! "sprites/nest/resources_b3e8b69/card_slots/frames/available_#{frame}.png", box[:path]
  before = $shim_tick_count
  $shim_tick_count = before + SnakeNestMapScreen::LINE_FRAME_TICKS
  assert.true! dashed.call[0][:path] != box[:path], 'the box animates'
  $shim_tick_count = before
  # Dropped on the fire it burns; while the sparks are up the box of the next
  # dragged card is the unavailable one, like a refused lane of the table.
  mouse.buttons.left.up = TestClick.new(Main::REMOVE_SLOT_X + 40, Main::REMOVE_SLOT_Y + 60)
  game.tick args
  mouse.buttons.left.up = nil
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.true! game.campfire_burn_active?, 'the burn is up'
  rect = game.remove_circle_rect(1)
  game.instance_variable_set(:@drag, { kind: :bonus_pool, index: 1, id: game.card_id(game.instance_variable_get(:@run_deck)[1]),
                                       x: rect[0], y: rect[1], w: Main::CARD_W, h: Main::CARD_H, dx: 0, dy: 0,
                                       start_x: rect[0], start_y: rect[1], foil: false })
  boxes = dashed.call
  assert.equal! 1, boxes.length, 'the slot is still boxed'
  assert.true! boxes[0][:path].include?('unavailable_'), 'and refused while the fire burns'
end

# The lifted card is projected from its texture by triangles. Their source
# rect used to reach exactly 43 and 67 - the texture's own size - so the
# sampling stepped one texel past the edge and the wrap brought the bottom
# of the texture in at the top: the bright border of the dice result showed
# as a thin line over every lifted card that carries a die. The frame's
# transparent margins also let whatever stands behind the card through at
# its top edge while it lifts, so a lifted card's texture carries an opaque
# backing the resting card does not need.
def test_the_lifted_card_texture_never_samples_outside_itself args, assert
  game = new_game
  game.tick args
  unit = game.make_unit('snake')
  entry = { id: 'snake', foil: false }
  x = game.board_lane_x(0)
  mouse = args.inputs.mouse
  mouse.x = x + Main::CARD_W - 4
  mouse.y = Main::PLAYER_ROW_Y + Main::CARD_H - 4
  20.times do
    game.card(x, Main::PLAYER_ROW_Y, 'snake', false, false, Main::CARD_W, Main::CARD_H, 2, true, entry, nil, :player_lane_0, unit)
  end
  args.outputs[:nest_scene].primitives.clear
  game.card(x, Main::PLAYER_ROW_Y, 'snake', false, false, Main::CARD_W, Main::CARD_H, 2, true, entry, nil, :player_lane_0, unit)
  tris = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:x2] }
  assert.true! tris.any?, 'a lifted card is drawn as projected triangles'
  assert.true! tris.all? { |p| [p[:source_x], p[:source_x2], p[:source_x3]].all? { |v| v >= 0 && v <= Main::CARD_TARGET_W - 1 } },
    'no triangle samples past the texture side edges'
  assert.true! tris.all? { |p| [p[:source_y], p[:source_y2], p[:source_y3]].all? { |v| v >= 0 && v <= Main::CARD_TARGET_H - 1 } },
    'no triangle samples past the texture top, where the wrapped dice border bleeds in'
  backing = args.outputs[:nest_card_player_lane_0].primitives.select do |p|
    p.is_a?(Hash) && p[:path] == :solid && p[:w] == Main::CARD_TARGET_W && p[:h] == Main::CARD_TARGET_H && p[:a] == 255
  end
  assert.true! backing.empty?, 'a lifted card fills no black rectangle behind its face'
  # At rest, with the cursor away, the margins stay transparent and no
  # backing is drawn.
  mouse.x = 0
  mouse.y = 0
  game.card(x + 200, Main::PLAYER_ROW_Y, 'snake', false, false, Main::CARD_W, Main::CARD_H, 2, true, entry, nil, :player_lane_1, unit)
  resting = args.outputs[:nest_card_player_lane_1].primitives.select do |p|
    p.is_a?(Hash) && p[:path] == :solid && p[:w] == Main::CARD_TARGET_W && p[:h] == Main::CARD_TARGET_H && p[:a] == 255
  end
  assert.true! resting.empty?, 'a resting card needs no backing'
  # A voucher answers the cursor with the same lift and the same backing.
  mouse.x = 240
  mouse.y = 280
  game.voucher(200, 200, 'snake', 100, 180, true, false, 7)
  voucher_backing = args.outputs[:nest_voucher_7].primitives.select do |p|
    p.is_a?(Hash) && p[:path] == :solid && p[:w] == Main::CARD_TARGET_W && p[:h] == Main::CARD_TARGET_H && p[:a] == 255
  end
  assert.true! voucher_backing.empty?, 'a lifted voucher fills no black rectangle either'
end

# A lane that would take the dragged card says so inside its frame, in the
# colour of an open slot; a refused lane keeps its red reason.
def test_a_playable_lane_says_play_the_card_inside_its_frame args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  game.start_battle
  348.times { game.update_battle_animation }
  game.instance_variable_set(:@hand, [{ id: 'snake' }])
  game.instance_variable_set(:@energy, 2)
  game.instance_variable_set(:@player, [nil, game.make_unit('snake'), nil, nil])
  game.instance_variable_set(:@drag, { kind: :offline_hand, index: 0, id: 'snake' })
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  play_prims = prims.select { |p| p[:semantic_text] == 'Play' }
  assert.equal! 3, play_prims.length, 'every playable lane says play the card'
  assert.true! play_prims.all? { |p| p[:r] == 0 && p[:g] == 220 && p[:b] == 220 }, 'in the colour of an open slot'
  assert.true! prims.any? { |p| p[:semantic_text] == 'Slot' && p[:r] == 255 }, 'the taken lane keeps its red refusal'
  inside_lane = play_prims.all? { |p| (0...Main::LANES).any? { |i| p[:x] >= game.board_lane_x(i) && p[:x] < game.board_lane_x(i) + Main::CARD_W } }
  assert.true! inside_lane, 'the caption stands inside a lane frame'
  lane_caption_prims = prims.select { |p| ['Play', 'the', 'card'].include?(p[:semantic_text]) }
  assert.true! lane_caption_prims.all? { |p| p[:y] >= Main::PLAYER_ROW_Y && p[:y] + Main::GLYPH_CELL_H <= Main::PLAYER_ROW_Y + Main::CARD_H },
    'the caption stands inside the lane frame vertically'
  game.instance_variable_set(:@language, 'ru')
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_drop_captions
  ru_prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
  assert.equal! 3, ru_prims.count { |p| p[:semantic_text] == 'Играй' }, 'the caption is localized'
end

# Inside the dashed box the fire slot says what a drop here does while a
# card is dragged over it - and goes quiet while the fire is still burning
# the last card, when the box itself refuses the drop.
def test_the_fire_slot_says_burn_the_card_while_a_card_is_dragged args, assert
  game = new_game
  game.tick args
  game.start_run
  game.begin_bonus(:remove, :map)
  captions = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.bonus_remove_screen
    args.outputs[:nest_scene].primitives.grep(Hash).select { |p| p[:semantic_text] }
  end
  assert.true! captions.call.none? { |p| p[:semantic_text] == 'Burn' }, 'no caption while nothing is dragged'
  rect = game.remove_circle_rect(0)
  mouse = args.inputs.mouse
  mouse.buttons.left.down = TestClick.new(rect[0] + 40, rect[1] + 60)
  game.tick args
  assert.true! !!game.instance_variable_get(:@drag), 'the card left the ring'
  caps = captions.call.select { |p| Main::REMOVE_SLOT_X <= p[:x] && p[:x] < Main::REMOVE_SLOT_X + Main::CARD_W }
  assert.equal! ['Burn', 'the', 'card'], caps.map { |p| p[:semantic_text] }
  assert.true! caps.all? { |p| p[:r] == 0 && p[:g] == 220 && p[:b] == 220 }, 'in the colour of an open slot'
  assert.true! caps.all? { |p| p[:y] >= Main::REMOVE_SLOT_Y && p[:y] + Main::GLYPH_CELL_H <= Main::REMOVE_SLOT_Y + Main::CARD_H },
    'the caption stands inside the fire slot frame'
  mouse.buttons.left.up = TestClick.new(Main::REMOVE_SLOT_X + 40, Main::REMOVE_SLOT_Y + 60)
  game.tick args
  mouse.buttons.left.up = nil
  SnakeNestBoardExit::CARD_FLIGHT_TICKS.times { game.update_card_flights }
  assert.true! game.campfire_burn_active?, 'the burn is up'
  rect = game.remove_circle_rect(1)
  game.instance_variable_set(:@drag, { kind: :bonus_pool, index: 1, id: game.card_id(game.instance_variable_get(:@run_deck)[1]),
                                       x: rect[0], y: rect[1], w: Main::CARD_W, h: Main::CARD_H, dx: 0, dy: 0,
                                       start_x: rect[0], start_y: rect[1], foil: false })
  assert.true! captions.call.none? { |p| p[:semantic_text] == 'Burn' }, 'no burn caption while the fire is busy'
end

# The highlighter of the phase list says whose Cards attack row is on. A side
# that attacked with nothing never gets an :attack step, so its own turn must
# still point at its own attack row instead of the row the opponent left lit.
def test_the_attack_row_belongs_to_the_side_that_attacks args, assert
  game = new_game
  assert.equal! false, game.attack_phase_enemy?({ type: :attack, side: :player })
  assert.equal! true, game.attack_phase_enemy?({ type: :attack, side: :enemy })
  assert.equal! false, game.attack_phase_enemy?({ type: :collect_wounds, side: :player })
  assert.equal! true, game.attack_phase_enemy?({ type: :collect_wounds, side: :enemy })
  # A wound names the side it hurt, which is the side that did not attack.
  assert.equal! false, game.attack_phase_enemy?({ type: :wound, wound: { target: :enemy } })
  assert.equal! true, game.attack_phase_enemy?({ type: :wound, wound: { target: :player } })
  # A wound step queued without the wound itself still says whose row it is.
  assert.equal! true, game.attack_phase_enemy?({ type: :wound, side: :enemy })
  assert.equal! false, game.attack_phase_enemy?({ type: :wound, side: :player })
  # The step without a side keeps the row the rest of its chain set.
  game.instance_variable_set(:@phase_attack_enemy, true)
  assert.equal! true, game.attack_phase_enemy?({ type: :resolve_wounds })
  game.instance_variable_set(:@phase_attack_enemy, false)
  assert.equal! false, game.attack_phase_enemy?({ type: :resolve_wounds })
end

def test_the_attack_row_of_the_player_follows_its_own_draw args, assert
  game = new_game
  game.tick args
  # The opponent opens the match and attacks; the player then takes one card
  # without playing any, so its attack phase has no card to move.
  game.instance_variable_set(:@opening_first, :enemy)
  game.instance_variable_set(:@opening_toss_values, [6, 1])
  game.start_run
  game.start_battle
  guard = 0
  while guard < 60_000
    guard += 1
    game.update_battle_animation
    break if !game.battle_busy? && game.instance_variable_get(:@turn).to_i == 2
  end
  assert.equal! 2, game.instance_variable_get(:@turn), 'the turn of the player has come'
  assert.equal! true, game.end_turn(:main), 'the player takes a card'
  rows = []
  guard = 0
  while guard < 4_000
    guard += 1
    game.update_battle_animation
    index = game.battle_phase_index
    rows << index unless rows.last == index
  end
  # Draw 1 card, the attack row of the player, its burn, and only then the turn
  # of the opponent, whose own attack row is the eighth.
  assert.equal! [2, 3, 4, 5, 6, 7, 8, 9, 0, 1], rows
end

# The banner of the search is a bar of the window: it hangs off the top border
# and is centred across the screen, whatever screen it is drawn over.
def test_the_search_banner_hangs_from_the_top_border_and_is_centred args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@net_searching, true)
  game.instance_variable_set(:@net_leaving, false)
  game.instance_variable_set(:@click, nil)
  args.outputs[:nest_scene].primitives.clear
  game.online_search_panel
  prims = args.outputs[:nest_scene].primitives.grep(Hash)
  panel = prims.find { |p| p[:path] == :solid }
  border = prims.find { |p| p[:primitive_marker] == :border }
  assert.true! !!panel && !!border, 'the banner is drawn'
  assert.equal! Main::LOGICAL_H, panel[:y] + panel[:h], 'the banner touches the top border'
  assert.equal! Main::LOGICAL_W / 2, panel[:x] + panel[:w] / 2, 'the banner is centred across the screen'
  assert.equal! [panel[:x], panel[:y], panel[:w], panel[:h]], [border[:x], border[:y], border[:w], border[:h]]
  # The caption starts at the inner margin of the bar and CANCEL stays inside it
  # on the right, as far from the edge as the caption is from its own.
  caption = prims.find { |p| p[:semantic_text].to_s == 'SEARCHING FOR A DUEL' }
  cancel = prims.find { |p| p[:semantic_text].to_s == 'CANCEL' }
  assert.true! !!caption && !!cancel, 'the caption and its way out are on the bar'
  assert.equal! panel[:x] + 10, caption[:x], 'the caption sits at the left margin'
  assert.equal! panel[:x] + panel[:w] - 4, cancel[:x] + 'CANCEL'.length * 12, 'CANCEL sits at the right margin'
  assert.equal! 0, (cancel[:y] - caption[:y]).abs, 'both sit on the same line'
  assert.true! caption[:y] >= panel[:y] && caption[:y] + 16 <= panel[:y] + panel[:h], 'the caption is inside the bar'
  # The way out answers the pointer where it is drawn: over the letters, inside
  # the bar, and nowhere else.
  game.instance_variable_set(:@click, TestClick.new(cancel[:x] + 20, panel[:y] + 20))
  game.online_search_panel
  assert.equal! true, game.instance_variable_get(:@net_leaving), 'a click on CANCEL leaves the search'
  game.instance_variable_set(:@net_leaving, false)
  game.instance_variable_set(:@click, TestClick.new(caption[:x] + 20, panel[:y] + 20))
  game.online_search_panel
  assert.equal! false, game.instance_variable_get(:@net_leaving), 'a click on the caption leaves nothing'
end

# The surrender panel of a hunt answered YES and NO in English: the table had a
# line for neither word. Everything the audit found still English is Russian now.
def test_node_and_sigil_descriptions_match_the_scenario_document args, assert
  game = new_game
  game.tick args
  game.set_language('ru')
  sigils = {
    'ALPHA' => 'Соседние союзники получают +1 к урону',
    'DIAGONAL' => 'Атакует по диагоналям',
    'FLYING' => 'Атакует противника напрямую',
    'GLITCH' => 'Можно разыграть левее или правее стола',
    'SIREN' => 'Заставляет противника играть в слот напротив',
    'HACKER' => 'Чтобы отразить кибератаку необходимо ввести почту',
    'NUTRITIOUS' => 'При сбросе приносит 2 пластины вместо 1',
    'POISON' => 'Урон по карте смертелен',
    'ARMOR' => 'Уменьшает входящий урон на 1',
    'WEAKEN' => 'У карты напротив на 1 меньше урона',
    'WOUNDS' => 'Урон равен числу полученных ран',
    'ALLIES' => 'Урон равен числу союзников, включая себя',
    'EMPTY' => 'Урон равен числу своих пустых ячеек'
  }
  assert.equal! sigils.keys.sort, SnakeNestResourceCards::SIGIL_RULES.keys.sort, 'every sigil of the document has its line'
  sigils.each do |sigil, russian|
    assert.equal! russian, game.translate(SnakeNestResourceCards::SIGIL_RULES[sigil]), "#{sigil} speaks the document in Russian"
  end
  nodes = {
    'Door' => 'Переход между локациями',
    'Cardbattle' => 'Партия и поход в магазин',
    'Bossbattle' => 'БОСС',
    'Campfire' => 'Сжечь карту чтобы увеличить своё здоровье',
    'Cardchoice' => 'Выбрать 1 из 3 карт чтобы добавить в колоду',
    'Duplicatecard' => 'Создать клон любой карты',
    'Cardmerge' => 'Принести 1 карту в жертву другой',
    'Twins' => 'Сшить 2 одинаковые карты',
    'Backpack' => 'Особая награда',
    'Gate' => 'Если пойти на этот нод то ран завершиться, все ваучеры (как взятые в ран так и найденные) сохранятся'
  }
  assert.equal! nodes.keys.sort, SnakeNestMapScreen::NODE_TEXTS.keys.sort, 'every node of the document has its line'
  nodes.each do |node, russian|
    assert.equal! russian, game.translate(SnakeNestMapScreen::NODE_TEXTS[node]), "#{node} speaks the document in Russian"
  end
  bonus = {
    cards: 'Выбрать 1 из 3 карт чтобы добавить в колоду',
    merge: 'Сшить 2 одинаковые карты',
    remove: 'Сжечь карту чтобы увеличить своё здоровье',
    sacrifice: 'Принести 1 карту в жертву другой',
    duplicate: 'Создать клон любой карты',
    treasure: 'Особая награда'
  }
  bonus.each do |type, russian|
    assert.equal! russian, game.translate(Main::BONUS_DESCRIPTIONS[type]), "#{type} follows its node line"
  end
end

def test_the_surrender_panel_and_the_audited_captions_speak_russian args, assert
  game = new_game
  game.tick args
  pairs = {
    'YES' => 'ДА', 'NO' => 'НЕТ', '< BACK' => '< НАЗАД', 'HUNT' => 'ОХОТА',
    'SEARCHING FOR A DUEL' => 'ПОИСК СОПЕРНИКА',
    'Choose 1 of 3 cards to add to your deck.' => 'Выбрать 1 из 3 карт чтобы добавить в колоду',
    'Burn a card to increase your health.' => 'Сжечь карту чтобы увеличить своё здоровье',
    'That card goes on the fire.' => 'Эта карта уже на костре.',
    'Spaces are not allowed in the password. Use _ instead.' => 'В пароле нельзя пробелы. Используй _.'
  }
  game.set_language('ru')
  pairs.each do |english, russian|
    assert.equal! russian, game.translate(english), "#{english} reads Russian"
  end
  # The two words of the panel reach the screen: the frozen text of a button is
  # drawn from the translated string, so it has to fit the frame.
  assert.true! game.ui_button_width('ДА', false, 280) <= 280, 'ДА fits the button of the panel'
  assert.true! game.ui_button_width('НЕТ', false, 280) <= 280, 'НЕТ fits the button of the panel'
  # The banner of the search and the crumb of the hunt draw Russian words.
  game.instance_variable_set(:@net_searching, true)
  game.instance_variable_set(:@net_leaving, false)
  args.outputs[:nest_scene].primitives.clear
  game.online_search_panel
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.include?('ПОИСК СОПЕРНИКА'), 'the search banner speaks Russian'
  assert.true! !texts.include?('SEARCHING FOR A DUEL'), 'no English banner'
  args.outputs[:nest_scene].primitives.clear
  game.breadcrumb_text('HUNT', 100, [0, 170, 170])
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.include?('ОХОТА'), 'the crumb of the hunt reads ОХОТА'
  # The tooltip of the campfire node goes through the wrap that draws it, so the
  # whole line is read off the translated text.
  lines = game.tooltip_wrap_block({ text: SnakeNestMapScreen::NODE_TEXTS['Campfire'] }, 500)[:lines]
  assert.true! lines.join(' ').include?('Сжечь'), 'the campfire node speaks Russian'
  assert.equal! [], lines.join(' ').scan(/[A-Za-z]{3,}/), 'no English words in the node tooltip'
  # English keeps every word as it is.
  game.set_language('en')
  pairs.each_key do |english|
    assert.equal! english, game.translate(english), "#{english} stays English"
  end
end

# A battle that ended while the list was still travelling leaves its beat owed.
# The opening of the next battle draws no phase row, so nothing advanced that
# beat: the queue waited for it for ever and the cards were never dealt - no
# hands, no dice, no first player, until the game was restarted.
def test_a_battle_still_deals_after_a_beat_was_left_behind args, assert
  game = new_game
  game.tick args
  game.start_run
  game.instance_variable_set(:@phase_anim, { index: 3, position: 3.0, from: 0.0, target: 3.0,
                                             elapsed: 0, span: SnakeNestBattlePhases::PHASE_SLIDE_TICKS, dark: 1.0 })
  game.start_battle
  260.times { game.update_battle_animation }
  assert.equal! 4, game.instance_variable_get(:@hand).length, 'the hand of the player is dealt'
  assert.equal! 4, game.instance_variable_get(:@enemy_hand).length, 'the hand of the opponent is dealt'
  assert.equal! false, game.opening_intro?, 'the dice have landed'
  assert.true! !game.battle_phase_index.nil?, 'the list points at the first phase'
end

# The scales of the Russian interface are plates: the phase list, the messages
# and the tooltips all say пластина, not чешуйка.
def test_the_scales_of_the_russian_ui_are_plates args, assert
  game = new_game
  game.tick args
  game.set_language('ru')
  assert.equal! 'Недостаточно пластин.', game.translate('Not enough scales this turn.')
  assert.equal! 'Твой ход. У тебя 2 пластины.', game.translate('Your turn. You have 2 scales.')
  assert.equal! 'ПЛАСТИНЫ ВРАГА  2', game.translate('ENEMY SCALES  2')
  # A count of a plate takes its form from the number: 0 пластин, 1 пластина,
  # 2 пластины, 5 пластин, 12 пластин, 21 пластина.
  forms = ['пластина', 'пластины', 'пластин']
  ['0 пластин', '1 пластина', '2 пластины', '5 пластин', '12 пластин', '21 пластина'].each do |expected|
    assert.equal! expected, game.tooltip_count(expected.split(' ')[0].to_i, forms)
  end
  # The rows of the phase list say plates as well.
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [])
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_phases
  texts = args.outputs[:nest_scene].primitives.map { |p| p.is_a?(Hash) ? p[:semantic_text] : nil }.compact
  assert.true! texts.include?('+2 пластины'), 'the row of the scales says plates'
  assert.true! texts.include?('Сгорание пластин'), 'the burn row says plates'
  assert.true! texts.none? { |text| text.to_s.include?('чешуй') }, 'no scales are left in the Russian list'
end

# The web build has no window to resize: the canvas is stretched by CSS to
# whatever box the page gives it. A windowed pixel-perfect ceiling there caps
# the backing store at 1280x720 and the browser then smooth-stretches it —
# the blurry web picture. So on the web: no ceiling, and no window calls.
def test_the_web_build_takes_no_render_ceiling args, assert
  game = new_game
  game.tick args
  dr = Object.const_get(:DR)
  calls = []
  dr.define_singleton_method(:platform?) { |value| value == :web }
  dr.define_singleton_method(:set_window_size) { |w, h| calls << [:size, w, h] }
  dr.define_singleton_method(:set_window_fullscreen) { |on| calls << [:fullscreen, on] }
  dr.define_singleton_method(:set_hd_max_scale) { |v| calls << [:hd_max, v] }
  dr.define_singleton_method(:set_hd_letterbox) { |v| calls << [:letterbox, v] }
  begin
    assert.equal! true, game.web_build?
    game.instance_variable_set(:@video_mode, :window_2x)
    assert.equal! 0, game.video_desired_scale, 'a ceiling on the web shrinks the backing store under the CSS stretch'
    assert.equal! true, game.apply_video_mode(:window_3x, args)
    assert.equal! :window_3x, game.video_mode, 'the pick is still stored per device'
    assert.true! calls.none? { |call| call[0] == :size || call[0] == :fullscreen }, 'the browser owns the window'
    assert.true! calls.none? { |call| call[0] == :hd_max && call[1] > 0 }, 'no positive ceiling reaches the engine'
    # Leave the shared display file the way it was found.
    game.instance_variable_set(:@video_mode, :window_2x)
    game.instance_variable_set(:@video_applied_mode, :window_2x)
    game.display_write
  ensure
    dr.singleton_class.send(:remove_method, :platform?)
    dr.singleton_class.send(:remove_method, :set_window_size)
    dr.singleton_class.send(:remove_method, :set_window_fullscreen)
    dr.singleton_class.send(:remove_method, :set_hd_max_scale)
    dr.singleton_class.send(:remove_method, :set_hd_letterbox)
  end
  assert.equal! false, game.web_build?, 'the headless stand-in is not the web build'
end

def test_the_web_build_asks_the_cors_door_for_the_functions args, assert
  game = new_game
  door = 'https://ieypkiicvvnmvnvkxlea.supabase.co/functions/v1/snake-nest-cors?to='
  assert.equal! game.account_function_url('name-auth'), door + 'name-auth'
  assert.equal! game.account_function_url('account'), door + 'account'
  assert.equal! game.account_function_url('device'), door + 'device'
  direct = 'https://ieypkiicvvnmvnvkxlea.supabase.co/functions/v1/'
  DR.singleton_class.send(:define_method, :platform?) { |value| value == :desktop }
  begin
    assert.equal! game.account_function_url('name-auth'), direct + 'snake-nest-name-auth'
    assert.equal! game.device_url, direct + 'snake-nest-device'
  ensure
    DR.singleton_class.send(:remove_method, :platform?)
  end
end

# Registration is name-first and an empty field is part of the deal: the server
# picks a snake_NNNN name for it (public.snake_nest_claim_name does exactly that).
def test_play_with_an_empty_name_still_registers args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@screen, :account_register)
  game.instance_variable_set(:@account_focus, :username)
  captured = nil
  original = DR.method(:http_post_body)
  DR.singleton_class.send(:define_method, :http_post_body) do |url, body, headers|
    captured = { url: url, body: body }
    nil
  end
  begin
    game.instance_variable_get(:@account_fields)[:username] = ''
    args.inputs.mouse.x = 1000
    args.inputs.mouse.y = 448
    args.inputs.mouse.click = TestClick.new(1000, 448)
    game.tick args
    args.inputs.mouse.click = nil
  ensure
    DR.singleton_class.send(:define_method, :http_post_body, original)
  end
  assert.equal! :name_register, game.instance_variable_get(:@account_action), 'an empty name goes to the server'
  assert.equal! '{"action":"register","username":""}', captured[:body]
end

# A stray space or capital in the name the player typed is trimmed and folded
# here, not sent as a name the server answers "Invalid request" to.
def test_a_typed_name_is_trimmed_and_lowercased args, assert
  game = new_game
  game.tick args
  captured = nil
  original = DR.method(:http_post_body)
  DR.singleton_class.send(:define_method, :http_post_body) do |url, body, headers|
    captured = { url: url, body: body, headers: headers }
    nil
  end
  begin
    game.instance_variable_get(:@account_fields)[:username] = '  ZW  '
    game.account_send(:name_check)
  ensure
    DR.singleton_class.send(:define_method, :http_post_body, original)
  end
  assert.equal! '{"action":"check","username":"zw"}', captured[:body]
  assert.equal! '(Invalid request)', game.account_server_note('{"error":"Invalid request"}')
  assert.equal! '', game.account_server_note('')
  assert.equal! '(plain words)', game.account_server_note('plain words')
  assert.equal! '(plain words)', game.account_server_note("  plain \t\n words  "),
                'the note folds whitespace without a regex'
end

# A hidden browser tab, a sleeping laptop or a switched phone stop the loop, not
# the session: coming back renews the lease instead of throwing the player out.
def test_a_paused_loop_renews_the_lease_instead_of_signing_out args, assert
  game = new_game
  game.tick args
  now = Time.now.to_i
  lease = 'a' * 64
  game.instance_variable_set(:@account_token, 'token')
  game.instance_variable_set(:@account_refresh_token, 'refresh')
  game.instance_variable_set(:@device_lease, lease)
  game.instance_variable_set(:@device_deadline, now - 10)
  game.instance_variable_set(:@device_deadline_tick, nil)
  game.instance_variable_set(:@device_frame_at, now - 600)
  game.instance_variable_set(:@device_request, nil)
  game.device_update
  assert.equal! lease, game.instance_variable_get(:@device_lease), 'the lease is kept after a pause'
  assert.equal! 'token', game.instance_variable_get(:@account_token), 'the token is kept after a pause'
  assert.equal! :claim, game.instance_variable_get(:@device_action), 'the lease is asked for again'
  assert.equal! true, game.instance_variable_get(:@device_reclaim)
  # A heartbeat sent before the pause can come back "expired" after it: the
  # answer is still a lease renewal, not a sign-out.
  game.instance_variable_set(:@device_lease, lease)
  game.instance_variable_set(:@device_deadline, Time.now.to_i + 60)
  game.instance_variable_set(:@device_request, nil)
  game.instance_variable_set(:@device_frame_at, Time.now.to_i - 600)
  expired = { complete: true, http_response_code: 401, response_data: '{"error":"Session expired"}' }
  original_post = DR.method(:http_post_body)
  DR.singleton_class.send(:define_method, :http_post_body) { |_url, _body, _headers| expired }
  begin
    game.device_send(:heartbeat)
    game.instance_variable_set(:@device_sent_suspended, true)
    game.device_update
  ensure
    DR.singleton_class.send(:define_method, :http_post_body, original_post)
  end
  assert.equal! 'token', game.instance_variable_get(:@account_token), 'an expired heartbeat after a pause keeps the session'
  assert.equal! :claim, game.instance_variable_get(:@device_action), 'the expired heartbeat is answered with a claim'
  # The same lapse while the loop kept running really is a lost connection.
  game.instance_variable_set(:@device_request, nil)
  game.instance_variable_set(:@device_deadline, Time.now.to_i - 10)
  game.instance_variable_set(:@device_frame_at, Time.now.to_i)
  game.device_update
  assert.equal! nil, game.instance_variable_get(:@account_token), 'a lost connection still ends the session'
  assert.equal! :account_login, game.instance_variable_get(:@screen)
end

def test_the_breadcrumb_strip_is_a_solid_black_plate args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :menu)
  strip = game.breadcrumb_overlay(false).select { |p|
    p.is_a?(Hash) && [p[:x], p[:y], p[:w], p[:h]] == [0, 16, 30, 704]
  }
  assert.equal! 1, strip.length, 'one plate along the left edge'
  plate = strip.first
  assert.equal! [0, 0, 0], [plate[:r], plate[:g], plate[:b]], 'black'
  # Nothing of the screens behind the strip may read through it.
  assert.equal! 255, plate[:a], 'opaque'
end

def test_the_card_name_wears_the_palette args, assert
  game = new_game
  game.tick args
  # Whatever palette the screen wears, the name is drawn in its colour.
  plain = []
  game.card_vertical_name(plain, 'Mouse')
  assert.equal! [game.hue_shift_color([0, 255, 255])] * 5, plain.map { |p| [p[:r], p[:g], p[:b]] }
  # Palette #3 turns it with the rest of the screen.
  game.instance_variable_set(:@map, {})
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@location_number, 3)
  shifted = []
  game.card_vertical_name(shifted, 'Mouse')
  assert.equal! [[0, 170, 255]] * 5, shifted.map { |p| [p[:r], p[:g], p[:b]] }
end

def test_a_battle_keeps_one_plate_for_every_tooltip args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  args.outputs[:nest_scene].primitives.clear
  game.battle_tooltip_box
  box = SnakeNestResourceCards::BATTLE_TOOLTIP
  assert.equal! [836, 196, 424, 308], box, 'the battle plate keeps its right padding and stands clear of the TABLE caption'
  plate = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
  assert.true! !plate.empty?, 'the plate of the table is drawn while nothing is hovered'
  assert.equal! box[0], plate.map { |p| p[:x] }.min
  assert.equal! box[0] + box[2], plate.map { |p| p[:x] + p[:w] }.max
  assert.equal! box[1], plate.map { |p| p[:y] }.min
  assert.equal! box[1] + box[3], plate.map { |p| p[:y] + p[:h] }.max
  # A tooltip of a card fills that same plate, wherever the card stands.
  [[0, 0], [1100, 600]].each do |origin|
    args.outputs[:nest_scene].primitives.clear
    game.resource_render_tooltip({ id: 'mouse', key: 'battle', x: origin[0], y: origin[1],
                                   rect: [origin[0], origin[1], Main::CARD_W, Main::CARD_H] })
    slices = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
    assert.equal! [box[0], box[1] + box[3]],
                  [slices.map { |p| p[:x] }.min, slices.map { |p| p[:y] + p[:h] }.max]
    assert.equal! box[3], slices.map { |p| p[:y] + p[:h] }.max - slices.map { |p| p[:y] }.min
    # The title and the body of the card sit inside the plate.
    glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('dinowyde_wip') }
    assert.true! !glyphs.empty?, 'the plate is filled with the card it stands for'
    assert.true! glyphs.all? { |g| g[:y] >= box[1] && g[:y] + g[:h] <= box[1] + box[3] }
    assert.true! glyphs.all? { |g| g[:x] >= box[0] && g[:x] + g[:w] <= box[0] + box[2] }
  end
  # Every other screen keeps the tooltip that follows its object.
  game.instance_variable_set(:@screen, :map)
  args.outputs[:nest_scene].primitives.clear
  game.battle_tooltip_box
  assert.equal! 0, args.outputs[:nest_scene].primitives.length
end

def test_a_hovered_card_is_joined_to_the_battle_plate_by_the_map_line args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.start_run
  game.start_battle
  game.instance_variable_get(:@player)[0] = game.make_unit('snake', false, 3, { id: 'snake' })
  lane_x = game.board_lane_x(0)
  args.inputs.mouse.x = lane_x + 20
  args.inputs.mouse.y = Main::PLAYER_ROW_Y + 20
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  tip = game.instance_variable_get(:@tooltip)
  assert.true! !!tip, 'the card under the cursor holds the tooltip'
  assert.equal! [lane_x, Main::PLAYER_ROW_Y, Main::CARD_W, Main::CARD_H], tip[:rect]
  assert.true! !!tip[:prims] && !tip[:prims].empty?, 'its own draw is remembered with the tooltip'
  game.render_card_tooltip
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  plate = SnakeNestResourceCards::BATTLE_TOOLTIP
  from = [lane_x + Main::CARD_W / 2.0, Main::PLAYER_ROW_Y + Main::CARD_H / 2.0]
  to = [plate[0] + plate[2] / 2.0, plate[1] + plate[3] / 2.0]
  dx = to[0] - from[0]
  dy = to[1] - from[1]
  length = Math.sqrt(dx * dx + dy * dy)
  ux = dx / length
  uy = dy / length
  # The black conduit of the map, centre to centre, under the animated line.
  black = prims.find { |p| p[:path] == :solid && p[:h] == SnakeNestMapScreen::CONNECTOR_WIDTH && (p[:w] - length).abs < 0.01 }
  assert.true! !!black, 'the black line of the map joins the two centres'
  assert.equal! [0, 0, 0], [black[:r], black[:g], black[:b]]
  # The bright tiles repeat between the centres, never stretched, at the
  # size and in the frame of the map, turned along the way from the card
  # to the plate.
  tiles = prims.select { |p| p[:path].to_s.include?('other/line/active/') }
  assert.equal! (length / SnakeNestMapScreen::TILE_DRAW_W).floor, tiles.length, 'the tiles repeat along the whole way between the centres'
  assert.true! tiles.all? { |p| p[:w] == SnakeNestMapScreen::TILE_DRAW_W && p[:h] == SnakeNestMapScreen::TILE_DRAW_H }, 'every tile keeps the size of the map'
  assert.equal! "#{SnakeNestMapScreen::MAP_ART}other/line/active/#{game.map_route_frame}.png", tiles.first[:path]
  assert.equal! game.map_route_angle(ux, uy), tiles.first[:angle], 'the tile points along the way from the card to the plate'
  first_centre = SnakeNestMapScreen::TILE_DRAW_W / 2.0
  assert.true! (tiles.first[:x] - (from[0] + ux * first_centre - SnakeNestMapScreen::TILE_DRAW_W / 2.0)).abs < 0.01, 'the first tile stands half a tile from the centre of the card'
  # Over everything but the pair: black under the tiles, the hovered card
  # redrawn over the tiles, the plate of the tooltip over the card.
  black_i = prims.index(black)
  tile_i = prims.index(tiles.first)
  card_i = prims.rindex { |p| p[:path] == :nest_card_player_lane_0 }
  plate_i = prims.rindex { |p| p[:path] == SnakeNestResourceCards::TOOLTIP_SHEET }
  assert.true! black_i < tile_i, 'the black line is under the animated one'
  assert.true! tile_i < card_i, 'the hovered card stands over the line'
  assert.true! card_i < plate_i, 'and the plate closes over both'
  # The line animates with the map: one frame of the drop later, another tile.
  before = $shim_tick_count
  $shim_tick_count = before + SnakeNestMapScreen::LINE_FRAME_TICKS
  args.outputs[:nest_scene].primitives.clear
  game.resource_render_tooltip(tip)
  later = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:path].to_s.include?('other/line/active/') }
  assert.true! !later.empty? && later.first[:path] != tiles.first[:path], 'the line turns to its next frame'
  $shim_tick_count = before
  # Without a hovered card there is no line at all.
  args.inputs.mouse.x = 5
  args.inputs.mouse.y = 5
  args.outputs[:nest_scene].primitives.clear
  game.battle_screen
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  assert.true! !prims.any? { |p| p[:path].to_s.include?('other/line/') }, 'no line without a hovered card'
end

def test_the_table_captions_keep_the_blueprint_gap_from_the_slots args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@language, 'en')
  game.instance_variable_set(:@screen, :battle)
  args.outputs[:nest_scene].primitives.clear
  game.battle_blueprint_captions('FOE', 0, 0)
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] == 'TABLE' }
  assert.equal! 2, prims.length, 'both TABLE captions are drawn'
  player = prims.find { |p| p[:angle] == 90 }
  enemy = prims.find { |p| p[:angle] == 270 }
  # A glyph's ink is rows 1..6 of its 8-row cell: 12 logical px, centred in
  # the 16 px prim, so turned sideways the ink spans [x, x + 12]. On the
  # blueprint (table_english_example2) the ink stands one author pixel -
  # 2 logical px - clear of the slot outline: the player outline is at 472,
  # the enemy outline ends at 810.
  assert.equal! 458, player[:x]
  assert.equal! 2, 472 - (player[:x] + 12), 'the player TABLE keeps the blueprint gap'
  assert.equal! 812, enemy[:x]
  assert.equal! 2, enemy[:x] - 810, 'the enemy TABLE keeps the blueprint gap'
  # The plate of the battle tooltip stands clear of the enemy caption.
  assert.equal! 12, SnakeNestResourceCards::BATTLE_TOOLTIP[0] - (enemy[:x] + 12), 'the plate is clear of the caption'
end

def test_a_deck_card_let_go_over_the_hand_lands_before_the_turn_starts args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@hand, [{ id: 'alpha' }])
  game.instance_variable_set(:@draw, [{ id: 'snake' }, { id: 'double' }])
  game.instance_variable_set(:@player, Array.new(6))
  game.instance_variable_set(:@enemy, Array.new(6))
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, nil)
  assert.true! game.begin_hand_drop(:main, [500, 300])
  hand = game.instance_variable_get(:@hand)
  # The hand takes the card on the tick of the release, so it makes room at once.
  assert.equal! 2, hand.length
  assert.equal! 'snake', game.card_id(hand.last)
  assert.equal! 1, game.instance_variable_get(:@draw).length, 'the card left the deck'
  # Nothing of the turn is queued while the card is still in the air.
  assert.equal! [], game.instance_variable_get(:@animation_queue)
  assert.true! game.battle_busy?, 'the table waits for the card'
  # The flying card is the last of the hand, and only the flight draws it.
  assert.equal! 1, game.hand_drop_flight_index
  flight = game.instance_variable_get(:@hand_drop_flight)
  game.update_hand_drop
  assert.true! flight[:elapsed] < Main::HAND_DROP_TICKS
  assert.equal! [], game.instance_variable_get(:@animation_queue)
  (Main::HAND_DROP_TICKS - 1).times { game.update_hand_drop }
  assert.equal! nil, game.instance_variable_get(:@hand_drop_flight), 'the card has landed'
  assert.equal! nil, game.hand_drop_flight_index
  queued = game.instance_variable_get(:@animation_queue).map { |step| step[:type] }
  assert.true! queued.include?(:enemy_begin), 'the turn starts after the landing, not before'
  assert.equal! 2, hand.length, 'the card stays in the hand'
end

def test_the_card_let_go_over_the_hand_is_drawn_only_by_its_flight args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@hand, [{ id: 'alpha' }, { id: 'snake' }])
  game.instance_variable_set(:@hand_drop_flight, { source: :main, entry: { id: 'snake' }, x: 500, y: 300, elapsed: 0 })
  target = :nest_card_120
  card_x = lambda do
    args.outputs[:nest_scene].primitives.clear
    game.render_hand_drop
    blit = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path] == target }
    blit && blit[:x]
  end
  # It leaves from under the cursor, not from the pile.
  assert.equal! 500, card_x.call
  game.instance_variable_get(:@hand_drop_flight)[:elapsed] = Main::HAND_DROP_TICKS / 2
  midway = card_x.call
  hand_slot = game.hand_card_x(1, 2)
  assert.true! midway > 500 && midway < hand_slot, 'the card travels towards its slot'
  # The hand does not draw it twice while it is in the air.
  assert.equal! 1, game.hand_drop_flight_index
  game.instance_variable_set(:@hand_drop_flight, nil)
  assert.equal! nil, game.hand_drop_flight_index
  assert.equal! nil, card_x.call
end


def test_the_next_box_holds_a_stranger_and_shows_him_as_a_silhouette args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  stranger = game.instance_variable_get(:@next_card)
  assert.true! !stranger.nil?, 'the box holds a card'
  assert.true! !game.glossary_seen.include?(stranger), 'the card of the box is closed in the glossary'
  assert.true! !SnakeNestGlossary::GLOSSARY_SPECIAL.include?(stranger), 'a special card never sits in the box'
  assert.equal! 'next battle contains a new enemy', game.next_box_caption
  # The box hangs over the screens of a hunt only.
  assert.true! game.next_box_visible?
  game.instance_variable_set(:@screen, :menu)
  assert.true! !game.next_box_visible?
  game.instance_variable_set(:@screen, :map)
  args.outputs[:nest_scene].primitives.clear
  game.render_next_box
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  x, y, w, h = SnakeNestNextBox::NEXT_BOX_RECT
  plate = prims.find { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_PLATE_PATH }
  assert.true! !!plate, 'the plate of the box'
  assert.equal! [x, y, w, h], [plate[:x], plate[:y], plate[:w], plate[:h]]
  # The shadow version of the card from the drop, at the size of a card.
  face = prims.find { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH && [p[:x], p[:y], p[:w], p[:h]] == [SnakeNestNextBox::NEXT_BOX_CARD_X, SnakeNestNextBox::NEXT_BOX_CARD_Y, Main::CARD_W, Main::CARD_H] }
  assert.true! !!face, 'the shadow of the stranger stands in the box'
  assert.equal! [nil, nil, nil], [face[:r], face[:g], face[:b]]
  art = prims.find { |p| p[:path].to_s.include?('cards/') }
  assert.true! !!art, 'the art of the card is on the shadow'
  assert.equal! [0, 0, 0], [art[:r], art[:g], art[:b]]
  # The plate and the shadow take the palette like everything else; only the
  # black art stays locked, black being the colour no shift moves.
  assert.true! !face[:hue_locked]
  assert.equal! true, art[:hue_locked]
  assert.true! !plate[:hue_locked]
end

def test_the_opponent_brings_the_card_of_the_box_and_the_box_owes_it args, assert
  game = new_game
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  stranger = game.instance_variable_get(:@next_card)
  game.start_battle
  # The plan of the turn pays for the stranger out of the hand, Mouse first.
  game.instance_variable_set(:@enemy_energy, 0)
  game.instance_variable_set(:@enemy_hand, ['snake', 'mouse'])
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :enemy_plan, elapsed: 0, duration: 0 })
  game.update_battle_animation
  pitched = game.instance_variable_get(:@animation_queue).select { |step| step[:type] == :enemy_discard_hand }
  assert.true! !pitched.empty?, 'the hand is pitched for the stranger'
  assert.equal! 'mouse', pitched.first[:discard_id], 'the Mouse goes first'
  assert.equal! nil, game.next_box_move, 'a card it cannot pay for is not brought'
  # Paid for, it is brought to the lane it is worth the most in.
  game.instance_variable_set(:@enemy_energy, 99)
  move = game.next_box_move
  assert.equal! :box, move[0]
  assert.true! move[1].is_a?(Integer)
  # The hand keeps everything it did not pitch.
  hand_before = game.instance_variable_get(:@enemy_hand).dup
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_play, duration: 36 }])
  game.update_battle_animation
  play = game.instance_variable_get(:@animation)
  assert.equal! stranger, play[:id]
  assert.equal! true, play[:from_box]
  assert.equal! hand_before, game.instance_variable_get(:@enemy_hand), 'the box card is not taken out of the hand'
  # The box refills the moment the card leaves: the played card is already
  # the reward the hunt owes, and another stranger — never the card just
  # played — already sits in the box under the words of the reward.
  assert.equal! stranger, game.instance_variable_get(:@next_reward_card), 'the reward is owed from the departure'
  refilled = game.instance_variable_get(:@next_card)
  assert.true! refilled && refilled != stranger, 'a new shadow is already in the box'
  assert.equal! SnakeNestNextBox::NEXT_BOX_REWARD, game.next_box_caption, 'and the words already speak of the reward'
  (SnakeNestNextBox::BONUS_FLY_TICKS + 2).times { game.update_battle_animation }
  assert.equal! stranger, game.instance_variable_get(:@next_reward_card), 'the box owes the card it brought'
  assert.true! game.next_box_caption.include?('win the battle')
  fresh = game.instance_variable_get(:@next_card)
  assert.true! fresh && fresh != stranger, 'a new stranger takes the box'
  assert.true! !game.glossary_seen.include?(fresh), 'the next stranger is still closed'
  assert.true! game.glossary_seen.include?(stranger), 'the card on the table is read'
end

def test_a_won_battle_owes_the_three_cards_before_the_shop args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  played = game.instance_variable_get(:@next_card)
  game.instance_variable_set(:@next_reward_card, played)
  game.instance_variable_set(:@next_box_played, played)
  fresh = game.next_box_pick
  game.instance_variable_set(:@next_card, fresh)
  assert.true! game.next_box_choice_due?
  game.won_battle
  assert.equal! :bonus, game.instance_variable_get(:@screen), 'the choice stands before the shop'
  choices = game.instance_variable_get(:@bonus_choices)
  assert.equal! played, choices[0], 'the card the opponent brought'
  assert.equal! fresh, choices[1], 'the stranger the box holds next'
  assert.true! choices[2] && game.glossary_seen.include?(choices[2]), 'and a card the player already knows'
  assert.equal! true, game.instance_variable_get(:@bonus_forced)
  # Nothing of it stands in the air: the stranger is drawn out of the box.
  assert.true! game.bonus_choice_flight_position(1).nil? || game.bonus_choice_flight_position(1).is_a?(Array)
  game.choose_bonus_card(0)
  assert.equal! :encounter_result, game.instance_variable_get(:@screen)
  assert.equal! nil, game.instance_variable_get(:@next_reward_card), 'the box is paid'
  assert.equal! fresh, game.instance_variable_get(:@next_card)
  assert.true! game.next_box_active?
  assert.equal! 'next battle contains a new enemy', game.next_box_caption
end

def test_a_lost_hunt_keeps_the_card_of_the_box args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  played = game.instance_variable_get(:@next_card)
  # The battle was won and the choice was never taken: the hunt is over.
  game.instance_variable_set(:@next_reward_card, played)
  game.instance_variable_set(:@next_box_played, played)
  game.instance_variable_set(:@next_card, nil)
  game.start_run
  assert.equal! played, game.instance_variable_get(:@next_card), 'the same card waits in the box'
  assert.equal! nil, game.instance_variable_get(:@next_reward_card)
  assert.equal! 'next battle contains a new enemy', game.next_box_caption, 'and the words are the promise again'
  assert.true! game.next_box_playable?
end

def test_the_box_stranger_flies_as_a_silhouette_and_the_box_refills_at_once args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  stranger = game.instance_variable_get(:@next_card)
  game.start_battle
  game.instance_variable_set(:@enemy_energy, 99)
  game.instance_variable_set(:@animation_queue, [{ type: :enemy_play, duration: 36 }])
  game.update_battle_animation
  play = game.instance_variable_get(:@animation)
  assert.equal! true, play[:from_box]
  assert.equal! stranger, play[:id]
  # From the moment the card leaves, the box already speaks of the reward.
  assert.equal! SnakeNestNextBox::NEXT_BOX_REWARD, game.next_box_caption
  # The box did not stay empty: a new shadow — a different card than the one
  # in the air — is already standing in it, and the travelling card is the
  # only copy of itself.
  fresh = game.instance_variable_get(:@next_card)
  assert.true! fresh && fresh != stranger, 'the refilled shadow is a different card'
  args.outputs[:nest_scene].primitives.clear
  game.render_next_box
  box_shadow = args.outputs[:nest_scene].primitives.find do |p|
    p.is_a?(Hash) && p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH && p[:x] == SnakeNestNextBox::NEXT_BOX_CARD_X &&
      p[:y] == SnakeNestNextBox::NEXT_BOX_CARD_Y && p[:w] == Main::CARD_W
  end
  assert.true! !!box_shadow, 'the new shadow stands in the box during the flight'
  # In the air the stranger is drawn as its silhouette, never as a visible
  # full card: its face is written into the lane target underneath (so the
  # landing texture already holds it a frame early), and the opaque
  # silhouette is drawn over that write.
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_animation
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  silhouette_index = prims.index { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH && p[:w] == Main::CARD_W && p[:h] == Main::CARD_H }
  assert.true! !!silhouette_index, 'the travelling card is the shadow'
  silhouette = prims[silhouette_index]
  assert.true! !silhouette[:hue_locked], 'the shadow takes the palette like everything else'
  face_index = prims.index { |p| p[:path] == :"nest_card_enemy_lane_#{play[:lane]}" }
  assert.true! !!face_index && face_index < silhouette_index, 'the hidden face write stays under the silhouette'
  # Halfway across it is still the silhouette, between the box and its lane.
  play[:elapsed] = SnakeNestNextBox::BONUS_FLY_TICKS / 2
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_animation
  prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  silhouette = prims.find { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH && p[:w] == Main::CARD_W && p[:h] == Main::CARD_H }
  assert.true! silhouette[:x] > SnakeNestNextBox::NEXT_BOX_CARD_X, 'the silhouette has left the box'
  assert.true! silhouette[:x] < game.board_lane_x(play[:lane]), 'and has not reached its lane yet'
end

def test_the_bonus_flying_card_lands_in_its_slot_without_crashing args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  played = game.instance_variable_get(:@next_card)
  game.instance_variable_set(:@next_reward_card, played)
  game.instance_variable_set(:@next_box_played, played)
  game.instance_variable_set(:@next_card, game.next_box_pick)
  game.won_battle
  assert.equal! :bonus, game.instance_variable_get(:@screen)
  # The flying stranger is composited while the flight runs: the call that
  # once put `true` where the badge unit belongs must render cleanly.
  args.outputs[:nest_scene].primitives.clear
  game.bonus_screen
  target = args.outputs[:nest_card_121].primitives.select { |p| p.is_a?(Hash) }
  assert.true! target.any? { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH }, 'the flying stranger is its shadow, drawn into its target'
  assert.true! !target.any? { |p| p[:path].to_s.include?('card_frame') }, 'no face of it crosses the room: it opens only when it lands'
  # While it crosses, its place in the box stands empty.
  args.outputs[:nest_scene].primitives.clear
  game.render_next_box
  box_prims = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) }
  assert.true! box_prims.any? { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_PLATE_EMPTY_PATH }, 'the box plate stands empty'
  assert.true! !box_prims.any? { |p| p[:path] == SnakeNestNextBox::NEXT_BOX_SHADOW_PATH }, 'no second shadow waits in the box'
  # Once the flight time has passed, the card stands in its slot and the
  # settle shakes the camera once.
  before = $shim_tick_count
  $shim_tick_count = 10_000
  assert.equal! nil, game.bonus_choice_flight_position(1)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  $shim_tick_count = before
end

def test_the_box_caption_stands_in_the_documented_lines_centred args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  assert.equal! SnakeNestNextBox::NEXT_BOX_ENEMY_LINES, game.next_box_caption_lines
  centred = lambda do |lines|
    args.outputs[:nest_scene].primitives.clear
    game.render_next_box
    glyphs = args.outputs[:nest_scene].primitives.select { |p| p.is_a?(Hash) && p[:semantic_text] }
    assert.equal! lines, glyphs.map { |p| p[:semantic_text] }, 'the words stand in the documented lines'
    glyphs.each_with_index do |glyph, index|
      ink_w = (lines[index].length - 1) * 12 + 10
      assert.true! (glyph[:x] + ink_w / 2 - SnakeNestNextBox::NEXT_BOX_CAPTION_X).abs <= 1, 'every line is centred in the box'
    end
  end
  centred.call(SnakeNestNextBox::NEXT_BOX_ENEMY_LINES)
  game.instance_variable_set(:@next_reward_card, game.instance_variable_get(:@next_card))
  assert.equal! SnakeNestNextBox::NEXT_BOX_REWARD_LINES, game.next_box_caption_lines
  centred.call(SnakeNestNextBox::NEXT_BOX_REWARD_LINES)
end

def test_the_box_never_refills_with_the_card_just_played args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  25.times do
    played = game.instance_variable_get(:@next_card)
    assert.true! !!played, 'the box holds a stranger'
    game.next_box_reveal
    assert.equal! played, game.instance_variable_get(:@next_reward_card), 'the played card is the reward'
    fresh = game.instance_variable_get(:@next_card)
    assert.true! !!fresh && fresh != played, 'the new shadow is another card'
  end
end

def test_taking_the_centre_stranger_refills_the_box args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@foils, Main::STARTER.dup)
  game.instance_variable_set(:@equipped, [0, 1, 2, 3])
  game.start_run
  played = game.instance_variable_get(:@next_card)
  game.instance_variable_set(:@next_reward_card, played)
  game.instance_variable_set(:@next_box_played, played)
  game.instance_variable_set(:@next_card, game.next_box_pick)
  fresh = game.instance_variable_get(:@next_card)
  # A played card is researched by the time the choice stands; with the
  # glossary cleared the pick for the refill has the whole drop to choose from.
  game.instance_variable_set(:@glossary_seen, [])
  game.won_battle
  choices = game.instance_variable_get(:@bonus_choices)
  assert.equal! fresh, choices[1], 'the stranger stands in the middle'
  game.choose_bonus_card(1)
  refilled = game.instance_variable_get(:@next_card)
  assert.true! refilled && refilled != fresh && refilled != played, 'another stranger takes the box'
  assert.true! !game.glossary_seen.include?(refilled), 'and it is closed still'
end

def test_a_finished_roll_keeps_its_face_until_the_board_die_takes_over args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@screen, :battle)
  unit = { id: 'snake', hp: 4, foil: false, dice_rolls: [4], entry: { id: 'snake' } }
  board = Array.new(Main::LANES)
  board[0] = unit
  game.instance_variable_set(:@player, board)
  game.instance_variable_set(:@enemy, Array.new(Main::LANES))
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :dice, owner: :player, lane: 0, rolls: [4], value: 4,
                                            elapsed: Main::D6_TOTAL_TICKS - 1, duration: Main::D6_TOTAL_TICKS })
  game.update_battle_animation
  assert.true! !!game.instance_variable_get(:@dice_handoff), 'the finished roll arms its handoff'
  expected_x = game.board_lane_x(0) + Main::CARD_W - 16 * Main::PIXEL_X
  3.times do
    args.outputs[:nest_scene].primitives.clear
    game.render_battle_animation
    die = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/result/4.png') }
    assert.true! !!die, 'the result face stays on screen through the handoff'
    assert.equal! expected_x, die[:x]
    assert.true! (die[:y] - Main::PLAYER_ROW_Y).abs < 0.01, 'at the place the board die settles'
  end
  args.outputs[:nest_scene].primitives.clear
  game.render_battle_animation
  die = args.outputs[:nest_scene].primitives.find { |p| p.is_a?(Hash) && p[:path].to_s.include?('/d6/result/') }
  assert.equal! nil, die, 'then the board die alone carries the face'
  assert.equal! nil, game.instance_variable_get(:@dice_handoff)
end

def test_a_card_settling_into_a_slot_shakes_the_camera_lightly args, assert
  game = new_game
  game.tick args
  # Idle: no offset at all. Armed: a few pixels at most, easing back to rest.
  assert.equal! [0.0, 0.0], game.camera_shake_offset
  game.camera_shake
  offsets = Array.new(Main::CAMERA_SHAKE_TICKS) { game.camera_shake_offset }
  assert.true! offsets.any? { |o| o[0].abs > 0.01 || o[1].abs > 0.01 }, 'the shake moves'
  assert.true! offsets.all? { |o| o[0].abs <= Main::CAMERA_SHAKE_MAX_X + 0.001 && o[1].abs <= Main::CAMERA_SHAKE_MAX_Y + 0.001 }, 'very lightly'
  assert.true! Main::CAMERA_SHAKE_MAX_X <= 2 && Main::CAMERA_SHAKE_MAX_Y <= 2, 'never more than a nudge'
  assert.equal! [0.0, 0.0], game.camera_shake_offset
  # A flight landing in an encounter slot arms the shake.
  game.instance_variable_set(:@bonus_type, :merge)
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.card_flight_land({ id: 'snake', unit: { id: 'snake' }, land: [:slot, 0, 0] })
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  # Landing in the hand does not: the hand is no slot.
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.instance_variable_set(:@hand, [])
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@animation, { type: :draw, id: 'snake', elapsed: 0, duration: 1 })
  game.update_battle_animation
  assert.equal! [{ id: 'snake', foil: nil }], game.instance_variable_get(:@hand)
  assert.true! !(game.instance_variable_get(:@camera_shake_frames).to_i > 0), 'the hand never shakes the camera'
end

def test_a_bite_shakes_the_camera_once_per_blow args, assert
  game = new_game
  game.tick args
  empty = [nil, nil, nil, nil, nil, nil]
  attacker = [game.make_unit('snake'), nil, nil, nil, nil, nil]
  # A presented bite dealing one wound token to the hearts shakes once.
  game.instance_variable_set(:@record_wounds, true)
  game.instance_variable_set(:@wounds, [])
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.attack_one(attacker, empty, false, 0)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  assert.equal! 1, game.instance_variable_get(:@wounds).length
  # A blow dealing two tokens is still one bite: the neighbouring ALPHA
  # raises the first alpha's bite to 2, and the shake fires once for it.
  pair = [game.make_unit('alpha'), game.make_unit('alpha'), nil, nil, nil, nil]
  game.instance_variable_set(:@wounds, [])
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.attack_one(pair, empty, false, 0)
  assert.equal! 2, game.instance_variable_get(:@wounds).length
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  # A bite into a creature shakes too.
  board = [game.make_unit('alpha'), nil, nil, nil, nil, nil]
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.attack_one(attacker, board, false, 0)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  # A DOUBLET bites twice: each lane's blow shakes on its own.
  doublet_side = [nil, game.make_unit('double'), nil, nil, nil, nil]
  [[1, 0], [1, 2]].each do |lane, target_lane|
    game.instance_variable_set(:@camera_shake_frames, nil)
    game.attack_one(doublet_side, empty, false, lane, target_lane)
    assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  end
  # No damage, no shake: a 0-attack bite fizzles.
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.attack_one([game.make_unit('mouse'), nil, nil, nil, nil, nil], empty, false, 0)
  assert.true! !(game.instance_variable_get(:@camera_shake_frames).to_i > 0), 'a bite that deals nothing does not shake'
  # The synchronous rules path is not presented, so it stays quiet.
  game.instance_variable_set(:@record_wounds, false)
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.instance_variable_set(:@enemy_hp, 20)
  game.attack_one(attacker, empty, false, 0)
  assert.true! !(game.instance_variable_get(:@camera_shake_frames).to_i > 0), 'an unpresented bite does not shake'
end

def test_a_wound_token_settling_into_a_heart_shakes_the_camera args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@in_tick, false)
  game.start_run
  game.instance_variable_set(:@run_difficulty, :normal)
  game.start_battle
  348.times { game.update_battle_animation }
  wound = { target: :player, lane: 0 }
  game.instance_variable_set(:@wounds, [wound])
  game.instance_variable_set(:@animation_queue, [{ type: :wound, wound: wound, duration: 1 }])
  game.instance_variable_set(:@camera_shake_frames, nil)
  hp_before = game.instance_variable_get(:@player_hp)
  game.update_battle_animation
  assert.equal! hp_before - 1, game.instance_variable_get(:@player_hp)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
end

def test_online_bites_and_wound_tokens_shake_the_camera args, assert
  game = new_game
  game.tick args
  view = {
    'me' => { 'hp' => 9, 'board' => [{ 'id' => 'snake', 'hp' => 6 }, nil, nil, nil], 'discard' => [] },
    'enemy' => { 'hp' => 9, 'board' => [nil, nil, nil, nil], 'discard_top' => nil }
  }
  game.instance_variable_set(:@net_visual, view)
  game.instance_variable_set(:@net_wounds, [])
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.online_strike({ owner: :me, lane: 0, target_lane: 0 })
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  assert.equal! 1, game.instance_variable_get(:@net_wounds).length
  # The token settles into the heart online too.
  wound = game.instance_variable_get(:@net_wounds)[0]
  game.instance_variable_set(:@net_steps, [{ type: :wound, wound: wound, duration: 1 }])
  game.instance_variable_set(:@net_events, [])
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.update_online_animation
  assert.equal! 8, view['enemy']['hp']
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
end

def test_a_scale_token_settling_into_its_slot_shakes_the_camera args, assert
  game = new_game
  game.tick args
  # The turn-opening flight lands its tokens one by one: each landing shakes,
  # and nothing shakes while a token is still in the air.
  game.instance_variable_set(:@camera_shake_frames, nil)
  (1...SnakeNestBattlePhases::PLATE_FLIGHT_TICKS).each do |t|
    game.phase_sound({ type: :new_turn, elapsed: t, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }, false)
  end
  assert.true! !(game.instance_variable_get(:@camera_shake_frames).to_i > 0), 'no shake while the token is still flying'
  game.phase_sound({ type: :new_turn, elapsed: SnakeNestBattlePhases::PLATE_FLIGHT_TICKS, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }, false)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.phase_sound({ type: :new_turn, elapsed: SnakeNestBattlePhases::PLATE_PHASE_TICKS, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }, false)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  # A plate step landing offline and an online phase flight shake the same way.
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.phase_sound({ type: :enemy_plate, elapsed: 30, duration: 30 }, false)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
  game.instance_variable_set(:@camera_shake_frames, nil)
  game.phase_sound({ type: :phase_begin, owner: :enemy, elapsed: SnakeNestBattlePhases::PLATE_FLIGHT_TICKS, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }, true)
  assert.equal! Main::CAMERA_SHAKE_TICKS, game.instance_variable_get(:@camera_shake_frames)
end

def test_the_snow_drifts_with_the_camera_and_never_stutters args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@map, {})
  game.instance_variable_set(:@screen, :map)
  game.instance_variable_set(:@location_number, 1)
  right = SnakeNestBackgroundCamera.offset_at(16)
  left = SnakeNestBackgroundCamera.offset_at(0)
  # The panorama of the drop runs leftwards while the camera turns right.
  assert.true! right < left, 'the camera of this sample turns right'
  # A flake of the far layer and one of the near layer both travel left when the
  # camera turns right, and the near one travels further.
  drift = [4, 5].map do |index|
    game.snow_flake_position(index, 240, right)[:x] - game.snow_flake_position(index, 240, left)[:x]
  end
  assert.true! drift.all? { |value| value < 0 }, 'a right turn carries the snow to the left'
  assert.true! drift[1].abs > drift[0].abs, 'the near layer travels further than the far one'
  assert.equal! ((right - left) * SnakeNestHue::SNOW_PARALLAX[4 % 3]).round(6), drift[0].round(6)
  assert.equal! ((right - left) * SnakeNestHue::SNOW_PARALLAX[5 % 3]).round(6), drift[1].round(6)
  # Nothing is pressed onto whole pixels: every flake falls its own speed every
  # tick, instead of a pixel every other tick and nothing in between.
  [0.5, 1.0, 1.5].each_with_index do |speed, index|
    step = game.snow_flake_position(index, 241, 0.0)[:y] - game.snow_flake_position(index, 240, 0.0)[:y]
    assert.equal! (-speed).round(6), step.round(6), "flake #{index} falls #{speed} a tick"
  end
  flakes = game.snow_flakes(240)
  assert.equal! SnakeNestHue::SNOW_FLAKES, flakes.length
  assert.true! flakes.all? { |flake| flake[:y].is_a?(Float) && flake[:x].is_a?(Float) },
              'the flakes are drawn between the pixels'
  # The clock of the flakes is the clock of the scenery: a paused background
  # keeps them where they are instead of sawing them sideways every six ticks.
  frozen = game.snow_flakes(240).map { |flake| flake[:x] }
  again = game.snow_flakes(240).map { |flake| flake[:x] }
  assert.equal! frozen, again
end


def test_board_card_drag_and_return_leave_every_hand_target_where_it_was args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  400.times { game.update_battle_animation }
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@hand_drop_flight, nil)
  game.instance_variable_set(:@phase_draw_choice, false)
  game.instance_variable_set(:@tutorial, nil)
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@hand, [{ id: 'snake' }, { id: 'alpha' }, { id: 'poison' }, { id: 'siren' }])
  game.instance_variable_set(:@player, [game.make_unit('snake'), nil, game.make_unit('alpha'), nil, nil, nil])
  game.instance_variable_set(:@enemy, [game.make_unit('poison'), nil, nil, nil, nil, nil])
  # The driven frames advance the shared tick clock; other tests read frames
  # off its absolute value, so the clock goes back when the drag is done.
  tick_backup = $shim_tick_count
  begin
  log = []
  probe = Module.new do
    define_method(:card) do |*a, &blk|
      before = instance_variable_get(:@card_index)
      r = super(*a, &blk)
      log << [a[1], a[2], a[11], before]
      r
    end
  end
  game.singleton_class.prepend(probe)
  mouse = args.inputs.mouse
  hand_row = lambda do
    args.outputs.clear
    game.tick args
    rows = log.select { |e| e[0] == Main::PLAYER_HAND_Y }.map { |e| [e[1], e[2].nil? ? e[3] : e[2]] }
    log.clear
    mouse.buttons.left.down = nil
    mouse.buttons.left.up = nil
    rows.sort_by { |(_id, target)| target.is_a?(Integer) ? target : 999 }
  end
  step_frame = lambda do |label, baseline|
    $shim_tick_count = ($shim_tick_count || 0) + 1
    snap = hand_row.call
    assert.equal! baseline, snap, "hand targets moved on frame #{label}"
  end
  baseline = hand_row.call
  assert.equal! [['snake', 0], ['alpha', 1], ['poison', 2], ['siren', 3], ['mouse', :side_player]], baseline
  bx = game.board_lane_x(0) + 10
  by = Main::PLAYER_ROW_Y + 10
  mouse.x = bx; mouse.y = by
  mouse.buttons.left.down = TestClick.new(bx, by)
  step_frame.call('press', baseline)
  mouse.x = 300; mouse.y = 620
  step_frame.call('drag1', baseline)
  step_frame.call('drag2', baseline)
  mouse.buttons.left.up = TestClick.new(300, 620)
  step_frame.call('release', baseline)
  26.times { |i| step_frame.call("return#{i}", baseline) }
  ensure
    $shim_tick_count = tick_backup
  end
end

def test_a_flying_drawn_card_keeps_its_hand_slot_counter args, assert
  game = new_game
  game.tick args
  game.start_run
  game.start_battle
  400.times { game.update_battle_animation }
  game.instance_variable_set(:@transition, nil)
  game.instance_variable_set(:@animation, nil)
  game.instance_variable_set(:@animation_queue, [])
  game.instance_variable_set(:@hand_drop_flight, nil)
  game.instance_variable_set(:@phase_draw_choice, false)
  game.instance_variable_set(:@tutorial, nil)
  game.instance_variable_set(:@discard, [])
  game.instance_variable_set(:@hand, [{ id: 'snake' }, { id: 'alpha' }, { id: 'poison' }, { id: 'siren' }])
  game.instance_variable_set(:@player, [game.make_unit('snake'), nil, nil, nil, nil, nil])
  game.instance_variable_set(:@enemy, [nil, nil, nil, nil, nil, nil])
  game.instance_variable_set(:@card_index, 0)
  game.battle_screen
  landed = game.instance_variable_get(:@card_index)
  assert.true! landed > 0, 'the hand drew its cards'
  game.instance_variable_set(:@hand_drop_flight, { source: :main, entry: { id: 'alpha' }, x: 100, y: 120, elapsed: 0 })
  game.instance_variable_set(:@card_index, 0)
  game.battle_screen
  assert.equal! landed, game.instance_variable_get(:@card_index),
                'the flying card slot still owns its counter slot, or the cards after the hand shift at landing'
end

def test_video_modes_reach_the_engine_even_when_dr_denies_the_window_calls args, assert
  game = new_game
  game.tick args
  dr = Object.const_get(:DR)
  calls = []
  window_methods = [:set_window_size, :set_window_fullscreen, :set_hd_max_scale, :set_hd_letterbox]
  saved = {}
  (window_methods + [:respond_to?]).each do |name|
    begin
      saved[name] = dr.method(name)
    rescue NameError
      saved[name] = nil
    end
  end
  dr.define_singleton_method(:set_window_size) { |w, h| calls << [:size, w, h] }
  dr.define_singleton_method(:set_window_fullscreen) { |on| calls << [:fullscreen, on] }
  dr.define_singleton_method(:set_hd_max_scale) { |v| calls << [:hd_max, v] }
  dr.define_singleton_method(:set_hd_letterbox) { |v| calls << [:letterbox, v] }
  saved_respond = saved[:respond_to?]
  dr.define_singleton_method(:respond_to?) do |name, include_private = false|
    window_methods.include?(name.to_sym) ? false : saved_respond.call(name, include_private)
  end
  begin
    game.instance_variable_set(:@args, args)
    # In the shipped engine DR delegates by method_missing and answers false
    # to respond_to? for these entry points until they were called once: a
    # respond_to? guard skipped every call, and the settings changed nothing.
    assert.equal! true, game.apply_video_mode(:window_3x, args)
    assert.equal! [[:fullscreen, false], [:size, 1920, 1080], [:hd_max, 150], [:letterbox, true]], calls
    calls.clear
    assert.equal! true, game.apply_video_mode(:fullscreen, args)
    assert.equal! [[:fullscreen, true], [:hd_max, 0]], calls
  ensure
    (window_methods + [:respond_to?]).each do |name|
      if saved[name]
        dr.define_singleton_method(name, &saved[name].to_proc)
      else
        begin
          dr.singleton_class.send(:undef_method, name)
        rescue NameError
        end
      end
    end
  end
end

def test_players_online_is_polled_on_the_menu_and_drawn_there args, assert
  game = new_game
  game.tick args
  game.instance_variable_set(:@players_online, nil)
  game.instance_variable_set(:@screen, :menu)
  args.outputs[:nest_scene].primitives.clear
  game.menu
  assert.equal! 0, args.outputs[:nest_scene].primitives.count { |p| p.is_a?(Hash) && p[:semantic_text].to_s.start_with?('Players online') },
                'no counter is pretended before the first answer'
  game.instance_variable_set(:@players_online_request, { complete: true, http_response_code: 200, response_data: '{"online":7}' })
  game.instance_variable_set(:@players_online_started, Kernel.tick_count)
  game.players_online_update
  assert.equal! 7, game.instance_variable_get(:@players_online)
  assert.equal! nil, game.instance_variable_get(:@players_online_request)
  args.outputs[:nest_scene].primitives.clear
  game.menu
  assert.true! args.outputs[:nest_scene].primitives.any? { |p| p.is_a?(Hash) && p[:semantic_text] == 'Players online: 7' }
  # A failed poll keeps the last known number instead of blanking the counter.
  game.instance_variable_set(:@players_online_request, { complete: true, http_response_code: 500, response_data: '' })
  game.players_online_update
  assert.equal! 7, game.instance_variable_get(:@players_online)
  # Away from the menu nothing is asked for.
  game.instance_variable_set(:@screen, :battle)
  game.instance_variable_set(:@players_online_next, 0)
  game.instance_variable_set(:@players_online_started, nil)
  game.players_online_update
  assert.equal! nil, game.instance_variable_get(:@players_online_started), 'no poll away from the menu'
  # The Russian menu reads the same counter in Russian.
  assert.equal! 'Игроков онлайн: %{count}', SnakeNestLocalization::RU['Players online: %{count}']
end
