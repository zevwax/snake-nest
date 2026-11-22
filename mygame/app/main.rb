# Snake Nest: an intentionally small, self-contained offline prototype.
# DragonRuby's logical canvas is 1280x720; the game uses its centered 960x720 area.
module Main
  CARDS = {
    'snake' => { name: 'SNAKE', atk: 1, hp: 2, cost: 1, sigil: 'NONE' },
    'double' => { name: 'DOUBLE SNAKE', atk: 1, hp: 2, cost: 2, sigil: 'DOUBLE' },
    'alpha' => { name: 'ALPHA', atk: 1, hp: 3, cost: 2, sigil: 'ALPHA' },
    'poison' => { name: 'VENOM', atk: 1, hp: 1, cost: 2, sigil: 'POISON' },
    'siren' => { name: 'SIREN', atk: 1, hp: 2, cost: 2, sigil: 'SIREN' }
  }
  STARTER = ['snake', 'snake', 'double', 'alpha']
  LANES = 4
  SAVE = 'snake_nest_save.txt'

  def tick args
    @args = args
    setup unless @ready
    args.outputs.background_color = [0, 0, 0]
    args.audio[:theme] ||= { input: 'sounds/theme.wav', looping: true, gain: 0.25 }
    @click = args.inputs.mouse.click
    case @screen
    when :menu then menu
    when :play then play_menu
    when :deck then deck_screen
    when :battle then battle_screen
    when :reward then reward_screen
    when :result then result_screen
    when :online then online_screen
    end
  end

  def setup
    @ready = true
    @screen = :menu
    @selected = nil
    @foils = STARTER.dup
    @equipped = [0, 1, 2, 3]
    load_collection
    DR.set_window_size 960, 720
  end

  def load_collection
    raw = DR.read_file SAVE
    return unless raw && raw.start_with?('SNAKE1|')
    parts = raw.split('|')
    cards = (parts[1] || '').split(',')
    indices = (parts[2] || '').split(',').map { |v| v.to_i }
    return if cards.length < 4 || cards.length > 100 || cards.any? { |id| !CARDS[id] }
    return if indices.empty? || indices.length > 8 || indices.uniq.length != indices.length || indices.any? { |i| i < 0 || i >= cards.length }
    @foils, @equipped = cards, indices
  end

  def save_collection
    DR.write_file SAVE, "SNAKE1|#{@foils.join(',')}|#{@equipped.join(',')}"
  end

  def rect(x, y, w, h, color, alpha = 255)
    @args.outputs.primitives << { x: x, y: y, w: w, h: h, path: :solid, r: color[0], g: color[1], b: color[2], a: alpha }
  end

  def border(x, y, w, h, color)
    @args.outputs.primitives << { x: x, y: y, w: w, h: h, r: color[0], g: color[1], b: color[2], primitive_marker: :border }
  end

  def label(x, y, text, size = 18, color = [0, 220, 220], align = 0)
    @args.outputs.primitives << { x: x, y: y, text: text, size_px: size, r: color[0], g: color[1], b: color[2], alignment_enum: align, primitive_marker: :label }
  end

  def hit?(x, y, w, h)
    @click && @click.x >= x && @click.x < x + w && @click.y >= y && @click.y < y + h
  end

  def button(x, y, w, h, text, enabled = true)
    hover = @args.inputs.mouse.x >= x && @args.inputs.mouse.x < x + w && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    rect(x, y, w, h, [0, 25, 25])
    border(x, y, w, h, color)
    label(x + w / 2, y + h / 2 + 8, text, 17, color, 1)
    enabled && hit?(x, y, w, h)
  end

  def frame(title, subtitle)
    rect(160, 0, 960, 720, [0, 9, 9])
    rect(160, 660, 960, 60, [0, 20, 20])
    label(190, 704, title, 26, [0, 255, 255])
    label(190, 675, subtitle, 14, [0, 150, 150])
    rect(160, 658, 960, 2, [0, 135, 135])
  end

  def menu
    @args.outputs.primitives << { x: 160, y: 0, w: 960, h: 720, path: 'sprites/nest/menu.png' }
    rect(160, 0, 960, 720, [0, 0, 0], 65)
    label(640, 690, 'A CARD DUEL IN THE DARK', 15, [0, 220, 220], 1)
    @screen = :play if button(520, 200, 240, 46, 'PLAY')
    @screen = :deck if button(520, 143, 240, 46, 'DECK')
    DR.request_quit if button(520, 86, 240, 46, 'EXIT')
    label(640, 42, 'THE NEST IS LISTENING', 13, [0, 180, 180], 1)
  end

  def play_menu
    frame('PLAY', 'CHOOSE YOUR PATH')
    label(640, 520, 'A path opens beneath the table.', 22, [0, 210, 210], 1)
    if button(470, 390, 340, 60, 'OFFLINE  /  BEGIN A RUN')
      start_run
    end
    @screen = :online if button(470, 310, 340, 60, 'ONLINE  /  DUEL')
    @screen = :menu if button(470, 220, 340, 45, 'BACK')
  end

  def online_screen
    frame('ONLINE DUEL', 'NOT AVAILABLE IN THIS BUILD')
    label(640, 485, 'Matchmaking is not connected yet.', 24, [255, 0, 0], 1)
    label(640, 435, 'No opponent is being searched for.', 18, [0, 190, 190], 1)
    @screen = :play if button(520, 300, 240, 50, 'BACK')
  end

  def deck_screen
    frame('YOUR DECK', 'CLICK A FOIL TO MOVE IT BETWEEN RESERVE AND RUN')
    label(190, 632, "RESERVE  /  #{@foils.length - @equipped.length}", 17)
    label(190, 324, "RUN DECK  /  #{@equipped.length} OF 8", 17)
    rect(185, 306, 910, 1, [0, 85, 85])
    reserve = (0...@foils.length).to_a.reject { |i| @equipped.include?(i) }
    # Page the reserve, so rare rewards remain reachable even in long-term play.
    @deck_page ||= 0
    max_page = [((reserve.length - 1) / 8), 0].max
    @deck_page = [[@deck_page, 0].max, max_page].min
    reserve[@deck_page * 8, 8].each_with_index do |idx, n|
      x = 190 + (n % 8) * 110
      card(x, 380, @foils[idx], true, false, 100, 180)
      if hit?(x, 380, 100, 180) && @equipped.length < 8
        @equipped << idx
        save_collection
      end
    end
    label(640, 352, "RESERVE PAGE #{@deck_page + 1} / #{max_page + 1}", 14, [0, 150, 150], 1)
    @deck_page -= 1 if button(400, 335, 80, 27, 'PREV', @deck_page > 0)
    @deck_page += 1 if button(800, 335, 80, 27, 'NEXT', @deck_page < max_page)
    @equipped.dup.each_with_index do |idx, n|
      x = 190 + n * 110
      card(x, 105, @foils[idx], true, false, 100, 180)
      if hit?(x, 105, 100, 180) && @equipped.length > 1
        @equipped.delete(idx)
        save_collection
      end
    end
    label(190, 70, 'At least one card must remain in the run deck.', 14, [0, 150, 150])
    @screen = :menu if button(910, 28, 175, 40, 'BACK')
  end

  def start_run
    @run_deck = @equipped.map { |i| @foils[i] }
    # Basic cards keep a small selected collection playable.
    @run_deck += ['snake', 'snake', 'snake', 'snake']
    @encounter = 1
    start_battle
  end

  def make_unit(id)
    { id: id, hp: CARDS[id][:hp] }
  end

  def start_battle
    @player = Array.new(LANES)
    @enemy = Array.new(LANES)
    @hand = []
    @draw = @run_deck.shuffle
    @discard = []
    @player_hp = 8
    @enemy_hp = 6 + @encounter * 2
    @turn = 1
    @energy = 3
    @selected = nil
    @message = 'Choose a card, then an empty lane.'
    3.times { draw_card }
    @screen = :battle
  end

  def draw_card
    if @draw.empty? && !@discard.empty?
      @draw = @discard.shuffle
      @discard = []
    end
    @hand << @draw.shift if !@draw.empty? && @hand.length < 7
  end

  def allowed_lane?(side, lane)
    return false if side[lane]
    opponents = side.equal?(@player) ? @enemy : @player
    sirens = []
    opponents.each_with_index { |u, i| sirens << i if u && CARDS[u[:id]][:sigil] == 'SIREN' && !side[i] }
    sirens.empty? || sirens.include?(lane)
  end

  def play_card(lane)
    return unless @selected && @hand[@selected]
    id = @hand[@selected]
    if !allowed_lane?(@player, lane)
      @message = 'Lane blocked. An opposing SIREN can force a lane.'
    elsif CARDS[id][:cost] > @energy
      @message = 'Not enough energy this turn.'
    else
      @energy -= CARDS[id][:cost]
      @player[lane] = make_unit(id)
      @hand.delete_at(@selected)
      @selected = nil
      @message = 'Play another card or end your turn.'
    end
  end

  def attack(side, target, enemy_side)
    side.each_with_index do |unit, lane|
      next unless unit
      data = CARDS[unit[:id]]
      bonus = 0
      [lane - 1, lane + 1].each do |n|
        bonus += 1 if n >= 0 && n < LANES && side[n] && CARDS[side[n][:id]][:sigil] == 'ALPHA'
      end
      strikes = data[:sigil] == 'DOUBLE' ? 2 : 1
      strikes.times do
        victim = target[lane]
        if victim
          victim[:hp] -= data[:sigil] == 'POISON' ? victim[:hp] : data[:atk] + bonus
          if victim[:hp] <= 0
            @discard << victim[:id] if enemy_side
            target[lane] = nil
          end
        elsif enemy_side
          @player_hp -= data[:atk] + bonus
        else
          @enemy_hp -= data[:atk] + bonus
        end
      end
    end
  end

  def end_turn
    attack(@player, @enemy, false)
    return won_battle if @enemy_hp <= 0
    # AI plays one card in a legal lane before attacking.
    pool = @encounter == 1 ? ['snake', 'snake', 'double'] : ['snake', 'double', 'alpha', 'poison', 'siren']
    choices = (0...LANES).to_a.select { |i| allowed_lane?(@enemy, i) }
    @enemy[choices.sample] = make_unit(pool.sample) unless choices.empty?
    attack(@enemy, @player, true)
    return lost_battle if @player_hp <= 0
    @turn += 1
    @energy = 3
    draw_card
    @message = 'A new card and 3 energy. The nest watches.'
  end

  def won_battle
    @reward_id = ['snake', 'double', 'alpha', 'poison', 'siren'].sample
    @reward_foil = rand(20) == 0 && @foils.length < 100
    @screen = :reward
  end

  def lost_battle
    @result_title = 'THE NEST CLAIMS YOU'
    @result_text = 'The run is over. Temporary cards are lost.'
    @screen = :result
  end

  def card(x, y, id, foil = false, selected = false, w = 120, h = 160, hp = nil)
    data = CARDS[id]
    return unless data
    color = foil ? [0, 255, 255] : [0, 150, 150]
    rect(x, y, w, h, [0, 18, 18])
    border(x, y, w, h, selected ? [255, 0, 0] : color)
    rect(x + 4, y + h - 29, w - 8, 24, [0, 55, 55])
    label(x + w / 2, y + h - 11, data[:name], w < 110 ? 11 : 13, color, 1)
    label(x + w / 2, y + h / 2 + 14, data[:sigil], 13, [0, 200, 200], 1)
    label(x + w / 2, y + h / 2 - 8, foil ? '* FOIL *' : '~  ~  ~', 12, color, 1)
    label(x + 8, y + 30, "ATK #{data[:atk]}", 12, color)
    label(x + w - 8, y + 30, "HP #{hp || data[:hp]}", 12, color, 2)
    label(x + w / 2, y + 14, "COST #{data[:cost]}", 11, [0, 145, 145], 1)
  end

  def battle_screen
    frame("ENCOUNTER #{@encounter} / 3", "TURN #{@turn}  |  ENERGY #{@energy}/3  |  DRAW #{@draw.length}  |  DISCARD #{@discard.length}")
    label(192, 625, "ENEMY  #{@enemy_hp} HP", 19, [255, 0, 0])
    label(910, 625, "YOU  #{@player_hp} HP", 19, [0, 255, 255])
    LANES.times do |i|
      x = 295 + i * 150
      rect(x, 427, 120, 145, [35, 0, 0])
      border(x, 427, 120, 145, [140, 0, 0])
      card(x, 427, @enemy[i][:id], false, false, 120, 145, @enemy[i][:hp]) if @enemy[i]
      rect(x, 258, 120, 145, [0, 25, 25])
      border(x, 258, 120, 145, [0, 100, 100])
      card(x, 258, @player[i][:id], false, false, 120, 145, @player[i][:hp]) if @player[i]
      play_card(i) if hit?(x, 258, 120, 145)
    end
    label(190, 242, @message, 14, [0, 200, 200])
    @hand.each_with_index do |id, i|
      x = 190 + i * 112
      card(x, 43, id, false, @selected == i, 102, 165)
      @selected = (@selected == i ? nil : i) if hit?(x, 43, 102, 165)
    end
    end_turn if button(1000, 140, 105, 52, 'END TURN')
    if button(1000, 75, 105, 45, 'RETREAT')
      lost_battle
    end
    label(190, 25, 'ALPHA: +1 adjacent ATK  |  POISON: lethal to cards  |  DOUBLE: strikes twice', 13, [0, 140, 140])
  end

  def reward_screen
    frame('THE NEST OFFERS A GIFT', 'CHOOSE TO CONTINUE')
    label(640, 590, @reward_foil ? 'RARE FOIL FOUND' : 'A TEMPORARY CARD', 22, @reward_foil ? [0, 255, 255] : [0, 180, 180], 1)
    card(580, 320, @reward_id, @reward_foil, false, 120, 190)
    label(640, 280, @reward_foil ? 'This card joins your permanent collection.' : 'This card lasts only until the run ends.', 16, [0, 180, 180], 1)
    if button(520, 190, 240, 50, 'TAKE AND CONTINUE')
      @run_deck << @reward_id
      if @reward_foil
        @foils << @reward_id
        save_collection
      end
      if @encounter >= 3
        @result_title = 'YOU ESCAPED THE NEST'
        @result_text = 'Three encounters survived. Temporary cards are lost.'
        @screen = :result
      else
        @encounter += 1
        start_battle
      end
    end
  end

  def result_screen
    frame('THE RUN IS OVER', 'EVERY END IS A BEGINNING')
    label(640, 490, @result_title, 30, [0, 255, 255], 1)
    label(640, 430, @result_text, 18, [0, 170, 170], 1)
    @screen = :menu if button(520, 280, 240, 50, 'MAIN MENU')
  end
end
