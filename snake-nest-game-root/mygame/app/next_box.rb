# The box in the corner of every offline run. It holds one stranger: the card
# the opponent will bring to the next battle, drawn as a silhouette so its rules
# stay unread until it is on the table. Once the opponent has played it, the box
# keeps that card as the reward of the hunt and takes the next stranger, so a
# run always shows one card the player has not met and one he is owed.
module SnakeNestNextBox
  # The empty corner of the table, above the strip of the breadcrumbs: a plate
  # one card wide, the card in it and the words under the card.
  NEXT_BOX_RECT = [48, 496, 132, 200].freeze
  NEXT_BOX_CARD_X = 71
  NEXT_BOX_CARD_Y = 552
  NEXT_BOX_CAPTION_Y = 556
  NEXT_BOX_CAPTION_LINE = 12
  NEXT_BOX_CAPTION_W = 124
  # The silhouette is the card at its own size, filled with the dark teal of the
  # palette and its art cut out of it in black; neither tone turns with the hue
  # shift, so a stranger looks the same in every location.
  NEXT_BOX_SILHOUETTE = [0, 85, 85].freeze
  NEXT_BOX_SILHOUETTE_ART = [0, 0, 0].freeze

  NEXT_BOX_ENEMY = 'next battle contains a new enemy'
  NEXT_BOX_REWARD = 'won the battle to get a new card'

  # The offline run screens the box hangs over, and no other: the menus, the
  # collection and the duels know nothing of a hunt.
  NEXT_BOX_SCREENS = [:map, :battle, :shop, :bonus, :encounter_result, :run_victory].freeze

  def next_box_active?
    !@next_card.nil?
  end

  def next_box_reward?
    !@next_reward_card.nil?
  end

  def next_box_visible?
    return false unless next_box_active? || next_box_reward?
    NEXT_BOX_SCREENS.include?(@screen)
  end

  # The strangers of an account: the cards of the drop its glossary still holds
  # closed. Mouse, Hacker and the Glitch have their own doors and never sit in
  # the box.
  def next_box_strangers
    glossary_regular_cards - glossary_seen - SnakeNestGlossary::GLOSSARY_SPECIAL
  end

  def next_box_pick
    pool = next_box_strangers - [@next_card, @next_reward_card].compact
    pool.sample || (next_box_strangers - [@next_card].compact).sample
  end

  # A hunt that was lost leaves its card in the box: the enemy simply brings it
  # to the next battle, and the words under it go back to the promise.
  def next_box_start_run
    if @next_reward_card
      @next_card = @next_reward_card
      @next_reward_card = nil
    end
    @next_card ||= next_box_pick
    @next_box_played = nil
  end

  def next_box_start_battle
    @next_box_played = nil
  end

  # The box card is on the table of this battle only while the box still holds a
  # silhouette: once it has been brought, the box owes a reward instead.
  def next_box_playable?
    !@next_card.nil? && @next_reward_card.nil? && @next_box_played.nil?
  end

  # The opponent has played the card of the box: it becomes what the hunt owes,
  # and the box takes the next stranger for the next battle.
  def next_box_reveal
    return unless @next_card
    @next_reward_card = @next_card
    @next_box_played = @next_card
    @next_card = next_box_pick
  end

  def next_box_clear_reward
    @next_reward_card = nil
  end

  # The stranger is in the air between the box and its lane: the silhouette
  # itself has left the box, so the box stands empty while it crosses, and
  # its words already speak of the reward the hunt now owes.
  def next_box_card_in_flight?
    !!(@animation && @animation[:type] == :enemy_play && @animation[:from_box])
  end

  def next_box_caption
    next_box_reward? || next_box_card_in_flight? ? NEXT_BOX_REWARD : NEXT_BOX_ENEMY
  end

  def render_next_box
    return unless next_box_visible?
    x, y, w, h = NEXT_BOX_RECT
    scene_primitives << { x: x, y: y, w: w, h: h, path: :solid, r: 0, g: 0, b: 0, a: 255, hue_locked: true }
    scene_primitives << { x: x, y: y, w: w, h: h, r: 0, g: 200, b: 200, primitive_marker: :border }
    if next_box_reward?
      card(NEXT_BOX_CARD_X, NEXT_BOX_CARD_Y, @next_reward_card, false, false, Main::CARD_W, Main::CARD_H,
           nil, false, nil, nil, nil, nil, true)
    elsif next_box_card_in_flight?
      # Empty while its card crosses the table: the silhouette in the air is
      # that card, and no copy of it stays behind in the box.
    else
      next_box_silhouette(NEXT_BOX_CARD_X, NEXT_BOX_CARD_Y, @next_card)
    end
    wrap_text(translate(next_box_caption), 13, NEXT_BOX_CAPTION_W).each_with_index do |line, index|
      label(NEXT_BOX_CARD_X, NEXT_BOX_CAPTION_Y - (index * NEXT_BOX_CAPTION_LINE), line, 12, [0, 200, 200])
    end
  end

  # The face of a stranger: the plate of the card in one tone and the art of the
  # card in the other, both locked so the palette of the location leaves them be.
  def next_box_silhouette(x, y, id)
    return unless id
    scene_primitives << { x: x, y: y, w: Main::CARD_W, h: Main::CARD_H, path: :solid,
      r: NEXT_BOX_SILHOUETTE[0], g: NEXT_BOX_SILHOUETTE[1], b: NEXT_BOX_SILHOUETTE[2],
      a: 255, hue_locked: true }
    art = if SnakeNestResourceCards::RESOURCE_ART.include?(id)
      { x: x + 18, y: y + 28, w: 52, h: 84,
        path: SnakeNestResourceCards::CARD_ART_PACK[id] || "sprites/nest/resources_68567c3/cards/#{id}.png" }
    else
      { x: x + 18, y: y + 34, w: 52, h: 72, path: card_art_path(id),
        source_x: 7, source_y: 10, source_w: 26, source_h: 36 }
    end
    art[:r] = NEXT_BOX_SILHOUETTE_ART[0]
    art[:g] = NEXT_BOX_SILHOUETTE_ART[1]
    art[:b] = NEXT_BOX_SILHOUETTE_ART[2]
    art[:hue_locked] = true
    art[:scale_quality_enum] = 0
    scene_primitives << art
  end

  # The choice a won battle leaves: the card the opponent brought (the box owes
  # it), the stranger the box holds next, and one card the player already knows.
  def next_box_choice_due?
    next_box_reward?
  end

  def next_box_choices
    played = @next_reward_card
    fresh = @next_card
    known = glossary_regular_cards.select { |id| glossary_seen.include?(id) } - [played, fresh]
    known = glossary_regular_cards - [played, fresh] if known.empty?
    [played, fresh, known.sample].compact
  end

  def next_box_open_choice
    return false unless next_box_choice_due?
    choices = next_box_choices
    if choices.length < 2
      next_box_clear_reward
      switch_screen(:encounter_result)
      return false
    end
    begin_bonus(:cards, :encounter_result)
    @bonus_choices = choices
    @bonus_forced = true
    @bonus_fly_start = Kernel.tick_count
    @bonus_fly_landed = nil
    true
  end

  BONUS_FLY_TICKS = 44
  # A warmed render target for the card in the air, as for the drop of the hand.
  BONUS_FLY_TARGET = 121

  # The stranger is drawn out of the box into the middle of the choice, slowly,
  # and only once it has landed can the three cards be taken.
  def bonus_choice_flight_position(index)
    return nil unless @bonus_forced && index == 1 && @bonus_fly_start
    t = (Kernel.tick_count - @bonus_fly_start).to_f / BONUS_FLY_TICKS
    if t >= 1
      # The stranger has settled into its slot of the choice: the same light
      # settle as every other slot the game puts a card down in.
      if @bonus_fly_landed != @bonus_fly_start
        @bonus_fly_landed = @bonus_fly_start
        camera_shake
      end
      return nil
    end
    eased = 1.0 - (1.0 - [t, 0.0].max) ** 3
    from = [NEXT_BOX_CARD_X, NEXT_BOX_CARD_Y]
    to = [395 + 170, 330]
    [from[0] + (to[0] - from[0]) * eased, from[1] + (to[1] - from[1]) * eased]
  end
end
