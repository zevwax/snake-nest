# The 640x360 battle blueprint is displayed at exactly 2x logical pixels.
require 'app/music.rb'
require 'app/drop_targets.rb'
require 'app/battle_phases.rb'
require 'app/alpha_buff.rb'

module SnakeNestBattleUI
  include SnakeNestMusic
  include SnakeNestDropTargets
  include SnakeNestBattlePhases
  include SnakeNestAlphaBuff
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
    # Same rule as the player's hand: a card that is still being dealt already
    # knows the slot it will occupy, so it never jumps after landing.
    if @screen == :battle && @enemy_hand && count == @enemy_hand.length
      pending = @animation && @animation[:type] == :enemy_draw ? 1 : 0
      (@animation_queue || []).each { |step| pending += 1 if step[:type] == :enemy_draw }
      count += pending
    end
    available = Main::ENEMY_HAND_RIGHT - Main::ENEMY_HAND_LEFT - Main::CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), Main::CARD_W].min : 0
    (Main::ENEMY_HAND_LEFT + index * spacing).round
  end

  # Player labels read bottom-to-top; the opponent's read top-to-bottom,
  # as if the entire table were viewed from the opposing side. Each glyph
  # remains on its own 2x pixel grid and the anchor is at the start of text.
  def battle_vertical_label(x, anchor, text, enemy = false, localize = true, alpha = 1.0)
    value = localize ? translate(text) : text.to_s
    tone = (120 * alpha).round
    editor_chars(value).each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      scene_primitives << { x: x, y: enemy ? anchor - index * 12 : anchor + index * 12, w: 12, h: 16,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0],
        source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        angle: enemy ? 270 : 90, r: 0, g: tone, b: tone, scale_quality_enum: 0,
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
    battle_vertical_label(812, 468, 'TABLE', true)
    battle_vertical_label(918, 634, 'MAIN DECK', true)
    battle_vertical_label(1026, 634, 'SIDE DECK', true)
    # The rank always rides along in brackets; the offline opponent has none.
    battle_vertical_label(32, 34, editor_chars(player_tagged_name)[0, 30].join, false, false)
    foe = enemy_name.to_s
    foe = translate('OPPONENT') if foe.empty?
    foe = rank_tagged(foe, rank_from_value(@net_opponent_rank)) if @screen == :online_battle && @net_opponent_rank
    battle_vertical_label(1238, 672, editor_chars(foe)[0, 30].join, true, false)
  end

  # The card being dragged or dealt has already left its visual stack.
  def visible_main_deck_count(count, online = false, enemy = false)
    result = count.to_i
    drag_kind = online ? :online_main_deck : :offline_main_deck
    result -= 1 if !enemy && drag_origin?(drag_kind, 0)
    step = online ? @net_animation : nil
    if step && step[:type] == :deal && step[:source] != :side && ((step[:owner] == :enemy) == enemy)
      result -= 1
    end
    [result, 0].max
  end

  # Populate the draw card's own render target before it flips from its back.
  # It has a stable identity, independent of cards appearing or disappearing.
  def warm_main_deck_card(entry, online = false)
    return unless entry
    step = online ? @net_animation : @animation
    return if step && (online ? step[:type] == :deal && step[:owner] == :me : step[:type] == :draw)
    id = online ? entry : card_id(entry)
    card(-200, -200, id, false, false, Main::CARD_W, Main::CARD_H, nil, false, online ? nil : entry, nil, :draw_preview)
  end

  # A wound of the drop: one blot for every wound token the card took. The blot
  # is drawn into the card's own 43x67 texture, so the card itself cuts off what
  # hangs over its edge, and the mark turns and travels with the card wherever
  # it goes: the hand, the board, the discard. The blot is in card pixels, a
  # third of the card wide, so several of them fit on one face.
  CARD_WOUND_PATH = 'sprites/nest/resources_c1f3ec3/card_wound.png'
  CARD_WOUND_W = 22
  CARD_WOUND_H = 16
  CARD_WOUND_LIMIT = 8

  # A scar is sewn into the same texture as the wound blots, so it turns and
  # travels with the card under every 3D tilt of a hover.
  SCAR_PATH = 'sprites/nest/resources_c1f3ec3/scar.png'
  SCAR_W = 22
  SCAR_H = 22

  # One blot per wound token, at a random spot of the card and a random angle.
  def card_new_wounds(count)
    marks = []
    count.to_i.times do
      break if marks.length >= CARD_WOUND_LIMIT
      marks << { x: rand(Main::CARD_TARGET_W) - (CARD_WOUND_W / 2),
                 y: rand(Main::CARD_TARGET_H) - (CARD_WOUND_H / 2),
                 angle: rand(360) }
    end
    marks
  end

  # The marks sit on the card itself, so they survive every move it makes.
  def card_add_wounds(card, count)
    return [] if count.to_i <= 0 || !card.is_a?(Hash)
    marks = card[:wounds] || (card[:wounds] = [])
    marks.concat(card_new_wounds([count.to_i, CARD_WOUND_LIMIT - marks.length].min))
    entry = card[:entry]
    entry[:wounds] = marks if entry.is_a?(Hash) && !entry.equal?(card)
    marks
  end

  # The blots of a card, wherever the caller holds it: the unit of this match or
  # the run card it was dealt from.
  def card_wound_marks(*sources)
    sources.each do |source|
      next unless source.is_a?(Hash)
      marks = source[:wounds]
      return marks if marks.is_a?(Array) && !marks.empty?
      nested = source[:entry]
      next unless nested.is_a?(Hash)
      marks = nested[:wounds]
      return marks if marks.is_a?(Array) && !marks.empty?
    end
    []
  end

  def card_wound_blots(primitives, *sources)
    card_wound_marks(*sources).each do |mark|
      primitives << { x: mark[:x], y: mark[:y], w: CARD_WOUND_W, h: CARD_WOUND_H,
        angle: mark[:angle], path: CARD_WOUND_PATH, scale_quality_enum: 0 }
    end
  end

  def card_scar_blots(primitives, *sources)
    sources.each do |source|
      next unless source.is_a?(Hash)
      marks = source[:scars] || source['scars']
      if (marks.nil? || (marks.respond_to?(:empty?) && marks.empty?)) && source[:entry].is_a?(Hash)
        marks = source[:entry][:scars] || source[:entry]['scars']
      end
      next unless marks.is_a?(Array) && !marks.empty?
      marks.each do |mark|
        primitives << { x: (mark[:x] || mark['x']).to_i, y: (mark[:y] || mark['y']).to_i,
                        w: SCAR_W, h: SCAR_H, angle: (mark[:angle] || mark['angle']).to_i,
                        path: SCAR_PATH, scale_quality_enum: 0 }
      end
      break
    end
  end

  # The scars a card carries, wherever it is held: the run card itself, or
  # the entry of a unit dealt from it. Marks are in card texture coordinates,
  # each a small hash of x, y and angle.
  def card_scars(entry)
    return [] unless entry.is_a?(Hash)
    marks = entry[:scars] || entry['scars'] || entry[:entry] && (entry[:entry][:scars] || entry[:entry]['scars'])
    marks.is_a?(Array) ? marks : []
  end

  def scar_count(entry)
    card_scars(entry).length
  end

  # One more scar, sewn at a random spot of the card at a random angle. Every
  # finished surgery leaves one on its result, on top of whatever scars the
  # members already carried.
  def card_add_scar(entry)
    return unless entry.is_a?(Hash)
    marks = entry[:scars] || (entry[:scars] = [])
    marks << { x: rand(43) - 11, y: rand(67) - 11, angle: rand(360) }
    marks
  end

  # How likely a stitching is to kill its members, by every scar the two of
  # them carry between them: clean cards never fail, scarred ones ever likelier.
  def surgery_failure_chance(total)
    case total.to_i
    when 0 then 0
    when 1 then 40
    when 2 then 55
    when 3 then 65
    else 70
    end
  end

  def surgery_chance_for(first, second)
    surgery_failure_chance(scar_count(@run_deck && @run_deck[first]) + scar_count(@run_deck && @run_deck[second]))
  end

  # The roll of the operation: true when it may proceed. The roll is a
  # parameter so a test can name its outcome.
  def surgery_succeeds?(first, second, roll = nil)
    chance = surgery_chance_for(first, second)
    return true if chance <= 0
    (roll || rand(100)) >= chance
  end

  # The player's hearts are the hunt deck itself, in its full strength at the
  # opening of the battle, plus the permanent hearts the campfires of this
  # hunt have granted on top of it.
  def battle_player_health_open
    @battle_player_base_hp = @run_deck.length
    @battle_player_perm_hp = (@run_permanent_hearts || 0).to_i
    @player_hp = @battle_player_base_hp + @battle_player_perm_hp
  end

  # The hearts on the table are the hunt deck at its opening strength plus
  # the permanent campfire hearts: four cards are four hearts. The flat
  # maximum of a difficulty is only the fallback where no deck was opened
  # (the tutorial, whose hearts are the rules' own).
  def battle_player_max_hp
    return @battle_player_base_hp.to_i + @battle_player_perm_hp.to_i if @battle_player_base_hp
    difficulty_rules(@run_difficulty)[:player_hp]
  end

  # The opponent's hearts are its own main deck at the opening of the battle,
  # exactly like the player's: no campfire hearts ever feed it, only a
  # location boss carries two permanent ones on top of its deck. The flat
  # maximum of a difficulty is only the fallback where no deck was opened
  # (the tutorial, whose hearts are the rules' own).
  def battle_enemy_max_hp
    return @battle_enemy_base_hp.to_i + @battle_enemy_perm_hp.to_i if @battle_enemy_base_hp
    difficulty_rules(@run_difficulty)[:enemy_hp]
  end

  # The computer's main deck opens every hunt at four cards, like the
  # player's, grows by one card from battle to battle of the hunt, and a
  # location boss brings two bonus cards of its own.
  def enemy_main_deck_size
    4 + (@run_battles_fought || 0).to_i + (@boss_battle ? 2 : 0)
  end

  def card_wound_tokens(primitives, unit)
    return unless unit
    hp = unit[:hp] || unit['hp']
    maximum = unit[:max_hp] || unit['max_hp']
    return unless hp.is_a?(Numeric) && maximum.is_a?(Numeric)
    count = [[maximum.to_i - hp.to_i, 0].max, maximum.to_i].min
    count.times do |i|
      primitives << { x: 9 + (i % 3) * 8, y: 22 + ((i / 3).to_i % 4) * 7,
        w: 13, h: 14, path: 'sprites/nest/resources_6b3a0f5/screens/battle/wound_token.png', scale_quality_enum: 0 }
    end
  end

  def battle_draw_token(x, y, name, enemy_wound = false, alpha = 1.0)
    width, height = name == 'scale_token.png' ? [30, 24] : [26, 28]
    token = { x: x, y: y, w: width, h: height,
      path: "sprites/nest/resources_6b3a0f5/screens/battle/#{name}",
      angle: enemy_wound ? 180 : 0, scale_quality_enum: 0 }
    token[:a] = (alpha * 255).round if alpha < 1.0
    scene_primitives << token
  end

  def battle_scale_destination(enemy, energy)
    i = [[energy.to_i, 0].max, 8].min
    [498 + i * 32, enemy ? 662 : 28]
  end

  # The heart rows are centred on the table whatever the health is: the
  # nine slots of a full row start where they always did, and every missing
  # slot shifts the whole group half a step right, so four hearts stand in
  # the middle of the row instead of hugging its left edge.
  def battle_heart_slot_x(index, slots)
    500 + (9 - [[slots.to_i, 0].max, 9].min) * 16 + index * 32
  end

  # The over-nine count is centred as one group - heart, gap, then the
  # count in the 18px glyph cells of 12 pixels each - on the same middle.
  def battle_count_heart_x(text)
    total = 26 + 8 + editor_chars(text.to_s).length * 12
    641 - total / 2
  end

  def battle_wound_destination(enemy, hp, maximum)
    return enemy ? [240, 236] : [1012, 450] if hp.to_i <= 0
    return [628, enemy ? 496 : 194] if maximum.to_i > 9
    wounds = [[maximum.to_i - hp.to_i, 0].max, 8].min
    i = enemy ? wounds : (maximum.to_i - 1) - wounds
    [battle_heart_slot_x(i, maximum), enemy ? 496 : 194]
  end

  def battle_blueprint_tokens(enemy_hp, player_hp, enemy_energy, player_energy, enemy_max_hp, player_max_hp)
    [[true, enemy_energy], [false, player_energy]].each do |enemy, energy|
      [energy.to_i, 9].min.times do |i|
        next if burning_plates?(enemy)
        x, y = battle_scale_destination(enemy, i)
        battle_draw_token(x, y, 'scale_token.png')
      end
    end
    # The hearts printed on the table sprite are nine whatever the health
    # is, so both rows are cleared to the black they sit on and the hearts
    # are drawn one by one: as many as the side actually has, turned for
    # the opponent, with a wound token over every heart already lost.
    rect(494, 190, 296, 32, [0, 0, 0])
    rect(494, 492, 296, 32, [0, 0, 0])
    [[true, enemy_hp, enemy_max_hp], [false, player_hp, player_max_hp]].each do |enemy, hp, maximum|
      base_hp = enemy ? @battle_enemy_base_hp : @battle_player_base_hp
      if maximum.to_i > 9 && base_hp
        # More hearts than the row has slots for, so the count itself is
        # the display: a heart, then current health over the main deck of
        # the opening, plus the permanent hearts on top of it - the player's
        # campfire hearts, or a boss's two. Both sides read the same way.
        perm_hp = enemy ? @battle_enemy_perm_hp : @battle_player_perm_hp
        count_text = "#{hp.to_i} / #{base_hp.to_i} + #{(perm_hp || 0).to_i}"
        heart_x = battle_count_heart_x(count_text)
        battle_draw_token(heart_x, enemy ? 496 : 194, 'heart.png', enemy)
        label(heart_x + 34, enemy ? 516 : 214, count_text, 18, [255, 40, 40], 0)
        next
      end
      slots = [[maximum.to_i, 0].max, 9].min
      slots.times do |i|
        battle_draw_token(battle_heart_slot_x(i, slots), enemy ? 496 : 194, 'heart.png', enemy)
      end
      missing = [[maximum.to_i - hp.to_i, 0].max, 9].min
      missing.times do |i|
        position = enemy ? i : (maximum.to_i - 1) - i
        battle_draw_token(battle_heart_slot_x(position, slots), enemy ? 496 : 194, 'wound_token.png', enemy)
      end
    end
  end
end
