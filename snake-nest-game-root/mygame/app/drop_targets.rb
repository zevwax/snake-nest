module SnakeNestDropTargets
  def glitch_adjacent_lanes(lane)
    case lane
    when 4 then [0]
    when 5 then [3]
    when 0 then [4, 1]
    when 3 then [2, 5]
    else [lane - 1, lane + 1]
    end
  end

  def deck_hand_drag?
    @drag && [:offline_main_deck, :offline_side_deck, :online_main_deck, :online_side_deck].include?(@drag[:kind])
  end

  def deck_hand_drop_targets
    return [] if @transition
    kind = @drag[:kind]
    side = kind == :offline_side_deck || kind == :online_side_deck
    if kind == :offline_main_deck || kind == :offline_side_deck
      return [] unless @screen == :battle && !battle_busy?
      return [] if !side && (!@draw || @draw.empty?)
    else
      return [] unless @screen == :online_battle && @net_view && @net_view['status'] == 'playing' && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
      return [] unless @net_view['me']
      return [] if !side && (@net_view['me']['deck'] || []).empty?
    end
    [{ x: Main::HAND_LEFT, y: Main::PLAYER_HAND_Y, w: Main::HAND_RIGHT - Main::HAND_LEFT, h: Main::CARD_H, kind: :hand, reason: nil }]
  end

  # Outline the actual drop hitbox without stretching card-slot sprites or
  # moving the hand artwork. Four thin segments remain visible over cards.
  def render_deck_hand_outline(target)
    x, y, w, h = target[:x], target[:y], target[:w], target[:h]
    phase = (Kernel.tick_count / 6).to_i % 6
    alpha = [145, 170, 200, 235, 200, 170][phase]
    color = [0, 255, 255]
    rect(x, y, w, 2, color, alpha)
    rect(x, y + h - 2, w, 2, color, alpha)
    rect(x, y, 2, h, color, alpha)
    rect(x + w - 2, y, 2, h, color, alpha)
  end

  # Classify the same destinations and restrictions used by perform_card_drop.
  # Online lane indices are mirrored for player 2.
  def battle_drop_targets
    return [] unless @drag && Main::CARDS[@drag[:id]]
    return deck_hand_drop_targets if deck_hand_drag?
    kind, index, id = @drag[:kind], @drag[:index], @drag[:id]
    hand = kind == :offline_hand || kind == :online_hand
    board = kind == :offline_board || kind == :online_board
    reasons = []
    discard_reason = nil
    if kind == :offline_hand && @screen == :battle && !battle_busy? && card_id(@hand[index]) == id
      Main::LANES.times do |i|
        reasons << if @player[i]
          :occupied
        elsif !allowed_lane?(@player, i)
          :siren
        elsif Main::CARDS[id][:cost] > @energy
          :energy
        end
      end
      discard_reason = :discard if sigil_count(@hand[index], 'BALLAST') > 0
    elsif kind == :offline_board && @screen == :battle && !battle_busy? && @player[index] && @player[index][:id] == id
      discard_reason = :discard if sigil_count(@player[index], 'BALLAST') > 0
    elsif (kind == :online_hand || kind == :online_board) && @screen == :online_battle && @net_view && @net_view['status'] == 'playing' && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
      me, enemy = @net_view['me'], @net_view['enemy']
      return [] unless me && enemy && me['board'] && enemy['board']
      if hand
        return [] unless me['hand'] && me['hand'][index] == id
        required = (0...Main::LANES).select { |n| enemy['board'][n] && enemy['board'][n]['id'] == 'siren' && !me['board'][n] }
        Main::LANES.times do |visual_lane|
          lane = online_lane(@net_view, visual_lane)
          reasons << if me['board'][lane]
            :occupied
          elsif !required.empty? && !required.include?(lane)
            :siren
          elsif Main::CARDS[id][:cost] > me['energy'].to_i
            :energy
          end
        end
      else
        return [] unless me['board'][index] && me['board'][index]['id'] == id
        discard_reason = :discard if id == 'hacker'
      end
    else
      return []
    end
    targets = []
    if hand
      Main::LANES.times do |i|
        targets << { x: board_lane_x(i), y: Main::PLAYER_ROW_Y, w: Main::CARD_W, h: Main::CARD_H, kind: :lane, lane: i, reason: reasons[i] }
      end
    end
    if kind == :offline_hand && sigil_count(@hand[index], 'GLITCH') > 0
      [4, 5].each do |lane|
        reason = if @player[lane]
          :occupied
        elsif !allowed_lane?(@player, lane)
          :siren
        elsif Main::CARDS[id][:cost] > @energy
          :energy
        end
        targets << { x: board_lane_x(lane), y: Main::PLAYER_ROW_Y, w: Main::CARD_W, h: Main::CARD_H, kind: :lane, lane: lane, reason: reason }
      end
    end
    if kind == :online_hand && id == 'glitch_hacker'
      [4, 5].each do |visual_lane|
        lane = online_lane(@net_view, visual_lane)
        reason = if @net_view['me']['board'][lane]
          :occupied
        elsif (0...Main::LANES).any? { |n| @net_view['enemy']['board'][n] && @net_view['enemy']['board'][n]['id'] == 'siren' && !@net_view['me']['board'][n] }
          :siren
        elsif Main::CARDS[id][:cost] > @net_view['me']['energy'].to_i
          :energy
        end
        targets << { x: board_lane_x(visual_lane), y: Main::PLAYER_ROW_Y, w: Main::CARD_W, h: Main::CARD_H, kind: :lane, lane: visual_lane, reason: reason }
      end
    end
    targets << { x: Main::RIGHT_PILE_X, y: Main::PLAYER_HAND_Y, w: Main::CARD_W, h: Main::CARD_H, kind: :discard,
                 reason: discard_reason, payout: discard_reason ? nil : discard_plates_for_drag } if hand || board
    # The lesson shows one destination at a time: the discard slot while the
    # Mouse is pitched, the lanes of the table once it stands.
    if @tutorial && @tutorial_step != :free
      targets = case @tutorial_step
                when :discard then targets.select { |t| t[:kind] == :discard }
                when :table then targets.select { |t| t[:kind] == :lane }
                else []
                end
    end
    targets
  end

  DROP_REASON_LINES = {
    energy: ['Need', 'more', 'scales'],
    occupied: ['Slot', 'taken'],
    siren: ['Siren', 'lane', 'only'],
    discard: ['This card', 'cannot be', 'discarded']
  }

  # The discard slot is the one destination that pays, so its box says what the
  # card under the cursor is worth. A card of the table is worth two plates; a
  # card of the hand one, unless it carries NUTRITIOUS, which doubles the
  # hand-discard reward. The drop and the caption both read this rule, so the
  # number on screen is the number the engine pays.
  DISCARD_BOARD_PLATES = 2
  DISCARD_HAND_BASE = 1
  DISCARD_HINT = 'Pitch a card to gain 2 scales'.freeze

  def discard_hand_plates(entry)
    [DISCARD_HAND_BASE, sigil_count(entry, 'NUTRITIOUS') * 2].max
  end

  def discard_plates_for_drag(drag = @drag)
    return DISCARD_BOARD_PLATES unless drag
    case drag[:kind]
    when :offline_hand then discard_hand_plates(@hand[drag[:index]])
    when :offline_board then DISCARD_BOARD_PLATES
    when :online_hand then DISCARD_HAND_BASE
    else DISCARD_BOARD_PLATES
    end
  end

  def discard_hint_text(plates)
    "Pitch a card to gain #{plates} scale#{plates == 1 ? '' : 's'}"
  end

  # The dashed box belongs to the table, not to the card: it goes over the table
  # and the slot art and under every card, so a card covers the dashes instead
  # of being crossed by them. The screens call this right after the table.
  def render_battle_drop_boxes
    battle_drop_targets.each do |target|
      next if target[:kind] == :hand
      dashed_drop_box(target[:x], target[:y], target[:w], target[:h], target[:reason])
    end
  end

  # One dashed box: the drop's six frames at the drop's pace, the available
  # frame while a drop would be taken and the unavailable one while it would
  # be refused - on the table of a battle and on the slot of the campfire alike.
  def dashed_drop_box(x, y, w, h, reason = nil)
    frame = ((Kernel.tick_count / 6).to_i % 6).to_s.rjust(2, '0')
    scene_primitives << { x: x, y: y, w: w, h: h,
      path: "sprites/nest/resources_b3e8b69/card_slots/frames/#{reason ? 'unavailable' : 'available'}_#{frame}.png", scale_quality_enum: 0 }
  end

  # The caption of a box stays above the cards: it belongs to the box, but it has
  # to be readable over whatever sits in the slot. A refused drop names the
  # reason in red; the discard slot, which always takes the card, says what it
  # pays instead.
  def render_battle_drop_captions
    battle_drop_targets.each do |target|
      next if target[:kind] == :hand
      reason = target[:reason]
      x, y, w, h = target[:x], target[:y], target[:w], target[:h]
      lines = reason ? DROP_REASON_LINES[reason].to_a : drop_hint_lines(target, w)
      next if lines.empty?
      color = reason ? [255, 0, 0] : [0, 220, 220]
      height = lines.length * 20 + 4
      lines.each_with_index do |line, i|
        glyph_cell_text(x + w / 2, y + (h + height) / 2 - 2 - i * 20, line, color)
      end
    end
  end

  def drop_hint_lines(target, width)
    # A lane that would take the card says so inside its frame, like the
    # discard slot says what it pays; a refused lane keeps its red reason.
    return wrap_text(translate('Play the card'), Main::GLYPH_CELL_H, width) if target[:kind] == :lane
    return [] unless target[:kind] == :discard
    text = target[:payout] ? discard_hint_text(target[:payout]) : DISCARD_HINT
    wrap_text(translate(text), Main::GLYPH_CELL_H, width)
  end

  # The hand is the one target with nothing to sit under: its outline is drawn
  # over the cards in the hand, which are drawn after this pass.
  def render_battle_hand_targets
    battle_drop_targets.each do |target|
      render_deck_hand_outline(target) if target[:kind] == :hand
    end
  end

end
