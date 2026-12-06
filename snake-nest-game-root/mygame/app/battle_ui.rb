# The 640x360 battle blueprint is displayed at exactly 2x logical pixels.
module SnakeNestBattleUI
  def enemy_hand_card_x(index, count)
    available = Main::ENEMY_HAND_RIGHT - Main::ENEMY_HAND_LEFT - Main::CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), Main::CARD_W].min : 0
    (Main::ENEMY_HAND_LEFT + index * spacing).round
  end

  def battle_vertical_label(x, top, text, enemy = false)
    color = [0, 120, 120]
    editor_chars(translate(text)).each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      scene_primitives << { x: x, y: top - index * 12, w: 12, h: 16,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0],
        source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        angle: 90, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0, semantic_text: index == 0 ? translate(text) : nil }
    end
  end

  def battle_blueprint_captions(enemy_name, enemy_rubies, player_rubies)
    # Original blueprint labels are erased from the derivative and redrawn in
    # the selected language, at the same edges and in the same orientation.
    battle_vertical_label(240, 170, 'SIDE DECK')
    battle_vertical_label(350, 170, 'MAIN DECK')
    battle_vertical_label(458, 145, 'HAND')
    battle_vertical_label(458, 322, 'TABLE')
    battle_vertical_label(930, 170, 'DISCARD')
    battle_vertical_label(338, 660, 'DISCARD', true)
    battle_vertical_label(810, 660, 'HAND', true)
    battle_vertical_label(810, 493, 'TABLE', true)
    battle_vertical_label(918, 660, 'MAIN DECK', true)
    battle_vertical_label(1026, 660, 'SIDE DECK', true)
    username = (@account_fields && @account_fields[:username]) || ''
    username = translate('PLAYER') if username.empty?
    battle_vertical_label(204, 108, editor_chars(username)[0, 15].join)
    battle_vertical_label(1060, 704, editor_chars(enemy_name || translate('OPPONENT'))[0, 15].join, true)
    label(272, 252, player_rubies.nil? ? '-' : player_rubies.to_s, 12, [0, 120, 120])
    label(984, 456, enemy_rubies.nil? ? '-' : enemy_rubies.to_s, 12, [0, 120, 120], 2)
  end

  def battle_draw_token(x, y, name)
    width, height = name == 'scale_token.png' ? [30, 24] : [26, 28]
    scene_primitives << { x: x, y: y, w: width, h: height,
      path: "sprites/nest/resources_6b3a0f5/screens/battle/#{name}", scale_quality_enum: 0 }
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
        battle_draw_token(500 + position * 32, enemy ? 496 : 194, 'wound_token.png')
      end
    end
  end
end
