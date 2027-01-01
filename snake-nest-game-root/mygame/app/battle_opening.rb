# The opening of a battle. Nothing is on the table yet: no plate, no phase, no
# card in a hand. Both players are dealt at once - three cards of the main deck
# and one of the side deck each - and then a die of each side is placed in the
# middle of its four slots and tossed. The two faces are drawn up front and are
# never equal, so the roll always names a first player: the red caption blinks
# four times between the winning die and the hearts of its side, the dice leave
# the table over the right edge of the screen and the phase list lights the +2
# Scales of the winner. Play then runs as usual from that phase.
#
# This lives in its own module body next to Main because mruby compiles every
# module body into one irep with a 256 symbol ceiling (docs/codegen-budget.md).
module SnakeNestBattleOpening
  # Both hands travel at the same time and the last card lands on the last tick.
  OPENING_DEAL_TICKS = 44
  # The six roll frames of the imported die art: the face shows on this tick.
  TOSS_ROLL_TICKS = 54
  # The same flash as the refused deck slot: four half blinks of nine ticks.
  TOSS_BLINKS = 4
  TOSS_BLINK_HALF = 9
  TOSS_CAPTION_TICKS = TOSS_BLINKS * TOSS_BLINK_HALF * 2
  # The two dice leave together and are gone by the last tick of the step.
  TOSS_EXIT_TICKS = 48
  TOSS_TICKS = TOSS_ROLL_TICKS + TOSS_CAPTION_TICKS + TOSS_EXIT_TICKS
  CAPTION_COLOR = [255, 0, 0]
  # The hearts sit just outside the card row of their side.
  PLAYER_HEARTS_Y = 194
  ENEMY_HEARTS_Y = 496
  HEART_H = 28

  # Three cards of the main deck and one of the side deck for each side. The
  # hands stay empty while the cards are in the air and fill on the landing.
  def opening_deal(event)
    player = []
    3.times do
      entry = @draw.shift
      next unless entry
      player << { id: card_id(entry), foil: card_foil?(entry), entry: copy_run_card(entry), source: :main }
    end
    player << { id: 'mouse', foil: false, entry: nil, source: :side }
    enemy = []
    3.times do
      id = @enemy_draw.shift
      next unless id
      enemy << { id: id, source: :main }
    end
    enemy << { id: 'mouse', source: :side }
    event[:deal] = { player: player, enemy: enemy }
  end

  def opening_deal_land(event)
    deal = event[:deal]
    return unless deal
    deal[:player].each { |card| @hand << (card[:entry] || { id: card[:id], foil: card[:foil] }) }
    deal[:enemy].each { |card| @enemy_hand << card[:id] }
    play_card_sound
  end

  # Two different faces, so the roll always names a first player: the higher one
  # goes to the side that starts. A test pins both through @opening_toss_values
  # and @opening_first, because a side that starts changes every timeline.
  def opening_toss_values
    pinned = @opening_toss_values
    return pinned if pinned.is_a?(Array) && pinned.length == 2 && pinned[0] != pinned[1]
    first = rand(6) + 1
    others = (1..6).select { |value| value != first }
    [first, others[rand(others.length)]]
  end

  def opening_first_side
    return @opening_first if @opening_first == :player || @opening_first == :enemy
    rand(2) < 1 ? :player : :enemy
  end

  def opening_toss(event)
    first, second = opening_toss_values
    high, low = first > second ? [first, second] : [second, first]
    winner = opening_first_side
    event[:toss] = { winner: winner,
                     player: winner == :player ? high : low,
                     enemy: winner == :enemy ? high : low,
                     exited: false }
    play_sound('on_die_rolling_animation_started')
  end

  # The die stands in the middle of the four slots of its side.
  def opening_toss_die_x
    Main::LOGICAL_W / 2 - (SnakeNestBoardExit::DIE_ART_W * Main::PIXEL_X) / 2
  end

  def opening_toss_die_y(enemy)
    row = enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y
    row + Main::CARD_H / 2 - (SnakeNestBoardExit::DIE_ART_H * Main::PIXEL_Y) / 2
  end

  # The strip between the tossed die and the hearts of the same player.
  def opening_caption_y(enemy)
    enemy ? ENEMY_HEARTS_Y - 5 : PLAYER_HEARTS_Y + HEART_H + 26
  end

  # The caption is gone when the dice start to move: both leave together.
  def update_opening_toss(event)
    return unless event && event[:type] == :toss && event[:toss]
    toss = event[:toss]
    return if toss[:exited]
    return if event[:elapsed] < TOSS_ROLL_TICKS + TOSS_CAPTION_TICKS
    toss[:exited] = true
    @die_exits ||= []
    [:player, :enemy].each do |side|
      enemy = side == :enemy
      @die_exits << { x: opening_toss_die_x, y: opening_toss_die_y(enemy), value: toss[side],
                      enemy: enemy, elapsed: 0, ticks: TOSS_EXIT_TICKS }
    end
  end

  # The list has no row while the intro runs, so its first phase would land
  # without the beat that dims the board. The anim is opened on the row of that
  # phase: the highlight is already there, the dim comes up over it and lifts
  # when the beat ends, and only then does the phase put its scales down. The
  # beat is opened by the render that first shows the row, because a beat that
  # nothing draws would hold the queue for good.
  def opening_arm_phase_beat(drawn_index)
    @phase_anim = { index: drawn_index, position: drawn_index.to_f, from: drawn_index.to_f,
                    target: drawn_index.to_f, elapsed: 0,
                    span: SnakeNestBattlePhases::PHASE_SLIDE_TICKS, dark: 0.0 }
  end

  # The dice have left the table: the screen darkens on the phase list and the
  # +2 Scales of the winner arrives first. A player who lost the roll waits one
  # full turn of the opponent, resolved by the normal enemy steps.
  def opening_toss_land(event)
    toss = event[:toss]
    return unless toss
    @opening_beat_pending = true
    if toss[:winner] == :player
      @energy = 2
      @animation_queue << { type: :phase_begin, owner: :player, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
      @message = 'Drag a card onto an empty lane.'
    else
      @enemy_energy = 2
      @animation_queue << { type: :enemy_begin, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
      @animation_queue << { type: :enemy_plan, duration: 1 }
      @animation_queue << { type: :enemy_play, duration: 36 }
      @animation_queue << { type: :enemy_phase, duration: 1 }
      @message = 'The opponent goes first.'
    end
  end

  # No phase is selected while the cards are dealt and the dice are in the air.
  def opening_intro?
    return false unless @screen == :battle
    event = @animation || (@animation_queue && @animation_queue[0])
    event && [:deal_all, :toss].include?(event[:type])
  end

  def render_opening_deal(event)
    deal = event[:deal]
    return unless deal
    progress = [event[:elapsed].to_f / event[:duration], 1.0].min
    eased = 1.0 - (1.0 - progress) ** 3
    count = deal[:player].length
    deal[:player].each_with_index do |face, index|
      source_x = face[:source] == :side ? Main::SIDE_PILE_X : Main::LEFT_PILE_X
      x = source_x + (hand_card_x(index, count) - source_x) * eased
      if face[:source] == :side
        card_back(x, Main::PLAYER_HAND_Y, Main::CARD_W, Main::CARD_H, false, nil, 1.0, path: Main::SIDE_DECK_BACK_PATH)
      else
        card(x, Main::PLAYER_HAND_Y, face[:id], face[:foil], false, Main::CARD_W, Main::CARD_H, nil, false, face[:entry], nil, :draw_preview)
      end
    end
    count = deal[:enemy].length
    deal[:enemy].each_with_index do |face, index|
      source_x = face[:source] == :side ? Main::ENEMY_SIDE_X : Main::ENEMY_MAIN_X
      x = source_x + (enemy_hand_card_x(index, count) - source_x) * eased
      if face[:source] == :side
        card_back(x, Main::ENEMY_HAND_Y, Main::CARD_W, Main::CARD_H, true, nil, 1.0, path: Main::SIDE_DECK_BACK_PATH)
      else
        card_back(x, Main::ENEMY_HAND_Y, Main::CARD_W, Main::CARD_H, true)
      end
    end
  end

  def render_opening_toss(event)
    toss = event[:toss]
    return unless toss
    elapsed = (event[:elapsed] || 0).to_i
    return if elapsed >= TOSS_ROLL_TICKS + TOSS_CAPTION_TICKS
    width = SnakeNestBoardExit::DIE_ART_W * Main::PIXEL_X
    [:player, :enemy].each do |side|
      enemy = side == :enemy
      draw_d6(opening_toss_die_x, opening_toss_die_y(enemy), toss[side],
              elapsed + Main::D6_FLIGHT_TICKS + Main::D6_HOLD_TICKS, width, enemy)
    end
    return if elapsed < TOSS_ROLL_TICKS
    # Arithmetic only, like the refused deck slot: a half blink lasts nine ticks.
    return unless ((elapsed - TOSS_ROLL_TICKS) / TOSS_BLINK_HALF) % 2 < 1
    label(Main::LOGICAL_W / 2, opening_caption_y(toss[:winner] == :enemy), translate('FIRST PLAYER'), 18, CAPTION_COLOR, 1)
  end
end
