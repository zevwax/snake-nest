# Resource phase indicators; the v5 journal synchronizes the pre-draw phase.
module SnakeNestBattlePhases
  # DragonRuby runs at 60 ticks/second: two consecutive 900 ms flights.
  PLATE_FLIGHT_TICKS = 54
  PLATE_PHASE_TICKS = 108
  # fire.gif: 10 frames of 100 ms each; keep in sync with the imported GIF.
  BURN_FADE_TICKS = 6
  BURN_WAIT_TICKS = 6
  BURN_FIRE_FRAME_TICKS = [6, 6, 6, 6, 6, 6, 6, 6, 6, 6]
  BURN_FIRE_TICKS = BURN_FIRE_FRAME_TICKS.inject(0) { |total, ticks| total + ticks }
  BURN_PHASE_TICKS = BURN_FIRE_TICKS + 2 * BURN_FADE_TICKS + 2 * BURN_WAIT_TICKS

  # Saves can contain an active or queued phase from the previous 54-tick timing.
  # Preserve its visual progress when restoring it, without repeating arrivals.
  def normalize_plate_phase(event, online)
    types = online ? [:phase_begin] : [:phase_begin, :enemy_begin, :new_turn]
    return unless types.include?(event[:type]) && event[:duration] == 54
    event[:duration] = PLATE_PHASE_TICKS
    event[:elapsed] = (event[:elapsed] || 0) * 2
  end

  def phase_sound(event, online)
    elapsed = event[:elapsed]
    begin_types = online ? [:phase_begin] : [:phase_begin, :enemy_begin, :new_turn]
    if begin_types.include?(event[:type]) && [PLATE_FLIGHT_TICKS, PLATE_PHASE_TICKS].include?(elapsed)
      play_sound('sfx_on_scale_token_placed')
      # The token has settled into its slot: the same camera nudge a card
      # settling into its slot gets.
      camera_shake
    elsif [:plate, :enemy_plate].include?(event[:type]) && elapsed == event[:duration]
      play_sound('sfx_on_scale_token_placed')
      camera_shake
    elsif event[:type] == :phase_burn && !event[:skipped] && elapsed == BURN_FADE_TICKS + BURN_WAIT_TICKS
      play_sound('sfx_scale_token_is_burning')
    end
  end

  # While a side burns, its scales are replaced by the fire animation: the
  # scale art must not sit underneath the flames waiting for them to finish.
  def burning_plates?(enemy)
    event = @net_animation || @animation
    return false unless event && event[:type] == :phase_burn && !event[:skipped]
    (event[:owner] == :enemy) == enemy
  end

  def burn_darkness(elapsed)
    fade = BURN_FADE_TICKS.to_f
    end_fade = BURN_PHASE_TICKS - BURN_FADE_TICKS
    return [[elapsed / fade, 0].max, 1].min if elapsed < BURN_FADE_TICKS
    return [[(BURN_PHASE_TICKS - elapsed) / fade, 0].max, 1].min if elapsed >= end_fade
    1.0
  end

  def burn_fire_frame(elapsed)
    offset = elapsed - BURN_FADE_TICKS - BURN_WAIT_TICKS
    return nil if offset < 0 || offset >= BURN_FIRE_TICKS
    BURN_FIRE_FRAME_TICKS.each_with_index do |duration, index|
      return index if offset < duration
      offset -= duration
    end
    nil
  end

  def render_burn_effect(online, view)
    burn = online ? @net_animation : @animation
    return unless burn && burn[:type] == :phase_burn && !burn[:skipped]
    elapsed = (burn[:elapsed] || 0).to_i
    enemy = burn[:owner] == :enemy
    opacity = (255 * burn_darkness(elapsed)).round
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: "sprites/nest/resources_0e32418/burn_mask_#{enemy ? 'enemy' : 'player'}.png", a: opacity, scale_quality_enum: 0 }
    frame = burn_fire_frame(elapsed)
    return if frame.nil?
    energy = online ? (view[enemy ? 'enemy' : 'me']['energy'] || 0).to_i : (enemy ? @enemy_energy : @energy).to_i
    [energy, 9].min.times do |i|
      x, y = battle_scale_destination(enemy, i)
      scene_primitives << { x: x - 3, y: enemy ? y + 24 - 118 : y, w: 36, h: 118, path: "sprites/nest/resources_0e32418/fire/#{frame.to_s.rjust(2, '0')}.png", angle: enemy ? 180 : 0, scale_quality_enum: 0 }
    end
  end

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

  # A queue always leaves one- or two-tick gaps between its steps. The list
  # keeps the phase it just showed instead of snapping back to play cards.
  def phase_index_hold(index, busy, fallback)
    @phase_hold = index if index
    return index if index
    return @phase_hold if busy && @phase_hold
    fallback
  end

  # A step is not shifted into the queue until the list of phases can point at
  # it, so the row of the next step is what the list must show the moment the
  # previous one ends. Otherwise the list falls back to the local play row and
  # has to travel twice: the first beat lands on the wrong line, and the step
  # after it starts flying while the second beat is still running.
  def battle_phase_index(online = false, view = nil)
    if online
      step = @net_animation || ((@net_steps && @net_steps[0]) || phase_begin_event(true))
      turn_enemy = view && view['turn'] != view['player']
      owner = step && step[:owner]
      enemy = owner ? owner == :enemy : turn_enemy
      base = enemy ? 5 : 0
      index = if step.nil?
        nil
      elsif step[:type] == :phase_begin
        base
      elsif step[:type] == :deal && step[:source]
        base + 2
      elsif [:strike, :collect, :wound].include?(step[:type])
        base + 3
      elsif step[:type] == :phase_burn
        base + 4
      else
        base + 1
      end
      fallback = view && view['draw_phase'] ? base + 2 : base + 1
      phase_index_hold(index, online_animating?, fallback)
    else
      event = @animation || ((@animation_queue && @animation_queue[0]) || phase_begin_event(false))
      index = if event.nil?
        phase_draw_choice? ? 2 : nil
      else
        case event[:type]
        when :draw then event[:turn_draw] ? 2 : 1
        when :attack, :collect_wounds, :wound, :resolve_wounds then attack_phase_enemy?(event) ? 8 : 3
        when :phase_burn then event[:owner] == :enemy ? 9 : 4
        when :alpha_buff then event[:owner] == :enemy ? 6 : 1
        when :phase_begin then 0
        when :enemy_begin then 5
        when :enemy_draw then event[:fallback_side] ? 7 : 1
        when :enemy_plan, :enemy_play, :enemy_discard_hand, :enemy_plate, :enemy_phase then 6
        when :dice then event[:owner] == :enemy ? 6 : 1
        when :new_turn then 0
        else 1
        end
      end
      phase_index_hold(index, battle_busy?, 1)
    end
  end

  # Whose Cards attack row a step belongs to. A side that attacked with nothing
  # has no :attack step at all, so the wounds of its own turn say which row the
  # list is on; the flag is only the answer for a step that carries no side
  # (resolve_wounds always follows a collect_wounds of the same turn).
  def attack_phase_enemy?(event)
    case event[:type]
    when :attack, :collect_wounds then event[:side] == :enemy
    when :wound
      wound = event[:wound]
      wound ? wound[:target] == :player : event[:side] == :enemy
    else @phase_attack_enemy
    end
  end

  # A side with no plates still gets its Scales burn row. The phase runs for
  # as long as the caption needs to appear and go away, then the highlight
  # moves on by itself.
  PHASE_SKIP_FADE_TICKS = 12
  PHASE_SKIP_HOLD_TICKS = 18
  PHASE_SKIP_TICKS = 2 * PHASE_SKIP_FADE_TICKS + PHASE_SKIP_HOLD_TICKS

  # Fade in, hold, fade out inside the skip: the word is gone when the phase
  # ends, so nothing but the moving highlight is left to read.
  def phase_skip_alpha(elapsed)
    return 0.0 if elapsed < 0
    fade = PHASE_SKIP_FADE_TICKS.to_f
    hold_until = PHASE_SKIP_FADE_TICKS + PHASE_SKIP_HOLD_TICKS
    return [[elapsed / fade, 0.0].max, 1.0].min if elapsed < PHASE_SKIP_FADE_TICKS
    return 1.0 if elapsed < hold_until
    [[(PHASE_SKIP_TICKS - elapsed) / fade, 0.0].max, 1.0].min
  end

  def skipped_burn_event(online)
    event = online ? @net_animation : @animation
    event && event[:type] == :phase_burn && event[:skipped] ? event : nil
  end

  # The caption sits on the burn row, right of the phase name, the way Finish
  # sits on the Play cards row.
  def render_phase_skip_caption(online, top)
    skip = skipped_burn_event(online)
    return unless skip
    alpha = phase_skip_alpha((skip[:elapsed] || 0).to_i)
    return if alpha <= 0.01
    name = @language == 'ru' ? 'Сгорание пластин' : 'Scales burn'
    row = skip[:owner] == :enemy ? 4 : 9
    tone = (220 * alpha).round
    caption_x = 188 + editor_chars(name).length * 12 + 12
    label(caption_x, top - row * 22 + 7, translate('skipped'), 16, [0, tone, tone])
  end

  # The Finish button of the list, drawn whole: the frame keeps the pixels
  # of the drop, so the pointer answers in the letters - Finish takes the
  # colours of a menu button, quiet while it waits and full cyan under the
  # pointer. The lesson draws it a second time over the line that joins
  # the pointer to it, so the button, like a tooltip plate over its line,
  # stands above the conduit and the animated tiles.
  def battle_finish_button(xbutton, ybutton, width, text)
    mouse = @args.inputs.mouse
    pointer = mouse.x >= xbutton && mouse.x < xbutton + width && mouse.y >= ybutton && mouse.y < ybutton + 20
    tone = if pointer
      [0, 255, 255]
    elsif @tutorial && tutorial_finish_red?
      [255, 40, 40]
    else
      [0, 145, 145]
    end
    # The extracted frame is transparent inside: the blueprint has a black
    # fill, which prevents the animated background from crossing the text.
    rect(xbutton + 2, ybutton + 2, width - 4, 16, [0, 0, 0])
    scene_primitives << { x: xbutton, y: ybutton, w: width, h: 20, path: 'sprites/nest/resources_0e32418/finish_frame.png', scale_quality_enum: 0 }
    label(xbutton + width / 2, ybutton + 23, text, 16, tone, 1)
  end

  def render_battle_phases(online = false, view = nil)
    # The lesson keeps its list folded until the card is played: no rows at
    # all before Play cards opens, as the scenario asks.
    return if @tutorial && !tutorial_phases_shown?
    # Nothing is selected while the cards are dealt and the dice are in the air.
    idx = opening_intro? ? nil : battle_phase_index(online, view)
    # The first row after the intro owns the beat that dims the board.
    if !online && @opening_beat_pending && !idx.nil?
      @opening_beat_pending = false
      opening_arm_phase_beat((idx + 5) % 10)
    end
    lines = if @language == 'ru'
      ['+2 пластины', 'Розыгрыш карт', 'Взять 1 карту', 'Карты атакуют', 'Сгорание пластин']
    else
      ['+2 Scales', 'Play cards', 'Draw 1 card', 'Cards attack', 'Scales burn']
    end
    headers = @language == 'ru' ? ['ВАШ ХОД', 'ХОД ВРАГА'] : ['YOUR TURN', 'ENEMY TURN']
    # The current blueprint places the opponent's five phases above ours.
    x = 188
    top = 464
    highlight, dark = idx.nil? ? [nil, 0.0] : phase_highlight((idx + 5) % 10)
    # The table is drawn first and the dim goes over it, so a phase change
    # darkens everything on the board and leaves only the list of phases lit.
    render_phase_plate_flight(online)
    # Only the local play phase offers Finish; drawing directly still works.
    enabled = if online
      view && view['turn'] == view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
    else
      !battle_busy?
    end
    if idx == 1 && enabled && !@drag
      text = @language == 'ru' ? 'ГОТОВО' : 'Finish'
      xbutton = @language == 'ru' ? 370 : 344
      width = 78
      ybutton = top - 6 * 22 - 16
      battle_finish_button(xbutton, ybutton, width, text)
      if hit?(xbutton, ybutton, width, 20)
        online ? online_send('finish_play') : @phase_draw_choice = true
      end
    end
    render_phase_deck_prompt if phase_draw_choice? && enabled
    render_burn_effect(online, view)
    # The board dims while the highlight travels, so the move reads clearly.
    rect(0, 0, Main::LOGICAL_W, Main::LOGICAL_H, [0, 0, 0], (150 * dark).round) if dark > 0.01
    10.times do |i|
      y = top - i * 22
      # In the lesson a row is black paper until the phase it names has run
      # once: the list opens on Play cards alone and uncovers as it walks.
      logical = (i + 5) % 10
      hidden = @tutorial && @tutorial_revealed && !@tutorial_revealed[logical]
      glow = highlight.nil? ? 0.0 : [[1.0 - (i - highlight).abs, 0.0].max, 1.0].min
      rect(x - 4, y - 14, editor_chars(lines[i % 5]).length * 12 + 6, 20, [0, 170, 170], (255 * glow).round) if glow > 0.01 && !hidden
      tone = (170 * (1.0 - glow)).round
      label(x, y + 7, lines[i % 5], 16, hidden ? [0, 0, 0] : [0, tone, tone])
    end
    render_phase_skip_caption(online, top)
    enemy_tone = @tutorial ? (165 * tutorial_enemy_header_alpha).round : 165
    label(32, top - 2 * 22 + 3, headers[1], 16, [0, enemy_tone, enemy_tone])
    label(44, top - 7 * 22 + 3, headers[0], 16, [0, 165, 165])
    # The two braces are taken directly from the current battle blueprint.
    scene_primitives << { x: 162, y: 250, w: 18, h: 218,
      path: 'sprites/nest/resources_5299979/phase_braces.png', scale_quality_enum: 0 }
  end

  # Every phase change plays one slow beat, in the order the battle blueprint
  # asks for: the board dims (leaving the list of phases lit), a pause, the
  # highlight travels to the next line instead of appearing there, another
  # pause, and only then does the dim lift. DragonRuby ticks 60 times a second.
  # The whole beat runs at half the speed the blueprint first asked for.
  PHASE_DIM_IN_TICKS = 12     # 200 ms into the dim
  PHASE_DELAY_TICKS = 14      # the 240 ms pause before the highlight moves
  PHASE_SLIDE_TICKS = 36      # 600 ms for a one-line step
  PHASE_SLIDE_LINE_TICKS = 12 # every extra line adds a little travel time
  PHASE_SLIDE_MAX_TICKS = 72
  PHASE_SETTLE_TICKS = 32     # the 540 ms pause after the highlight lands
  PHASE_DIM_OUT_TICKS = 12    # 200 ms out of the dim

  def phase_beat_ticks(anim)
    PHASE_DELAY_TICKS + anim[:span] + PHASE_SETTLE_TICKS
  end

  # True for the whole beat: the dim comes up, the highlight travels, the pause
  # after it lands and the dim going away again. The battle queue is held while
  # this is true, so a phase never resolves under the animation of the list.
  def phase_beat_running?
    anim = @phase_anim
    return false unless anim
    # The opening has no row to travel to, so no beat can own it.
    return false if opening_intro?
    return true if anim[:elapsed].to_i < phase_beat_ticks(anim)
    anim[:dark].to_f > 0.01
  end

  def phase_slide_span(distance)
    extra = [distance.round - 1, 0].max * PHASE_SLIDE_LINE_TICKS
    [[PHASE_SLIDE_TICKS + extra, PHASE_SLIDE_MAX_TICKS].min, PHASE_SLIDE_TICKS].max
  end

  def phase_highlight(index)
    anim = (@phase_anim ||= { index: index, position: index.to_f, from: index.to_f,
                              target: index.to_f, elapsed: 1_000,
                              span: PHASE_SLIDE_TICKS, dark: 0.0 })
    if anim[:index] != index
      # A change that lands mid-beat keeps the dim up and re-targets the slide
      # from wherever the highlight currently is, so even a queue of steps never
      # teleports the highlight to its line.
      anim[:from] = anim[:position]
      anim[:index] = index
      anim[:target] = index.to_f
      anim[:elapsed] = 0
      anim[:span] = phase_slide_span((anim[:target] - anim[:from]).abs)
    elsif anim[:elapsed] < phase_beat_ticks(anim)
      anim[:elapsed] += animation_ticks(anim)
    end
    elapsed = anim[:elapsed]
    slide_start = PHASE_DELAY_TICKS
    slide_end = slide_start + anim[:span]
    position = if elapsed < slide_start
                 anim[:from]
               elsif elapsed < slide_end
                 ratio = (elapsed - slide_start).to_f / anim[:span]
                 eased = ratio * ratio * (3 - 2 * ratio)
                 anim[:from] + ((anim[:target] - anim[:from]) * eased)
               else
                 anim[:target]
               end
    anim[:position] = position
    if elapsed < slide_end + PHASE_SETTLE_TICKS
      anim[:dark] = [anim[:dark] + 1.0 / PHASE_DIM_IN_TICKS, 1.0].min
    else
      anim[:dark] = [anim[:dark] - 1.0 / PHASE_DIM_OUT_TICKS, 0.0].max
    end
    [position, anim[:dark]]
  end

  # Four plain colour flashes, no fade: the deck slot and its caption turn red.
  DRAW_DENY_BLINKS = 4
  DRAW_DENY_HALF_TICKS = 9

  def draw_deny_active?
    @draw_deny_at && Kernel.tick_count - @draw_deny_at < DRAW_DENY_BLINKS * DRAW_DENY_HALF_TICKS * 2
  end

  # DragonRuby hands out tick_count as a Float, and a player build has already
  # stopped a frame inside even? on such a value, so the blink is decided with
  # arithmetic only: /, % and < answer for any numeric, while even?, zero? and a
  # to_i that keeps the type would each be another way to crash a render.
  # Half-open steps keep the same rhythm: on for 0..0.99, off for 1..1.99.
  def draw_deny_flash?
    return false unless draw_deny_active?
    step = (Kernel.tick_count - @draw_deny_at) / DRAW_DENY_HALF_TICKS
    (step % 2) < 1
  end

  # Cards cannot leave the hand while the deck waits to be drawn from.
  def draw_deny_check(hand = @hand)
    down = @args.inputs.mouse.down
    fresh = down && !@draw_deny_held
    @draw_deny_held = !!down
    return unless fresh
    return if draw_deny_active?
    return if @drag || @return_drag || @transition || battle_busy?
    hand.each_index do |index|
      next unless point_in?(down, hand_card_x(index, hand.length), Main::PLAYER_HAND_Y, Main::CARD_W, Main::CARD_H)
      @draw_deny_at = Kernel.tick_count
      return
    end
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
    flashing = draw_deny_flash?
    kind = flashing ? 'unavailable' : 'available'
    color = flashing ? [255, 0, 0] : [0, 220, 220]
    decks.each do |x|
      scene_primitives << { x: x, y: Main::PLAYER_HAND_Y, w: Main::CARD_W, h: Main::CARD_H, path: "sprites/nest/resources_b3e8b69/card_slots/frames/#{kind}_#{frame}.png", scale_quality_enum: 0 }
      glyph_cell_text(x + Main::CARD_W / 2, Main::PLAYER_HAND_Y + 81, @language == 'ru' ? 'ВЗЯТЬ' : 'DRAW', color)
      glyph_cell_text(x + Main::CARD_W / 2, Main::PLAYER_HAND_Y + 61, @language == 'ru' ? 'КАРТУ' : 'CARD', color)
    end
  end
end
