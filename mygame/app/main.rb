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
  ONLINE_URL = 'https://ieypkiicvvnmvnvkxlea.supabase.co/rest/v1/rpc/snake_nest_duel'
  # Supabase anon key is intentionally public; it cannot access match rows.
  ONLINE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImlleXBraWljdnZubXZudmt4bGVhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUzNTYxOTAsImV4cCI6MjExMDkzMjE5MH0.iyECQR4H2Al_oPG0xgdiGGzulRgcT5L0c9Xh8ZIQaAs'

  def tick args
    @args = args
    setup unless @ready
    args.outputs.background_color = [0, 0, 0]
    args.audio[:theme] ||= { input: 'sounds/theme.wav', looping: true, gain: 0.25 }
    @click = args.inputs.mouse.click
    @card_index = 0
    update_battle_animation if @screen == :battle
    online_update if @screen == :online || @screen == :online_battle
    case @screen
    when :menu then menu
    when :play then play_menu
    when :deck then deck_screen
    when :battle then battle_screen
    when :encounter_result then encounter_result_screen
    when :reward then reward_screen
    when :result then result_screen
    when :online then online_screen
    when :online_battle then online_battle_screen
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

  def menu_background(tick)
    # DragonRuby integer division returns a Float; coerce before building a path.
    frame_number = (tick / 12).to_i % 2
    "sprites/nest/menu_0#{frame_number}.png"
  end

  def menu
    # The source GIF has two 200 ms frames. Preserve its original RGB colours.
    @args.outputs.primitives << { x: 160, y: 0, w: 960, h: 720, path: menu_background(Kernel.tick_count) }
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
    if button(470, 310, 340, 60, 'ONLINE  /  DUEL')
      online_start
    end
    @screen = :menu if button(470, 220, 340, 45, 'BACK')
  end

  def online_start
    @screen = :online
    @net_token = nil
    @net_request = nil
    @net_view = nil
    @net_selected = nil
    @net_leaving = false
    @net_message = 'Connecting to the nest...'
    online_send('join')
  end

  def online_send(op, lane = nil, index = nil)
    return if @net_request
    payload = "{\"op\":\"#{op}\""
    payload += ",\"token\":\"#{@net_token}\"" if @net_token
    payload += ",\"lane\":#{lane},\"card_index\":#{index}" if op == 'play'
    payload += '}'
    headers = ["Content-Type: application/json", "apikey: #{ONLINE_KEY}",
               "Authorization: Bearer #{ONLINE_KEY}", "Content-Length: #{payload.bytesize}"]
    @net_request = DR.http_post_body ONLINE_URL, payload, headers
    @net_op = op
    @net_started = Kernel.tick_count
  end

  def online_update
    if @net_request
      if @net_request[:complete]
        request = @net_request
        operation = @net_op
        @net_request = nil
        if request[:http_response_code] == 200
          begin
            data = DR.parse_json(request[:response_data].to_s)
            online_response(operation, data)
          rescue
            @net_message = 'Invalid server response. Please retry.'
          end
        else
          @net_message = 'Connection failed. Check your internet and retry.'
          online_abandon if operation == 'leave'
        end
      elsif Kernel.tick_count - @net_started > 1200
        operation = @net_op
        @net_request = nil
        @net_message = 'Connection timed out. Check your internet and retry.'
        online_abandon if operation == 'leave'
      end
    end
    return unless @screen == :online || @screen == :online_battle
    if @net_leaving && !@net_request
      if @net_token
        online_send('leave')
      else
        @net_leaving = false
        @screen = :play
      end
    elsif @net_token && !@net_request && (!@net_view || @net_view['status'] != 'finished') && Kernel.tick_count >= (@net_next_poll || 0)
      online_send('poll')
    end
  end

  # If a leave cannot reach the server, its heartbeat expiry forfeits the match.
  def online_abandon
    @net_token = nil
    @net_leaving = false
    @screen = :play
  end

  def online_response(operation, data)
    unless data.is_a?(Hash)
      @net_message = 'Invalid server response. Please retry.'
      return
    end
    if data['error']
      @net_message = data['error'].to_s
      if data['error'] == 'Session expired' || data['error'] == 'Invalid session'
        @net_token = nil
        @net_view = nil
        @screen = :online
      end
      @net_next_poll = Kernel.tick_count + 120
      return
    end
    @net_token = data['token'] if data['token']
    @net_next_poll = Kernel.tick_count + 120
    case data['status']
    when 'waiting'
      @net_message = 'Searching for another player...'
    when 'matched'
      @net_message = 'Opponent found. Loading the duel...'
      @net_next_poll = 0
    when 'playing', 'finished'
      if operation == 'play' && @net_view && data['status'] == 'playing' && data['me'] && @net_view['me'] && data['me']['hand'].length < @net_view['me']['hand'].length
        play_card_sound
      end
      @net_view = data
      @net_selected = nil if operation == 'play' || operation == 'end'
      @net_message = 'Opponent connected.'
      @screen = :online_battle unless @net_leaving
    when 'left'
      @net_token = nil
      @net_leaving = false
      @screen = :play
    else
      @net_message = 'Unexpected server response.'
    end
    if operation == 'leave' && data['status'] == 'finished'
      @net_token = nil
      @net_leaving = false
      @screen = :online_battle
    end
  end

  def online_screen
    frame('ONLINE DUEL', 'MATCHMAKING')
    label(640, 500, @net_message, 21, [0, 220, 220], 1)
    label(640, 450, 'Both players use the same starter deck.', 17, [0, 150, 150], 1)
    if !@net_token && !@net_request && !@net_leaving
      if button(520, 340, 240, 50, 'RETRY')
        @net_message = 'Connecting to the nest...'
        online_send('join')
      end
    end
    if button(520, 260, 240, 50, @net_leaving ? 'CANCELLING...' : 'CANCEL', !@net_leaving)
      @net_leaving = true
    end
  end

  def play_sound(name)
    @args.outputs.sounds << "sounds/sfx/#{name}.wav" if @args
  end

  def play_card_sound
    play_sound("card_#{rand(10) + 1}")
  end

  def board_lane_x(i)
    350 + i * 145
  end

  def online_lane(view, i)
    view['player'] == 1 ? LANES - 1 - i : i
  end

  def card_back(x, y, w, h)
    rect(x, y, w, h, [0, 28, 28])
    border(x, y, w, h, [0, 160, 160])
    label(x + w / 2, y + h / 2 + 8, 'S', 20, [180, 0, 0], 1)
  end

  def pile(x, y, title, count, top_id = nil)
    label(x + 35, y + 83, title, 12, [0, 190, 190], 1)
    if top_id && CARDS[top_id]
      card(x, y, top_id, false, false, 70, 75, nil, false)
    elsif count && count > 0
      card_back(x, y, 70, 75)
    else
      border(x, y, 70, 75, [0, 60, 60])
    end
    label(x + 35, y - 2, count.nil? ? '' : count.to_s, 12, [0, 150, 150], 1)
  end

  def battle_table(enemy_hp, player_hp, enemy_energy, player_energy, enemy_hand_count, enemy_deck_count, enemy_discard_id, player_deck_count, player_discard_id)
    rect(160, 0, 960, 720, [0, 9, 9])
    [605, 572, 402, 225, 190].each { |y| rect(170, y, 940, 1, [0, 95, 95]) }
    pile(180, 630, 'DISCARD', enemy_discard_id ? 1 : 0, enemy_discard_id)
    pile(1010, 630, 'DECK', enemy_deck_count)
    n = [enemy_hand_count || 0, 7].min
    n.times { |i| card_back(640 - n * 25 + i * 50, 638, 42, 60) }
    label(190, 596, "ENEMY ENERGY  #{enemy_energy || '?'}", 15, [255, 0, 0])
    label(640, 596, "ENEMY HP  #{enemy_hp}", 17, [255, 0, 0], 1)
    label(640, 217, "YOUR HP  #{player_hp}", 17, [0, 255, 255], 1)
    label(1090, 217, "ENERGY  #{player_energy}", 15, [0, 210, 210], 2)
    pile(180, 20, 'DECK', player_deck_count)
    pile(1010, 20, 'DISCARD', player_discard_id ? 1 : 0, player_discard_id)
  end

  def slot_hover_sound
    mouse = @args.inputs.mouse
    hovered = nil
    LANES.times do |i|
      x = board_lane_x(i)
      hovered = i if mouse.x >= x && mouse.x < x + 120 && mouse.y >= 240 && mouse.y < 385
    end
    play_sound('cardslot_hover') if hovered && hovered != @hovered_lane
    @hovered_lane = hovered
  end

  def online_battle_screen
    view = @net_view
    return unless view
    if view['status'] == 'finished'
      online_result_screen(view)
      return
    end
    me = view['me']
    enemy = view['enemy']
    return unless me && enemy
    my_turn = view['turn'] == view['player']
    battle_table(enemy['hp'], me['hp'], enemy['energy'], me['energy'], enemy['hand_count'], enemy['deck_count'], enemy['discard_top'], (me['deck'] || []).length, (me['discard'] || [])[-1])
    label(640, 400, my_turn ? 'YOUR TURN' : 'OPPONENT TURN', 13, [0, 180, 180], 1)
    LANES.times do |i|
      x = board_lane_x(i)
      lane = online_lane(view, i)
      rect(x, 415, 120, 145, [35, 0, 0])
      border(x, 415, 120, 145, [140, 0, 0])
      u = enemy['board'][lane]
      card(x, 415, u['id'], false, false, 120, 145, u['hp']) if u
      rect(x, 240, 120, 145, [0, 25, 25])
      border(x, 240, 120, 145, [0, 100, 100])
      u = me['board'][lane]
      card(x, 240, u['id'], false, false, 120, 145, u['hp']) if u
      if hit?(x, 240, 120, 145) && my_turn && @net_selected && !@net_request && !@net_leaving
        online_send('play', lane, @net_selected)
      end
    end
    slot_hover_sound
    label(190, 183, @net_leaving ? 'Leaving the duel...' : @net_message, 13, [0, 200, 200])
    me['hand'].each_with_index do |id, i|
      x = 305 + i * 90
      card(x, 20, id, false, @net_selected == i, 82, 150)
      if hit?(x, 20, 82, 150) && my_turn && !@net_leaving
        @net_selected = (@net_selected == i ? nil : i)
      end
    end
    online_send('end') if button(975, 330, 125, 45, 'END TURN', my_turn && !@net_request && !@net_leaving)
    @net_leaving = true if button(975, 275, 125, 40, 'RETREAT', !@net_leaving)
  end

  def online_result_screen(view)
    won = view['winner'] == view['player']
    frame('ONLINE DUEL', 'MATCH COMPLETE')
    outcome_heading(won)
    label(640, 390, 'The duel is over.', 18, [0, 170, 170], 1)
    if button(520, 280, 240, 50, 'BACK')
      @net_token = nil
      @net_view = nil
      @screen = :play
    end
  end

  def outcome_heading(won)
    label(640, 500, won ? 'YOU WIN' : 'DEFEAT', 52,
          won ? [0, 255, 255] : [255, 0, 0], 1)
  end

  def encounter_result_screen
    frame("ENCOUNTER #{@encounter} / 3", 'ENCOUNTER COMPLETE')
    outcome_heading(true)
    label(640, 390, 'The nest offers a reward.', 18, [0, 170, 170], 1)
    @screen = :reward if button(520, 280, 240, 50, 'CLAIM REWARD')
  end

  def deck_screen
    frame('YOUR DECK', 'CLICK A FOIL TO MOVE IT BETWEEN RESERVE AND RUN')
    label(190, 632, "RESERVE  /  #{@foils.length - @equipped.length}", 17)
    label(190, 324, "RUN DECK  /  #{@equipped.length} OF 8", 17)
    rect(185, 306, 910, 1, [0, 85, 85])
    reserve = (0...@foils.length).to_a.reject { |i| @equipped.include?(i) }
    # Page the reserve, so rare rewards remain reachable even in long-term play.
    @deck_page ||= 0
    max_page = [((reserve.length - 1) / 8).to_i, 0].max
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
    @player_hp = 9
    @enemy_hp = 9
    @enemy_energy = 3
    @enemy_discard = []
    enemy_pool = @encounter == 1 ? ['snake', 'snake', 'double'] : ['snake', 'double', 'alpha', 'poison', 'siren']
    @enemy_draw = (enemy_pool + enemy_pool + ['snake', 'snake']).shuffle
    @enemy_hand = []
    3.times { @enemy_hand << @enemy_draw.shift }
    @turn = 1
    @energy = 3
    @selected = nil
    @message = 'Choose a card, then an empty lane.'
    @screen = :battle
    @animation_queue = []
    @animation = nil
    @battle_outcome = nil
    3.times { queue_draw }
    @message = 'Dealing cards...' if battle_busy?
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
    return if battle_busy?
    return unless @selected && @hand[@selected]
    id = @hand[@selected]
    if !allowed_lane?(@player, lane)
      @message = 'Lane blocked. An opposing SIREN can force a lane.'
    elsif CARDS[id][:cost] > @energy
      @message = 'Not enough energy this turn.'
    else
      @energy -= CARDS[id][:cost]
      from_x = 305 + @selected * 90
      @hand.delete_at(@selected)
      @selected = nil
      @animation_queue << { type: :play, id: id, lane: lane, from_x: from_x, duration: 30 }
      @message = 'Playing a card...'
    end
  end

  def attack_one(side, target, enemy_side, lane)
    unit = side[lane]
    return unless unit
    data = CARDS[unit[:id]]
    bonus = 0
    [lane - 1, lane + 1].each do |n|
      bonus += 1 if n >= 0 && n < LANES && side[n] && CARDS[side[n][:id]][:sigil] == 'ALPHA'
    end
    victim = target[lane]
    play_sound(victim ? 'card_attack_creature' : 'card_attack_directly')
    if victim
      victim[:hp] -= data[:sigil] == 'POISON' ? victim[:hp] : data[:atk] + bonus
      if victim[:hp] <= 0
        if enemy_side
          @discard << victim[:id]
        else
          @enemy_discard << victim[:id] if @enemy_discard
        end
        play_sound('card_death')
        target[lane] = nil
      end
    elsif enemy_side
      @player_hp -= data[:atk] + bonus
    else
      @enemy_hp -= data[:atk] + bonus
    end
  end

  # Kept as a synchronous rules helper; normal play uses the sequence below.
  def attack(side, target, enemy_side)
    lanes = (0...LANES).to_a
    lanes.reverse! if enemy_side
    lanes.each do |lane|
      unit = side[lane]
      next unless unit
      strikes = CARDS[unit[:id]][:sigil] == 'DOUBLE' ? 2 : 1
      strikes.times { attack_one(side, target, enemy_side, lane) }
    end
  end

  def battle_busy?
    !!@animation || (@animation_queue && !@animation_queue.empty?)
  end

  def queue_draw
    return if @hand.length + @animation_queue.count { |event| event[:type] == :draw } >= 7
    if @draw.empty? && !@discard.empty?
      @draw = @discard.shuffle
      @discard = []
    end
    id = @draw.shift
    @animation_queue << { type: :draw, id: id, duration: 30 } if id
  end

  def queue_attacks(side_name)
    side = side_name == :player ? @player : @enemy
    lanes = (0...LANES).to_a
    lanes.reverse! if side_name == :enemy
    lanes.each do |lane|
      unit = side[lane]
      next unless unit
      strikes = CARDS[unit[:id]][:sigil] == 'DOUBLE' ? 2 : 1
      strikes.times { @animation_queue << { type: :attack, side: side_name, lane: lane, duration: 32 } }
    end
  end

  def end_turn
    return if battle_busy?
    @selected = nil
    @message = 'Resolving attacks...'
    queue_attacks(:player)
    @animation_queue << { type: :enemy_play, duration: 36 }
    @animation_queue << { type: :enemy_phase, duration: 1 }
  end

  def update_battle_animation
    return unless @animation_queue
    if !@animation && !@animation_queue.empty?
      @animation = @animation_queue.shift
      @animation[:elapsed] = 0
      if @animation[:type] == :enemy_play
        @enemy_energy = 3
        if @enemy_draw.empty? && !@enemy_discard.empty?
          @enemy_draw = @enemy_discard.shuffle
          @enemy_discard = []
        end
        if !@enemy_draw.empty? && @enemy_hand.length < 7
          @enemy_hand << @enemy_draw.shift
          play_card_sound
        end
        choices = (0...LANES).to_a.select { |i| allowed_lane?(@enemy, i) }
        @animation[:lane] = choices.sample unless choices.empty?
        if @animation[:lane] && !@enemy_hand.empty?
          @animation[:id] = @enemy_hand.delete_at(rand(@enemy_hand.length))
          @enemy_energy -= CARDS[@animation[:id]][:cost]
        end
      end
    end
    return unless @animation
    event = @animation
    event[:elapsed] += 1
    if event[:type] == :attack && event[:elapsed] == 16
      if event[:side] == :player
        attack_one(@player, @enemy, false, event[:lane])
        @battle_outcome = :win if @enemy_hp <= 0
      else
        attack_one(@enemy, @player, true, event[:lane])
        @battle_outcome = :loss if @player_hp <= 0
      end
    end
    return if event[:elapsed] < event[:duration]
    @animation = nil
    if @battle_outcome
      @animation_queue.clear
      @battle_outcome == :win ? won_battle : lost_battle
      return
    end
    case event[:type]
    when :draw
      @hand << event[:id]
      play_card_sound
      @message = 'Choose a card, then an empty lane.' if @animation_queue.empty?
    when :play
      play_card_sound
      @player[event[:lane]] = make_unit(event[:id])
      @message = 'Play another card or end your turn.'
    when :enemy_play
      if event[:id]
        play_card_sound
        @enemy[event[:lane]] = make_unit(event[:id])
      end
    when :enemy_phase
      queue_attacks(:enemy)
      @animation_queue << { type: :new_turn, duration: 1 }
    when :new_turn
      @turn += 1
      @energy = 3
      queue_draw
      @message = 'A new card and 3 energy. The nest watches.'
    end
  end

  def attack_offset(side, lane)
    event = @animation
    return 0 unless event && event[:type] == :attack && event[:side] == side && event[:lane] == lane
    # Smooth lunge toward the opposing row, then return.
    progress = event[:elapsed].to_f / event[:duration]
    distance = Math.sin(progress * Math::PI) * 38
    side == :player ? distance : -distance
  end

  def render_battle_animation
    event = @animation
    return unless event && (event[:type] == :draw || event[:type] == :play || (event[:type] == :enemy_play && event[:id]))
    progress = [event[:elapsed].to_f / event[:duration], 1.0].min
    eased = 1.0 - (1.0 - progress) ** 3
    if event[:type] == :draw
      target_x = 305 + @hand.length * 90
      card(180 + (target_x - 180) * eased, 20, event[:id], false, false, 82, 150, nil, false)
    elsif event[:type] == :play
      target_x = board_lane_x(event[:lane])
      card(event[:from_x] + (target_x - event[:from_x]) * eased, 20 + (240 - 20) * eased, event[:id], false, false, 82 + 38 * eased, 150 - 5 * eased, nil, false)
    else
      target_x = board_lane_x(event[:lane])
      card(640 + (target_x - 640) * eased, 638 + (415 - 638) * eased, event[:id], false, false, 120, 145, nil, false)
    end
  end

  def won_battle
    play_sound('found_cards')
    @reward_id = ['snake', 'double', 'alpha', 'poison', 'siren'].sample
    @reward_foil = rand(20) == 0 && @foils.length < 100
    @screen = :encounter_result
  end

  def lost_battle
    @result_title = 'DEFEAT'
    @result_text = 'The run is over. Temporary cards are lost.'
    @screen = :result
  end

  # Composite each card to a texture so art, frame and live stats tilt together.
  # The small perspective deformation is driven by mouse position, then eased
  # back to flat when the pointer leaves. Hit testing stays on the original slot.
  def card(x, y, id, foil = false, selected = false, w = 120, h = 160, hp = nil, hoverable = true)
    data = CARDS[id]
    return unless data
    @card_index ||= 0
    target_name = "nest_card_#{@card_index}".to_sym
    @card_index += 1
    target = @args.outputs[target_name]
    target.w = 240
    target.h = 360
    target.background_color = [0, 0, 0, 0]
    p = target.primitives
    color = foil ? [0, 255, 255] : [0, 175, 175]
    edge = selected ? [255, 0, 0] : color
    p << { x: 0, y: 0, w: 240, h: 360, path: :solid, r: 0, g: 18, b: 18 }
    p << { x: 4, y: 72, w: 232, h: 242, path: "sprites/nest/cards/#{id}.png" }
    p << { x: 4, y: 320, w: 232, h: 35, path: :solid, r: 0, g: 55, b: 55 }
    p << { x: 120, y: 349, text: data[:name], size_px: 24, r: color[0], g: color[1], b: color[2], alignment_enum: 1, primitive_marker: :label }
    p << { x: 120, y: 75, text: foil ? "#{data[:sigil]}  /  FOIL" : data[:sigil], size_px: 19, r: 0, g: 225, b: 225, alignment_enum: 1, primitive_marker: :label }
    p << { x: 10, y: 42, text: "ATK #{data[:atk]}", size_px: 22, r: color[0], g: color[1], b: color[2], primitive_marker: :label }
    p << { x: 230, y: 42, text: "HP #{hp || data[:hp]}", size_px: 22, r: color[0], g: color[1], b: color[2], alignment_enum: 2, primitive_marker: :label }
    p << { x: 120, y: 20, text: "COST #{data[:cost]}", size_px: 16, r: 0, g: 175, b: 175, alignment_enum: 1, primitive_marker: :label }
    p << { x: 0, y: 0, w: 240, h: 360, r: edge[0], g: edge[1], b: edge[2], primitive_marker: :border }

    @card_tilts ||= {}
    key = "#{@screen}:#{x}:#{y}" if hoverable
    tilt = hoverable ? (@card_tilts[key] ||= [0.0, 0.0, 0.0]) : [0.0, 0.0, 0.0]
    mouse = @args.inputs.mouse
    hovered = hoverable && mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h
    dx = hovered ? (mouse.x - (x + w / 2.0)) / (w / 2.0) : 0.0
    dy = hovered ? (mouse.y - (y + h / 2.0)) / (h / 2.0) : 0.0
    tilt[0] += (dx - tilt[0]) * 0.20
    tilt[1] += (dy - tilt[1]) * 0.20
    tilt[2] += ((hovered ? 1.0 : 0.0) - tilt[2]) * 0.20
    # A single rigid sprite avoids the diagonal crease of a two-triangle warp.
    # Tilt and lift are eased with the same hover state as before.
    lift = 6 * tilt[2]
    @args.outputs.primitives << { x: x - w * 0.02 * tilt[2], y: y + lift,
      w: w * (1.0 + 0.04 * tilt[2]), h: h * (1.0 + 0.04 * tilt[2]),
      angle: -tilt[0] * 5, path: target_name }

  end

  def battle_screen
    battle_table(@enemy_hp, @player_hp, @enemy_energy, @energy, @enemy_hand.length, @enemy_draw.length, @enemy_discard[-1], @draw.length, @discard[-1])
    label(640, 400, "ENCOUNTER #{@encounter}/3  |  TURN #{@turn}", 13, [0, 180, 180], 1)
    LANES.times do |i|
      x = board_lane_x(i)
      rect(x, 415, 120, 145, [35, 0, 0])
      border(x, 415, 120, 145, [140, 0, 0])
      card(x, 415 + attack_offset(:enemy, i), @enemy[i][:id], false, false, 120, 145, @enemy[i][:hp], attack_offset(:enemy, i) == 0) if @enemy[i]
      rect(x, 240, 120, 145, [0, 25, 25])
      border(x, 240, 120, 145, [0, 100, 100])
      card(x, 240 + attack_offset(:player, i), @player[i][:id], false, false, 120, 145, @player[i][:hp], attack_offset(:player, i) == 0) if @player[i]
      play_card(i) if !battle_busy? && hit?(x, 240, 120, 145)
    end
    slot_hover_sound
    label(190, 183, @message, 13, [0, 200, 200])
    @hand.each_with_index do |id, i|
      x = 305 + i * 90
      card(x, 20, id, false, @selected == i, 82, 150)
      @selected = (@selected == i ? nil : i) if !battle_busy? && hit?(x, 20, 82, 150)
    end
    render_battle_animation
    end_turn if button(975, 330, 125, 45, 'END TURN', !battle_busy?)
    lost_battle if button(975, 275, 125, 40, 'RETREAT', !battle_busy?)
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
        @result_title = 'YOU WIN'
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
    outcome_heading(@result_title == 'YOU WIN')
    label(640, 430, @result_text, 18, [0, 170, 170], 1)
    @screen = :menu if button(520, 280, 240, 50, 'MAIN MENU')
  end
end
