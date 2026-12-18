# Cards and dice that leave the board. A card that goes to a discard pile flies
# there instead of blinking out of its slot, and the die that showed the health
# of that card leaves the board on a flight of its own: it is thrown past the
# right edge of the screen. Both are pure presentation: the rules have already
# taken the card off the board when the flight starts.
#
# This lives in its own module body next to Main because mruby compiles every
# module body into one irep with a 256 symbol ceiling (docs/codegen-budget.md).
module SnakeNestBoardExit
  # A dying card has always taken sixteen ticks to reach its pile.
  EXIT_TICKS = 16
  # The die has further to go and is still leaving when the card lands.
  DIE_EXIT_TICKS = 34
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
  def start_card_exit(unit, lane, enemy, online = false)
    card = board_exit_unit(unit)
    return false unless card
    @dying ||= []
    @dying << { unit: card, id: card[:id], entry: card[:entry], target: enemy ? :enemy : :player,
                lane: lane, elapsed: 0, online: online }
    start_die_exit(unit, lane, enemy)
    true
  end

  # A die leaves the board from the exact place it sat in the card face, then
  # flies past the right edge. A second die of a 2D6 card starts a little later.
  def start_die_exit(unit, lane, enemy)
    starts = die_exit_starts(unit, lane, enemy)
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
  def die_exit_starts(unit, lane, enemy)
    rolls = dice_values(unit)
    return [] unless rolls.is_a?(Array)
    rolls = rolls.select { |value| value.is_a?(Integer) && value.between?(1, 6) }
    return [] if rolls.empty?
    step = rolls.length > 1 ? [(DIE_ART_X / (rolls.length - 1)), 16].min : 0
    slot_x = board_lane_x(lane)
    rolls.each_with_index.map do |value, index|
      art_x = (DIE_ART_X - step * (rolls.length - 1) + index * step).round
      if enemy
        [slot_x + Main::CARD_W - ((art_x + DIE_ART_W) * Main::PIXEL_X),
         Main::ENEMY_ROW_Y + Main::CARD_H - (DIE_ART_H * Main::PIXEL_Y), value]
      else
        [slot_x + (art_x * Main::PIXEL_X), Main::PLAYER_ROW_Y, value]
      end
    end
  end

  def update_card_exits
    return unless @dying
    @dying.dup.each do |death|
      death[:elapsed] += 1
      next if death[:elapsed] < EXIT_TICKS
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
    @die_exits.each { |die| die[:elapsed] += 1 }
    @die_exits.reject! { |die| die[:elapsed] >= DIE_EXIT_TICKS }
    @die_exits = nil if @die_exits.empty?
  end

  def update_board_exits
    update_card_exits
    update_die_exits
  end

  # The card flies to the pile it went to and keeps its own face; its health die
  # is no longer part of it, because that die is leaving the screen on its own.
  def render_card_exits
    return unless @dying
    @dying.each do |death|
      t = [[death[:elapsed].to_f / EXIT_TICKS, 0.0].max, 1.0].min
      eased = 1.0 - (1.0 - t) ** 2
      enemy = death[:target] == :enemy
      x = board_lane_x(death[:lane])
      y = enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y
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
      t = [die[:elapsed].to_f / DIE_EXIT_TICKS, 1.0].min
      eased = t * t
      x = die[:x] + ((Main::LOGICAL_W + 48) - die[:x]) * eased
      y = die[:y] + Math.sin(Math::PI * t) * 34
      draw_d6(x.round, y.round, die[:value], Main::D6_REVEAL_TICKS, width, die[:enemy])
    end
  end

  def render_board_exits
    render_card_exits
    render_die_exits
  end
end
