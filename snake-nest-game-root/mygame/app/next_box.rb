# The box in the corner of every offline run. It holds one stranger: the card
# the opponent will bring to the next battle, drawn as its shadow version so
# its rules stay unread until it is on the table. The moment the opponent
# plays it, the box takes another stranger — never the card just played,
# which is researched now — and keeps the played card as the reward of the
# hunt, standing at the left of the choice a won battle opens. The stranger
# the box took in that moment is the middle card of that choice: it crosses
# the room as its shadow and opens only when it lands.
module SnakeNestNextBox
  # The plate of the box, from the drop: a black box with the shadow slot in
  # it, and the same box empty. The slot of the plate and the shadow card
  # line up pixel for pixel at the two-times size the game draws in, so the
  # card sits in the plate and the caption fits under it inside the box.
  NEXT_BOX_RECT = [35, 492, 160, 196].freeze
  NEXT_BOX_PLATE_PATH = 'sprites/nest/resources_339ccb9/screens/hunt/next_box/where_to_place.png'.freeze
  NEXT_BOX_PLATE_EMPTY_PATH = 'sprites/nest/resources_339ccb9/screens/hunt/next_box/next_box_bg.png'.freeze
  NEXT_BOX_SHADOW_PATH = 'sprites/nest/resources_339ccb9/card/shadow_version/shadow_bg.png'.freeze
  NEXT_BOX_CARD_X = 71
  NEXT_BOX_CARD_Y = 552
  NEXT_BOX_CAPTION_X = 114
  NEXT_BOX_CAPTION_Y = 556
  NEXT_BOX_CAPTION_LINE = 12
  # The art of a shadow is the art of the card in black over the teal plate of
  # the shadow version; neither tone turns with the hue shift, so a stranger
  # looks the same in every location.
  NEXT_BOX_SILHOUETTE_ART = [0, 0, 0].freeze

  # The words of the box, in the three lines the drop documents; the text
  # inside the container stands centred.
  NEXT_BOX_ENEMY = 'next battle contains a new enemy'
  NEXT_BOX_REWARD = 'win the battle to get a new card'
  NEXT_BOX_ENEMY_LINES = ['next battle', 'contains a', 'new enemy'].freeze
  NEXT_BOX_REWARD_LINES = ['win the battle', 'to get a', 'new card'].freeze

  # The offline run screens the box hangs over, and no other: the menus, the
  # collection and the duels know nothing of a hunt.
  NEXT_BOX_SCREENS = [:map, :battle, :shop, :bonus, :encounter_result, :run_victory].freeze

  def next_box_active?
    !@next_card.nil?
  end

  def next_box_reward?
    !@next_reward_card.nil?
  end

  # The box stands only while it holds a stranger, or while that stranger is
  # still crossing to the choice a won battle opened. Once every card is
  # researched there is no next stranger to refill it with, and an empty box
  # standing in the corner would only promise a card that cannot come: it
  # disappears instead.
  def next_box_visible?
    return false if @tutorial
    return false unless NEXT_BOX_SCREENS.include?(@screen)
    return true if @next_card
    @bonus_forced && !!@bonus_fly_start && @bonus_fly_landed.nil?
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
  # shadow that has not been brought yet in this battle, and no reward of an
  # earlier battle is still owed.
  def next_box_playable?
    !@next_card.nil? && @next_reward_card.nil? && @next_box_played.nil?
  end

  # The opponent has played the card of the box: the card becomes what the hunt
  # owes, and the box takes the next stranger at once — the pick excludes the
  # card just played (held as the reward and as the box card at pick time), so
  # a revealed card never sits down in the box again. Called as the flight
  # leaves the box, not when it lands: from that moment the box already holds
  # its new shadow and its words speak of the reward.
  def next_box_reveal
    return unless @next_card
    @next_reward_card = @next_card
    @next_box_played = @next_card
    @next_card = next_box_pick
  end

  def next_box_clear_reward
    @next_reward_card = nil
  end

  # The stranger is in the air between the box and its lane.
  def next_box_card_in_flight?
    !!(@animation && @animation[:type] == :enemy_play && @animation[:from_box])
  end

  def next_box_caption
    next_box_reward? || next_box_card_in_flight? ? NEXT_BOX_REWARD : NEXT_BOX_ENEMY
  end

  def next_box_caption_lines
    next_box_reward? || next_box_card_in_flight? ? NEXT_BOX_REWARD_LINES : NEXT_BOX_ENEMY_LINES
  end

  def render_next_box
    return unless next_box_visible?
    x, y, w, h = NEXT_BOX_RECT
    if @next_card && !@bonus_forced
      scene_primitives << { x: x, y: y, w: w, h: h, path: NEXT_BOX_PLATE_PATH,
        scale_quality_enum: 0 }
      next_box_silhouette(NEXT_BOX_CARD_X, NEXT_BOX_CARD_Y, @next_card)
    else
      # No stranger in the box: every card is researched already, or the
      # stranger is out of it — crossing to the middle of the choice a won
      # battle opened, where it lands as its face.
      scene_primitives << { x: x, y: y, w: w, h: h, path: NEXT_BOX_PLATE_EMPTY_PATH,
        scale_quality_enum: 0 }
    end
    next_box_caption_lines.each_with_index do |line, index|
      label(NEXT_BOX_CAPTION_X, NEXT_BOX_CAPTION_Y - (index * NEXT_BOX_CAPTION_LINE), line, 12, [0, 200, 200], 1, ink_centered: true)
    end
  end

  # The face of a stranger: the plate of its shadow version from the drop and
  # the art of the card cut out of it in black. The art prim keeps its lock:
  # black is the one colour every hue shift leaves be, and a variant swap
  # would delete the tint and show the face in full colour. With a target, the same two prims are written
  # into that card target at its own 43x67 size, for a card that crosses the
  # room as a shadow and opens only when it lands.
  def next_box_silhouette(x, y, id, target = nil)
    return unless id
    prims = target ? card_target_primitives(target) : scene_primitives
    resource = SnakeNestResourceCards::RESOURCE_ART.include?(id)
    if target
      prims << { x: 0, y: 0, w: 43, h: 67, path: NEXT_BOX_SHADOW_PATH,
        scale_quality_enum: 0 }
      art_x, art_y, art_w, art_h = resource ? [9, 14, 26, 42] : [9, 17, 26, 36]
    else
      prims << { x: x, y: y, w: Main::CARD_W, h: Main::CARD_H, path: NEXT_BOX_SHADOW_PATH,
        scale_quality_enum: 0 }
      art_x, art_y, art_w, art_h = resource ? [x + 18, y + 28, 52, 84] : [x + 18, y + 34, 52, 72]
    end
    art = if resource
      { x: art_x, y: art_y, w: art_w, h: art_h,
        path: SnakeNestResourceCards::CARD_ART_PACK[id] || "sprites/nest/resources_68567c3/cards/#{id}.png" }
    else
      { x: art_x, y: art_y, w: art_w, h: art_h, path: card_art_path(id),
        source_x: 7, source_y: 10, source_w: 26, source_h: 36 }
    end
    art[:r] = NEXT_BOX_SILHOUETTE_ART[0]
    art[:g] = NEXT_BOX_SILHOUETTE_ART[1]
    art[:b] = NEXT_BOX_SILHOUETTE_ART[2]
    art[:hue_locked] = true
    art[:scale_quality_enum] = 0
    prims << art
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
    # The flight belongs to the stranger: when the box held none (the played
    # card was the last unresearched one), the middle card of the choice is
    # an ordinary known card and simply stands there - and with the flight
    # gone, the empty box goes with it.
    @bonus_fly_start = @next_card ? Kernel.tick_count : nil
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
