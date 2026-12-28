# Snake Nest: part 3 of module Main.
# DragonRuby compiles every class/module body with a hard ceiling of 256
# distinct symbols (method names, constants, symbol literals, ivars); mruby
# raises "too big operand" past that. Main used to be one body of 256+ symbols,
# so it is reopened here and in the other main_part files. Everything below
# still belongs to Main.
module Main
  def dice_pending?(owner, lane, online = false)
    current = online ? @net_animation : @animation
    queue = online ? @net_steps : @animation_queue
    ([current] + (queue || [])).any? do |step|
      step && step[:type] == :dice && step[:owner] == owner && step[:lane] == lane
    end
  end

  def render_rolling_dice(lane_x, bottom_y, rolls, elapsed, enemy = false)
    return if rolls.empty?
    width = 16 * PIXEL_X
    step = rolls.length > 1 ? [width, (CARD_W - width) / (rolls.length - 1)].min : 0
    t = [[elapsed.to_f / D6_FLIGHT_TICKS, 0].max, 1].min
    rolls.each_with_index do |value, index|
      destination = enemy ? lane_x + 2 + (rolls.length - 1 - index) * step : lane_x + CARD_W - width - step * (rolls.length - 1) + index * step
      x = index * step + (destination - index * step) * t
      y = bottom_y + (enemy ? (CARD_H - 32 * PIXEL_Y + 6) * t : 0) + Math.sin(Math::PI * t) * 70
      draw_d6(x, y, value, elapsed, width, enemy)
    end
  end

  # A roll that has just ended keeps its result face drawn for a few frames
  # more (see render_battle_animation), so the handoff to the die inside the
  # card texture passes without a frame where neither die is on screen.
  def dice_handoff_arm(owner, lane, rolls)
    @dice_handoff = { owner: owner, lane: lane, rolls: rolls, frames: 3 }
  end

  def render_battle_animation
    render_glitch_death
    event = @animation
    if event && event[:type] == :enemy_discard_hand && event[:id]
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      card_back(640 + (ENEMY_DISCARD_X - 640) * t, ENEMY_HAND_Y, CARD_W, CARD_H, true)
      return
    elsif event && event[:type] == :enemy_plate
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      x = ENEMY_DISCARD_X + 40 + (battle_scale_destination(true, @enemy_energy)[0] - ENEMY_DISCARD_X - 40) * t
      y = ENEMY_HAND_Y + 40 + (662 - ENEMY_HAND_Y - 40) * t
      battle_draw_token(x, y, 'scale_token.png')
      return
    elsif event && event[:type] == :plate
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      x = RIGHT_PILE_X + 40 + (battle_scale_destination(false, @energy)[0] - RIGHT_PILE_X - 40) * t
      y = PLAYER_HAND_Y + 40 + (28 - PLAYER_HAND_Y - 40) * t
      battle_draw_token(x, y, 'scale_token.png')
      return
    elsif event && event[:type] == :deal_all
      render_opening_deal(event)
      return
    elsif event && event[:type] == :toss
      render_opening_toss(event)
      return
    elsif event && event[:type] == :dice
      dest_y = event[:owner] == :player ? PLAYER_ROW_Y : ENEMY_ROW_Y
      render_rolling_dice(board_lane_x(event[:lane]), dest_y, event[:rolls] || [event[:value]], event[:elapsed], event[:owner] == :enemy)
      return
    end
    # The finished roll hands its face to the die the board prints into the
    # card's own texture, and a render target shows the text written into it a
    # frame late - so for the first frames of the board die the result face is
    # still drawn here, at the exact place and size the board die settles at,
    # and the roll never blinks between the animation and the card.
    if @dice_handoff
      @dice_handoff = nil if @dice_handoff[:frames] <= 0
    end
    if @dice_handoff
      @dice_handoff[:frames] -= 1
      lane = @dice_handoff[:lane]
      unit = @dice_handoff[:owner] == :player ? (@player || [])[lane] : (@enemy || [])[lane]
      if unit
        dest_y = @dice_handoff[:owner] == :player ? PLAYER_ROW_Y : ENEMY_ROW_Y
        render_rolling_dice(board_lane_x(lane), dest_y, @dice_handoff[:rolls], D6_REVEAL_TICKS, @dice_handoff[:owner] == :enemy)
      end
    end
    return unless event && (event[:type] == :draw || event[:type] == :play || (event[:type] == :enemy_play && event[:id]) || (event[:type] == :enemy_draw && event[:id]))
    progress = [event[:elapsed].to_f / event[:duration], 1.0].min
    eased = 1.0 - (1.0 - progress) ** 3
    if event[:type] == :draw
      target_x = hand_card_x(@hand.length, @hand.length)
      source_x = event[:source] == :side ? SIDE_PILE_X : LEFT_PILE_X
      card(source_x + (target_x - source_x) * eased, PLAYER_HAND_Y, event[:id], event[:foil], false, CARD_W, CARD_H, nil, false, event[:entry], nil, event[:source] == :side ? :side_player : :draw_preview)
    elsif event[:type] == :play
      target_x = board_lane_x(event[:lane])
      # The flight writes into its lane's own target, the very texture the
      # board slot will show: the engine displays a target a frame late, so
      # the face is already in the slot's texture when the card lands there,
      # instead of the slot flashing empty for one frame.
      card(event[:from_x] + (target_x - event[:from_x]) * eased, event[:from_y] + (PLAYER_ROW_Y - event[:from_y]) * eased, event[:id], event[:foil], false, CARD_W, CARD_H, nil, false, event[:entry], nil, :"player_lane_#{event[:lane]}")
    elsif event[:type] == :enemy_play
      target_x = board_lane_x(event[:lane])
      # A card of the next box starts in the box and crosses the table to its
      # lane; the hand cards keep leaving from the middle of the enemy's side.
      from_x = event[:from_box] ? SnakeNestNextBox::NEXT_BOX_CARD_X : 640
      from_y = event[:from_box] ? SnakeNestNextBox::NEXT_BOX_CARD_Y : ENEMY_HAND_Y
      flight_x = from_x + (target_x - from_x) * eased
      flight_y = from_y + (ENEMY_ROW_Y - from_y) * eased
      if event[:from_box]
        # The stranger travels as the silhouette it was in the box: the card
        # itself leaves the box, so nothing of it stays behind there, and its
        # face is read only once it stands in its lane. Under the silhouette
        # its face is still written into the lane's target every flight
        # frame (the enemy composite sits two and six pixels further, so the
        # opaque silhouette drawn over it covers it exactly): when the
        # silhouette lands and the face takes the slot, the texture the
        # engine shows a frame late already holds that face.
        enemy_card(flight_x - 2, flight_y - 6, event[:id], false, false, CARD_W, CARD_H, nil, false, nil, nil, :"enemy_lane_#{event[:lane]}")
        next_box_silhouette(flight_x, flight_y, event[:id])
      else
        enemy_card(flight_x, flight_y, event[:id], false, false, CARD_W, CARD_H, nil, false, nil, nil, :"enemy_lane_#{event[:lane]}", nil, event[:glossary_new])
      end
    elsif event[:type] == :enemy_draw
      source_x = event[:source] == :side ? ENEMY_SIDE_X : ENEMY_MAIN_X
      target_x = enemy_hand_card_x((@enemy_hand || []).length, (@enemy_hand || []).length)
      if event[:source] == :side
        enemy_card(source_x + (target_x - source_x) * eased, ENEMY_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, false)
      else
        card_back(source_x + (target_x - source_x) * eased, ENEMY_HAND_Y, CARD_W, CARD_H, true)
      end
    end
  end

  def render_wounds
    return unless @wounds
    @wounds.each_with_index do |wound, index|
      x = board_lane_x(wound[:lane]) + 40 + (index % 3) * 14
      y = wound[:target] == :enemy ? ENEMY_ROW_Y + 65 : PLAYER_ROW_Y + 65
      if index == 0 && @animation && @animation[:type] == :wound
        t = @animation[:elapsed].to_f / @animation[:duration]
        t = 1.0 - (1.0 - t) ** 2
        enemy = wound[:target] == :enemy
        rules = difficulty_rules(@run_difficulty)
        hp = enemy ? @enemy_hp : @player_hp
        destination = battle_wound_destination(enemy, hp, enemy ? rules[:enemy_hp] : battle_player_max_hp)
        x += (destination[0] - x) * t
        y += (destination[1] - y) * t
      end
      battle_draw_token(x, y, 'wound_token.png', wound[:target] == :enemy)
    end
  end

  # Every win pays one ruby, a location boss pays two, and the extra wounds
  # already credited past the enemy's last heart stay additional rubies.
  def won_battle(humiliation = false)
    # The one battle of the tutorial is the whole hunt: winning it ends the
    # run at once, with no shop and no next box behind it.
    return finish_tutorial if @tutorial
    unless @battle_rubies_paid
      @battle_rubies_paid = true
      @fangs = (@fangs || 0) + (@boss_battle ? 2 : 1)
    end
    play_sound('found_cards')
    # A humiliation replaces the choice of the next box: one card of the
    # enemy deck as it opened the battle - the box card among them, when
    # there was one - or none at all.
    return humiliation_open_choice if humiliation
    # A won battle owes the card the opponent brought: the choice stands between
    # the table and the shop of the node, and its own screen closes into the
    # encounter the way a bought encounter does.
    return if next_box_open_choice
    switch_screen(:encounter_result)
  end

  def immortal_voucher?(index)
    (@immortal_voucher_indices || []).include?(index)
  end

  # Voucher identity is its collection index at run start, not card name.
  def lose_staked_vouchers
    lost = (@run_staked_indices || @equipped || []).select { |i| i.is_a?(Integer) && i >= 0 && i < @foils.length && !immortal_voucher?(i) }.uniq.sort
    kept = []
    index_map = {}
    @foils.each_with_index do |id, index|
      next if lost.include?(index)
      index_map[index] = kept.length
      kept << id
    end
    @foils = kept
    @immortal_voucher_indices = (@immortal_voucher_indices || []).map { |i| index_map[i] }.compact
    @equipped = (@equipped || []).map { |i| index_map[i] }.compact
    @run_staked_indices = nil
    @run_earned_foils = []
    save_collection
  end

  # A hunt on the tutorial difficulty stakes nothing: neither a defeat
  # nor a surrender from the pause may take vouchers from the collection.
  def tutorial_difficulty?
    difficulty_key(@run_difficulty || @difficulty) == :tutorial
  end

  def lost_battle
    return finish_tutorial_defeat if @tutorial || tutorial_difficulty?
    count_completed_run
    lose_staked_vouchers
    @result_title = 'DEFEAT'
    @result_text = 'The hunt is over. Temporary cards are lost.'
    switch_screen(:result)
  end

  # Dinowyde's source sheet is a 6×8 Unicode grid. Restrict the WIP atlas
  # to the complete Latin and Cyrillic cells used on card faces.
  def card_glyph_position(char)
    b = char.bytes
    code = if b.length == 1
             b[0]
           elsif b.length == 2
             ((b[0] & 31) << 6) | (b[1] & 63)
           else
             -1
           end
    if code >= 32 && code <= 126
      [(code % 16) * 6, (code / 16).to_i * 8]
    elsif code >= 0x400 && code <= 0x45f
      [96 + (code % 16) * 6, 120 + ((code - 0x400) / 16).to_i * 8]
    end
  end

  # `locked:` keeps the colour exactly as given: the palette pass and this call
  # both rotate a colour towards the hue of the screen, which a badge that has to
  # be one documented RGB must not do.
  def card_pixel_text(primitives, text, center_x, y, max_width, max_scale, color, locked: false, ink_centered: false)
    color = hue_shift_color(color) unless locked
    chars = editor_chars(text)
    return false unless chars.all? { |c| card_glyph_position(c) }
    return true if chars.empty?
    scale = [max_scale, (max_width / (chars.length * 6)).to_i].min
    return false if scale < 1
    x = (center_x - chars.length * 6 * scale / 2).round
    if ink_centered
      # A glyph's ink is 5 of the 6 game pixels of its cell and starts at the
      # cell's left edge, so centring the cells leaves the visible text half
      # a game pixel to the left of the frame it sits in. Centre the ink:
      # from the first drawn glyph to one game pixel before the last cell's
      # right edge.
      first = 0
      first += 1 while first < chars.length && chars[first] == ' '
      last = chars.length - 1
      last -= 1 while last > first && chars[last] == ' '
      ink_w = (last - first) * 6 + 5
      x = (center_x - first * 6 * scale - ink_w * scale / 2.0).round
    end
    y = y.round
    chars.each_with_index do |char, index|
      source = card_glyph_position(char)
      glyph = { x: x + index * 6 * scale, y: y, w: 6 * scale, h: 8 * scale,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0], source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        r: color[0], g: color[1], b: color[2], scale_quality_enum: 0 }
      glyph[:hue_locked] = true if locked
      primitives << glyph
    end
    true
  end

  def card_art_path(id)
    return 'sprites/nest/card_example_source.png' if id == 'hacker' || id == 'glitch_hacker'
    older = ['snake', 'anteater', 'armor', 'cobra', 'flyer', 'masochist', 'moon']
    older.include?(id) ? "sprites/nest/pixel_grid/cards/#{id}.png" : "sprites/nest/cards/#{id}.png"
  end

  # DragonRuby draws a render target one frame after its primitives were
  # written, and a target that has never been drawn shows the missing-texture
  # checkerboard. A card composited into a fresh index therefore flashed that
  # grid, which is what happened to the cards dealt at the start of a battle.
  # The whole board is opened once at boot, while the menu is on screen, so an
  # index is never new by the time a card is drawn into it.
  CARD_TARGET_W = 43
  CARD_TARGET_H = 67
  CARD_TARGET_COUNT = 128
  VOUCHER_TARGET_COUNT = 64

  def warm_card_targets
    return if @card_targets_warmed
    @card_targets_warmed = true
    @card_targets_warm = {}
    [['nest_card_', CARD_TARGET_COUNT], ['nest_voucher_', VOUCHER_TARGET_COUNT]].each do |prefix, count|
      count.times do |index|
        name = "#{prefix}#{index}".to_sym
        target = @args.outputs[name]
        target.w = CARD_TARGET_W
        target.h = CARD_TARGET_H
        target.background_color = [0, 0, 0, 0]
        target.primitives << { x: 0, y: 0, w: 1, h: 1, path: :solid, r: 0, g: 0, b: 0, a: 0 }
        @card_targets_warm[name] = true
      end
    end
    # The board lanes keep one named target each for the whole battle (see
    # battle_screen), so a card's flight and its landing write the very same
    # texture: the target the engine shows a frame late is already carrying
    # that card's face when the slot takes it, and the landing cannot blink.
    ['player_lane_', 'enemy_lane_'].each do |prefix|
      6.times do |index|
        name = "nest_card_#{prefix}#{index}".to_sym
        target = @args.outputs[name]
        target.w = CARD_TARGET_W
        target.h = CARD_TARGET_H
        target.background_color = [0, 0, 0, 0]
        target.primitives << { x: 0, y: 0, w: 1, h: 1, path: :solid, r: 0, g: 0, b: 0, a: 0 }
        @card_targets_warm[name] = true
      end
    end
  rescue StandardError
    nil
  end

  # The transparent pixel of the boot warm is dropped by the first real card, so
  # a target never shows it as part of its own picture.
  def card_target_primitives(target_name)
    target = @args.outputs[target_name]
    target.w = CARD_TARGET_W
    target.h = CARD_TARGET_H
    target.background_color = [0, 0, 0, 0]
    primitives = target.primitives
    primitives.clear if @card_targets_warm && @card_targets_warm.delete(target_name)
    primitives
  end

  # A voucher identifies the card it grants; it is not itself a foil card.
  # A voucher answers the cursor exactly as a card does - the same eased lift
  # and tilt of its own slot - while the tooltip plate stays optional: the email
  # reminder wants the living card without the popup over its form.
  def voucher(x, y, id, w = 100, h = 180, hoverable = true, immortal = false, render_index = nil, tooltip = true)
    return unless CARDS[id]
    w, h = CARD_W, CARD_H
    @card_index ||= 0
    target_name = "nest_voucher_#{render_index.nil? ? @card_index : render_index}".to_sym
    @card_index += 1 if render_index.nil?
    p = card_target_primitives(target_name)
    p << { x: 0, y: 0, w: 43, h: 67, path: 'sprites/nest/resources_01ed866/card/voucher_frame.png', scale_quality_enum: 0 }
    resource_card_art(p, id)
    card_vertical_name(p, translate(CARDS[id][:name]))
    [[CARDS[id][:cost].to_s, 7, 57], [CARDS[id][:atk].to_s, 7, 3], ['D6', 35, 3]].each do |value, vx, vy|
      card_pixel_text(p, value, vx, vy, 18, 1, [0, 255, 255])
    end
    mouse = @args.inputs.mouse
    key = card_slot_key(x, y)
    hovered = hoverable && !@drag && mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h
    @tooltip = { id: id, key: key, x: mouse.x, y: mouse.y, immortal: immortal, rect: [x, y, w, h] } if hovered && tooltip
    @card_tilts ||= {}
    tilt = hoverable ? (@card_tilts[key] ||= [0.0, 0.0, 0.0]) : [0.0, 0.0, 0.0]
    dx = hovered ? (mouse.x - (x + w / 2.0)) / (w / 2.0) : 0.0
    dy = hovered ? (mouse.y - (y + h / 2.0)) / (h / 2.0) : 0.0
    tilt[0] += (dx - tilt[0]) * 0.20
    tilt[1] += (dy - tilt[1]) * 0.20
    tilt[2] += ((hovered ? 1.0 : 0.0) - tilt[2]) * 0.20
    p.each { |primitive| hue_shift_sprite!(primitive) }
    if tilt[2] < 0.001
      # A resting voucher is a plain blit on the slot it was given; only a
      # lifted one has to be projected, and that pass snaps to the art grid.
      scene_primitives << { x: x, y: y, w: w, h: h, path: target_name, scale_quality_enum: 0 }
    else
      card_draw(target_name, x, y + 6 * tilt[2], w, h, tilt, [255, 255, 255], 0.0)
    end
  end

  # A tooltip belongs to one card slot, not to a card id: the same card can sit
  # in the hand and in the opponent's deck, and only the hovered copy may react.
  def card_slot_key(x, y)
    "#{@screen}:#{x}:#{y}"
  end

  # Composite each card to a texture so art, frame and live stats tilt together.
  # The small perspective deformation is driven by mouse position, then eased
  # back to flat when the pointer leaves. Hit testing stays on the original slot.
  def card(x, y, id, foil = false, selected = false, w = 120, h = 160, hp = nil, hoverable = true, entry = nil, die_unit = nil, render_index = nil, board_unit = nil, new_badge = false)
    w, h = CARD_W, CARD_H
    data = CARDS[id]
    return unless data
    @card_index ||= 0
    target_name = "nest_card_#{render_index.nil? ? @card_index : render_index}".to_sym
    @card_index += 1 if render_index.nil?
    p = card_target_primitives(target_name)
    p << { x: 0, y: 0, w: 43, h: 67, path: 'sprites/nest/resources_01ed866/card/card_frame.png', scale_quality_enum: 0 }
    resource_card_art(p, id)
    # The wounds the card has taken are part of its own face: under the name and
    # the stats, cut off by the card's texture, and carried by every copy of it.
    card_wound_blots(p, entry, board_unit || die_unit)
    card_scar_blots(p, entry, board_unit || die_unit)

    card_vertical_name(p, translate(data[:name]))

    attack_text = data[:atk_label] || (data[:atk] * (entry && entry[:attack_multiplier] || 1)).to_s
    attack_text = "#{entry[:attack_multiplier]}x #{attack_text}" if data[:atk_label] && entry && entry[:attack_multiplier] && entry[:attack_multiplier] > 1
    board_attack = card_board_attack(board_unit || die_unit)
    attack_text = board_attack.to_s unless board_attack.nil?
    health_text = id == 'mouse' ? '1' : (entry && entry[:dice] && entry[:dice] > 1 ? "#{entry[:dice]}D6" : 'D6')
    [[data[:cost].to_s, 7, 57], [translate(attack_text.to_s), 7, 3], [health_text, 35, 3]].each do |value, vx, vy|
      safe = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }[0, 3].join
      card_pixel_text(p, safe, vx, vy, 18, 1, [0, 255, 255])
    end
    rolls = dice_values(die_unit)
    rolls.each_with_index do |value, index|
      step = rolls.length > 1 ? [16, (43 - 16) / (rolls.length - 1)].min : 0
      dx = (43 - 16 - step * (rolls.length - 1) + index * step).round
      p << { x: dx, y: 0, w: 16, h: 32, path: "sprites/nest/resources_13830/d6/result/#{value}.png", scale_quality_enum: 0 }
    end
    card_wound_tokens(p, die_unit)
    badge_unit = board_unit || die_unit
    glossary_new_badge(p) if new_badge || (badge_unit.is_a?(Hash) && (badge_unit[:glossary_new] || badge_unit['glossary_new']))
    if selected
      border_rgb = hue_shift_color([255, 0, 0])
      p << { x: 0, y: 0, w: 43, h: 67, r: border_rgb[0], g: border_rgb[1], b: border_rgb[2], primitive_marker: :border }
    end

    @card_tilts ||= {}
    key = card_slot_key(x, y)
    tilt = hoverable ? (@card_tilts[key] ||= [0.0, 0.0, 0.0]) : [0.0, 0.0, 0.0]
    mouse = @args.inputs.mouse
    hovered = hoverable && mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h
    flip, held, tip_x, tip_y = card_fx(id, key, hovered)
    if (hovered || held) && !@drag && !hacker_notice_mouse_in_panel?
      @tooltip = { id: id, key: key, x: held ? tip_x : mouse.x, y: held ? tip_y : mouse.y,
                   entry: entry || board_unit, rect: [x, y, w, h] }
      if id == 'hacker' && y >= ENEMY_ROW_Y && [:battle, :online_battle].include?(@screen) && @account_id && (@account_confirmed_email || '').empty?
        @hacker_notice_open = true
        @hacker_notice_card = { x: x, y: y, w: w, h: h, screen: @screen }
      end
    end
    dx = hovered ? (mouse.x - (x + w / 2.0)) / (w / 2.0) : 0.0
    dy = hovered ? (mouse.y - (y + h / 2.0)) / (h / 2.0) : 0.0
    tilt[0] += (dx - tilt[0]) * 0.20
    tilt[1] += (dy - tilt[1]) * 0.20
    tilt[2] += ((hovered ? 1.0 : 0.0) - tilt[2]) * 0.20
    # Project a planar card in three dimensions. Subdividing the texture keeps
    # perspective interpolation smooth instead of folding along one diagonal.
    # Vouchers generate ordinary cards; the legacy foil flag is retained only for save compatibility.
    p.each { |primitive| hue_shift_sprite!(primitive) }
    tint = [255, 255, 255]
    prims_before = scene_primitives.length
    card_draw(target_name, x + (@render_enemy_card ? 2 : 0),
              y + (@render_enemy_card ? 6 : 0) + 6 * tilt[2], w, h, tilt, tint, flip)
    # The card under the cursor stands over the line that joins it to the
    # battle tooltip: the prims its draw just appended are remembered with
    # the tooltip, so the tooltip render can draw the card again above the
    # line before the plate closes over both.
    @tooltip[:prims] = scene_primitives[prims_before..-1] if @tooltip && @tooltip[:key] == key

  end

  def card_project(x, y, w, h, u, v, yaw, pitch, roll = 0.0)
    a = yaw * 0.22
    b = -pitch * 0.22
    px = (u - 0.5) * w
    py = (v - 0.5) * h
    if roll != 0.0
      rx = px * Math.cos(roll) - py * Math.sin(roll)
      ry = px * Math.sin(roll) + py * Math.cos(roll)
      px = rx
      py = ry
    end
    xx = px * Math.cos(a)
    zz = -px * Math.sin(a)
    yy = py * Math.cos(b) - zz * Math.sin(b)
    zz = py * Math.sin(b) + zz * Math.cos(b)
    scale = 900.0 / (900.0 - zz)
    [x + w / 2.0 + xx * scale, y + h / 2.0 + yy * scale]
  end

  def draw_card_perspective(path, x, y, w, h, yaw, pitch, tint, roll = 0.0)
    divisions = 6
    divisions.times do |i|
      divisions.times do |j|
        u0, u1 = i.to_f / divisions, (i + 1).to_f / divisions
        v0, v1 = j.to_f / divisions, (j + 1).to_f / divisions
        p00 = card_project(x, y, w, h, u0, v0, yaw, pitch, roll)
        p10 = card_project(x, y, w, h, u1, v0, yaw, pitch, roll)
        p01 = card_project(x, y, w, h, u0, v1, yaw, pitch, roll)
        p11 = card_project(x, y, w, h, u1, v1, yaw, pitch, roll)
        [[p00,p10,p11,[u0,v0],[u1,v0],[u1,v1]], [p00,p11,p01,[u0,v0],[u1,v1],[u0,v1]]].each do |a,b,c,sa,sb,sc|
          if @render_enemy_card
            sa, sb, sc = [1.0-sa[0], 1.0-sa[1]], [1.0-sb[0], 1.0-sb[1]], [1.0-sc[0], 1.0-sc[1]]
          end
          # The source rect stops one texel short of the texture's far edge:
          # sampling exactly at 43 or 67 steps outside the texture, and the
          # wrap brings the opposite edge in - the bright bottom border of
          # the dice result bled onto the top of every lifted card.
          scene_primitives << { x: a[0], y: a[1], x2: b[0], y2: b[1], x3: c[0], y3: c[1],
            source_x: sa[0] * (CARD_TARGET_W - 1), source_y: sa[1] * (CARD_TARGET_H - 1),
            source_x2: sb[0] * (CARD_TARGET_W - 1), source_y2: sb[1] * (CARD_TARGET_H - 1),
            source_x3: sc[0] * (CARD_TARGET_W - 1), source_y3: sc[1] * (CARD_TARGET_H - 1),
            path: path, r: tint[0], g: tint[1], b: tint[2] }
        end
      end
    end
  end

  def battle_screen
    return tutorial_battle_screen if @tutorial
    battle_table(@enemy_hp, @player_hp, phase_visible_energy(@enemy_energy, true, false), phase_visible_energy(@energy, false, false), @enemy_hand.length, @enemy_draw.length, @enemy_discard[-1], @draw.length, card_id(@discard[-1]), card_foil?(@discard[-1]), ENEMY_NAME, @enemy_fangs || 0, @fangs || 0, difficulty_rules(@run_difficulty)[:enemy_hp], battle_player_max_hp, @discard[-1])
    LANES.times do |i|
      x = board_lane_x(i)
      if @enemy[i]
        offset = attack_offset(:enemy, i)
        enemy_card(x, ENEMY_ROW_Y + offset, @enemy[i][:id], false, false, CARD_W, CARD_H, @enemy[i][:hp], offset == 0, nil, dice_pending?(:enemy, i) ? nil : @enemy[i], :"enemy_lane_#{i}", @enemy[i])
      end
      if @player[i]
        begin_card_drag(:offline_board, i, @player[i][:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, @player[i][:foil]) unless battle_busy? || phase_draw_choice?
        unless reserve_drag_render_slot?(:offline_board, i, :"player_lane_#{i}")
          offset = attack_offset(:player, i)
          card(x, PLAYER_ROW_Y + offset, @player[i][:id], @player[i][:foil], false, CARD_W, CARD_H, @player[i][:hp], offset == 0, @player[i][:entry], dice_pending?(:player, i) ? nil : @player[i], :"player_lane_#{i}", @player[i])
        end
      end
    end
    [4, 5].each do |i|
      u = @player[i]
      next unless u
      x = board_lane_x(i)
      begin_card_drag(:offline_board, i, u[:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, u[:foil]) unless battle_busy? || phase_draw_choice?
      unless reserve_drag_render_slot?(:offline_board, i, :"player_lane_#{i}")
        offset = attack_offset(:player, i)
        card(x, PLAYER_ROW_Y + offset, u[:id], u[:foil], false, CARD_W, CARD_H, u[:hp], offset == 0, u[:entry], dice_pending?(:player, i) ? nil : u, :"player_lane_#{i}", u)
      end
    end
    unless battle_busy?
      begin_card_drag(:offline_main_deck, 0, card_id(@draw[0]), LEFT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H) unless @draw.empty?
      begin_card_drag(:offline_side_deck, 0, 'mouse', SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
      (phase_draw_choice? ? -1 : @hand.length - 1).downto(0) do |i|
        entry = @hand[i]
        begin_card_drag(:offline_hand, i, card_id(entry), hand_card_x(i, @hand.length), PLAYER_HAND_Y, CARD_W, CARD_H, card_foil?(entry))
      end
      # Taking the card comes first; a hand drag only flashes the deck slot red.
      draw_deny_check if phase_draw_choice?
    end
    flying = hand_drop_flight_index
    @hand.each_with_index do |entry, i|
      # The card the turn draws is drawn by its own flight until it lands.
      if flying && i == flying
        # Its flight draws into a fixed target, but the slot still owns this
        # counter slot: not counting it would hand the index to the next card
        # drawn this frame, and the hand would shift back with a flash when
        # the flight lands.
        @card_index ||= 0
        @card_index += 1
        next
      end
      x = hand_card_x(i, @hand.length)
      id = card_id(entry)
      foil = card_foil?(entry)
      card(x, PLAYER_HAND_Y, id, foil, false, CARD_W, CARD_H, nil, true, entry) unless reserve_drag_render_slot?(:offline_hand, i)
    end
    render_hand_drop
    render_battle_drop_captions
    render_battle_hand_targets
    finish_card_drag
    # The scales of a spent plate fly over the cards of the board; the card being
    # played is drawn after them, so only that card covers them.
    render_scale_flights
    render_battle_animation
    render_alpha_buff(false)
    render_board_exits
    render_wounds
    render_battle_phases
    render_humiliation_label
    warm_main_deck_card(@draw[0])
  end

  # The tutorial: the scripted battle of the scenario, beat by beat. The
  # field thaws from black, the hand zone fades in and the cards are dealt
  # creep, creep, mouse, doublet; the discard slot with its hint line; the
  # row of scales
  # with the one scale already at hand and then the Mouse's payout; the
  # player's table; the list of phases opening on Play cards with its Finish
  # button and the line to the pointer; the two decks with the words of the
  # draw; the hearts; the opponent's side fading in for its turn; then an
  # ordinary battle whose opponent ever after draws and plays only from its
  # side deck. Pitch every card away before the table and the narrator hands
  # over a ROCK that cannot be pitched at all.
  TUTORIAL_DEAL_TICKS = 30
  TUTORIAL_DEAL_STAGGER = 9
  TUTORIAL_BG_WAIT = 30          # 500 ms of black before the field thaws
  TUTORIAL_BG_FADE = 42          # 700 ms from black to the field as usual
  TUTORIAL_HAND_FADE = 42        # 700 ms: the hand zone alpha 0 -> 1
  # The narrator's letters land one by one, never on a metronome: a letter
  # waits 25-45 ms, the gap after a word 120-220 ms (the tutorial's own doc).
  TUTORIAL_LETTER_PAUSE = [1.5, 2.7]
  TUTORIAL_WORD_PAUSE = [7.2, 13.2]
  TUTORIAL_PAUSE_TICKS = 30      # 500 ms of quiet after the hand zone
  TUTORIAL_ZONE_FADE = 42        # 700 ms for discard, scales, table, decks, hearts
  TUTORIAL_SCALES_HANG = 18      # 300 ms the scale row hangs whole before the payout flies
  TUTORIAL_LETTER_GAIN = 3.0     # each landed letter sounds three times louder
  TUTORIAL_ENEMY_FADE = 60       # 1000 ms for the opponent's zones
  TUTORIAL_HINT_WAIT = 60        # a second without understanding earns a hint
  TUTORIAL_TABLE_DELAY = 30      # 500 ms between the payout and the table
  TUTORIAL_MESSAGE_TICKS = 360   # each red line stands 6 s, or one click
  # The opening lines of the narrator, spoken over the thawed field before
  # the hand fades in; <red> in a line is the phrase that burns brighter.
  TUTORIAL_INTRO_MESSAGES = [
    'If your opponent has <red>one heart left</red>...',
    'You may take whatever you wish from the humiliated opponent.',
    'Let us begin...'
  ].freeze
  TUTORIAL_ROCK_MESSAGES = [
    'What have you done...',
    'Sacrificed all your snakes - for what?',
    'Sick sadist.',
    "I'll give you something that you won't be able to kill:"
  ].freeze
  TUTORIAL_DECK_LINES = [
    'Side deck is the pool of your preys.',
    'Main deck is the pool of your warriors.',
    'You have to choose where from you want to draw...'
  ].freeze

  def start_tutorial_battle
    clear_blood
    @phase_draw_choice = false
    @phase_attack_enemy = false
    @phase_hold = nil
    @phase_anim = nil
    @draw_deny_at = nil
    @draw_deny_held = nil
    @tutorial = true
    @tutorial_step = :intro_bg
    @tutorial_at = Kernel.tick_count
    @tutorial_msg_at = @tutorial_at
    @tutorial_rock_messages = nil
    @tutorial_rock_given = false
    @tutorial_revealed = Array.new(10, false)
    @tutorial_hearts_at = nil
    @tutorial_enemy_at = nil
    @tutorial_discard_at = nil
    @tutorial_scales_at = nil
    @tutorial_table_at = nil
    @tutorial_enemy_seeded = false
    @tutorial_scales_done_at = nil
    @tutorial_decks_at = nil
    @next_card = nil
    @next_reward_card = nil
    @player = Array.new(LANES)
    @enemy = Array.new(LANES)
    # The hand of the lesson, dealt in the scenario's own order: two Creep,
    # the Mouse to pitch, one Doublet.
    @hand = [{ id: 'snake', foil: false }, { id: 'snake', foil: false },
             { id: 'mouse', foil: false }, { id: 'double', foil: false }]
    # The main deck of the lesson holds the single Alpha, face down. The
    # opponent has no main deck at all: it ever after draws from its side.
    @draw = [{ id: 'alpha', foil: false }]
    @discard = []
    rules = difficulty_rules(:tutorial)
    @player_hp = rules[:player_hp]
    @battle_player_base_hp = nil
    @battle_player_perm_hp = 0
    @humiliation_winner = nil
    @battle_health_version = 20
    @enemy_hp = rules[:enemy_hp]
    @enemy_energy = 0
    @enemy_fangs = 0
    @enemy_discard = []
    @enemy_draw = []
    @enemy_hand = []
    @turn = 1
    # The lesson fights from the first turn: its cards attack at once, with
    # no opening grace.
    @battle_first_turn = false
    @hacker_autoplay_done = true
    # No scale is the player's until the row appears with the Mouse's
    # discard: one scale at hand, then the payout of the pitched card.
    @energy = 0
    @selected = nil
    @message = ''
    @battle_message_error = false
    switch_screen(:battle)
    @animation_queue = []
    @animation = nil
    @scale_flights = nil
    @battle_outcome = nil
    @battle_rubies_paid = false
    @wounds = []
    @dying = []
    @record_wounds = false
    @hp_pulse = 0
  end

  # Winning the lesson finishes the hunt: no shop, no next box, only the
  # result and the vouchers of the hunt (there are none to lose here). Win
  # or lose, the lesson ends with the same words.
  def finish_tutorial
    @tutorial = false
    @tutorial_step = nil
    count_completed_run
    @foils.concat(@run_earned_foils || [])
    @run_earned_foils = []
    @run_staked_indices = nil
    save_collection
    @result_title = 'HUNT ENDED'
    @result_text = 'Tutorial complete.'
    switch_screen(:result)
  end

  def finish_tutorial_defeat
    @tutorial = false
    @tutorial_step = nil
    count_completed_run
    @result_title = 'DEFEAT'
    @result_text = 'Tutorial complete.'
    switch_screen(:result)
  end

  def tutorial_advance(step)
    @tutorial_step = step
    @tutorial_at = Kernel.tick_count
    case step
    when :discard then @tutorial_discard_at = @tutorial_at
    when :scales then @tutorial_scales_at = @tutorial_at
    when :table then @tutorial_table_at = @tutorial_at
    end
  end

  def tutorial_step_at_least?(step)
    order = [:intro_bg, :intro_text, :intro_hand, :intro_pause, :deal,
             :discard, :scales, :table, :play, :free]
    (order.index(@tutorial_step) || 0) >= (order.index(step) || order.length)
  end

  # The opponent's side of the field exists only once its turn begins: the
  # header fades in first, then the zones over a full second.
  def tutorial_enemy_shown?
    !!@tutorial_enemy_at
  end

  def tutorial_phases_shown?
    tutorial_step_at_least?(:play)
  end

  # How far a fade that began at `from_at` (default: the current step) has
  # come after `ticks`: 0.0 while it waits, 1.0 when it is done.
  def tutorial_faded(ticks, from_at = nil)
    at = from_at || @tutorial_at || Kernel.tick_count
    [[(Kernel.tick_count - at).to_f / ticks, 0.0].max, 1.0].min
  end

  def tutorial_hand_alpha
    return 0.0 if [:intro_bg, :intro_text].include?(@tutorial_step)
    return tutorial_faded(TUTORIAL_HAND_FADE) if @tutorial_step == :intro_hand
    1.0
  end

  # The discard slot, the scale row and the table each fade in once, when
  # their step begins, and stay: the fade is counted from the step's own
  # first tick, never restarted by the step that follows it.
  def tutorial_discard_alpha
    tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_discard_at || @tutorial_at)
  end

  def tutorial_scales_alpha
    tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_scales_at || @tutorial_at)
  end

  # The payout of the first Mouse waits for its zone: the row of scale
  # slots fades in slowly, hangs whole for 300 ms, and only then do the
  # plates for the pitched Mouse fly into the zone that has just appeared.
  def tutorial_payout_waiting?(step)
    return false unless @tutorial && step && step[:type] == :plate
    return false unless @tutorial_step == :scales && @tutorial_scales_at
    Kernel.tick_count < @tutorial_scales_at + TUTORIAL_ZONE_FADE + TUTORIAL_SCALES_HANG
  end

  def tutorial_table_alpha
    tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_table_at || @tutorial_at)
  end

  def tutorial_enemy_header_alpha
    return 0.0 unless @tutorial_enemy_at
    tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_enemy_at)
  end

  def tutorial_enemy_alpha
    return 0.0 unless @tutorial_enemy_at
    elapsed = Kernel.tick_count - @tutorial_enemy_at - TUTORIAL_ZONE_FADE
    [[elapsed.to_f / TUTORIAL_ENEMY_FADE, 0.0].max, 1.0].min
  end

  def tutorial_hearts_alpha
    return 0.0 unless @tutorial_hearts_at
    tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_hearts_at)
  end

  # The words of a narrator line without its <red> marks: the marks only
  # colour a phrase, they are not letters the typewriter lands.
  def tutorial_plain_text(text)
    # No regexp here: the engine's mruby has no Regexp constant, and a regex
    # literal stops the frame the moment the tutorial battle draws its first
    # line. The two marks are plain strings, folded out by hand.
    text.to_s.gsub('<red>', '').gsub('</red>', '')
  end

  # Tutorial text is written letter by letter, each letter with its own
  # small sound thrown a little sharp or flat and a little louder or
  # softer. A fresh text starts from nothing; the same text keeps its
  # place, so callers may ask every frame. Returns the letters landed so
  # far.
  def tutorial_typewriter(text)
    now = Kernel.tick_count
    if @tutorial_type_text != text
      @tutorial_type_text = text
      @tutorial_type_shown = 0
      @tutorial_type_next = now
    end
    landed = 0
    while @tutorial_type_shown < text.length && now >= @tutorial_type_next && landed < 8
      letter = text[@tutorial_type_shown]
      @tutorial_type_shown += 1
      landed += 1
      # No rand(Range) either: the engine mruby tries to convert the range to
      # an integer and stops the frame. The throws are spelled out instead.
      # The doc's throw (x0.75-1.25) is kept whole, three times louder.
      play_sound('letter_sound', (0.75 + rand * 0.5) * TUTORIAL_LETTER_GAIN, 0.95 + rand * 0.1) unless letter == ' '
      pause_range = letter == ' ' ? TUTORIAL_WORD_PAUSE : TUTORIAL_LETTER_PAUSE
      pause = pause_range[0] + rand * (pause_range[1] - pause_range[0])
      @tutorial_type_next = now + pause
    end
    text[0, @tutorial_type_shown || 0]
  end

  def tutorial_typewriter_done?(text)
    @tutorial_type_text == text && (@tutorial_type_shown || 0) >= text.length
  end

  def tutorial_typewriter_skip(text)
    @tutorial_type_text = text
    @tutorial_type_shown = text.length
  end

  # One red narrator line, advanced by a click or by its six seconds. The
  # index lives in the ivar named by `key`, so the opening lines and the
  # ROCK lines share this one clock. A click while the line is still being
  # written finishes the line; the next click moves on.
  def tutorial_message_update(messages, key)
    index = instance_variable_get(key)
    return unless index
    now = Kernel.tick_count
    text = tutorial_plain_text(translate(messages[index].to_s)) if index < messages.length
    if @click && now > (@tutorial_msg_at || 0)
      if text && !tutorial_typewriter_done?(text)
        tutorial_typewriter_skip(text)
        return
      end
      index += 1
      instance_variable_set(key, index)
      @tutorial_msg_at = now
      yield if index >= messages.length
      return
    end
    return unless now - (@tutorial_msg_at || now) >= TUTORIAL_MESSAGE_TICKS
    index += 1
    instance_variable_set(key, index)
    @tutorial_msg_at = now
    yield if index >= messages.length
  end

  def tutorial_give_rock
    @tutorial_rock_messages = nil
    @tutorial_rock_given = true
    @hand << { id: 'rock', foil: false } if @hand && !(@hand || []).any? { |e| card_id(e) == 'rock' }
    @message = ''
  end

  # The list of phases uncovers row by row as the battle itself walks the
  # cycle: the hearts appear with the first attack, the opponent's header
  # and zones with its first phase.
  def tutorial_track_phases
    @tutorial_revealed ||= Array.new(10, false)
    idx = battle_phase_index(false)
    return unless idx
    @tutorial_revealed[idx] = true
    @tutorial_hearts_at ||= Kernel.tick_count if idx == 3
    @tutorial_enemy_at ||= Kernel.tick_count if idx == 5
  end

  # The timed beats of the lesson from the scenario: black field, the red
  # lines, the hand zone, the deal, the discard slot; the scales step waits
  # for the payout to run out and a breath more; an empty hand at the table
  # earns the ROCK. The decks join when Finish opens the draw.
  def update_tutorial
    return unless @tutorial && @tutorial_step
    now = Kernel.tick_count
    case @tutorial_step
    when :intro_bg
      if now - @tutorial_at >= TUTORIAL_BG_WAIT + TUTORIAL_BG_FADE
        @tutorial_intro_messages = 0
        @tutorial_msg_at = now
        tutorial_advance(:intro_text)
      end
    when :intro_text
      tutorial_message_update(TUTORIAL_INTRO_MESSAGES, :@tutorial_intro_messages) { tutorial_advance(:intro_hand) }
    when :intro_hand
      tutorial_advance(:intro_pause) if now - @tutorial_at >= TUTORIAL_HAND_FADE
    when :intro_pause
      tutorial_advance(:deal) if now - @tutorial_at >= TUTORIAL_PAUSE_TICKS
    when :deal
      done = @tutorial_at + (TUTORIAL_DEAL_STAGGER * [(@hand.length - 1), 0].max) + TUTORIAL_DEAL_TICKS
      tutorial_advance(:discard) if now >= done
    when :scales
      paid = (@discard || []).any? { |entry| card_id(entry) == 'mouse' }
      quiet = (@animation_queue || []).none? { |step| step[:type] == :plate } && !@scale_flights && !@animation
      if paid && quiet
        @tutorial_scales_done_at ||= now
        tutorial_advance(:table) if now - @tutorial_scales_done_at >= TUTORIAL_TABLE_DELAY
      end
    when :table
      if (@hand || []).empty? && !@tutorial_rock_given && !@tutorial_rock_messages
        @tutorial_rock_messages = 0
        @tutorial_msg_at = now
      end
    end
    if @tutorial_rock_messages
      tutorial_message_update(TUTORIAL_ROCK_MESSAGES, :@tutorial_rock_messages) { tutorial_give_rock }
    end
    @tutorial_decks_at ||= now if @tutorial_step == :play && phase_draw_choice?
    tutorial_track_phases if tutorial_phases_shown?
  end

  # Only the Mouse carries the lesson on: other cards may be pitched at the
  # discard slot too (and the ROCK never may), but the scales row waits for
  # the Mouse, with its one scale already at hand before the payout lands.
  def tutorial_after_discard(entry = nil)
    id = entry ? card_id(entry) : card_id((@discard || [])[-1])
    return unless id == 'mouse'
    tutorial_advance(:scales)
    @tutorial_scales_done_at = nil
    @energy = [[(@energy || 0).to_i, 1].max, 9].min
  end

  # The card is down: the list of phases opens on Play cards alone and
  # waits for Finish. Drawing is not offered until the button is pressed.
  def tutorial_after_play
    tutorial_advance(:play)
    @tutorial_revealed ||= Array.new(10, false)
    @tutorial_revealed[1] = true
    @phase_draw_choice = false
    @message = ''
    @battle_message_error = false
  end

  def tutorial_after_draw
    tutorial_advance(:free)
    @message = ''
    # The opponent's one scripted Creep waits in its hand for the turn the
    # lesson walks through; from then on it ever after only draws from its
    # side deck, never from a main deck it does not have.
    unless @tutorial_enemy_seeded
      @tutorial_enemy_seeded = true
      @enemy_hand = ['snake']
    end
    @enemy_draw = []
  end

  def tutorial_hand_x(index)
    target = hand_card_x(index, @hand.length)
    return target unless @tutorial_step == :deal
    elapsed = Kernel.tick_count - @tutorial_at - index * TUTORIAL_DEAL_STAGGER
    t = [[elapsed.to_f / TUTORIAL_DEAL_TICKS, 0.0].max, 1.0].min
    eased = 1.0 - (1.0 - t) ** 3
    (-160 + (target + 160) * eased).round
  end

  def tutorial_hand_drag_allowed?(index)
    return false if battle_busy? || phase_draw_choice?
    return false if @tutorial_rock_messages
    case @tutorial_step
    when :discard, :table, :free then true
    else false
    end
  end

  # A second of hesitation over the open Play cards row and Finish blinks
  # red four times, the way the scenario asks.
  def tutorial_finish_red?
    return false unless @tutorial_step == :play && !phase_draw_choice?
    elapsed = Kernel.tick_count - (@tutorial_at || Kernel.tick_count) - TUTORIAL_HINT_WAIT
    return false if elapsed < 0 || elapsed >= 120
    (elapsed % 30) < 15
  end

  def tutorial_finish_rect
    [@language == 'ru' ? 370 : 344, 316, 78, 20]
  end

  # The black field and its zones, in the order the lesson introduces them.
  # Every zone of the lesson is drawn exactly as the same zone is drawn on
  # an ordinary battle table - never a frame invented for the lesson. The
  # battle table sprite (resources_5299979/table_sprite.png, the very
  # picture a battle opens on) is cut into its zones, the crops beside it,
  # each drawn at the very place it holds on the full sprite at the same 2x
  # size; the captions are the blueprint captions of the table, the piles
  # and the side Mouse are the piles of the table, and the scale and wound
  # tokens are the tokens of the table. The lesson governs only when a zone
  # fades in, so with every fade done the field is the ordinary battle
  # table, piece for piece. The pure black mass at the left of the sprite
  # is left out: on the black field it draws nothing.
  def tutorial_tile(x, y, w, h, zone, alpha)
    scene_primitives << { x: x, y: y, w: w, h: h,
      path: "sprites/nest/resources_5299979/table_#{zone}_zone.png",
      scale_quality_enum: 0, a: (alpha * 255).round }
  end

  def tutorial_table
    hand_alpha = tutorial_hand_alpha
    if hand_alpha > 0.0
      tutorial_tile(470, 68, 450, 120, 'hand', hand_alpha)
      battle_vertical_label(458, 72, 'HAND', false, true, hand_alpha)
    end
    if tutorial_step_at_least?(:discard)
      alpha = tutorial_discard_alpha
      tutorial_tile(944, 68, 86, 120, 'discard', alpha)
      battle_vertical_label(930, 72, 'DISCARD', false, true, alpha)
    end
    if tutorial_step_at_least?(:scales)
      tutorial_tile(494, 28, 296, 40, 'player_scales', tutorial_scales_alpha)
    end
    if tutorial_step_at_least?(:table)
      alpha = tutorial_table_alpha
      tutorial_tile(468, 218, 346, 136, 'player_table', alpha)
      battle_vertical_label(458, 242, 'TABLE', false, true, alpha)
    end
    decks_alpha = nil
    if @tutorial_decks_at
      decks_alpha = tutorial_faded(TUTORIAL_ZONE_FADE, @tutorial_decks_at)
      if decks_alpha > 0.0
        tutorial_tile(SIDE_PILE_X, 68, 90, 120, 'player_side_deck', decks_alpha)
        tutorial_tile(LEFT_PILE_X, 68, 90, 120, 'player_main_deck', decks_alpha)
        battle_vertical_label(240, 72, 'SIDE DECK', false, true, decks_alpha)
        battle_vertical_label(350, 72, 'MAIN DECK', false, true, decks_alpha)
      end
    end
    tutorial_enemy_table if tutorial_enemy_shown?
    # The dashed drop boxes belong to the table surface: over the zone art
    # and under every pile and card, the order battle_table keeps.
    render_battle_drop_boxes
    if tutorial_step_at_least?(:discard)
      pile(RIGHT_PILE_X, PLAYER_HAND_Y, 'DISCARD', @discard.length, card_id(@discard[-1]), card_foil?(@discard[-1]), false, @discard[-1])
    end
    if decks_alpha && decks_alpha > 0.0
      pile(LEFT_PILE_X, PLAYER_HAND_Y, 'DECK', visible_main_deck_count(@draw.length, false), nil, false, false, nil, decks_alpha)
      # The side Mouse is gone from its pile while it is dragged or flying back.
      card(SIDE_PILE_X, PLAYER_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, true, nil, nil, :side_player) unless drag_origin?(:offline_side_deck, 0) || drag_origin?(:online_side_deck, 0)
    end
    tutorial_enemy_piles if tutorial_enemy_shown?
    tutorial_tokens
    battle_tooltip_box if @tooltip
  end

  def tutorial_enemy_table
    alpha = tutorial_enemy_alpha
    tutorial_tile(494, 650, 296, 40, 'enemy_scales', alpha)
    tutorial_tile(252, 530, 86, 120, 'enemy_discard', alpha)
    tutorial_tile(362, 530, 450, 120, 'enemy_hand', alpha)
    tutorial_tile(834, 530, 88, 120, 'enemy_main_deck', alpha)
    tutorial_tile(942, 530, 88, 120, 'enemy_side_deck', alpha)
    tutorial_tile(468, 364, 346, 126, 'enemy_table', alpha)
    battle_vertical_label(338, 634, 'DISCARD', true, true, alpha)
    battle_vertical_label(810, 634, 'HAND', true, true, alpha)
    battle_vertical_label(812, 468, 'TABLE', true, true, alpha)
    battle_vertical_label(918, 634, 'MAIN DECK', true, true, alpha)
    battle_vertical_label(1026, 634, 'SIDE DECK', true, true, alpha)
  end

  def tutorial_enemy_piles
    alpha = tutorial_enemy_alpha
    pile(ENEMY_DISCARD_X, ENEMY_HAND_Y, 'DISCARD', @enemy_discard[-1] ? 1 : 0, @enemy_discard[-1], false, true, nil, alpha)
    pile(ENEMY_MAIN_X, ENEMY_HAND_Y, 'DECK', @enemy_draw.length, nil, false, true, nil, alpha)
    enemy_card(ENEMY_SIDE_X, ENEMY_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, true, nil, nil, :side_enemy) if alpha >= 1.0
    n = @enemy_hand.length
    n.times { |i| card_back(enemy_hand_card_x(i, n), ENEMY_HAND_Y, CARD_W, CARD_H, true, nil, alpha) }
  end

  # The tokens of the table, at the table's own places and angles, counted
  # the table's own way - the scale row and the heart rows fade in with
  # their zones, so no token floats over a field that is not there yet.
  def tutorial_tokens
    if tutorial_step_at_least?(:scales)
      alpha = tutorial_scales_alpha
      [(@energy || 0).to_i, 9].min.times do |i|
        next if burning_plates?(false)
        x, y = battle_scale_destination(false, i)
        battle_draw_token(x, y, 'scale_token.png', false, alpha)
      end
    end
    if tutorial_enemy_shown?
      alpha = tutorial_enemy_alpha
      [(@enemy_energy || 0).to_i, 9].min.times do |i|
        next if burning_plates?(true)
        x, y = battle_scale_destination(true, i)
        battle_draw_token(x, y, 'scale_token.png', false, alpha)
      end
    end
    if @tutorial_hearts_at
      alpha = tutorial_hearts_alpha
      tutorial_tile(494, 190, 296, 32, 'player_hearts', alpha)
      tutorial_tile(494, 492, 296, 32, 'enemy_hearts', alpha)
      tutorial_wounds(false, @player_hp, difficulty_rules(:tutorial)[:player_hp], alpha)
      tutorial_wounds(true, @enemy_hp, difficulty_rules(:tutorial)[:enemy_hp], alpha)
    end
  end

  def tutorial_wounds(enemy, hp, maximum, alpha = 1.0)
    missing = [[maximum.to_i - hp.to_i, 0].max, 9].min
    missing.times do |i|
      position = enemy ? i : (maximum.to_i - 1) - i
      battle_draw_token(500 + position * 32, enemy ? 496 : 194, 'wound_token.png', enemy, alpha)
    end
  end

  # The teaching lines of the lesson behave exactly as the line of a battle
  # tooltip does: the black conduit first, then the animated dashes from
  # the middle of one object to the middle of the other, and over the line
  # the two joined objects themselves, redrawn last. Only once the player
  # has been stuck for a second: the Mouse to the discard slot while it is
  # pitched, the Creep (or the ROCK) to the second slot of the table.
  def tutorial_links
    # While a card is dragged or flying back to its slot the hint rests:
    # redrawing the joined card over the line would leave a phantom copy
    # in the hand for the returning card to land on.
    return if @drag || @return_drag
    return unless @tutorial_at && Kernel.tick_count - @tutorial_at >= TUTORIAL_HINT_WAIT
    if @tutorial_step == :discard
      index = @hand.index { |entry| card_id(entry) == 'mouse' }
      if index
        x = tutorial_hand_x(index)
        battle_tooltip_link({ rect: [x, PLAYER_HAND_Y, CARD_W, CARD_H] },
                            RIGHT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
        # The two joined objects close over the line, as the hovered card
        # and the plate do in a battle tooltip: the Mouse redrawn, and the
        # discard slot itself - its cut of the table sprite and its caption,
        # then the pile on it - because an empty pile draws nothing and the
        # slot would stay under the conduit and the tiles.
        card(x, PLAYER_HAND_Y, 'mouse', card_foil?(@hand[index]), false, CARD_W, CARD_H, nil, true, @hand[index])
        alpha = tutorial_discard_alpha
        tutorial_tile(944, 68, 86, 120, 'discard', alpha)
        battle_vertical_label(930, 72, 'DISCARD', false, true, alpha)
        pile(RIGHT_PILE_X, PLAYER_HAND_Y, 'DISCARD', @discard.length, card_id(@discard[-1]), card_foil?(@discard[-1]), false, @discard[-1])
      end
    elsif @tutorial_step == :table && !@tutorial_rock_messages
      index = @hand.index { |entry| ['snake', 'rock'].include?(card_id(entry)) }
      if index
        x = tutorial_hand_x(index)
        battle_tooltip_link({ rect: [x, PLAYER_HAND_Y, CARD_W, CARD_H] },
                            board_lane_x(1), PLAYER_ROW_Y, CARD_W, CARD_H)
        card(x, PLAYER_HAND_Y, card_id(@hand[index]), card_foil?(@hand[index]), false, CARD_W, CARD_H, nil, true, @hand[index])
        # The table slot closes over the line with the table's own art,
        # never a frame of the lesson's invention, and the card in the
        # slot over that.
        tutorial_tile(468, 218, 346, 136, 'player_table', tutorial_table_alpha)
        if @player[1]
          unit = @player[1]
          card(board_lane_x(1), PLAYER_ROW_Y, unit[:id], unit[:foil], false, CARD_W, CARD_H, unit[:hp], true, unit[:entry], dice_pending?(:player, 1) ? nil : unit, :player_lane_1, unit)
        end
      end
    end
  end

    # The narrator: red lines near the top of the field, written letter by
  # letter, one click or six seconds each, over the black opening and
  # over the empty hand alike. A <red> phrase in a line burns at full red
  # while the rest of the line stays a softer red.
  def tutorial_red_message
    text = nil
    if @tutorial_rock_messages && @tutorial_rock_messages < TUTORIAL_ROCK_MESSAGES.length
      text = TUTORIAL_ROCK_MESSAGES[@tutorial_rock_messages]
    elsif @tutorial_step == :intro_text && @tutorial_intro_messages &&
          @tutorial_intro_messages < TUTORIAL_INTRO_MESSAGES.length
      text = TUTORIAL_INTRO_MESSAGES[@tutorial_intro_messages]
    end
    return unless text
    raw = translate(text.to_s)
    shown = tutorial_typewriter(tutorial_plain_text(raw)).length
    return if shown <= 0
    segments = []
    burning = false
    rest = raw
    until rest.empty?
      open_at = rest.index('<red>')
      close_at = rest.index('</red>')
      if close_at && (open_at.nil? || close_at < open_at)
        segments << [rest[0, close_at], burning] if close_at > 0
        burning = false
        rest = rest[close_at + 6, rest.length] || ''
      elsif open_at
        segments << [rest[0, open_at], burning] if open_at > 0
        burning = true
        rest = rest[open_at + 5, rest.length] || ''
      else
        segments << [rest, burning]
        rest = ''
      end
    end
    total = 0
    segments.each { |part, _burning| total += part.length }
    x = 640 - (total * 12) / 2
    left = shown
    segments.each do |part, burning|
      break if left <= 0
      piece = part[0, left]
      label(x, 640, piece, 20, burning ? [255, 0, 0] : [255, 40, 40], 0)
      x += piece.length * 12
      left -= piece.length
    end
  end

  # The opening black: full while the field is still dark, then a linear
  # thaw to the background as usual over the next 700 ms.
  def tutorial_intro_overlay
    return unless @tutorial_step == :intro_bg
    elapsed = Kernel.tick_count - (@tutorial_at || Kernel.tick_count)
    alpha = if elapsed < TUTORIAL_BG_WAIT
      255
    else
      t = [[(elapsed - TUTORIAL_BG_WAIT).to_f / TUTORIAL_BG_FADE, 0.0].max, 1.0].min
      (255 * (1.0 - t)).round
    end
    rect(0, 0, LOGICAL_W, LOGICAL_H, [0, 0, 0], alpha) if alpha > 0
  end

  def tutorial_battle_screen
    # The drop boxes are drawn inside tutorial_table, over the zone art
    # and under the piles, exactly where battle_table draws them.
    tutorial_table
    LANES.times do |i|
      x = board_lane_x(i)
      if @enemy[i] && tutorial_enemy_shown?
        offset = attack_offset(:enemy, i)
        enemy_card(x, ENEMY_ROW_Y + offset, @enemy[i][:id], false, false, CARD_W, CARD_H, @enemy[i][:hp], offset == 0, nil, dice_pending?(:enemy, i) ? nil : @enemy[i], :"enemy_lane_#{i}", @enemy[i])
      end
      if @player[i]
        begin_card_drag(:offline_board, i, @player[i][:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, @player[i][:foil]) if @tutorial_step == :free && !battle_busy? && !phase_draw_choice?
        unless reserve_drag_render_slot?(:offline_board, i, :"player_lane_#{i}")
          offset = attack_offset(:player, i)
          card(x, PLAYER_ROW_Y + offset, @player[i][:id], @player[i][:foil], false, CARD_W, CARD_H, @player[i][:hp], offset == 0, @player[i][:entry], dice_pending?(:player, i) ? nil : @player[i], :"player_lane_#{i}", @player[i])
        end
      end
    end
    [4, 5].each do |i|
      u = @player[i]
      next unless u
      x = board_lane_x(i)
      begin_card_drag(:offline_board, i, u[:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, u[:foil]) if @tutorial_step == :free && !battle_busy? && !phase_draw_choice?
      unless reserve_drag_render_slot?(:offline_board, i, :"player_lane_#{i}")
        offset = attack_offset(:player, i)
        card(x, PLAYER_ROW_Y + offset, u[:id], u[:foil], false, CARD_W, CARD_H, u[:hp], offset == 0, u[:entry], dice_pending?(:player, i) ? nil : u, :"player_lane_#{i}", u)
      end
    end
    unless battle_busy?
      if phase_draw_choice? && tutorial_step_at_least?(:play)
        begin_card_drag(:offline_main_deck, 0, card_id(@draw[0]), LEFT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H) unless @draw.empty?
        begin_card_drag(:offline_side_deck, 0, 'mouse', SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
      end
      @hand.each_index do |i|
        entry = @hand[i]
        if tutorial_hand_drag_allowed?(i)
          begin_card_drag(:offline_hand, i, card_id(entry), tutorial_hand_x(i), PLAYER_HAND_Y, CARD_W, CARD_H, card_foil?(entry))
        end
      end
    end
    if tutorial_step_at_least?(:deal)
      flying = hand_drop_flight_index
      @hand.each_with_index do |entry, i|
        if flying && i == flying
          @card_index ||= 0
          @card_index += 1
          next
        end
        card(tutorial_hand_x(i), PLAYER_HAND_Y, card_id(entry), card_foil?(entry), false, CARD_W, CARD_H, nil, true, entry) unless reserve_drag_render_slot?(:offline_hand, i)
      end
    end
    render_hand_drop
    render_battle_drop_captions
    render_battle_hand_targets
    finish_card_drag
    render_scale_flights
    render_battle_animation
    render_alpha_buff(false)
    render_board_exits
    render_wounds
    render_battle_phases if tutorial_phases_shown?
    if @tutorial_step == :play && phase_draw_choice? && !battle_busy?
      # The words of the draw are written out like the narrator's lines:
      # letter by letter, with the sound of each letter, across all three.
      full = TUTORIAL_DECK_LINES.map { |line| translate(line) }.join("\n")
      tutorial_typewriter(full).split("\n", -1).each_with_index do |line, i|
        label(640, 430 - i * 26, line, 18, [0, 220, 220], 1) unless line.empty?
      end
    end
    # The line to the pointer: over the table, the cards and the list of
    # phases alike - over every object but the two it joins, the pointer
    # itself and the Finish button, which is drawn again over the conduit
    # and the animated tiles to close the line, as the plate closes over
    # a tooltip line in a battle.
    if @tutorial_step == :play && !phase_draw_choice? && !battle_busy? && !@drag && !@return_drag
      mouse = @args.inputs.mouse
      fx, fy, fw, fh = tutorial_finish_rect
      battle_tooltip_link({ rect: [mouse.x, mouse.y, 1, 1] }, fx, fy, fw, fh)
      battle_finish_button(fx, fy, fw, @language == 'ru' ? 'ГОТОВО' : 'Finish')
    end
    tutorial_links
    tutorial_red_message
    render_humiliation_label
    tutorial_intro_overlay
  end

  BONUS_NAMES = { cards: 'CHOOSE CARDS', merge: 'MERGE', remove: 'REMOVE', sacrifice: 'SACRIFICE', duplicate: 'DUPLICATE', treasure: 'TREASURE', humiliation: 'HUMILIATION' }
  # Each bonus speaks its node's line from the scenario document
  # (descriptions.txt); humiliation is no node of the drop and keeps its own.
  BONUS_DESCRIPTIONS = { cards: 'Choose 1 of 3 cards to add to your deck.', merge: 'Sew 2 identical cards together.', remove: 'Burn a card to increase your health.', sacrifice: 'Sacrifice 1 card to another.', duplicate: 'Create a clone of any card.', treasure: 'A special reward.', humiliation: 'Take one card from the enemy deck.' }
  SHOP_PRICES = { cards: 2, merge: 4, remove: 2, sacrifice: 4, duplicate: 3, treasure: 8 }

  # The drop has four node kinds on the map: the door the location starts on,
  # the two battle skulls, the boss and the two changing bonus encounters. The
  # right door is the only way out of the location, and the shop follows a won
  # round instead of being a node of its own.
  def enter_map_node(node)
    case node
    when :skull1, :skull2, :boss
      @encounter += 1
      @boss_battle = node == :boss
      # Every boss round draws its track again.
      @music_boss_track = nil if @boss_battle
      start_battle
    when :bonus1, :bonus2
      begin_bonus(@map[:bonuses][node == :bonus1 ? 0 : 1], :map)
    when :backpack
      # The backpack on the road: pressed where it waits, the pawn never
      # leaves the node it stands on. Its vouchers are for studied cards.
      begin_bonus(:treasure, :map)
      @bonus_backpack = true
      @bonus_choices = backpack_voucher_choices
    when :door_out
      leave_location
    end
  end

  # The two vouchers of a backpack: different vouchers, each for a random
  # studied card - a card not yet researched never hides in a backpack.
  def backpack_voucher_choices
    pool = glossary_regular_cards.select { |id| glossary_seen.include?(id) }
    pool = glossary_regular_cards.dup if pool.empty?
    picks = pool.shuffle.first(2)
    picks << pool.sample while picks.length < 2 && !pool.empty?
    picks
  end

  def open_shop
    pool = MAP_BONUSES - [:treasure]
    @shop_offers = pool.shuffle.first(3)
    @shop_after_boss = !!@boss_battle
    switch_screen(:shop)
  end

  # The shop of a battle opens right after the round and always hands the map
  # back: even the boss shop, because the right door is what closes a location.
  def leave_shop
    @boss_battle = false
    switch_screen(:map)
  end

  # The exit door closes the location and opens the next one at its own door.
  # The row is rebuilt under the opaque middle of the fade, so the pawn never
  # jumps in plain sight.
  def leave_location
    if (@location_number || 1) == 4 && !@run_endless
      # A finished hunt promotes into the rank it is named after.
      @run_promotion = rank_after_hunt(@run_difficulty)
      switch_screen(:run_victory)
      return
    end
    @location_number = (@location_number || 1) + 1
    previous = @map[:bonuses].dup
    if @in_tick && @screen == :map
      @pending_location = previous
      @transition = { to: :map, elapsed: 0 }
    else
      new_location(previous)
      switch_screen(:map)
    end
  end

  def continue_endless
    @run_endless = true
    @location_number = 5
    new_location(@map[:bonuses].dup)
    switch_screen(:map)
  end

  def run_victory_screen
    frame('HUNT COMPLETE', 'FOUR LOCATIONS CLEARED')
    label(640, 550, 'YOU WIN', 28, [0, 255, 255], 1)
    label(640, 460, 'Finish the hunt to save vouchers.', 16, [0, 220, 220], 1)
    if @run_promotion
      label(640, 400, "#{translate('RANK')}: #{rank_name(@run_promotion)}", 15, [0, 255, 255], 1)
    elsif !expert_difficulty_unlocked?
      label(640, 400, 'Reach the SENIOR rank to unlock EXPERT.', 13, [0, 180, 180], 1)
    end
    with_button_group(['CONTINUE ENDLESS', 'FINISH HUNT'], [], 500) do
      continue_endless if button(390, 270, 500, 55, 'CONTINUE ENDLESS')
      if button(440, 175, 400, 50, 'FINISH HUNT')
        count_completed_run
        @foils.concat(@run_earned_foils || [])
        @run_earned_foils = []
        @run_staked_indices = nil
        save_collection
        @result_title = 'YOU WIN'
        @result_text = 'Four locations cleared.'
        switch_screen(:result)
      end
    end
  end

  def buy_shop_offer(index)
    type = @shop_offers && @shop_offers[index]
    return false unless type && @fangs >= SHOP_PRICES[type]
    @fangs -= SHOP_PRICES[type]
    @shop_offers.delete_at(index)
    begin_bonus(type, :shop)
    true
  end

  def begin_bonus(type, return_to)
    @bonus_type = type
    @bonus_return = return_to
    @bonus_entered_at = Kernel.tick_count
    @bonus_backpack = false
    @bonus_treasure_done = false
    @bonus_selected = nil
    @bonus_slots = type == :remove ? [nil] : [nil, nil]
    @bonus_page = 0
    @bonus_message = BONUS_DESCRIPTIONS[type]
    @bonus_message_error = false
    @bonus_new_ids = nil
    campfire_burn_cancel
    @bonus_mors = nil
    @twins_stitched_at = nil
    @twins_result = nil
    if type == :cards
      @bonus_choices = glossary_choice_cards
    elsif type == :treasure
      @bonus_choices = glossary_regular_cards.select { |id| glossary_seen.include?(id) }.shuffle.first(2)
    end
    switch_screen(:bonus)
  end

  def complete_bonus
    @bonus_slots = nil
    @twins_stitched_at = nil
    @twins_result = nil
    @bonus_new_ids = nil
    campfire_burn_cancel
    # The reward of a won battle is spent by its choice, whether a card was
    # taken or not: the box goes back to the stranger of the next battle.
    next_box_clear_reward if @bonus_forced
    @bonus_forced = false
    @bonus_fly_start = nil
    switch_screen(@bonus_return)
  end

  def choose_bonus_card(index)
    id = @bonus_choices && @bonus_choices[index]
    return false unless id && (@bonus_type == :cards || @bonus_type == :treasure || @bonus_type == :humiliation)
    foil = @bonus_type == :treasure
    if foil && @account_id && !voucher_record(id)
      @bonus_message = 'Voucher report could not be saved.'
      @bonus_message_error = true
      error_notify(@bonus_message)
      return false
    end
    # A backpack voucher goes into the stock of the hunt and brings no card
    # into the deck: it is kept only by finishing the hunt at the backpack,
    # which the encounter offers as soon as the voucher is taken.
    if foil && @bonus_backpack
      @run_earned_foils << id
      @bonus_treasure_done = true
      @bonus_choices = nil
      return true
    end
    # The stranger of the middle of the choice was taken: it leaves the box
    # for good, and another closed card — never the one just taken — sits
    # down in the box for the next battle.
    @next_card = next_box_pick if @bonus_forced && id == @next_card
    @run_deck << { id: id, foil: foil }
    @run_earned_foils << id if foil
    @bonus_choices = nil
    complete_bonus
    true
  end

  BONUS_SLOT_X = [465, 695]
  BONUS_SLOT_Y = 400
  BONUS_SLOT_W = CARD_W
  BONUS_SLOT_H = CARD_H

  # The Twins encounter instead of the two plain slots of the stitch: the
  # two-headed serpent of the drop, its open mouths the two slots, the
  # closed flower above its heads the place where the stitched child
  # waits. The sprite stands at its own size between the top buttons and
  # the pool of the deck; mouths and flower sit where card_slots.png
  # marks them in the 366x258 art.
  TWINS_RECT = [457, 172, 366, 258]
  TWINS_SLOT_CENTERS = [[592, 383], [664, 391]]
  TWINS_RESULT_CENTER = [651, 224]
  TWINS_POOL_Y = 442
  TWINS_STITCH_TICKS = 60 # one second with the heads closed before the bloom
  TWINS_ART = 'sprites/nest/screens/hunt/encounters/twins/art'

  # A card dropped on a slot of an encounter flies there: the slot takes it when
  # it lands, the same way the discard pile of the table waits for the card.
  # The pool row of the two-slot encounters: under the Twins it waits
  # below the serpent, under the sacrifice where it always stood.
  def bonus_pool_y
    @bonus_type == :merge ? TWINS_POOL_Y : 180
  end

  # While the Twins digest a pair nothing may be dragged in or out: the
  # heads are closed, and then the child waits on the flower.
  def twins_busy?
    @bonus_type == :merge && (!!@twins_stitched_at || !!@twins_result)
  end

  # Which frame of the Twins the screen wears: mouths open while a slot
  # waits, a mouth shut on the card it ate, both shut on the pair, and
  # the flower open when the child is ready.
  def twins_sprite_name
    return '4' if @twins_result
    return '3' if @twins_stitched_at
    left, right = @bonus_slots || [nil, nil]
    left_filled = left.is_a?(Integer)
    right_filled = right.is_a?(Integer)
    return '3' if left_filled && right_filled
    return '1' unless left_filled || right_filled
    left_filled ? '2A' : '2B'
  end

  # A second after the stitch the child blooms on the flower slot.
  def twins_update_stitch
    return unless @bonus_type == :merge && @twins_stitched_at && !@twins_result
    return if Kernel.tick_count - @twins_stitched_at < TWINS_STITCH_TICKS
    left, right = @bonus_slots || []
    @twins_result = merged_run_entry(left, right)
    @twins_stitched_at = nil if @twins_result
  end

  # The bloomed child is taken by dragging it into the deck pool below
  # the serpent. It flies there first; on landing the parents leave the
  # deck, the child takes their place at its end, and the encounter ends
  # (see card_flight_land in board_exit.rb).
  def twins_drop_result(drag, point)
    return false unless @bonus_type == :merge && @twins_result && drag[:kind] == :twins_result && card_id(@twins_result) == drag[:id]
    return false unless point_in?(point, 185, bonus_pool_y - 5, 910, 165)
    start_card_flight(@twins_result, bonus_drop_origin(drag, point), [590, bonus_pool_y], 100, 155,
                      [:twins_result], false, [:twins_result, 0], [:bonus_pool, -1])
    true
  end

  def bonus_drop_card(drag, point)
    return unless [:merge, :sacrifice, :remove].include?(@bonus_type)
    return twins_drop_result(drag, point) if drag[:kind] == :twins_result
    from = bonus_drop_origin(drag, point)
    if @bonus_type == :remove
      # The fire is the only place a card of this encounter can go, and it takes
      # one card at a time: while the sparks are up the slot is busy.
      return false if campfire_burn_active?
      @bonus_slots ||= [nil]
      source = drag[:kind] == :bonus_slot ? 0 : nil
      index = source.nil? ? drag[:index] : @bonus_slots[0]
      return unless index.is_a?(Integer) && @run_deck[index] && card_id(@run_deck[index]) == drag[:id]
      return unless point_in?(point, REMOVE_SLOT_X, REMOVE_SLOT_Y, CARD_W, CARD_H)
      @bonus_slots[0] = nil
      start_card_flight(@run_deck[index], from, [REMOVE_SLOT_X, REMOVE_SLOT_Y], CARD_W, CARD_H,
                        [:slot, 0, index], false,
                        source.nil? ? [:bonus_pool, index] : [:bonus_slot, 0], [:bonus_slot, 0])
      true
    end
    return false if twins_busy?
    @bonus_slots ||= [nil, nil]
    source = drag[:kind] == :bonus_slot ? drag[:index] : nil
    index = source.nil? ? drag[:index] : @bonus_slots[source]
    return unless index.is_a?(Integer) && @run_deck[index] && card_id(@run_deck[index]) == drag[:id]
    containing = 2.times.select { |i| r = bonus_slot_rect(i); point_in?(point, r[0], r[1], r[2], r[3]) }
    # The mouths' drop rectangles overlap a little: a card from the pool
    # feeds an open mouth in that strip rather than the shut one.
    target = if @bonus_type == :merge && source.nil?
               containing.find { |i| !@bonus_slots[i].is_a?(Integer) } || containing[0]
             else
               containing[0]
             end
    if target
      if source.nil?
        # A mouth that has taken a card is shut: its sprite has changed
        # to frame 2A/2B and the slot is gone until the stitch.
        return false if @bonus_type == :merge && @bonus_slots[target].is_a?(Integer)
        start_card_flight(@run_deck[index], from, bonus_slot_rect(target), BONUS_SLOT_W, BONUS_SLOT_H,
                          [:slot, target, index], false, [:bonus_pool, index], [:bonus_slot, target])
        return true
      elsif source != target
        # A swap: both cards leave their slots at the drop, and the one that
        # stood in the target flies back to the slot the dragged card came from.
        displaced = @bonus_slots[target]
        @bonus_slots[source] = nil
        @bonus_slots[target] = nil
        start_card_flight(@run_deck[index], from, bonus_slot_rect(target), BONUS_SLOT_W, BONUS_SLOT_H,
                          [:swap, source, target, index, displaced], false, [:bonus_slot, source], [:bonus_slot, target])
        return true
      end
    elsif !source.nil? && point_in?(point, 185, bonus_pool_y - 5, 910, 165)
      @bonus_slots[source] = nil
      start_card_flight(@run_deck[index], from, bonus_pool_rect(index, bonus_pool_y), 100, 155,
                        nil, false, [:bonus_slot, source], [:bonus_pool, index])
      return true
    end
  end

  def bonus_slots_ready?
    left, right = @bonus_slots || []
    return false unless left.is_a?(Integer) && right.is_a?(Integer) && left != right && @run_deck[left] && @run_deck[right]
    @bonus_type != :merge || card_id(@run_deck[left]) == card_id(@run_deck[right])
  end

  def bonus_confirm_slots(roll = nil)
    return false unless bonus_slots_ready?
    left, right = @bonus_slots
    unless surgery_succeeds?(left, right, roll)
      start_bonus_mors(left, right)
      return false
    end
    if @bonus_type == :merge
      # The Twins take the pair from the mouths: the heads close for a
      # second, then the child blooms on the flower to be dragged into
      # the deck (see bonus_twins_screen).
      @twins_stitched_at = Kernel.tick_count
      @twins_result = nil
      @bonus_message = 'The Twins are stitching the pair.'
      @bonus_message_error = false
      return true
    end
    success = sacrifice_run_card(left, right)
    complete_bonus if success
    success
  end

  BONUS_MORS_ACTIVE_TICKS = 60
  BONUS_MORS_TOTAL_TICKS = 100

  # A failed surgery: both members are sprayed with blood for a second, the
  # spray then slows and stops, and the two cards leave the deck for good.
  def start_bonus_mors(first, second)
    @bonus_mors = { at: Kernel.tick_count, members: first < second ? [first, second] : [second, first],
                    drops: [], last_spawn: -100, last_mark: -100 }
    @bonus_message = ''
    @bonus_message_error = false
  end

  def update_bonus_mors
    mors = @bonus_mors
    return unless mors
    elapsed = Kernel.tick_count - mors[:at]
    active = elapsed < BONUS_MORS_ACTIVE_TICKS
    if elapsed - mors[:last_spawn] >= (active ? 3 : 10)
      mors[:last_spawn] = elapsed
      mors[:members].each_with_index do |index, slot|
        next unless @run_deck[index]
        rect = bonus_slot_rect(slot)
        cx = rect[0] + rect[2] / 2
        cy = rect[1] + rect[3] / 2
        (active ? 3 : 1).times do
          mors[:drops] << { x: cx + rand(160) - 80, y: cy + rand(220) - 110, s: 2 + rand(4), h: 3 + rand(6) }
        end
      end
    end
    if elapsed - mors[:last_mark] >= (active ? 6 : 15)
      mors[:last_mark] = elapsed
      mors[:members].each { |index| card_add_wounds(@run_deck[index], 1) if @run_deck[index] }
    end
    return if elapsed < BONUS_MORS_TOTAL_TICKS
    members = mors[:members]
    @bonus_mors = nil
    members.reverse.each { |index| @run_deck.delete_at(index) }
    complete_bonus
  end

  def render_bonus_mors
    mors = @bonus_mors
    return unless mors
    mors[:drops].each { |drop| rect(drop[:x], drop[:y], drop[:s], drop[:h], [85, 0, 0]) }
    elapsed = Kernel.tick_count - mors[:at]
    label(640, 360, 'Mors in tabula', 36, [255, 30, 30], 1) if ((elapsed / 60) % 2) == 0
  end

  # The humiliation choice: one card of the deck the enemy opened the battle
  # with, the next-box card among them when the box held one, or none. It
  # stands in place of the choice of three a won battle would have opened.
  def humiliation_open_choice
    return false if @tutorial || !@enemy_hunt_deck
    begin_bonus(:humiliation, :encounter_result)
    pool = @enemy_hunt_deck.dup
    pool << @next_card if @next_card
    @bonus_choices = pool
    @bonus_forced = true
    true
  end

  def humiliation_screen
    pages = [((@bonus_choices.length - 1) / 8).to_i, 0].max
    @bonus_page = [[@bonus_page || 0, 0].max, pages].min
    @bonus_choices[@bonus_page * 8, 8].each_with_index do |id, n|
      index = @bonus_page * 8 + n
      x = 190 + n * 110
      begin_card_drag(:bonus_choice, index, id, x, 180, 100, 155, false)
      card(x, 180, id, false, false, 100, 155, nil, true, nil) unless reserve_drag_render_slot?(:bonus_choice, index)
    end
    @bonus_page -= 1 if button(310, 125, 120, 40, 'PREV', @bonus_page > 0)
    @bonus_page += 1 if button(850, 125, 120, 40, 'NEXT', @bonus_page < pages)
    label(640, 153, "PAGE #{@bonus_page + 1} / #{pages + 1}", 11, [0, 180, 180], 1)
    bonus_main_deck_zone
    finish_card_drag
    complete_bonus if button(1010, 75, 175, 45, 'SKIP')
  end

  def render_humiliation_label
    if @animation && @animation[:type] == :one_heart_left
      label(640, 360, 'ONE HEART LEFT', 54, [255, 30, 30], 1)
    elsif @humiliation_winner
      label(640, 360, 'Humiliation', 54, [255, 30, 30], 1)
    end
  end

  def bonus_two_slots_screen
    return bonus_twins_screen if @bonus_type == :merge
    @bonus_slots ||= [nil, nil]
    BONUS_SLOT_X.each_with_index do |x, i|
      scene_primitives << { x: x, y: BONUS_SLOT_Y, w: BONUS_SLOT_W, h: BONUS_SLOT_H, path: 'sprites/nest/resources_b3e8b69/card_slots/card_slot.png', scale_quality_enum: 0 }
      index = @bonus_slots[i]
      entry = index && @run_deck[index]
      next unless entry
      begin_card_drag(:bonus_slot, i, card_id(entry), x, BONUS_SLOT_Y, BONUS_SLOT_W, BONUS_SLOT_H, false) unless @bonus_mors
      card(x, BONUS_SLOT_Y, card_id(entry), false, false, BONUS_SLOT_W, BONUS_SLOT_H, nil, true, entry) unless reserve_drag_render_slot?(:bonus_slot, i)
    end
    pages = [((@run_deck.length - 1) / 8).to_i, 0].max
    @bonus_page = [[@bonus_page || 0, 0].max, pages].min
    @run_deck[@bonus_page * 8, 8].to_a.each_with_index do |entry, n|
      index = @bonus_page * 8 + n
      next if @bonus_slots.include?(index)
      next if card_in_flight?(:bonus_pool, index)
      x = 190 + n * 110
      begin_card_drag(:bonus_pool, index, card_id(entry), x, 180, 100, 155, false) unless @bonus_mors
      card(x, 180, card_id(entry), false, false, 100, 155, nil, true, entry) unless reserve_drag_render_slot?(:bonus_pool, index)
    end
    finish_card_drag
    @bonus_page -= 1 if button(310, 125, 120, 40, 'PREV', @bonus_page > 0)
    @bonus_page += 1 if button(850, 125, 120, 40, 'NEXT', @bonus_page < pages)
    label(640, 153, "PAGE #{@bonus_page + 1} / #{pages + 1}", 11, [0, 180, 180], 1)
    unless @bonus_mors
      bonus_confirm_slots if button(480, 75, 320, 45, 'SACRIFICE', bonus_slots_ready?)
      complete_bonus if button(1010, 75, 175, 45, 'SKIP')
      if bonus_slots_ready?
        chance = surgery_chance_for(@bonus_slots[0], @bonus_slots[1])
        label(640, 368, "Surgical mortality risk: #{chance}%", 18, [255, 40, 40], 1) if chance > 0
      end
    end
    # Over the slots: a card that was just dropped flies into its slot.
    render_card_flights
    render_bonus_mors
  end

  # The Twins: the serpent's open mouths are the slots. A card dropped in
  # a mouth is eaten - the slot vanishes and the frame changes to the
  # bloody mouth (2A left, 2B right). With both mouths fed the frame is
  # 3 and STITCH is available; one second after the stitch the flower
  # opens (frame 4) with the child on its invisible slot, and dragging
  # the child into the deck pool below ends the encounter.
  def bonus_twins_screen
    twins_update_stitch
    @bonus_slots ||= [nil, nil]
    x, y, w, h = TWINS_RECT
    scene_primitives << { x: x, y: y, w: w, h: h,
                          path: "#{TWINS_ART}/#{twins_sprite_name}.png", scale_quality_enum: 0 }
    pages = [((@run_deck.length - 1) / 8).to_i, 0].max
    @bonus_page = [[@bonus_page || 0, 0].max, pages].min
    @run_deck[@bonus_page * 8, 8].to_a.each_with_index do |entry, n|
      index = @bonus_page * 8 + n
      next if @bonus_slots.include?(index)
      next if card_in_flight?(:bonus_pool, index)
      px = 190 + n * 110
      begin_card_drag(:bonus_pool, index, card_id(entry), px, bonus_pool_y, 100, 155, false) unless @bonus_mors || twins_busy?
      card(px, bonus_pool_y, card_id(entry), false, false, 100, 155, nil, true, entry) unless reserve_drag_render_slot?(:bonus_pool, index)
    end
    if @twins_result
      rx, ry, rw, rh = twins_result_rect
      begin_card_drag(:twins_result, 0, card_id(@twins_result), rx, ry, rw, rh, card_foil?(@twins_result)) unless @bonus_mors || card_in_flight?(:twins_result, 0)
      unless reserve_drag_render_slot?(:twins_result, 0) || card_in_flight?(:twins_result, 0)
        card(rx, ry, card_id(@twins_result), card_foil?(@twins_result), false, rw, rh, nil, true, @twins_result)
      end
    end
    finish_card_drag
    @bonus_page -= 1 if button(310, 125, 120, 40, 'PREV', @bonus_page > 0)
    @bonus_page += 1 if button(850, 125, 120, 40, 'NEXT', @bonus_page < pages)
    label(640, 153, "PAGE #{@bonus_page + 1} / #{pages + 1}", 11, [0, 180, 180], 1)
    unless @bonus_mors || twins_busy?
      bonus_confirm_slots if button(480, 75, 320, 45, 'STITCH', bonus_slots_ready?)
      complete_bonus if button(1010, 75, 175, 45, 'SKIP')
      if bonus_slots_ready?
        chance = surgery_chance_for(@bonus_slots[0], @bonus_slots[1])
        label(640, 330, "Surgical mortality risk: #{chance}%", 18, [255, 40, 40], 1) if chance > 0
      end
    end
    # Over the serpent: a card dropped in a mouth, or the child dragged
    # into the deck, flies through the air.
    render_card_flights
    render_bonus_mors
  end

  # REMOVE CARD: the card is burned, so the fire stands in the middle of the
  # screen and the slot stands on it, in the same middle: the card is painted
  # over the flames. The fire is drawn at two screen pixels per art pixel like
  # every other sprite, 96x144, and its visible flames are what gets centred.
  REMOVE_SLOT_X = (LOGICAL_W - CARD_W) / 2
  REMOVE_SLOT_Y = (LOGICAL_H - CARD_H) / 2
  REMOVE_FIRE_SCALE = PIXEL_X
  REMOVE_FIRE_X = (LOGICAL_W - SnakeNestCampfire::CAMPFIRE_ART_W * REMOVE_FIRE_SCALE) / 2
  REMOVE_FIRE_Y = (LOGICAL_H / 2) - SnakeNestCampfire::CAMPFIRE_VISUAL_MIDDLE

  def bonus_remove_ready?
    index = (@bonus_slots || [])[0]
    index.is_a?(Integer) && index >= 0 && index < @run_deck.length
  end

  def bonus_confirm_remove
    return false unless bonus_remove_ready?
    index = @bonus_slots[0]
    @bonus_slots = [nil]
    @bonus_message = ''
    @bonus_message_error = false
    @run_deck.delete_at(index)
    # The fire takes the card but leaves a heart behind: this hunt fights
    # on with one permanent heart over the deck count, however the deck
    # shrinks from here.
    @run_permanent_hearts = (@run_permanent_hearts || 0).to_i + 1
    complete_bonus
    true
  end

  # A card of the deck waits on the circle around the fire: its own angle for
  # its own index, so the whole deck is spread over the ring instead of a row of
  # pages. The circle of a quarter of the screen height is never drawn, and the
  # middle of a card is what sits on it.
  def remove_circle_rect(index)
    total = [@run_deck.length, 1].max
    radius = LOGICAL_H / 4
    angle = (Math::PI / 2) - (2 * Math::PI * index / total)
    x = (LOGICAL_W / 2) + (Math.cos(angle) * radius) - (CARD_W / 2)
    y = (LOGICAL_H / 2) + (Math.sin(angle) * radius) - (CARD_H / 2)
    [x.round, y.round, CARD_W, CARD_H]
  end

  def bonus_remove_screen
    @bonus_slots ||= [nil]
    slot = @bonus_slots[0]
    campfire(REMOVE_FIRE_X, REMOVE_FIRE_Y, REMOVE_FIRE_SCALE)
    scene_primitives << { x: REMOVE_SLOT_X, y: REMOVE_SLOT_Y, w: CARD_W, h: CARD_H,
                          path: 'sprites/nest/resources_b3e8b69/card_slots/card_slot.png', scale_quality_enum: 0 }
    # While a card is in the hand the fire slot wears the dashed box of a
    # battle lane - the one place the card can go - in its unavailable frame
    # while the fire is still burning the last card.
    if @drag && (@drag[:kind] == :bonus_pool || @drag[:kind] == :bonus_slot)
      burning = campfire_burn_active?
      dashed_drop_box(REMOVE_SLOT_X, REMOVE_SLOT_Y, CARD_W, CARD_H, burning ? :busy : nil)
      # Inside its frame the slot says what a drop here does, like a lane of
      # the table says 'Play the card' - unless the fire is still burning
      # the last card, when the box itself refuses the drop.
      unless burning
        lines = wrap_text(translate('Burn the card'), Main::GLYPH_CELL_H, CARD_W)
        height = lines.length * 20 + 4
        lines.each_with_index do |line, i|
          glyph_cell_text(REMOVE_SLOT_X + CARD_W / 2, REMOVE_SLOT_Y + (CARD_H + height) / 2 - 2 - i * 20, line, [0, 220, 220])
        end
      end
    end
    entry = slot && @run_deck[slot]
    # The card that was just dropped on the fire stands in the slot while the
    # first sparks go up and is gone with them.
    if entry && campfire_card_visible?
      unless campfire_burn_active?
        begin_card_drag(:bonus_slot, 0, card_id(entry), REMOVE_SLOT_X, REMOVE_SLOT_Y, CARD_W, CARD_H, false)
      end
      card(REMOVE_SLOT_X, REMOVE_SLOT_Y, card_id(entry), false, false, CARD_W, CARD_H, nil, true, entry) unless reserve_drag_render_slot?(:bonus_slot, 0)
    end
    @run_deck.each_with_index do |card_entry, index|
      next if slot == index
      next if card_in_flight?(:bonus_pool, index)
      x, y, w, h = remove_circle_rect(index)
      begin_card_drag(:bonus_pool, index, card_id(card_entry), x, y, w, h, false)
      unless reserve_drag_render_slot?(:bonus_pool, index)
        # The ring of the remove screen is the deck to pick from, so the cards
        # stand without the attack and dice caption the other encounters print
        # under them.
        card(x, y, card_id(card_entry), card_foil?(card_entry), false, w, h, nil, true, card_entry)
      end
    end
    finish_card_drag
    complete_bonus if button(1010, 75, 175, 45, 'SKIP')
    # Over the fire: the card that was dropped on it flies into the slot, and
    # the slot goes up in sparks once it lands.
    render_card_flights
    render_campfire_burn(REMOVE_SLOT_X, REMOVE_SLOT_Y, CARD_W, CARD_H)
  end

  def bonus_select_run_card(index)
    return false unless index.is_a?(Integer) && index >= 0 && index < @run_deck.length
    if @bonus_type == :duplicate
      copy = copy_run_card(@run_deck[index])
      copy[:foil] = false
      @run_deck << copy
      complete_bonus
      return true
    end
    if @bonus_type == :remove
      @bonus_slots ||= [nil]
      @bonus_slots[0] = index
      @bonus_message = 'That card goes on the fire.'
      @bonus_message_error = false
      return true
    end
    if @bonus_type == :merge
      # The click path feeds the mouths in order, exactly as a drop does:
      # the second card starts the stitch, and the child still has to be
      # dragged into the deck when it blooms.
      return false if twins_busy? || @bonus_mors
      @bonus_slots ||= [nil, nil]
      if @bonus_slots.include?(index)
        @bonus_slots[@bonus_slots.index(index)] = nil
        @bonus_message = BONUS_DESCRIPTIONS[@bonus_type]
        @bonus_message_error = false
        return true
      end
      slot = @bonus_slots.index(nil)
      return false unless slot
      if slot == 1 && card_id(@run_deck[@bonus_slots[0]]) != card_id(@run_deck[index])
        @bonus_message = 'Those cards cannot be combined.'
        @bonus_message_error = true
        error_notify(@bonus_message)
        return false
      end
      @bonus_slots[slot] = index
      @bonus_message = slot == 0 ? 'Choose another copy of the same card.' : BONUS_DESCRIPTIONS[@bonus_type]
      @bonus_message_error = false
      if slot == 1
        unless surgery_succeeds?(@bonus_slots[0], @bonus_slots[1])
          start_bonus_mors(@bonus_slots[0], @bonus_slots[1])
          return false
        end
        @twins_stitched_at = Kernel.tick_count
        @twins_result = nil
        @bonus_message = 'The Twins are stitching the pair.'
      end
      return true
    end
    if @bonus_selected.nil?
      @bonus_selected = index
      @bonus_message = @bonus_type == :merge ? 'Choose another copy of the same card.' : 'Choose the card to receive its sigils.'
      @bonus_message_error = false
      return true
    end
    if @bonus_selected == index
      @bonus_selected = nil
      @bonus_message = BONUS_DESCRIPTIONS[@bonus_type]
      @bonus_message_error = false
      return true
    end
    if [:merge, :sacrifice].include?(@bonus_type) && !surgery_succeeds?(@bonus_selected, index)
      start_bonus_mors(@bonus_selected, index)
      return false
    end
    success = if @bonus_type == :merge
      merge_run_cards(@bonus_selected, index)
    elsif @bonus_type == :sacrifice
      sacrifice_run_card(@bonus_selected, index)
    else
      false
    end
    if success
      complete_bonus
    else
      @bonus_message = 'Those cards cannot be combined.'
      @bonus_message_error = true
      error_notify(@bonus_message)
    end
    success
  end

  def finish_run_at_river
    count_completed_run
    saved = @run_earned_foils.length
    @foils.concat(@run_earned_foils)
    @run_earned_foils = []
    @run_staked_indices = nil
    save_collection
    @result_title = 'HUNT ENDED'
    @result_text = if @bonus_backpack
                     "Finished at the backpack. #{saved} found voucher(s) saved."
                   else
                     "Reached the river. #{saved} found voucher(s) saved."
                   end
    switch_screen(:result)
  end

  def shop_screen
    frame('THE SHOP', 'SPEND RUBIES ON BONUS ENCOUNTERS')
    label(640, 610, "RUBIES #{@fangs}", 24, [255, 40, 40], 1)
    @shop_offers.each_with_index do |type, index|
      x = 215 + index * 295
      rect(x, 210, 265, 375, [0, 25, 25])
      border(x, 210, 265, 375, [0, 160, 160])
      rect(x + 69, 403, 49 * PIXEL_X + 4, 49 * PIXEL_Y + 4, [0, 180, 180])
      scene_primitives << { x: x + 71, y: 405, w: 49 * PIXEL_X, h: 49 * PIXEL_Y, path: "sprites/nest/resources_13830/nodes/#{BONUS_ART[type]}/art.png", scale_quality_enum: 0 }
      label(x + 132, 572, BONUS_NAMES[type], 21, [0, 230, 230], 1)
      paragraph(x + 12, 385, BONUS_DESCRIPTIONS[type], 14, 241, [0, 180, 180])
      label(x + 132, 300, "#{SHOP_PRICES[type]} RUBIES", 19, [255, 50, 50], 1)
      buy_shop_offer(index) if button(x + 42, 225, 180, 45, 'BUY', @fangs >= SHOP_PRICES[type])
    end
    leave_shop if button(445, 130, 390, 50, 'LEAVE SHOP')
  end

  # The hint of the choice of three cards keeps quiet for the first nine
  # seconds (540 ticks), then blinks four times - nine ticks on, nine off,
  # the deck slot's own refusal rhythm - and stays lit after that.
  BONUS_CARDS_HINT_DELAY = 540
  BONUS_CARDS_HINT_BLINK_HALF = 9
  BONUS_CARDS_HINT_BLINKS = 4

  def bonus_cards_hint_visible?
    return false unless @bonus_entered_at
    elapsed = Kernel.tick_count - @bonus_entered_at
    return false if elapsed < BONUS_CARDS_HINT_DELAY
    blink_end = BONUS_CARDS_HINT_DELAY + BONUS_CARDS_HINT_BLINKS * BONUS_CARDS_HINT_BLINK_HALF * 2
    return true if elapsed >= blink_end
    ((elapsed - BONUS_CARDS_HINT_DELAY) / BONUS_CARDS_HINT_BLINK_HALF) % 2 < 1
  end

  # The main deck at the foot of the choice: the same rectangle the hand
  # occupies on the table, with the deck's own caption where the table
  # writes HAND, and every card of the hunt deck laid out inside it like a
  # hand. A card of the choice is taken by dragging it in here.
  def bonus_main_deck_zone
    battle_vertical_label(458, 72, 'MAIN DECK')
    border(HAND_LEFT - 6, PLAYER_HAND_Y - 6, HAND_RIGHT - HAND_LEFT + 12, CARD_H + 12, [0, 120, 120])
    @run_deck.each_with_index do |entry, index|
      x = hand_card_x(index, @run_deck.length)
      card(x, PLAYER_HAND_Y, card_id(entry), card_foil?(entry), false, CARD_W, CARD_H, nil, false, entry)
    end
    # A plain press on the deck opens it full-screen, like the pile on the
    # table; a drag of the choice is still in hand here and keeps its drop.
    if @click && !@drag && !@return_drag && point_in?(@click, HAND_LEFT, PLAYER_HAND_Y, HAND_RIGHT - HAND_LEFT, CARD_H)
      @deck_view_source = :hunt
      switch_screen(:run_deck_view)
    end
  end

  def bonus_screen
    glossary_reveal_choices
    frame(BONUS_NAMES[@bonus_type], 'HUNT ENCOUNTER')
    # The fire speaks for itself: the encounter of the campfire carries no
    # description, no wrote-of hint and no picture of itself in the corner, only
    # the fire with the slot on it and the deck around them.
    unless @bonus_type == :remove || @bonus_type == :humiliation
      rect(1100, 535, 49 * PIXEL_X + 4, 49 * PIXEL_Y + 4, [0, 180, 180])
      scene_primitives << { x: 1102, y: 537, w: 49 * PIXEL_X, h: 49 * PIXEL_Y, path: "sprites/nest/resources_13830/nodes/#{BONUS_ART[@bonus_type]}/art.png", scale_quality_enum: 0 }
      if @bonus_type == :cards
        # The choice explains itself only to a player who lingers: the words
        # appear after nine seconds, blink four times and then stay.
        label(640, 620, BONUS_DESCRIPTIONS[:cards], 18, [255, 0, 0], 1) if bonus_cards_hint_visible?
      else
        label(640, 620, @bonus_message, 18, [0, 220, 220], 1) unless @bonus_message_error
      end
    end
    if @bonus_type == :cards
      flying = nil
      @bonus_choices.each_with_index do |id, index|
        x = 395 + index * 170
        # The stranger of the box is still crossing the room: its slot waits
        # empty and cannot be taken until the card has landed in it.
        if (position = bonus_choice_flight_position(index))
          flying = [id, position]
          next
        end
        # The card is taken by dragging it into the main deck below, the
        # same way a card of the hand is dragged onto the table.
        begin_card_drag(:bonus_choice, index, id, x, 330, CARD_W, CARD_H, false)
        unless reserve_drag_render_slot?(:bonus_choice, index)
          card(x, 330, id, false, false, 120, 190, nil, true, nil, nil, nil, nil, (@bonus_new_ids || []).include?(id))
        end
      end if @bonus_choices
      if flying
        # The stranger crosses the room as the shadow it was in the box: its
        # face is written only into the slot it lands in, never shown in the
        # air, so the middle card of the choice opens at the end of its flight.
        target = :"nest_card_#{SnakeNestNextBox::BONUS_FLY_TARGET}"
        next_box_silhouette(flying[1][0], flying[1][1], flying[0], target)
        card_draw(target, flying[1][0], flying[1][1], CARD_W, CARD_H, [0.0, 0.0, 0.0], [255, 255, 255], 0.0)
      end
      bonus_main_deck_zone
      finish_card_drag
      # The choice can always be passed over - after a won battle exactly as
      # on the map: the reward of the battle is spent either way.
      complete_bonus if button(1010, 75, 175, 45, 'SKIP')
    elsif @bonus_type == :treasure
      @bonus_choices.each_with_index do |id, index|
        x = 395 + index * 170
        voucher(x, 330, id, 120, 190)
        choose_bonus_card(index) if button(x, 265, 120, 40, 'CHOOSE')
      end if @bonus_choices
      # A backpack voucher cannot be refused: until one is taken the
      # encounter offers nothing else, and after the taking it offers the
      # finish of the hunt with every voucher kept.
      if @bonus_backpack && @bonus_treasure_done
        label(640, 470, "Found vouchers to save: #{@run_earned_foils.length}", 20, [0, 220, 220], 1)
        with_button_group(['END HUNT AND SAVE VOUCHERS', 'CONTINUE HUNT'], [], 380) do
          finish_run_at_river if button(450, 320, 380, 50, 'END HUNT AND SAVE VOUCHERS')
          complete_bonus if button(520, 240, 240, 45, 'CONTINUE HUNT')
        end
      end
    elsif @bonus_type == :humiliation
      humiliation_screen
    elsif @bonus_type == :merge || @bonus_type == :sacrifice
      bonus_two_slots_screen
    elsif @bonus_type == :remove
      bonus_remove_screen
    else
      pages = [((@run_deck.length - 1) / 8).to_i, 0].max
      @bonus_page = [[@bonus_page, 0].max, pages].min
      @run_deck[@bonus_page * 8, 8].each_with_index do |entry, n|
        index = @bonus_page * 8 + n
        x = 190 + n * 110
        card(x, 350, card_id(entry), card_foil?(entry), @bonus_selected == index, 100, 180, nil, true, entry)
        label(x + 50, 340, "#{entry[:attack_multiplier] || 1}x / #{entry[:dice] || 1}D6", 13, [0, 200, 200], 1) unless @bonus_type == :duplicate
        bonus_select_run_card(index) if button(x, 285, 100, 36, 'SELECT')
      end
      @bonus_page -= 1 if button(390, 220, 100, 35, 'PREV', @bonus_page > 0)
      label(640, 247, "PAGE #{@bonus_page + 1} / #{pages + 1}", 14, [0, 180, 180], 1)
      @bonus_page += 1 if button(790, 220, 100, 35, 'NEXT', @bonus_page < pages)
      complete_bonus if button(520, 140, 240, 45, 'SKIP')
    end
  end

  def result_screen
    frame('THE HUNT IS OVER', 'EVERY END IS A BEGINNING')
    if @result_title == 'HUNT ENDED'
      label(640, 500, 'HUNT ENDED', 40, [0, 220, 220], 1)
    else
      outcome_heading(@result_title == 'YOU WIN')
    end
    label(640, 430, @result_text, 18, [0, 170, 170], 1)
    switch_screen(:menu) if button(520, 280, 240, 50, 'MAIN MENU')
  end
end
