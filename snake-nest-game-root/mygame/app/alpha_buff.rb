# Presentation of the existing ALPHA adjacency rule, never changes combat data.
module SnakeNestAlphaBuff
  ALPHA_BUFF_TICKS = 120
  ALPHA_REVEAL_TICK = 80

  def alpha_board(owner, online)
    online ? (@net_visual && @net_visual[owner.to_s] && @net_visual[owner.to_s]['board']) : (owner == :enemy ? @enemy : @player)
  end

  def alpha_bonus(board, lane)
    return 0 unless board && board[lane]
    glitch_adjacent_lanes(lane).inject(0) { |n, i| n + (board[i] ? sigil_count(board[i], 'ALPHA') : 0) }
  end

  # Only relations involving the newly placed card can have appeared.
  def queue_alpha_after_placement(owner, lane, online)
    board = alpha_board(owner, online)
    return unless board && board[lane]
    events = []
    glitch_adjacent_lanes(lane).each do |other|
      next unless board[other]
      sigil_count(board[other], 'ALPHA').times { events << { type: :alpha_buff, owner: owner, source_lane: other, lane: lane, duration: ALPHA_BUFF_TICKS } }
      sigil_count(board[lane], 'ALPHA').times { events << { type: :alpha_buff, owner: owner, source_lane: lane, lane: other, duration: ALPHA_BUFF_TICKS } }
    end
    queue = online ? @net_steps : @animation_queue
    events.reverse.each { |event| queue.unshift(event) }
  end

  def alpha_context(unit)
    return nil unless unit
    online = @screen == :online_battle
    owners = online ? [:me, :enemy] : [:player, :enemy]
    owners.each do |owner|
      board = alpha_board(owner, online)
      next unless board
      lane = board.index { |item| item && item.equal?(unit) }
      return [owner, lane, board, online] unless lane.nil?
    end
    nil
  end

  def card_board_attack(unit)
    context = alpha_context(unit)
    return nil unless context
    owner, lane, board, online = context
    current = online ? @net_animation : @animation
    queue = online ? @net_steps : @animation_queue
    pending = (queue || []).count { |e| e[:type] == :alpha_buff && e[:owner] == owner && e[:lane] == lane }
    pending += 1 if current && current[:type] == :alpha_buff && current[:owner] == owner && current[:lane] == lane && (current[:elapsed] || 0) < ALPHA_REVEAL_TICK
    [unit_attack(unit, board) + alpha_bonus(board, lane) - pending, 0].max
  end

  def render_alpha_buff(online, view = nil)
    event = online ? @net_animation : @animation
    return unless event && event[:type] == :alpha_buff
    elapsed = event[:elapsed] || 0
    enemy = event[:owner] == :enemy
    source_lane = online ? online_lane(view, event[:source_lane]) : event[:source_lane]
    target_lane = online ? online_lane(view, event[:lane]) : event[:lane]
    source_x, target_x = board_lane_x(source_lane), board_lane_x(target_lane)
    y = enemy ? Main::ENEMY_ROW_Y : Main::PLAYER_ROW_Y
    if elapsed < 35
      border(source_x + 4, y + 8, Main::CARD_W - 8, Main::CARD_H - 16, [0, 240, 240])
    elsif elapsed < ALPHA_REVEAL_TICK
      t = (elapsed - 35).to_f / (ALPHA_REVEAL_TICK - 35)
      x = source_x + Main::CARD_W / 2 + (target_x - source_x) * t
      rect(x.round - 4, y + 65, 8, 8, [0, 255, 255])
      rect((x - 12).round, y + 68, 4, 4, [0, 180, 180])
    else
      border(target_x + 4, y + 8, Main::CARD_W - 8, Main::CARD_H - 16, [0, 240, 240])
      rect(target_x + 34, y + 92, 30, 20, [0, 0, 0], 230)
      label(target_x + 36, y + 109, '+1', 16, [0, 255, 255])
    end
  end

  def empty_burn?(event, online)
    return false unless event && event[:type] == :phase_burn
    if online
      side = @net_visual && @net_visual[event[:owner].to_s]
      side && side['energy'].to_i <= 0
    else
      (event[:owner] == :enemy ? @enemy_energy : @energy).to_i <= 0
    end
  end

  # The burn row is never dropped from the queue: a side with nothing to burn
  # keeps its turn in the list, the phase is marked as skipped, and it lasts
  # only as long as the caption beside it needs to appear and go away.
  def mark_skipped_burn!(event, online)
    return false unless event && event[:type] == :phase_burn && !event[:skipped]
    return false unless empty_burn?(event, online)
    event[:skipped] = true
    event[:elapsed] = 0
    event[:duration] = SnakeNestBattlePhases::PHASE_SKIP_TICKS
    true
  end
end
