# Resource phase indicators; the v5 journal synchronizes the pre-draw phase.
module SnakeNestBattlePhases
  # DragonRuby runs at 60 ticks/second: two consecutive 450 ms flights.
  PLATE_FLIGHT_TICKS = 27
  PLATE_PHASE_TICKS = 54

  def phase_begin_event(online)
    event = online ? @net_animation : @animation
    queue = online ? @net_steps : @animation_queue
    event ||= queue && queue[0]
    return nil unless event
    types = online ? [:phase_begin] : [:phase_begin, :enemy_begin, :new_turn]
    types.include?(event[:type]) ? event : nil
  end

  def phase_begin_enemy?(event, online)
    online ? event[:owner] == :enemy : event[:type] == :enemy_begin
  end

  def phase_visible_energy(energy, enemy, online)
    event = phase_begin_event(online)
    return energy unless event && phase_begin_enemy?(event, online) == enemy
    [[((event[:elapsed] || 0).to_i / PLATE_FLIGHT_TICKS).to_i, 0].max, 2].min
  end

  def render_phase_plate_flight(online)
    event = phase_begin_event(online)
    return unless event
    elapsed = [[(event[:elapsed] || 0).to_i, 0].max, PLATE_PHASE_TICKS - 1].min
    index = (elapsed / PLATE_FLIGHT_TICKS).to_i
    t = (elapsed - index * PLATE_FLIGHT_TICKS).to_f / PLATE_FLIGHT_TICKS
    destination = battle_scale_destination(phase_begin_enemy?(event, online), index)
    start_x = -30
    peak = [70, 720 - 24 - destination[1]].min
    x = start_x + (destination[0] - start_x) * t
    y = destination[1] + Math.sin(Math::PI * t) * peak
    battle_draw_token(x.round, y.round, 'scale_token.png')
  end

  def phase_draw_choice?
    if @screen == :online_battle
      view = @net_visual || @net_view
      !!(view && view['turn'] == view['player'] && view['draw_phase'])
    else
      !!@phase_draw_choice
    end
  end

  def battle_phase_index(online = false, view = nil)
    if online
      step = @net_animation || phase_begin_event(true)
      turn_enemy = view && view['turn'] != view['player']
      owner = step && step[:owner]
      enemy = owner ? owner == :enemy : turn_enemy
      base = enemy ? 5 : 0
      return base if step && step[:type] == :phase_begin
      return base + 2 if step && step[:type] == :deal && step[:source]
      return base + 3 if step && [:strike, :collect, :wound].include?(step[:type])
      return base + 4 if step && step[:type] == :phase_burn
      return base + 2 if view && view['draw_phase']
      base + 1
    else
      event = @animation || phase_begin_event(false)
      return 2 if phase_draw_choice? && !event
      return 1 unless event
      case event[:type]
      when :draw then event[:turn_draw] ? 2 : 1
      when :attack then event[:side] == :enemy ? 8 : 3
      when :collect_wounds, :wound, :resolve_wounds then @phase_attack_enemy ? 8 : 3
      when :phase_burn then event[:owner] == :enemy ? 9 : 4
      when :phase_begin then 0
      when :enemy_begin then 5
      when :enemy_draw then event[:fallback_side] ? 7 : 1
      when :enemy_plan, :enemy_play, :enemy_discard_hand, :enemy_plate, :enemy_phase then 6
      when :new_turn then 0
      else 1
      end
    end
  end

  def render_battle_phases(online = false, view = nil)
    idx = battle_phase_index(online, view)
    lines = if @language == 'ru'
      ['+2 пластины', 'Розыгрыш карт', 'Взять 1 карту', 'Карты атакуют', 'Сгорание пластин']
    else
      ['+2 Plates', 'Play cards', 'Draw 1 card', 'Cards attack', 'Plates burn']
    end
    headers = @language == 'ru' ? ['ВАШ ХОД', 'ХОД ВРАГА'] : ['YOUR TURN', 'ENEMY TURN']
    # A 195x109 reference occupies the free left margin, at 2x.
    x = 120
    top = 462
    rect(0, top - 9 * 22 - 20, 360, 222, [0, 0, 0], 220)
    10.times do |i|
      y = top - i * 22
      rect(x - 2, y - 17, editor_chars(lines[i % 5]).length * 12 + 4, 18, [0, 205, 205]) if i == idx
      label(x, y + 3, lines[i % 5], 16, i == idx ? [0, 0, 0] : [0, 165, 165])
    end
    label(2, top - 2 * 22 + 3, headers[0], 16, [0, 165, 165])
    label(2, top - 7 * 22 + 3, headers[1], 16, [0, 165, 165])
    rect(112, top - 9 * 22 - 17, 2, 220, [0, 145, 145])
    if idx == 1
      rect(102, top - 22 - 10, 2, 8, [0, 220, 220])
      rect(104, top - 22 - 8, 2, 4, [0, 220, 220])
      rect(106, top - 22 - 7, 2, 2, [0, 220, 220])
    end
    render_phase_plate_flight(online)
    if idx == 4 || idx == 9
      burn = online ? @net_animation : @animation
      if burn && burn[:type] == :phase_burn
        frame = ((burn[:elapsed] / 6).to_i % 10).to_s.rjust(2, '0')
        energy = online ? (view[idx == 9 ? 'enemy' : 'me']['energy'] || 0).to_i : (idx == 9 ? @enemy_energy : @energy).to_i
        [energy, 9].min.times do |i|
          xfire, yfire = battle_scale_destination(idx == 9, i)
          scene_primitives << { x: xfire, y: yfire, w: 36, h: 118, path: "sprites/nest/resources_0e32418/fire/#{frame}.png", angle: idx == 9 ? 180 : 0, scale_quality_enum: 0 }
        end
      end
    end
    # Only the local play phase offers Finish; drawing directly still works.
    enabled = if online
      view && view['turn'] == view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
    else
      !battle_busy?
    end
    if idx == 1 && enabled && !@drag
      text = @language == 'ru' ? 'ГОТОВО' : 'Finish'
      xbutton = @language == 'ru' ? 280 : 248
      width = 78
      ybutton = top - 22 - 18
      scene_primitives << { x: xbutton, y: ybutton, w: width, h: 20, path: 'sprites/nest/resources_0e32418/finish_frame.png', scale_quality_enum: 0 }
      label(xbutton + width / 2, ybutton + 19, text, 16, [0, 185, 185], 1)
      if hit?(xbutton, ybutton, width, 20)
        online ? online_send('finish_play') : @phase_draw_choice = true
      end
    end
    render_phase_deck_prompt if phase_draw_choice? && enabled
  end

  def render_phase_deck_prompt
    return if deck_hand_drag?
    mouse = @args.inputs.mouse
    deck_positions = [Main::SIDE_PILE_X, Main::LEFT_PILE_X]
    return if deck_positions.any? { |x| point_in?(mouse, x, Main::PLAYER_HAND_Y, Main::CARD_W, Main::CARD_H) }
    main_cards = if @screen == :online_battle
      view = @net_visual || @net_view
      view && view['me'] && view['me']['deck']
    else
      @draw
    end
    decks = [Main::SIDE_PILE_X]
    decks << Main::LEFT_PILE_X if main_cards && !main_cards.empty?
    frame = ((Kernel.tick_count / 6).to_i % 6).to_s.rjust(2, '0')
    decks.each do |x|
      scene_primitives << { x: x, y: Main::PLAYER_HAND_Y, w: Main::CARD_W, h: Main::CARD_H, path: "sprites/nest/resources_b3e8b69/card_slots/frames/available_#{frame}.png", scale_quality_enum: 0 }
      rect(x + 4, Main::PLAYER_HAND_Y + 52, Main::CARD_W - 8, 38, [0, 0, 0], 220)
      label(x + Main::CARD_W / 2, Main::PLAYER_HAND_Y + 81, @language == 'ru' ? 'ВЗЯТЬ' : 'DRAW', 16, [0, 220, 220], 1)
      label(x + Main::CARD_W / 2, Main::PLAYER_HAND_Y + 61, @language == 'ru' ? 'КАРТУ' : 'CARD', 16, [0, 220, 220], 1)
    end
  end
end
