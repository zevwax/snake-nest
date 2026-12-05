# Presentation helpers for the 9fd8ab4 battle blueprint.
module SnakeNestBattleUI
  def enemy_hand_card_x(index, count)
    available = Main::ENEMY_HAND_RIGHT - Main::ENEMY_HAND_LEFT - Main::CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), Main::CARD_W].min : 0
    (Main::ENEMY_HAND_LEFT + index * spacing).round
  end

  def battle_counter_row(y, value, kind, enemy = false, start_x = 470)
    count = value.is_a?(Numeric) ? [value.to_i, 0].max : 0
    icon = "sprites/nest/resources_9fd8ab4/screens/battle/#{kind}.png"
    12.times do |i|
      color = i < count ? (enemy ? [255, 55, 55] : [0, 220, 220]) : [0, 50, 50]
      scene_primitives << { x: start_x + i * 30, y: y, w: 30, h: 30, path: icon, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0 }
    end
    label(enemy && kind == 'heart' ? start_x - 30 : start_x + 376, y + 25, value.nil? ? '?' : value.to_s, 12, enemy ? [255, 50, 50] : [0, 220, 220])
  end

  def battle_vertical_label(x, top, text, enemy = false)
    color = enemy ? [255, 90, 90] : [0, 180, 180]
    editor_chars(translate(text)).each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      scene_primitives << { x: x, y: top - index * 12, w: 12, h: 16,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0],
        source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        angle: 90, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0 }
    end
  end
end
