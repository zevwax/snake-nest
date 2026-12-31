# Cards and dice that leave the board. A card dropped anywhere - a discard pile,
# a slot of an encounter - flies there instead of blinking out of the place it
# came from, and the die that showed the health of a card off the board leaves on
# a flight of its own: it is thrown past the right edge of the screen. A flight
# always starts where the player let go of the card, so a drop never snaps back
# to the slot it was dragged out of. The rules hear about the move when the card
# lands, which is why a pile or a slot fills on the tick of the arrival and not
# on the tick of the drop.
#
# This lives in its own module body next to Main because mruby compiles every
# module body into one irep with a 256 symbol ceiling (docs/codegen-budget.md).
module SnakeNestBoardExit
  # A card takes a little over a second to reach the place it was dropped on:
  # sixty-four ticks is four times the sixteen the first attempt used, and the
  # drop reads as one move instead of a snap.
  EXIT_TICKS = 64
  # The same four-fold time for a card that travels to any other drop zone.
  CARD_FLIGHT_TICKS = 64
  # The die has further to go and is still leaving when the card lands.
  DIE_EXIT_TICKS = 136
  # Where a die sits in the face of a card, in author pixels: the card is 43x67
  # and the dice are drawn along its bottom, 16x32 each, the last one 27 pixels
  # from the left edge.
  DIE_ART_X = 43 - 16
  DIE_ART_W = 16
  DIE_ART_H = 32

  # One unit of either side becomes the shape the flight draws: the online view
  # hands string keys, the offline board symbol keys.
  def board_exit_unit(unit)
    return nil unless unit
    id = unit[:id] || unit['id']
    return nil unless id
    { id: id,
      foil: unit[:foil].nil? ? unit['foil'] : unit[:foil],
      hp: unit[:hp] || unit['hp'],
      entry: unit[:entry] || unit['entry'],
      dice_rolls: unit[:dice_rolls] || unit['dice_rolls'],
      max_hp: unit[:max_hp] || unit['max_hp'] }
  end

  # Sends a card off the board: details to its pile, and its dice off the screen.
  # online keeps the pile untouched, because the authoritative view already
  # carries the discard and a second write would double the card.
  # from is where the card was when the player let go of it: a card dragged off
  # the board must carry on from under the cursor and never jump back into the
  # slot it came from.
  def start_card_exit(unit, lane, enemy, online = false, from = nil)
    card = board_exit_unit(unit)
    return false unless card
    @dying ||= []
    @dying << { unit: card, id: card[:id], entry: card[:entry], target: enemy ? :enemy : :player,
                lane: lane, elapsed: 0, online: online,
                from_x: from && from[0], from_y: from && from[1] }
    start_die_exit(unit, lane, enemy, from)
    true
  end

  # A die leaves the board from the exact place it sat in the card face, then
  # flies past the right edge. A second die of a 2D6 card starts a little later.
  def start_die_exit(unit, lane, enemy, from = nil)
    starts = die_exit_starts(unit, lane, enemy, from)
    return false if starts.empty?
    @die_exits ||= []
    starts.each_with_index do |start, index|
      @die_exits << { x: start[0], y: start[1], value: start[2], enemy: enemy,
                      elapsed: -(index * 6) }
    end
    true
  end

  # Die positions follow the card face: the dice sit along the bottom edge, the
  # last one against the right side, and the enemy's face is turned by a half
  # turn, which mirrors both of those.
  def die_exit_starts(unit, lane, enemy, from = nil)
    rolls = dice_values(unit)
    return [] unless rolls.is_a?(Array)
    rolls = rolls.select { |value| value.is_a?(Integer) && value.between?(1, 6) }
    return [] if rolls.empty?
    step = rolls.length > 1 ? [(DIE_ART_X / (rolls.length - 1)), 16].min : 0
    slot_x = from ? from[0] : board_lane_x(lane)
    row_y = from ? from[1] : (enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y)
    rolls.each_with_index.map do |value, index|
      art_x = (DIE_ART_X - step * (rolls.length - 1) + index * step).round
      if enemy
        [slot_x + Main::CARD_W - ((art_x + DIE_ART_W) * Main::PIXEL_X),
         row_y + Main::CARD_H - (DIE_ART_H * Main::PIXEL_Y), value]
      else
        [slot_x + (art_x * Main::PIXEL_X), row_y, value]
      end
    end
  end

  def update_card_exits
    return unless @dying
    @dying.dup.each do |death|
      death[:elapsed] += animation_ticks(death)
      next if death[:elapsed] < EXIT_TICKS
      camera_shake
      unless death[:online]
        if death[:target] == :player
          @discard << copy_run_card(death[:entry] || death[:unit])
        else
          @enemy_discard << death[:id]
        end
      end
      @dying.delete(death)
    end
  end

  def update_die_exits
    return unless @die_exits
    @die_exits.each { |die| die[:elapsed] += animation_ticks(die) }
    @die_exits.reject! { |die| die[:elapsed] >= (die[:ticks] || DIE_EXIT_TICKS) }
    @die_exits = nil if @die_exits.empty?
  end

  # A card in the air between two rectangles. The drop empties the source at
  # once and the landing fills the target, so a card is never in two places at
  # once: the pile or the slot takes it on the tick it arrives.
  def start_card_flight(entry, from, to, w, h, land = nil, enemy = false, source = nil, dest = nil)
    return false unless entry && from && to
    @card_flights ||= []
    @card_flights << { unit: entry, id: entry[:id] || entry['id'], from_x: from[0], from_y: from[1],
                       to_x: to[0], to_y: to[1], w: w, h: h, enemy: enemy,
                       elapsed: 0, land: land, source: source, dest: dest }
    true
  end

  def update_card_flights
    return unless @card_flights
    @card_flights.dup.each do |flight|
      flight[:elapsed] += animation_ticks(flight)
      next if flight[:elapsed] < CARD_FLIGHT_TICKS
      @card_flights.delete(flight)
      card_flight_land(flight)
    end
    @card_flights = nil if @card_flights && @card_flights.empty?
  end

  # The rules hear about the move when the card lands. Nothing here draws: the
  # slot of an encounter asks this before it prints the card that stands in it,
  # so the card never shows twice in the air.
  def card_flight_land(flight)
    land = flight[:land]
    return unless land
    # Every flight that lands in a fixed place - a discard pile, a slot of an
    # encounter, the far side of a swap - settles with the same light shake.
    camera_shake
    case land[0]
    when :discard
      if land[1] == :enemy
        @enemy_discard << flight[:id] if @enemy_discard
      else
        @discard << (land[2] || copy_run_card(flight[:unit]))
      end
    when :slot
      @bonus_slots ||= Array.new(2)
      @bonus_slots[land[1]] = land[2]
      # The campfire is the one slot that answers a landing with a burst: the
      # card has reached the fire, so it burns away there.
      campfire_burn_start if @bonus_type == :remove
    when :swap
      # The card of the target slot was taken out of it at the drop; it flies
      # back to the slot the dragged card came from.
      @bonus_slots ||= Array.new(2)
      @bonus_slots[land[2]] = land[3]
      displaced = land[4]
      return unless displaced.is_a?(Integer) && @run_deck[displaced]
      start_card_flight(@run_deck[displaced], bonus_slot_rect(land[2]), bonus_slot_rect(land[1]),
                        Main::BONUS_SLOT_W, Main::BONUS_SLOT_H, [:slot, land[1], displaced],
                        false, [:bonus_slot, land[2]], [:bonus_slot, land[1]])
    when :twins_result
      # The child has reached the deck: the parents it was stitched from
      # leave the deck and the child takes their place at its end.
      result = @twins_result
      return unless result
      (@bonus_slots || []).select { |i| i.is_a?(Integer) }.sort.reverse.each do |i|
        @run_deck.delete_at(i) if @run_deck[i]
      end
      @run_deck << result
      @twins_result = nil
      complete_bonus
    end
  end

  # A card is in the air when it left this place or is on its way to it: either
  # way the screen must not print it there as well.
  def card_in_flight?(kind, index)
    return false unless @card_flights
    @card_flights.any? do |flight|
      card_flight_side?(flight[:source], kind, index) || card_flight_side?(flight[:dest], kind, index)
    end
  end

  def card_flight_side?(side, kind, index)
    side && side[0] == kind && side[1] == index
  end

  def update_board_exits
    update_card_exits
    update_die_exits
    update_card_flights
  end

  # The card flies to the pile it went to and keeps its own face; its health die
  # is no longer part of it, because that die is leaving the screen on its own.
  def render_card_exits
    return unless @dying
    @dying.each do |death|
      t = [[death[:elapsed].to_f / EXIT_TICKS, 0.0].max, 1.0].min
      eased = 1.0 - (1.0 - t) ** 2
      enemy = death[:target] == :enemy
      x = death[:from_x] || board_lane_x(death[:lane])
      y = death[:from_y] || (enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y)
      target_x = enemy ? Main::ENEMY_DISCARD_X : Main::RIGHT_PILE_X
      target_y = enemy ? Main::ENEMY_HAND_Y : Main::PLAYER_HAND_Y
      moving_x = x + (target_x - x) * eased
      moving_y = y + (target_y - y) * eased
      unit = death[:unit]
      if enemy
        enemy_card(moving_x, moving_y, unit[:id], unit[:foil], false, Main::CARD_W, Main::CARD_H,
                   nil, false, unit[:entry], nil)
      else
        card(moving_x, moving_y, unit[:id], unit[:foil], false, Main::CARD_W, Main::CARD_H,
             nil, false, unit[:entry], nil)
      end
    end
  end

  # The die keeps its final face and accelerates off the right edge, lifting a
  # little on the way so the flight reads even over a full board.
  def render_die_exits
    return unless @die_exits
    width = DIE_ART_W * Main::PIXEL_X
    height = DIE_ART_H * Main::PIXEL_Y
    @die_exits.each do |die|
      next if die[:elapsed].negative?
      t = [die[:elapsed].to_f / (die[:ticks] || DIE_EXIT_TICKS), 1.0].min
      eased = t * t
      x = die[:x] + ((Main::LOGICAL_W + 48) - die[:x]) * eased
      y = die[:y] + Math.sin(Math::PI * t) * 34
      draw_d6(x.round, y.round, die[:value], Main::D6_REVEAL_TICKS, width, die[:enemy])
    end
  end

  # Any other drop zone: the card keeps its face and eases into the rectangle it
  # was dropped on.
  def render_card_flights
    return unless @card_flights
    @card_flights.each do |flight|
      t = [[flight[:elapsed].to_f / CARD_FLIGHT_TICKS, 0.0].max, 1.0].min
      eased = 1.0 - (1.0 - t) ** 2
      x = flight[:from_x] + (flight[:to_x] - flight[:from_x]) * eased
      y = flight[:from_y] + (flight[:to_y] - flight[:from_y]) * eased
      unit = flight[:unit]
      if flight[:enemy]
        enemy_card(x, y, flight[:id], unit[:foil], false, flight[:w], flight[:h], nil, false, unit, nil)
      else
        card(x, y, flight[:id], unit[:foil], false, flight[:w], flight[:h], nil, false, unit, nil)
      end
    end
  end

  def render_board_exits
    render_card_exits
    render_die_exits
    render_card_flights
  end

  # The plate of a slot of an encounter, and the card of the pool that may be
  # dropped into it: both screens print their pool as a row of 100x155 cards.
  def bonus_slot_rect(i)
    return twins_slot_rect(i) if @bonus_type == :merge
    [Main::BONUS_SLOT_X[i], Main::BONUS_SLOT_Y, Main::BONUS_SLOT_W, Main::BONUS_SLOT_H]
  end

  # A mouth of the Twins is a slot of the stitch: sized for a card and
  # centred where the drop marks the mouth.
  def twins_slot_rect(i)
    cx, cy = Main::TWINS_SLOT_CENTERS[i]
    [cx - Main::CARD_W / 2, cy - Main::CARD_H / 2, Main::CARD_W, Main::CARD_H]
  end

  # The flower above the heads: the invisible slot where the stitched
  # child blooms before it is dragged into the deck.
  def twins_result_rect
    cx, cy = Main::TWINS_RESULT_CENTER
    [cx - Main::CARD_W / 2, cy - Main::CARD_H / 2, Main::CARD_W, Main::CARD_H]
  end

  def bonus_pool_rect(index, y)
    [190 + (index - (@bonus_page.to_i * 8)) * 110, y, 100, 155]
  end

  # Where the card was when it was let go: the drag draws it under the cursor,
  # so the flight has to start there or the card would jump.
  def bonus_drop_origin(drag, point)
    [point.x - drag[:dx].to_i, point.y - drag[:dy].to_i]
  end
end
