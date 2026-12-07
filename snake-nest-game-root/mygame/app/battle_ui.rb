# The 640x360 battle blueprint is displayed at exactly 2x logical pixels.
require 'app/music.rb'
require 'app/drop_targets.rb'
require 'app/battle_phases.rb'

module SnakeNestBattleUI
  include SnakeNestMusic
  include SnakeNestDropTargets
  include SnakeNestBattlePhases
  # Preserve the full 43x67 texture (including glyphs and dice) while rotating
  # the opponent's card, including perspective rendering and motion frames.
  def enemy_card(*arguments)
    previous = @render_enemy_card
    @render_enemy_card = true
    card(*arguments)
  ensure
    @render_enemy_card = previous
  end

  def enemy_hand_card_x(index, count)
    available = Main::ENEMY_HAND_RIGHT - Main::ENEMY_HAND_LEFT - Main::CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), Main::CARD_W].min : 0
    (Main::ENEMY_HAND_LEFT + index * spacing).round
  end

  # Player labels read bottom-to-top; the opponent's read top-to-bottom,
  # as if the entire table were viewed from the opposing side. Each glyph
  # remains on its own 2x pixel grid and the anchor is at the start of text.
  def battle_vertical_label(x, anchor, text, enemy = false, localize = true)
    value = localize ? translate(text) : text.to_s
    editor_chars(value).each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      scene_primitives << { x: x, y: enemy ? anchor - index * 12 : anchor + index * 12, w: 12, h: 16,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0],
        source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        angle: enemy ? 270 : 90, r: 0, g: 120, b: 120, scale_quality_enum: 0,
        semantic_text: index == 0 ? value : nil }
    end
  end

  def battle_ruby_count(value, enemy = false)
    text = value.nil? ? '-' : value.to_s
    chars = editor_chars(text)
    chars = chars.reverse if enemy
    # Blueprint 12 starts at (137, 231) in top-left 640x360 pixels.
    # Account for the glyph cell's transparent top row; rotate the anchor
    # around the table for the opposing player.
    x = enemy ? 1006 - chars.length * 12 : 274
    y = enemy ? 456 : 244
    chars.each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      scene_primitives << { x: x + index * 12, y: y, w: 12, h: 16,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0],
        source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        angle: enemy ? 180 : 0, r: 0, g: 120, b: 120, scale_quality_enum: 0,
        semantic_text: index == 0 ? text : nil }
    end
  end

  def battle_blueprint_captions(enemy_name, enemy_rubies, player_rubies)
    battle_vertical_label(240, 72, 'SIDE DECK')
    battle_vertical_label(350, 72, 'MAIN DECK')
    battle_vertical_label(458, 72, 'HAND')
    battle_vertical_label(458, 242, 'TABLE')
    battle_vertical_label(930, 72, 'DISCARD')
    battle_vertical_label(338, 634, 'DISCARD', true)
    battle_vertical_label(810, 634, 'HAND', true)
    battle_vertical_label(810, 468, 'TABLE', true)
    battle_vertical_label(918, 634, 'MAIN DECK', true)
    battle_vertical_label(1026, 634, 'SIDE DECK', true)
    username = (@account_fields && @account_fields[:username]) || ''
    username = translate('PLAYER') if username.empty?
    battle_vertical_label(204, 34, editor_chars(username)[0, 24].join, false, false)
    battle_vertical_label(1060, 672, editor_chars(enemy_name || translate('OPPONENT'))[0, 24].join, true, false)
    battle_ruby_count(player_rubies)
    battle_ruby_count(enemy_rubies, true)
  end

  def battle_draw_token(x, y, name, enemy_wound = false)
    width, height = name == 'scale_token.png' ? [30, 24] : [26, 28]
    scene_primitives << { x: x, y: y, w: width, h: height,
      path: "sprites/nest/resources_6b3a0f5/screens/battle/#{name}",
      angle: enemy_wound ? 180 : 0, scale_quality_enum: 0 }
  end

  def battle_scale_destination(enemy, energy)
    i = [[energy.to_i, 0].max, 8].min
    [498 + i * 32, enemy ? 662 : 28]
  end

  def battle_wound_destination(enemy, hp, maximum)
    return enemy ? [240, 236] : [1012, 450] if hp.to_i <= 0
    wounds = [[maximum.to_i - hp.to_i, 0].max, 8].min
    i = enemy ? wounds : 8 - wounds
    [500 + i * 32, enemy ? 496 : 194]
  end

  def battle_blueprint_tokens(enemy_hp, player_hp, enemy_energy, player_energy, enemy_max_hp, player_max_hp)
    [[true, enemy_energy], [false, player_energy]].each do |enemy, energy|
      [energy.to_i, 9].min.times do |i|
        x, y = battle_scale_destination(enemy, i)
        battle_draw_token(x, y, 'scale_token.png')
      end
    end
    [[true, enemy_hp, enemy_max_hp], [false, player_hp, player_max_hp]].each do |enemy, hp, maximum|
      missing = [[maximum.to_i - hp.to_i, 0].max, 9].min
      missing.times do |i|
        position = enemy ? i : 8 - i
        battle_draw_token(500 + position * 32, enemy ? 496 : 194, 'wound_token.png', enemy)
      end
    end
  end
end
