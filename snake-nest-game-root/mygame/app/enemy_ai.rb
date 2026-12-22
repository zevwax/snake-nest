# The offline duelist. One turn it may place a single card, so the whole
# character of a difficulty lives in which card goes to which lane:
#
#   TUTORIAL  the training partner: any legal card, in any legal lane.
#   NOVICE  now and then a gross mistake: a DOUBLET in an edge lane, where one
#           of its two attacks is swallowed by the wall, or a turn spent on
#           nothing so the plates of the burned hand just go out.
#   SENIOR  never a gross mistake, but a plain move slips in now and then.
#   EXPERT  plays the combinations (an ALPHA next to a DOUBLET is worth two
#           attacks, not one) and only rarely slips.
#
# The opponent never cheats: it reads the same boards the attacks use.
module SnakeNestEnemyAI
  ENEMY_SLIP = { tutorial: 1.0, novice: 0.5, senior: 0.25, expert: 0.08 }.freeze
  ENEMY_COMBO = { tutorial: 0.0, novice: 0.0, senior: 1.0, expert: 2.5 }.freeze
  # A kill is worth more than the damage itself, a heart more than a body.
  ENEMY_KILL_BONUS = 2.0
  ENEMY_HEART_VALUE = 1.5

  def enemy_level(difficulty)
    level = difficulty || :novice
    SnakeNestEnemyAI::ENEMY_SLIP.key?(level) ? level : :novice
  end

  # The play of this turn: [hand index, lane], or nil when the opponent spends
  # the turn without placing anything.
  def enemy_pick_play(difficulty = @run_difficulty)
    hand = @enemy_hand || []
    level = enemy_level(difficulty)
    moves = enemy_legal_moves(hand)
    return nil if moves.empty?
    case level
    when :tutorial then moves.sample
    when :novice then enemy_novice_play(moves, hand)
    when :senior then rand < ENEMY_SLIP[:senior] ? moves.sample : enemy_best_move(moves, hand, level)
    else rand < ENEMY_SLIP[:expert] ? moves.sample : enemy_best_move(moves, hand, level)
    end
  end

  # The stranger of the box, in the lane it is worth the most. The box promises
  # that the next battle holds this enemy, so it is brought on the first turn
  # the opponent can pay for it - the hand was already pitched for it by the
  # plan of the turn.
  def next_box_move
    return nil unless next_box_playable?
    data = Main::CARDS[@next_card]
    return nil unless data
    return nil if data[:cost].to_i > @enemy_energy.to_i
    lanes = (0...Main::LANES).to_a.select { |lane| allowed_lane?(@enemy, lane) }
    return nil if lanes.empty?
    level = enemy_level(@run_difficulty)
    [:box, lanes.max_by { |lane| enemy_move_value(@next_card, lane, level) }]
  end

  # Every card of the hand that fits the plates of this turn, in every lane the
  # opponent may still take.
  def enemy_legal_moves(hand)
    energy = @enemy_energy.to_i
    lanes = (0...Main::LANES).to_a.select { |lane| allowed_lane?(@enemy, lane) }
    return [] if lanes.empty?
    hand.each_with_index.flat_map do |id, index|
      data = Main::CARDS[id]
      next [] unless data && data[:cost].to_i <= energy
      lanes.map { |lane| [index, lane] }
    end
  end

  def enemy_novice_play(moves, hand)
    return moves.sample if rand >= ENEMY_SLIP[:novice]
    edge = moves.find { |index, lane| hand[index] == 'double' && enemy_edge_lane?(lane) }
    edge || nil
  end

  def enemy_edge_lane?(lane)
    lane == 0 || lane == Main::LANES - 1
  end

  # The best move of the board, with every equally good choice still possible.
  def enemy_best_move(moves, hand, level)
    scored = moves.map { |index, lane| [enemy_move_value(hand[index], lane, level), index, lane] }
    best = scored.map(&:first).max
    pick = scored.select { |value, _index, _lane| value >= best - 0.001 }.sample
    [pick[1], pick[2]]
  end

  # What placing this card in this lane is worth right now.
  def enemy_move_value(id, lane, level)
    data = Main::CARDS[id]
    # The placed card is not on the board yet, so its ALPHA neighbours are
    # counted here the way attack_one counts them for a card already down.
    attack = data[:atk].to_i + enemy_lane_alpha(@enemy, lane)
    flying = sigil_count(id, 'FLYING') > 0
    value = 0.0
    enemy_attack_lanes(id, lane).each do |target_lane|
      # A wall swallows the attack of a DOUBLET in an edge lane.
      next if target_lane < 0 || target_lane >= Main::LANES
      victim = flying ? nil : (@player && @player[target_lane])
      if victim.nil?
        # An empty lane is a way to the heart: no body stands in the way.
        value += attack + ENEMY_HEART_VALUE
        next
      end
      damage = enemy_damage_to(id, victim, attack)
      value += damage
      value += ENEMY_KILL_BONUS if damage >= enemy_victim_hp(victim)
    end
    value + (enemy_alpha_gain(id, lane) * ENEMY_COMBO[level])
  end

  # The lanes this card attacks from that lane: a DOUBLET swings both ways, and
  # the wall swallows the swing that runs off the board.
  def enemy_attack_lanes(id, lane)
    return [lane] if sigil_count(id, 'FLYING') > 0
    lanes = sigil_count(id, 'DIAGONAL') > 0 ? [lane - 1, lane + 1] : [lane]
    lanes.select { |other| other >= 0 && other < Main::LANES }
  end

  def enemy_damage_to(id, victim, attack)
    return 0 if attack <= 0
    return enemy_victim_hp(victim) if sigil_count(id, 'POISON') > 0
    [attack - sigil_count(victim, 'ARMOR'), 0].max
  end

  def enemy_victim_hp(victim)
    (victim[:hp] || victim['hp'] || 0).to_i
  end

  # How much ALPHA stands beside a lane of a board.
  def enemy_lane_alpha(board, lane)
    glitch_adjacent_lanes(lane).inject(0) do |sum, other|
      ally = board && board[other]
      sum + (ally ? sigil_count(ally, 'ALPHA') : 0)
    end
  end

  # An ALPHA lifts every neighbour: a DOUBLET next to it attacks twice.
  def enemy_alpha_gain(id, lane)
    return 0.0 unless sigil_count(id, 'ALPHA') > 0
    glitch_adjacent_lanes(lane).inject(0.0) do |sum, other|
      ally = @enemy && @enemy[other]
      next sum unless ally
      sum + (sigil_count(ally, 'DIAGONAL') > 0 ? 2.0 : 1.0)
    end
  end
end
