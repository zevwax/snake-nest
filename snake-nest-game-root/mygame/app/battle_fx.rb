# Battle presentation effects that keep their own symbol budget: plates spent
# on a played card, the hover flip of an opposing card and the glitch death of
# the hacker once the account email is linked.
module SnakeNestBattleFx
  # Roughly 1.6 seconds at DragonRuby's fixed 60 Hz.
  GLITCH_TICKS = 96
  GLITCH_CRUMBLE_TICKS = 48

  # Scales leave their slots, arc into the lane and fade out exactly where the
  # card is placed, so the cost is visible instead of silently disappearing.
  # Scales leave the plate when a card is played. Their flight is its own state
  # instead of a part of the queue step: it outlives the step, it never fades and
  # never shrinks (a flying scale keeps its alpha and its size), and it ends the
  # instant the token reaches the centre of the slot the card went to. The battle
  # screen draws the flights over the cards of the board but under the card that
  # is being played, so that card alone covers them.
  SCALE_FLIGHT_TICKS = 100   # four times the old 0.70 * 36 tick flight
  SCALE_FLIGHT_STAGGER = 17  # the scales leave the plate one after another
  SCALE_TOKEN_W = 30
  SCALE_TOKEN_H = 24

  def start_scale_flight(event, enemy = false)
    spent = (event[:cost] || 0).to_i
    return false if spent <= 0
    lane = event[:lane] || 0
    target_x = board_lane_x(lane) + Main::CARD_W / 2
    target_y = (enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y) + Main::CARD_H / 2
    @scale_flights ||= []
    spent.times do |i|
      x, y = battle_scale_destination(enemy, (event[:energy] || spent).to_i - 1 - i)
      @scale_flights << { from_x: x + SCALE_TOKEN_W / 2, from_y: y + SCALE_TOKEN_H / 2,
                          to_x: target_x, to_y: target_y, enemy: enemy,
                          elapsed: -(i * SCALE_FLIGHT_STAGGER) }
    end
    true
  end

  def update_scale_flights
    return unless @scale_flights
    @scale_flights.each { |flight| flight[:elapsed] += animation_ticks(flight) }
    @scale_flights.reject! { |flight| flight[:elapsed] >= SCALE_FLIGHT_TICKS }
    @scale_flights = nil if @scale_flights.empty?
  end

  def render_scale_flights
    return unless @scale_flights
    @scale_flights.each do |flight|
      next if flight[:elapsed].negative?
      t = [flight[:elapsed].to_f / SCALE_FLIGHT_TICKS, 1.0].min
      eased = 1.0 - (1.0 - t) ** 2
      x = flight[:from_x] + (flight[:to_x] - flight[:from_x]) * eased
      y = flight[:from_y] + (flight[:to_y] - flight[:from_y]) * eased + Math.sin(Math::PI * eased) * 26
      scene_primitives << { x: art_grid(x - SCALE_TOKEN_W / 2), y: art_grid(y - SCALE_TOKEN_H / 2),
                            w: SCALE_TOKEN_W, h: SCALE_TOKEN_H,
                            path: 'sprites/nest/resources_6b3a0f5/screens/battle/scale_token.png',
                            angle: flight[:enemy] ? 180 : 0, scale_quality_enum: 0 }
    end
  end

  # The cursor may travel from the card into its tooltip; both keep the flip.
  # The tooltip names the exact slot, so an identical card elsewhere on screen
  # (the opponent's copy of the same unit) keeps its own state.
  def card_fx(id, key, hovered)
    return [0.0, false, 0, 0] unless @render_enemy_card
    mouse = @args.inputs.mouse
    hold = @tip_rect && @tip_key == key &&
      point_in?(mouse, @tip_rect[0], @tip_rect[1], @tip_rect[2], @tip_rect[3])
    @card_flips ||= {}
    target = (hovered || hold) ? 1.0 : 0.0
    value = @card_flips[key] || 0.0
    value += (target - value) * 0.22
    value = 0.0 if target < 0.01 && value < 0.01
    @card_flips[key] = value
    tip = @tip_mouse || [0, 0]
    [value, !!hold, tip[0], tip[1]]
  end

  # An opposing card turns clockwise so it faces the player while hovered.
  # Every authoring pixel is two logical pixels, and the render scales the game
  # allows (1x, 1.5x, 2x...) keep that grid on whole screen pixels only while the
  # corner of a drawing sits on it. The hover lift and the eased attack offsets
  # are floats, so a card that is off the grid by half a pixel shows some texels
  # one screen pixel wider than others. Snapping the blit fixes the whole card:
  # frame, art, name, cost and dice.
  ART_GRID = 2

  def art_grid(value)
    (value.to_f / ART_GRID).round * ART_GRID
  end

  def card_draw(name, x, y, w, h, tilt, tint, flip)
    x = art_grid(x)
    y = art_grid(y)
    base = @render_enemy_card ? 180 : 0
    if flip.to_f > 0.001
      # The flip is the same planar turn as before, but projected: the hover
      # tilt of the player's cards applies here too, so an opposing card
      # turns in three dimensions exactly like a card of one's own.
      draw_card_perspective(name, x, y, w, h, tilt[0], tilt[1], tint, Math::PI * flip.to_f)
    elsif tilt[2] < 0.001
      scene_primitives << { x: x, y: y, w: w, h: h, path: name, angle: base,
        r: tint[0], g: tint[1], b: tint[2] }
    else
      draw_card_perspective(name, x, y, w, h, tilt[0], tilt[1], tint)
    end
  end

  def glitch_death_start
    return unless @enemy
    lane = @enemy.index { |unit| unit && unit[:id] == 'hacker' }
    return unless lane
    @glitch_death = { unit: @enemy[lane], lane: lane, started: Kernel.tick_count }
    @enemy[lane] = nil
    @progress_dirty = true
    play_sound('card_death')
  end

  # The caller feeds ticks, and tick_count is a Float in the player build: the
  # seed is cut to a whole number because Float has no bitwise &.
  def glitch_noise(seed)
    seed = seed.to_i
    ((seed + 1) * 1103515245 + 12345) & 0x3fffffff
  end

  # The card tears into offset RGB copies, then crumbles into falling shards.
  def render_glitch_death
    death = @glitch_death
    return unless death
    elapsed = Kernel.tick_count - death[:started]
    if elapsed >= GLITCH_TICKS
      @glitch_death = nil
      return
    end
    x = board_lane_x(death[:lane])
    y = Main::ENEMY_ROW_Y
    glitch_card_target(death[:unit])
    progress = elapsed.to_f / GLITCH_TICKS
    copies = elapsed < 12 ? 1 : 3
    copies.times do |i|
      seed = glitch_noise(elapsed * 7 + i * 31)
      first = i == 0
      dx = first ? (seed % 3) - 1 : (seed % 9) - 4
      dy = first ? 0 : ((seed / 9) % 7) - 3
      tint = first ? [255, 255, 255] : (i == 1 ? [255, 30, 80] : [0, 200, 255])
      alpha = first ? 255 : [80, (200 - progress * 140).to_i].max
      scene_primitives << { x: x + dx, y: y + dy, w: Main::CARD_W, h: Main::CARD_H,
        path: :nest_glitch_card, angle: 180, r: tint[0], g: tint[1], b: tint[2],
        a: alpha, scale_quality_enum: 0 }
    end
    3.times do |i|
      seed = glitch_noise(elapsed * 11 + i * 53)
      rect(x + (seed % 36), y + ((seed / 36) % 58), 6 + (seed % 26), 2,
           [i.odd? ? 255 : 0, 255, 255], 200)
    end
    return if elapsed < GLITCH_CRUMBLE_TICKS
    fall = (elapsed - GLITCH_CRUMBLE_TICKS).to_f / (GLITCH_TICKS - GLITCH_CRUMBLE_TICKS)
    7.times do |i|
      seed = glitch_noise(i * 17 + 5)
      sx = seed % 30
      sy = (seed / 30) % 52
      scene_primitives << { x: (x + sx + ((sx - 15) * fall)).round,
        y: (y + sy + fall * (24 + seed % 44)).round, w: 8, h: 8,
        path: :nest_glitch_card, source_x: sx, source_y: sy, source_w: 8, source_h: 8,
        a: (255 * (1.0 - fall)).round, scale_quality_enum: 0 }
    end
  end

  def glitch_card_target(unit)
    target = @args.outputs[:nest_glitch_card]
    target.w = 43
    target.h = 67
    target.background_color = [0, 0, 0, 0]
    primitives = target.primitives
    primitives << { x: 0, y: 0, w: 43, h: 67,
      path: 'sprites/nest/resources_01ed866/card/card_frame.png', scale_quality_enum: 0 }
    resource_card_art(primitives, unit[:id])
    card_vertical_name(primitives, translate(Main::CARDS[unit[:id]][:name]))
  end
end
