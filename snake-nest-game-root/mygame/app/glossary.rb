# Per-account discoveries. Ordinary cards have controlled offline introductions;
# Mouse, Hacker and Glitch Hacker follow their own special availability rules.
module SnakeNestGlossary
  GLOSSARY_STARTER = ['snake', 'double', 'alpha', 'mouse']
  # The cards the Expert opponent keeps for itself. No reward, no shop and no
  # lower level ever shows them, so their rules stay unread until a hunt on the
  # top level finally puts one down on the table.
  EXPERT_ENEMY_CARDS = ['poison', 'armor', 'cobra', 'masochist', 'anteater', 'moon'].freeze
  EXPERT_ENEMY_CARDS_IN_DECK = 3
  GLOSSARY_SPECIAL = ['mouse', 'hacker', 'glitch_hacker']
  GLOSSARY_PAGE_SIZE = 14

  def glossary_seen
    @glossary_seen ||= GLOSSARY_STARTER.dup
  end

  def glossary_discover(id)
    return false unless Main::CARDS[id] && !glossary_seen.include?(id)
    glossary_seen << id
    @progress_dirty = true
    true
  end

  def glossary_regular_cards
    SnakeNestResourceCards::ACTIVE_CARDS.reject { |id| GLOSSARY_SPECIAL.include?(id) }
  end

  # A choice outside the next box never holds a stranger: unresearched cards
  # enter the hunt only through the box, as the opponent's next card. What is
  # offered here is only what the player has already opened.
  def glossary_choice_cards
    known = glossary_regular_cards.select { |id| glossary_seen.include?(id) }
    return known.shuffle.first(3) if known.length >= 3
    (known + known).shuffle.first(3)
  end

  def glossary_offline_enemy_deck(difficulty = nil, size = nil)
    pool = glossary_regular_cards
    known = pool.select { |id| glossary_seen.include?(id) }
    unseen = pool - known
    known = ['snake', 'double', 'alpha'] if known.empty?
    if difficulty_key(difficulty) == :expert
      # Only the best opponent reaches for its own, harder cards.
      exclusive = EXPERT_ENEMY_CARDS.sample(EXPERT_ENEMY_CARDS_IN_DECK)
      cards = known + known + exclusive + ['snake']
      return glossary_fit_enemy_deck(cards, exclusive, size) if size
      return cards.shuffle
    end
    # An ordinary stranger never sits in a deck: it comes to the table through
    # the next box of the run, one battle at a time.
    cards = known + known + ['snake', 'snake']
    return glossary_fit_enemy_deck(cards, [], size) if size
    cards.shuffle
  end

  # Exactly `size` cards for the battle about to open: the must-keep cards
  # (the Expert opponent's own three) always ride along inside the size, the
  # rest is drawn from the shuffled pool and topped up with fresh shuffles of
  # it when the pool runs short, so a long hunt never deals a thin deck.
  def glossary_fit_enemy_deck(cards, keep, size)
    target = [[size.to_i, keep.length].max, 1].max
    deck = keep.dup
    rest = cards.dup
    keep.each do |id|
      at = rest.index(id)
      rest.delete_at(at) if at
    end
    deck.concat(rest.shuffle.first(target - deck.length)) if deck.length < target
    while deck.length < target && !rest.empty?
      deck.concat(rest.shuffle.first(target - deck.length))
    end
    deck.first(target).shuffle
  end

  # A card that belongs to the Expert opponent survives a reload untouched.
  def expert_enemy_card?(id)
    EXPERT_ENEMY_CARDS.include?(id) && difficulty_key(@run_difficulty) == :expert
  end

  # A pre-feature save may have multiple unknown cards in the opponent's
  # private hand/deck. Keep at most one single introduction, never leak them.
  def glossary_migrate_enemy_deck
    return unless @screen == :battle || @resume_screen == :battle
    return unless @enemy_draw.is_a?(Array) && @enemy_hand.is_a?(Array)
    pool = glossary_regular_cards
    known = pool.select { |id| glossary_seen.include?(id) }
    known = ['snake', 'double', 'alpha'] if known.empty?
    allow = (pool - known).sample
    used = false
    [@enemy_hand, @enemy_draw].each do |deck|
      deck.map! do |id|
        next id if expert_enemy_card?(id)
        if !active_card?(id)
          known.sample
        elsif pool.include?(id) && !glossary_seen.include?(id)
          if id == allow && !used
            used = true
            id
          else
            known.sample
          end
        else
          id
        end
      end
    end
  end

  def glossary_migrate_legacy
    @glossary_seen = GLOSSARY_STARTER.dup
    (@foils || []).each { |id| glossary_discover(id) }
    (@run_deck || []).each { |entry| glossary_discover(card_id(entry)) }
    (@enemy || []).each { |unit| glossary_discover(unit[:id]) if unit }
    glossary_discover('glitch_hacker') if @glitch_reward_granted
    glossary_migrate_enemy_deck
    @progress_dirty = true
  end

  def glossary_reveal_choices
    return if @bonus_new_ids || @bonus_type != :cards || !@bonus_choices
    return if @transition && transition_alpha >= 255
    @bonus_new_ids = []
    @bonus_choices.each { |id| @bonus_new_ids << id if glossary_discover(id) }
  end

  def glossary_online_reveal(step)
    return unless step[:owner] == :enemy && step[:id]
    @glossary_online_new ||= {}
    @glossary_online_new.delete(step[:lane])
    if glossary_discover(step[:id])
      step[:glossary_new] = true
      @glossary_online_new[step[:lane]] = step[:id]
    end
  end

  def glossary_online_board(view)
    return unless view && view['enemy'] && view['enemy']['board']
    @glossary_online_new ||= {}
    view['enemy']['board'].each_with_index do |unit, lane|
      if unit
        id = unit['id']
        @glossary_online_new.delete(lane) if @glossary_online_new[lane] != id
        @glossary_online_new[lane] = id if glossary_discover(id)
      else
        placing = @net_animation && @net_animation[:type] == :place && @net_animation[:owner] == :enemy && @net_animation[:lane] == lane
        @glossary_online_new.delete(lane) unless placing
      end
    end
  end

  # The badge reads bottom-to-top right under the vertical name plate, closer
  # to the card centre than the old corner tag, and its letters hop in a slow
  # wave so newcomers are noticed without pulling attention off the board.
  def glossary_new_badge(primitives)
    chars = editor_chars(translate('NEW'))
    return if chars.empty?
    tick = Kernel.tick_count
    # The badge is baked into the card texture, so the scene hue pass never
    # sees it: its colours take the shift here, like every other drawn colour.
    plate = hue_shift_color([0, 10, 10])
    ink = hue_shift_color([0, 255, 255])
    primitives << { x: 9, y: 14, w: 10, h: chars.length * 6 + 2, path: :solid,
      r: plate[0], g: plate[1], b: plate[2], a: 200 }
    chars.each_with_index do |char, index|
      glyph = vertical_glyph_source(char) || vertical_glyph_source('?')
      hop = Math.sin((tick / 14.0) - index * 0.85)
      lift = hop > 0.3 ? ((hop - 0.3) / 0.7 * 1.6).round : 0
      primitives << { x: 10, y: 15 + index * 6 + lift, w: 8, h: 6,
        path: SnakeNestResourceCards::VERTICAL_FONT, source_x: glyph[0], source_y: glyph[1],
        source_w: 8, source_h: 6, r: ink[0], g: ink[1], b: ink[2], scale_quality_enum: 0 }
    end
  end

  # A card only the Expert opponent plays earns its page once it was seen.
  def glossary_page_ids
    SnakeNestResourceCards::ACTIVE_CARDS + EXPERT_ENEMY_CARDS.select { |id| glossary_seen.include?(id) }
  end

  def glossary_screen
    frame('GLOSSARY', '')
    label(640, 655, 'GLOSSARY', 18, [0, 220, 220], 1)
    # A shared dark backing makes a genuinely black silhouette visible without
    # revealing its name, artwork, stats, or tooltip.
    rect(160, 175, 960, 440, [0, 35, 35], 235)
    ids = glossary_page_ids
    @glossary_page ||= 0
    last = [((ids.length - 1) / GLOSSARY_PAGE_SIZE).to_i, 0].max
    @glossary_page = [[@glossary_page, 0].max, last].min
    (ids[@glossary_page * GLOSSARY_PAGE_SIZE, GLOSSARY_PAGE_SIZE] || []).each_with_index do |id, i|
      x = 212 + (i % 7) * 130
      y = i < 7 ? 450 : 250
      if glossary_seen.include?(id)
        card(x, y, id, false, false, Main::CARD_W, Main::CARD_H)
      else
        scene_primitives << { x: x, y: y, w: Main::CARD_W, h: Main::CARD_H, path: 'sprites/nest/glossary/unknown.png', scale_quality_enum: 0 }
      end
    end
    @glossary_page -= 1 if button(330, 95, 100, 35, 'PREV', @glossary_page > 0)
    label(640, 123, "#{@glossary_page + 1} / #{last + 1}", 14, [0, 180, 180], 1)
    @glossary_page += 1 if button(850, 95, 100, 35, 'NEXT', @glossary_page < last)
  end
end
