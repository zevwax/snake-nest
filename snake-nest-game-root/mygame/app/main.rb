require 'app/localization.rb'
require 'app/text_editor.rb'
require 'app/release.rb'
require 'app/playtime.rb'
require 'app/voucher_top.rb'
require 'app/account.rb'
require 'app/progress_codec.rb'
require 'app/progress_cloud.rb'
require 'app/sessions.rb'
require 'app/device.rb'
require 'app/error_notice.rb'
require 'app/battle_ui.rb'
require 'app/hacker_tooltip.rb'
require 'app/glossary.rb'

# Snake Nest: an intentionally small, self-contained offline prototype.
# The game uses DragonRuby's full 1280x720 logical canvas.
module Main
  include SnakeNestLocalization
  include SnakeNestTextEditor
  include SnakeNestRelease
  include SnakeNestPlaytime
  include SnakeNestVoucherTop
  include SnakeNestAccount
  include SnakeNestProgressCodec
  include SnakeNestProgressCloud
  include SnakeNestSessions
  include SnakeNestDevice
  include SnakeNestErrorNotice
  include SnakeNestBattleUI
  include SnakeNestHackerTooltip
  include SnakeNestGlossary
  CARDS = {
    'mouse' => { name: 'MOUSE', atk: 0, hp: 1, cost: 0, sigil: 'NUTRITIOUS' },
    'hacker' => { name: 'HACKER', atk: 1, hp: 999, cost: 0, sigil: 'HACKER' },
    'snake' => { name: 'DEAD MEAT', atk: 1, hp: 2, cost: 2, sigil: 'NONE' },
    'double' => { name: 'FORKED', atk: 1, hp: 2, cost: 4, sigil: 'DIAGONAL' },
    'alpha' => { name: 'ALPHA', atk: 1, hp: 3, cost: 4, sigil: 'ALPHA' },
    'poison' => { name: 'VENOM', atk: 1, hp: 1, cost: 5, sigil: 'POISON' },
    'siren' => { name: 'SIREN', atk: 1, hp: 2, cost: 2, sigil: 'SIREN' },
    'armor' => { name: 'THICK SKIN', atk: 1, hp: 2, cost: 6, sigil: 'ARMOR' },
    'cobra' => { name: 'COBRA', atk: 1, hp: 2, cost: 6, sigil: 'WEAKEN' },
    'flyer' => { name: 'FLYER', atk: 1, hp: 2, cost: 2, sigil: 'FLYING' },
    'masochist' => { name: 'MASOCHIST', atk: 0, hp: 2, cost: 2, sigil: 'WOUNDS', atk_label: 'WOUNDS' },
    'anteater' => { name: 'ANTEATER', atk: 0, hp: 2, cost: 4, sigil: 'ALLIES', atk_label: 'ALLIES' },
    'moon' => { name: 'MOON SNAKE', atk: 0, hp: 2, cost: 4, sigil: 'EMPTY', atk_label: 'EMPTY' }
  }
  STARTER = ['snake', 'snake', 'double', 'alpha']
  TEXT_SCALE = 3
  LANES = 4
  LOGICAL_W = 1280
  LOGICAL_H = 720
  PIXEL_X = 2.0
  PIXEL_Y = 2.0
  CARD_W = 43 * PIXEL_X
  CARD_H = 67 * PIXEL_Y
  # Sprite positions are the origins of the complete 43x67 canvases, not
  # the visible bounds of their artwork. These origins align with the slots
  # already drawn into the 640x360 battle blueprint, displayed at 2x.
  PLAYER_ROW_Y = 224
  ENEMY_ROW_Y = 354
  PLAYER_HAND_Y = 58
  ENEMY_HAND_Y = 520
  SIDE_PILE_X = 252
  LEFT_PILE_X = 360
  RIGHT_PILE_X = 942
  ENEMY_DISCARD_X = 252
  ENEMY_MAIN_X = 834
  ENEMY_SIDE_X = 942
  HAND_LEFT = 468
  HAND_RIGHT = 916
  ENEMY_HAND_LEFT = 360
  ENEMY_HAND_RIGHT = 806
  SAVE = 'snake_nest_save.txt'
  AUDIO_SAVE = 'snake_nest_audio.txt'
  ONLINE_URL = 'https://ieypkiicvvnmvnvkxlea.supabase.co/rest/v1/rpc/snake_nest_duel_v2'
  # Supabase anon key is intentionally public; it cannot access match rows.
  ONLINE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImlleXBraWljdnZubXZudmt4bGVhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUzNTYxOTAsImV4cCI6MjExMDkzMjE5MH0.iyECQR4H2Al_oPG0xgdiGGzulRgcT5L0c9Xh8ZIQaAs'

  MAP_NODES = {
    camp:  { x: 408, y: 260, description: 'Campfire: start of the location.' },
    skull1: { x: 408, y: 460, description: 'Skull: battle, then a shop.' },
    bonus1: { x: 640, y: 160, description: 'A bonus encounter.' },
    skull2: { x: 640, y: 560, description: 'Skull: battle, then a shop.' },
    bonus2: { x: 871, y: 260, description: 'A bonus encounter.' },
    boss: { x: 871, y: 460, description: 'Boss: battle, then a shop.' }
  }
  MAP_EDGES = { camp: [:skull1, :bonus1], skull1: [:skull2, :bonus2],
                bonus1: [:skull2, :bonus2], skull2: [:boss], bonus2: [:boss], boss: [] }
  MAP_BONUSES = [:cards, :merge, :remove, :sacrifice, :river, :duplicate, :treasure]
  BONUS_ART = { cards: 'Cardchoice', merge: 'Mushrooms', remove: 'Removecard', sacrifice: 'Cardmerge', river: 'Egress', duplicate: 'Duplicatecard', treasure: 'Backpack' }
  MAP_MOVE_TICKS = 42
  MAP_HOLD_TICKS = 18

  TRANSITION_PHASE_TICKS = 15 # 250 ms at DragonRuby's fixed 60 Hz

  def tick args
    @args = args
    setup unless @ready
    args.outputs.background_color = [0, 0, 0]
    update_audio_background
    @in_tick = true
    @card_index = 0
    @tooltip = nil
    account_update if @account_request
    device_update
    progress_cloud_poll if @progress_request
    progress_apply_loaded if @progress_needs_apply
    release_update
    playtime_tick
    voucher_tick
    voucher_top_tick
    @net_leaving = true if @net_searching && @progress_pending_action
    online_update if @net_searching || @screen == :online || @screen == :online_battle
    if @account_token && @account_refresh_at && !@account_request && Kernel.tick_count >= @account_refresh_at
      account_send(:refresh)
    end
    if @progress_loaded && @progress_error
      progress_begin_recovery unless @progress_request
    end
    if @progress_pending_action && @progress_loaded && !@progress_error
      @click = nil
      render_scene(false)
      progress_autosave
      progress_finish_pending_action unless @net_searching || @net_request
      present_scene
      @in_tick = false
      return
    end
    if @transition
      advance_transition
      # Render targets must be populated every tick. Reusing :nest_scene
      # without drawing it can expose DragonRuby's checkerboard placeholder.
      render_scene(false)
    else
      @click = args.inputs.mouse.click
      if @screen == :map
        update_map_motion
        arrival = take_map_arrival if @map && @map[:arrived]
        enter_map_node(arrival) if arrival
      end
      update_battle_animation if @screen == :battle
      render_scene(true) unless @transition
    end
    progress_autosave if @progress_loaded
    present_scene
    @in_tick = false
  end

  def scene_primitives
    @args.outputs[:nest_scene].primitives
  end

  def render_scene(interactive)
    target = @args.outputs[:nest_scene]
    target.w = LOGICAL_W
    target.h = LOGICAL_H
    target.background_color = [0, 0, 0, 0]
    @click = nil unless interactive
    update_hacker_notice(interactive)
    panel_click = @click if hacker_notice_mouse_in_panel?
    @click = nil if hacker_notice_mouse_in_panel?
    case @screen
    when :auth_choice then auth_choice_screen
    when :accounts then sessions_screen
    when :account_login then account_login_screen
    when :account_password then account_password_screen
    when :account_register then account_register_screen
    when :account_settings then account_settings_screen
    when :account_devices then device_screen
    when :account_loading then progress_loading_screen
    when :menu then menu
    when :glossary then glossary_screen
    when :play then play_menu
    when :voucher_top then voucher_top_screen
    when :difficulty then difficulty_screen
    when :run_victory then run_victory_screen
    when :settings then settings_menu
    when :sound_settings then sound_settings_screen
    when :deck then deck_screen
    when :battle then battle_screen
    when :map then map_screen
    when :shop then shop_screen
    when :bonus then bonus_screen
    when :encounter_result then encounter_result_screen
    when :result then result_screen
    when :online then online_screen
    when :online_battle then online_battle_screen
    when :online_result then online_result_screen(@net_visual || @net_view)
    end
    render_dragged_card if interactive && @drag
    render_returning_card if @return_drag && @return_drag[:screen] == @screen
    render_card_tooltip if @tooltip && !@drag && !@hacker_notice_open
    @click = panel_click if hacker_notice_mouse_in_panel? && panel_click
    render_hacker_notice if @hacker_notice_open && [:battle, :online_battle].include?(@screen)
    online_search_panel if @net_searching && interactive
    breadcrumbs(interactive) unless [:battle, :online_battle].include?(@screen)
    snap_scene_primitives(target.primitives)
  end

  # Positions are rounded in DragonRuby logical pixels, not to a shared
  # two-pixel lattice. Sprite source pixels are scaled independently by 2.
  def snap_scene_primitives(primitives)
    primitives.each do |p|
      next unless p.is_a?(Hash)
      [:x, :y, :x2, :y2, :x3, :y3, :w, :h].each do |key|
        p[key] = p[key].round if p[key].is_a?(Numeric)
      end
      p[:w] = 1 if p[:w].is_a?(Numeric) && p[:w] < 1
      p[:h] = 1 if p[:h].is_a?(Numeric) && p[:h] < 1
    end
  end

  def breadcrumb_path
    root = [['SN', :auth_choice]]
    case @screen
    when :auth_choice then root
    when :account_register then root + [['SIGN UP', :account_register]]
    when :account_login then root + [['SIGN IN', :account_login]]
    when :account_password then root + [['SIGN IN', :account_login], ['PASSWORD', :account_password]]
    when :accounts, :account_loading then root + [['ACCOUNTS', :accounts]]
    when :account_devices then root + [['MENU', :menu], ['ACCOUNT', :account_settings], ['TRUSTED DEVICES', :account_devices]]
    else
      root += [['MENU', :menu]]
      case @screen
      when :menu then root
      when :account_settings
        root += [['SETTINGS', :settings]] if @profile_return == :settings
        root + [['ACCOUNT', :account_settings]]
      when :settings then root + [['SETTINGS', :settings]]
      when :sound_settings then root + [['SETTINGS', :settings], ['SOUND', :sound_settings]]
      when :deck then root + [['DECK', :deck]]
      when :glossary then root + [['GLOSSARY', :glossary]]
      when :play then root + [['PLAY', :play]]
      when :difficulty then root + [['PLAY', :play], ['DIFFICULTY', :difficulty]]
      when :voucher_top then root + [['ONLINE TOP', :voucher_top]]
      when :online, :online_battle, :online_result then root + [['PLAY', :play], ['ONLINE', :online]]
      when :map, :battle, :shop, :bonus, :encounter_result, :run_victory, :result
        root + [['PLAY', :play], ['RUN', @screen]]
      else root
      end
    end
  end

  def breadcrumb_navigate(destination)
    return if @account_request || @progress_request || @device_request
    if @screen == :online_battle
      @net_leaving = true
      return
    end
    if destination == :auth_choice && @account_id && @progress_loaded
      @progress_pending_action = :go_root
      @progress_dirty = true
      return
    end
    if @screen == :account_loading && destination == :auth_choice
      account_setup
      progress_cloud_reset
      @progress_pending_action = nil
    end
    if @screen == :online_result
      @net_token = nil
      @net_view = nil
      @net_visual = nil
    end
    if [:account_login, :account_password, :account_register, :auth_choice].include?(destination)
      account_open(destination)
    else
      DR.stop_text_input if @screen == :account_settings
      switch_screen(destination)
    end
  end

  def breadcrumbs(interactive)
    return if @screen == :quit
    path = breadcrumb_path
    rect(0, 690, 1090, 30, [0, 12, 12], 235)
    x = 12
    path.each_with_index do |entry, index|
      title, destination = entry
      text = translate(title)
      width = editor_chars(text).length * 6 * 2.0
      label(x, 714, text, 9, index == path.length - 1 ? [0, 220, 220] : [0, 150, 150])
      breadcrumb_navigate(destination) if interactive && index < path.length - 1 && hit?(x, 690, width, 30)
      x += width
      if index < path.length - 1
        label(x, 714, ' > ', 9, [0, 130, 130])
        x += 3 * 6 * 2.0
      end
    end
  end

  def switch_screen(destination)
    if destination == :quit && @progress_loaded && @account_id
      @progress_pending_action = :quit
      @progress_dirty = true
      return
    end
    return if destination == @screen || @transition
    if @screen == :menu && @account_focus == :email
      DR.stop_text_input
      @account_focus = nil
      @editor_field = nil
    end
    unless @in_tick
      @drag = nil
      @return_drag = nil
      @screen = destination
      return
    end
    @drag = nil
    @return_drag = nil
    @transition = { to: destination, elapsed: 0 }
  end

  def advance_transition
    t = @transition
    t[:elapsed] += 1
    if t[:elapsed] == TRANSITION_PHASE_TICKS * 2
      if t[:to] == :quit
        DR.request_quit
      else
        @screen = t[:to]
      end
    elsif t[:elapsed] >= TRANSITION_PHASE_TICKS * 3
      @transition = nil
    end
  end

  def transition_alpha
    return 0 unless @transition
    elapsed = @transition[:elapsed]
    phase = TRANSITION_PHASE_TICKS
    if elapsed < phase
      (255.0 * elapsed / phase).to_i
    elsif elapsed <= phase * 2
      255
    else
      (255.0 * (phase * 3 - elapsed) / phase).to_i
    end
  end

  def build_stamp(now = Time.now)
    utc = now.utc
    "V #{SnakeNestRelease::CLIENT_VERSION.to_s.rjust(4, '0')}  #{utc.year.to_s.rjust(4, '0')}-#{utc.month.to_s.rjust(2, '0')}-#{utc.day.to_s.rjust(2, '0')} #{utc.hour.to_s.rjust(2, '0')}:#{utc.min.to_s.rjust(2, '0')}:#{utc.sec.to_s.rjust(2, '0')} UTC"
  end

  # The source GIF has 2522 frames at 100 ms each. One frame is used
  # throughout the game, so the animation does not restart on screen changes.
  def background_frame(tick)
    frame = ((tick / 6).to_i % 2522).to_s.rjust(4, '0')
    "sprites/nest/resources_e3d2ddf/background/frames/#{frame}.png"
  end

  # Pause at the last displayed frame from the beginning of the transition
  # into a battle until its result transition starts; resume without a jump.
  def background_animation_tick(now)
    destination = @transition && @transition[:to]
    paused = destination ? [:battle, :online_battle].include?(destination) : [:battle, :online_battle].include?(@screen)
    if @background_last_tick.nil?
      @background_clock = now
    elsif !paused && !@background_was_paused
      @background_clock += [now - @background_last_tick, 0].max
    end
    @background_last_tick = now
    @background_was_paused = paused
    @background_clock
  end

  def present_scene
    background = background_frame(background_animation_tick(Kernel.tick_count))
    if @background_previous_path && @background_previous_path != background
      $gtk.reset_sprite(@background_previous_path)
    end
    @background_previous_path = background
    @args.outputs.primitives << { x: 0, y: 0, w: 1280, h: 720, path: background, scale_quality_enum: 0 }
    @args.outputs.primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_scene, scale_quality_enum: 0 }
    alpha = transition_alpha
    if alpha > 0
      @args.outputs.primitives << { x: 0, y: 0, w: 1280, h: 720, path: background, a: alpha, scale_quality_enum: 0 }
    end
    # The stamp is composited last, including over fully opaque transitions.
    stamp = build_stamp
    stamp_target = @args.outputs[:nest_build_stamp]
    stamp_target.w = 640
    stamp_target.h = 360
    stamp_target.background_color = [0, 0, 0, 0]
    stamp_width = editor_chars(stamp).length * 6
    card_pixel_text(stamp_target.primitives, stamp, 4 + stamp_width / 2, 4, stamp_width, 1, [85, 85, 85])
    @args.outputs.primitives << { x: 0, y: 0, w: stamp_width + 8, h: 16, path: :solid, r: 0, g: 0, b: 0, a: 255 }
    @args.outputs.primitives << { x: 0, y: 0, w: 640, h: 360, path: :nest_build_stamp, scale_quality_enum: 0 }
    error_present
  end

  def setup
    @ready = true
    @language = 'en'
    @glossary_seen = SnakeNestGlossary::GLOSSARY_STARTER.dup
    account_setup
    progress_cloud_reset
    release_setup
    @screen = :auth_choice
    @difficulty = :normal
    @master_unlocked = false
    @selected = nil
    @drag = nil
    @foils = STARTER.dup
    @immortal_voucher_indices = [0, 1, 2, 3]
    @equipped = [0, 1, 2, 3]
    @suspended_foils = []
    @music_volume, @sfx_volume, @ambient_volume = [25, 100, 25]
    @sfx_seq = 0
    # Legacy shared files are deliberately not imported into an arbitrary account.
    DR.set_window_size 1280, 720
    # Saved refresh tokens alone are not proof that this installation and
    # current network have been trusted. Start at SN until trust is verified.
    DR.start_text_input
    device_setup
  end

  # The temporarily disabled Fetch cards are hidden but preserved in saves.
  def decode_collection(raw)
    return nil unless raw && raw.start_with?('SNAKE1|')
    parts = raw.split('|')
    cards = (parts[1] || '').split(',')
    indices = (parts[2] || '').split(',').map { |v| v.to_i }
    suspended = (parts[3] || '').split(',')
    return nil if cards.any? { |id| !CARDS[id] && id != 'fetch' }
    return nil if suspended.any? { |id| id != 'fetch' }
    return nil if indices.length > 8 || indices.uniq.length != indices.length || indices.any? { |i| i < 0 || i >= cards.length }
    active = []
    equipped = []
    cards.each_with_index do |id, old_index|
      if id == 'fetch'
        suspended << id
      else
        equipped << active.length if indices.include?(old_index)
        active << id
      end
    end
    equipped = [0] if equipped.empty? && !indices.empty?
    { foils: active, equipped: equipped, suspended: suspended }
  end

  def load_collection
    decoded = decode_collection(DR.read_file(SAVE))
    return unless decoded
    @foils = decoded[:foils]
    @equipped = decoded[:equipped]
    @suspended_foils = decoded[:suspended]
  end

  def save_collection
    @progress_dirty = true
  end

  def decode_audio_settings(raw)
    return [25, 100] unless raw && raw.start_with?('SNAKEAUDIO1|')
    fields = raw.split('|')
    return [25, 100] unless fields.length == 3 && [fields[1], fields[2]].all? { |value| value.length.between?(1, 3) && value.chars.all? { |c| c >= '0' && c <= '9' } }
    music, effects = fields[1].to_i, fields[2].to_i
    return [25, 100] unless music <= 100 && effects <= 100
    [music, effects]
  end

  def persist_audio_settings
    @progress_dirty = true
  end

  def change_volume(channel, amount)
    return false unless [:music, :effects, :ambient].include?(channel) && amount.is_a?(Integer)
    if channel == :music
      @music_volume = [[@music_volume + amount, 0].max, 100].min
      @args.audio[:music][:gain] = @music_volume / 100.0 if @args && @args.audio[:music] && !@music_fade
    elsif channel == :ambient
      @ambient_volume = [[(@ambient_volume || 25) + amount, 0].max, 100].min
      @args.audio[:theme][:gain] = @ambient_volume / 100.0 if @args && @args.audio[:theme]
    else
      @sfx_volume = [[@sfx_volume + amount, 0].max, 100].min
      if @args
        32.times do |index|
          track = @args.audio["snake_sfx_#{index}".to_sym]
          track[:gain] = @sfx_volume / 100.0 if track
        end
      end
    end
    persist_audio_settings
    true
  end

  def rect(x, y, w, h, color, alpha = 255)
    scene_primitives << { x: x, y: y, w: w, h: h, path: :solid, r: color[0], g: color[1], b: color[2], a: alpha }
  end

  def border(x, y, w, h, color)
    scene_primitives << { x: x, y: y, w: w, h: h, r: color[0], g: color[1], b: color[2], primitive_marker: :border }
  end

  # Each glyph uses 2×2 logical pixels, with independently positioned origins.
  def label(x, y, text, size = 18, color = [0, 220, 220], align = 0)
    value = translate(text.to_s).gsub('—', '-').gsub('–', '-')
    chars = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }
    gx = x.round
    gx -= chars.length * 6 if align == 1
    gx -= chars.length * 12 if align == 2
    gy = (y - 21).round
    chars.each_with_index do |char, i|
      src = card_glyph_position(char)
      x0 = gx + i * 12
      x1 = x0 + 12
      y0 = gy
      y1 = y0 + 16
      scene_primitives << { x: x0, y: y0, w: x1 - x0, h: y1 - y0,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: src[0], source_y: 384 - src[1] - 8,
        source_w: 6, source_h: 8, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0,
        semantic_text: i == 0 ? translate(text.to_s) : nil }
    end
  end

  def wrap_text(text, size, width)
    limit = [(width * 0.5 / 6).to_i, 1].max
    lines = []
    current = ''
    (text || '').split(' ').each do |word|
      chars = editor_chars(word)
      unless current.empty?
        if editor_chars(current).length + 1 + chars.length <= limit
          current += ' ' + word
          next
        end
        lines << current
        current = ''
      end
      while chars.length > limit
        lines << chars[0, limit].join
        chars = chars[limit..-1]
      end
      current = chars.join
    end
    lines << current unless current.empty?
    lines
  end

  def paragraph(x, y, text, size, width, color = [0, 220, 220])
    wrap_text(translate(text || ''), size, width).each_with_index do |line, index|
      label(x, y - index * 25, line, size, color)
    end
  end

  def hit?(x, y, w, h)
    @click && @click.x >= x && @click.x < x + w && @click.y >= y && @click.y < y + h
  end

  # A vertical menu uses the smallest resource variant that fits its longest
  # visible label. Groups are local to a draw call and may be nested.
  def with_button_group(labels, raw_labels = [], fallback_width = 0)
    previous = @button_group_chars
    previous_width = @button_group_fallback_width
    lengths = labels.map { |value| editor_chars(translate(value.to_s)).length }
    lengths += raw_labels.map { |value| editor_chars(value.to_s).length }
    @button_group_chars = lengths.max || 0
    @button_group_fallback_width = fallback_width
    yield
  ensure
    @button_group_chars = previous
    @button_group_fallback_width = previous_width
  end

  def ui_button_char_count(text, raw = false)
    actual = editor_chars(raw ? text.to_s : translate(text.to_s)).length
    [actual, @button_group_chars || 0].max
  end

  def ui_button_width(text, raw = false, original_width = 0)
    n = ui_button_char_count(text, raw)
    if n > 16
      minimum = @button_group_chars ? (@button_group_fallback_width || 0) : original_width
      return [n * 12 + 8, minimum].max
    end
    group = [[((n - 1) / 4).to_i, 0].max, 3].min
    [27, 51, 75, 99][group] * PIXEL_X
  end

  def ui_button_background(x, y, w, h, text, color, raw = false)
    n = ui_button_char_count(text, raw)
    sw = ui_button_width(text, raw, w)
    sh = 10 * PIXEL_Y
    bx = x + (w - sw) / 2
    by = y + (h - sh) / 2
    state = color[1] <= 65 ? 'disabled' : (color[1] >= 255 ? 'hover' : 'enabled')
    if n > 16
      # Extend the middle column of the supplied 27-pixel frame; its corner
      # and border pixels remain exactly 2x2 logical pixels.
      path = "sprites/nest/resources_24e016a/ui/buttons/border_color/#{state}.png"
      scene_primitives << { x: bx, y: by, w: 2, h: sh, path: path,
        source_x: 0, source_y: 0, source_w: 1, source_h: 10, scale_quality_enum: 0 }
      scene_primitives << { x: bx + 2, y: by, w: sw - 4, h: sh, path: path,
        source_x: 1, source_y: 0, source_w: 1, source_h: 10, scale_quality_enum: 0 }
      scene_primitives << { x: bx + sw - 2, y: by, w: 2, h: sh, path: path,
        source_x: 26, source_y: 0, source_w: 1, source_h: 10, scale_quality_enum: 0 }
    else
      group = [[((n - 1) / 4).to_i, 0].max, 3].min
      names = ['1_to_4', '5_to_8', '9_to_12', '13_to_16']
      scene_primitives << { x: bx, y: by, w: sw, h: sh,
        path: "sprites/nest/resources_24e016a/ui/buttons/derived/button_from_#{names[group]}_chars_#{state}.png", scale_quality_enum: 0 }
    end
    sw
  end

  def button(x, y, w, h, text, enabled = true)
    hit_width = [w, ui_button_width(text, false, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    ui_button_background(x, y, w, h, text, color)
    label(x + w / 2, y + h / 2 + 13, text, 21, color, 1)
    enabled && hit?(hit_x, y, hit_width, h)
  end

  def frame(title, subtitle)
    rect(0, 660, 1280, 60, [0, 20, 20])
    rect(0, 658, 1280, 2, [0, 135, 135])
  end

  # Text glyphs use their source pixels at 2×2; positions are logical integers.
  def menu_pixel_text(text, center_x, bottom_y, max_width, color = [0, 220, 220])
    ok = pixel_grid_text(:nest_menu_text, translate(text), center_x, bottom_y, max_width, color)
    label(center_x, bottom_y + 34, text, 12, color, 1) unless ok
  end

  def pixel_grid_text(target_name, text, center_x, bottom_y, max_width, color)
    target = @args.outputs[target_name]
    target.w = LOGICAL_W
    target.h = LOGICAL_H
    target.background_color = [0, 0, 0, 0]
    return false if editor_chars(text).length * 12 > max_width
    card_pixel_text(target.primitives, text, center_x.round,
      bottom_y.round, max_width.round, 2, color)
  end

  def menu_nav_button(x, y, w, h, text, enabled = true)
    hit_width = [w, ui_button_width(text, false, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    ui_button_background(x, y, w, h, text, color)
    menu_pixel_text(text, x + w / 2, y + (h - 16) / 2, hit_width - 4, color)
    enabled && hit?(hit_x, y, hit_width, h)
  end

  def menu
    items = ['PLAY', 'DECK', 'SETTINGS', 'ONLINE TOP', 'EXIT', 'GLOSSARY']
    items << 'CONTINUE' if @resume_screen
    with_button_group(items) do
      switch_screen(:glossary) if menu_nav_button(520, 305, 240, 46, 'GLOSSARY')
      switch_screen(:play) if menu_nav_button(520, 250, 240, 46, 'PLAY')
      switch_screen(:deck) if menu_nav_button(520, 195, 240, 46, 'DECK')
      switch_screen(:settings) if menu_nav_button(520, 140, 240, 46, 'SETTINGS')
      voucher_top_open if menu_nav_button(520, 85, 240, 46, 'ONLINE TOP', !!@account_token)
      switch_screen(:quit) if menu_nav_button(520, 30, 240, 46, 'EXIT')
      if @resume_screen && menu_nav_button(520, 360, 240, 46, 'CONTINUE')
        destination = @resume_screen
        @resume_screen = nil
        switch_screen(destination)
      end
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_menu_text, scale_quality_enum: 0 }
    profile_menu
    password_reminder
    release_banner
  end

  # This is account progress, not a trusted anti-cheat counter. Existing saves
  # did not record battles, so their earlier total cannot be reconstructed.
  def count_started_battle(match_token = nil)
    return unless @account_id
    if match_token
      return if @counted_started_match_token == match_token
      @counted_started_match_token = match_token
    end
    @started_battles = (@started_battles || 0) + 1
    @progress_dirty = true
  end

  def count_completed_run
    return if @run_counted
    @run_counted = true
    @completed_runs = (@completed_runs || 0) + 1
    @progress_dirty = true
  end

  def settings_menu
    frame('SETTINGS', 'SOUND AND ACCOUNT')
    with_button_group(['SOUND', 'ACCOUNT']) do
      switch_screen(:sound_settings) if button(440, 430, 400, 55, 'SOUND')
      if button(440, 345, 400, 55, 'ACCOUNT')
        @profile_return = :settings
        account_open(:account_settings)
      end
    end
    set_language(@language == 'ru' ? 'en' : 'ru') if button(1080, 600, 160, 45, @language == 'ru' ? 'ENGLISH' : 'РУССКИЙ')
  end

  def sound_settings_screen
    frame('SOUND', 'MUSIC AND SOUND EFFECTS')
    label(290, 530, 'MUSIC', 20, [0, 220, 220])
    label(640, 530, "#{@music_volume}%", 20, [0, 220, 220], 1)
    change_volume(:music, -10) if button(800, 480, 100, 50, '-')
    change_volume(:music, 10) if button(920, 480, 100, 50, '+')
    label(290, 390, 'SOUND EFFECTS', 20, [0, 220, 220])
    label(640, 390, "#{@sfx_volume}%", 20, [0, 220, 220], 1)
    if button(800, 340, 100, 50, '-')
      change_volume(:effects, -10)
      play_card_sound
    end
    if button(920, 340, 100, 50, '+')
      change_volume(:effects, 10)
      play_card_sound
    end
    label(290, 250, 'AMBIENT', 20, [0, 220, 220])
    label(640, 250, "#{@ambient_volume}%", 20, [0, 220, 220], 1)
    change_volume(:ambient, -10) if button(800, 200, 100, 50, '-')
    change_volume(:ambient, 10) if button(920, 200, 100, 50, '+')
  end

  def play_menu
    frame('PLAY', '')
    with_button_group(['OFFLINE', 'ONLINE']) do
      if button(470, 390, 340, 60, 'OFFLINE', !@equipped.empty?)
        switch_screen(:difficulty)
      end
      if button(470, 310, 340, 60, 'ONLINE', !!release_available? && !@equipped.empty? && !@net_searching)
        online_start
      end
    end
    label(640, 180, 'Select at least one voucher for the run deck.', 12, [0, 150, 150], 1) if @equipped.empty?
    if release_outdated?
      label(640, 292, 'UPDATE REQUIRED FOR ONLINE', 10, [0, 180, 180], 1)
    elsif !@release_latest
      label(640, 292, 'CHECKING FOR UPDATES...', 10, [0, 180, 180], 1) unless @release_error
    end
  end

  DIFFICULTIES = {
    easy: { player_hp: 9, enemy_hp: 7 }, normal: { player_hp: 9, enemy_hp: 9 },
    hard: { player_hp: 9, enemy_hp: 11 }, master: { player_hp: 9, enemy_hp: 13 }
  }

  def difficulty_screen
    frame('DIFFICULTY', 'CHOOSE YOUR CHALLENGE')
    [:easy, :normal, :hard, :master].each_with_index do |level, index|
      unlocked = level != :master || @master_unlocked
      text = level.to_s.upcase
      text += ' *' if level == (@difficulty || :normal)
      @difficulty = level if button(195 + index * 225, 410, 210, 55, text, unlocked)
    end
    label(640, 340, 'Win on HARD to unlock MASTER.', 13, [0, 180, 180], 1)
    start_run if button(440, 230, 400, 55, 'BEGIN RUN', !@equipped.empty?)
  end

  def online_start
    return false if @equipped.empty?
    return false unless release_available?
    return false if @net_searching
    @net_searching = true
    @phase_draw_choice = false
    @net_search_error = false
    @net_token = nil
    @glossary_online_new = {}
    @net_request = nil
    @net_view = nil
    @net_visual = nil
    @net_history_due = false
    @net_seq = 0
    @net_events = []
    @net_steps = []
    @net_animation = nil
    @net_wounds = []
    @net_selected = nil
    @net_leaving = false
    @net_message = 'Connecting to the nest...'
    @net_message_error = false
    online_send('join')
  end

  # Carry the signed-in identity to matchmaking so server-side rules can
  # associate future matches with accounts. The anon key is only a fallback.
  def online_authorization
    token = @account_token
    token.is_a?(String) && !token.empty? ? token : ONLINE_KEY
  end

  def online_prior_battles
    count = @started_battles || 0
    count -= 1 if @net_token && @counted_started_match_token == @net_token
    [count, 0].max
  end

  def online_send(op, lane = nil, index = nil)
    return if @net_request || !release_available?
    if op == 'join'
      cards = @equipped.map { |i| '"' + @foils[i] + '"' }.join(',')
      payload = '{"selected":[' + cards + '],"client_version":' + SnakeNestRelease::CLIENT_VERSION.to_s + ',"prior_battles":' + online_prior_battles.to_s + '}'
    elsif op == 'history'
      payload = "{\"token\":\"#{@net_token}\",\"after_id\":#{@net_seq || 0},\"client_version\":#{SnakeNestRelease::CLIENT_VERSION}}"
    else
      payload = "{\"op\":\"#{op}\",\"client_version\":#{SnakeNestRelease::CLIENT_VERSION}"
      payload += ",\"token\":\"#{@net_token}\"" if @net_token
      payload += ",\"lane\":#{lane}" unless lane.nil?
      payload += ",\"card_index\":#{index}" unless index.nil?
      payload += ",\"prior_battles\":#{online_prior_battles}"
      payload += '}'
    end
    headers = ["Content-Type: application/json", "apikey: #{ONLINE_KEY}",
               "Authorization: Bearer #{online_authorization}", "Content-Length: #{payload.bytesize}"]
    url = if op == 'history'
            ONLINE_URL.sub('snake_nest_duel_v2', 'snake_nest_history_v5')
          elsif op == 'join'
            ONLINE_URL.sub('snake_nest_duel_v2', 'snake_nest_join_v5')
          else
            ONLINE_URL.sub('snake_nest_duel_v2', 'snake_nest_duel_v5')
          end
    headers << "x-snake-lease: #{@device_lease}" if @device_lease
    @net_request = DR.http_post_body url, payload, headers
    @net_op = op
    @net_started = Kernel.tick_count
  end

  def online_update
    if release_outdated?
      @net_request = nil
      @net_token = nil
      @net_leaving = false
      @net_searching = false
      switch_screen(:play) if @screen == :online || @screen == :online_battle
      return
    end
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
            @net_message_error = true
            error_notify(@net_message)
            online_search_failed if operation == 'join'
          end
        else
          @net_message = 'Connection failed. Check your internet and retry.'
          @net_message_error = true
          error_notify(@net_message)
          if operation == 'history'
            @net_history_due = true
            @net_history_retry = Kernel.tick_count + 120
          end
          online_search_failed if operation == 'join'
          online_abandon if operation == 'leave'
        end
      elsif Kernel.tick_count - @net_started > 1200
        operation = @net_op
        @net_request = nil
        @net_message = 'Connection timed out. Check your internet and retry.'
        @net_message_error = true
        error_notify(@net_message)
        if operation == 'history'
          @net_history_due = true
          @net_history_retry = Kernel.tick_count + 120
        end
        online_search_failed if operation == 'join'
        online_abandon if operation == 'leave'
      end
    end
    return unless @net_searching || @screen == :online || @screen == :online_battle
    update_online_animation if @screen == :online_battle
    if @net_leaving && !@net_request
      if @net_token
        online_send('leave')
      else
        @net_leaving = false
        @net_searching = false
        switch_screen(:play) if @screen == :online
      end
    elsif @net_token && !@net_request && @net_history_due && Kernel.tick_count >= (@net_history_retry || 0)
      @net_history_due = false
      online_send('history')
    elsif @net_token && !@net_request && (!@net_view || @net_view['status'] != 'finished') && Kernel.tick_count >= (@net_next_poll || 0)
      online_send('poll')
    end
  end

  def online_search_failed
    @net_searching = false
    @net_leaving = false
    @net_search_error = true
  end

  # If a leave cannot reach the server, its heartbeat expiry forfeits the match.
  def online_abandon
    @net_token = nil
    @net_leaving = false
    @net_searching = false
    switch_screen(:play) if @screen == :online || @screen == :online_battle
  end

  def online_response(operation, data)
    unless data.is_a?(Hash)
      @net_message = 'Invalid server response. Please retry.'
      @net_message_error = true
      error_notify(@net_message)
      return
    end
    if data['error']
      if data['error'] == 'Update required'
        latest = data['latest_version']
        release_apply({ 'latest_version' => latest.to_i, 'download_url' => @release_url }) if latest.is_a?(Numeric)
        @release_next_check = 0
        @net_token = nil
        @net_leaving = false
        @net_searching = false
        switch_screen(:play) if @screen == :online || @screen == :online_battle
      end
      server_error = data['error'].to_s
      @net_message = @language == 'ru' && !SnakeNestLocalization::RU.key?(server_error) ? 'Unexpected server response.' : server_error
      @net_message_error = true
      error_notify(@net_message)
      online_search_failed if operation == 'join'
      if data['error'] == 'Session expired' || data['error'] == 'Invalid session'
        @net_token = nil
        @net_view = nil
        @net_searching = false
        switch_screen(:online) if @screen == :online || @screen == :online_battle
      end
      @net_next_poll = Kernel.tick_count + 120
      return
    end
    if operation == 'history'
      events = data['events'] || []
      @net_events ||= []
      events.each do |event|
        next unless event['id'] && event['id'] > (@net_seq || 0)
        @net_events << event
        @net_seq = event['id']
      end
      @net_history_due = true if events.length == 100
      if events.empty? && !@net_visual && @net_view
        @net_visual = copy_online_value(@net_view)
      end
      return
    end
    @net_token = data['token'] if data['token']
    count_started_battle(@net_token) if @net_token && ['matched', 'playing', 'finished'].include?(data['status'])
    @net_next_poll = Kernel.tick_count + 120
    case data['status']
    when 'waiting'
      @net_message = 'Searching for another player...'
      @net_message_error = false
    when 'matched'
      if @net_searching && !@net_leaving
        online_preserve_run
        @transition = nil
        @screen = :online
        @drag = nil
      end
      @net_message = 'Opponent found. Loading the duel...'
      @net_message_error = false
      @net_next_poll = 0
    when 'playing', 'finished'
      online_preserve_run if @net_searching && !@net_leaving
      if operation == 'play' && @net_view && data['status'] == 'playing' && data['me'] && @net_view['me'] && data['me']['hand'].length < @net_view['me']['hand'].length
        play_card_sound
      end
      if data['status'] == 'finished' && @net_token && @counted_match_token != @net_token
        @counted_match_token = @net_token
        @completed_runs = (@completed_runs || 0) + 1
        @progress_dirty = true
      end
      @net_view = data
      @net_history_due = true if @net_token
      @net_selected = nil if ['play', 'end_main', 'end_side'].include?(operation)
      @net_message = 'Opponent connected.'
      @net_message_error = false
      unless @net_leaving
        if @net_searching
          @net_searching = false
          @transition = nil
          @screen = :online_battle
          @drag = nil
        else
          switch_screen(:online_battle)
        end
      end
    when 'left'
      @net_token = nil
      @net_leaving = false
      @net_searching = false
      switch_screen(:play) if @screen == :online
    else
      @net_message = 'Unexpected server response.'
      @net_message_error = true
      error_notify(@net_message)
    end
    if operation == 'leave' && data['status'] == 'finished'
      @net_leaving = false
      @net_history_due = true
      switch_screen(:online_battle)
    end
  end

  # Matching ends an active offline run, preserving its selected vouchers (already
  # in the collection) and its staged treasure vouchers exactly once.
  def online_preserve_run
    active = [:map, :battle, :shop, :bonus, :encounter_result, :run_victory]
    destination = @transition && @transition[:to]
    return unless active.include?(@screen) || active.include?(destination) || active.include?(@resume_screen)
    count_completed_run
    @foils.concat(@run_earned_foils || [])
    @run_earned_foils = []
    @run_staked_indices = nil
    @resume_screen = nil
    @run_deck = nil
    save_collection
  end

  def online_search_panel
    rect(10, 668, 440, 45, [0, 15, 15])
    border(10, 668, 440, 45, [0, 180, 180])
    text = @net_leaving ? 'CANCELLING...' : 'SEARCHING FOR A DUEL'
    label(20, 697, text, 8, [0, 220, 220])
    if !@net_leaving && hit?(370, 668, 80, 45)
      @net_leaving = true
    end
    label(410, 697, 'CANCEL', 9, [0, 220, 220], 1) unless @net_leaving
  end

  def online_screen
    frame('ONLINE DUEL', 'MATCHMAKING')
    label(640, 500, @net_message, 21, [0, 220, 220], 1) unless @net_message_error
    label(640, 450, 'Each player brings their selected deck.', 17, [0, 150, 150], 1)
    cancel_text = @net_leaving ? 'CANCELLING...' : 'CANCEL'
    labels = [cancel_text]
    labels << 'RETRY' if !@net_token && !@net_request && !@net_leaving
    with_button_group(labels, [], 240) do
      if !@net_token && !@net_request && !@net_leaving
        if button(520, 340, 240, 50, 'RETRY')
          @net_message = 'Connecting to the nest...'
          @net_message_error = false
          online_send('join')
        end
      end
      @net_leaving = true if button(520, 260, 240, 50, cancel_text, !@net_leaving)
    end
  end

  def play_sound(name)
    return unless @args
    @sfx_seq = ((@sfx_seq || 0) + 1) % 32
    @args.audio["snake_sfx_#{@sfx_seq}".to_sym] = { input: "sounds/sfx/#{name}.#{name == 'sfx_scale_token_is_burning' ? 'mp3' : 'wav'}", gain: (@sfx_volume || 100) / 100.0 }
  end

  def play_card_sound
    play_sound("card_#{rand(10) + 1}")
  end

  def board_lane_x(i)
    return 364 if i == 4
    return 834 if i == 5
    HAND_LEFT + i * CARD_W
  end

  def online_lane(view, i)
    return view['player'] == 1 ? (i == 4 ? 5 : 4) : i if i >= LANES
    view['player'] == 1 ? LANES - 1 - i : i
  end

  def card_back(x, y, w, h, enemy = false)
    scene_primitives << { x: x + (enemy ? 2 : 0), y: y + (enemy ? 6 : 0), w: CARD_W, h: CARD_H, angle: enemy ? 180 : 0, path: 'sprites/nest/resources_56ee/card/back.png', scale_quality_enum: 0 }
  end

  def pile(x, y, title, count, top_id = nil, top_foil = false, enemy = false)
    # Pile positions and card dimensions follow the battle layout spreadsheet.
    if top_id && CARDS[top_id]
      if enemy
        enemy_card(x, y, top_id, top_foil, false, CARD_W, CARD_H)
      else
        card(x, y, top_id, top_foil, false, CARD_W, CARD_H)
      end
    elsif count && count > 0
      card_back(x, y, CARD_W, CARD_H, enemy)
    end
  end

  def hand_card_x(index, count)
    available = HAND_RIGHT - HAND_LEFT - CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), CARD_W].min : 0
    (HAND_LEFT + index * spacing).round
  end

  def battle_table(enemy_hp, player_hp, enemy_energy, player_energy, enemy_hand_count, enemy_deck_count, enemy_discard_id, player_deck_count, player_discard_id, player_discard_foil = false, enemy_name = nil, enemy_rubies = nil, player_rubies = nil, enemy_max_hp = 9, player_max_hp = 9)
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: 'sprites/nest/resources_5299979/battle_table_overlay.png', scale_quality_enum: 0 }
    pile(ENEMY_DISCARD_X, ENEMY_HAND_Y, 'DISCARD', enemy_discard_id ? 1 : 0, enemy_discard_id, false, true)
    pile(ENEMY_MAIN_X, ENEMY_HAND_Y, 'DECK', visible_main_deck_count(enemy_deck_count, @screen == :online_battle, true), nil, false, true)
    enemy_card(ENEMY_SIDE_X, ENEMY_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, false, nil, nil, :side_enemy)
    n = enemy_hand_count || 0
    n.times { |i| card_back(enemy_hand_card_x(i, n), ENEMY_HAND_Y, CARD_W, CARD_H, true) }
    pile(LEFT_PILE_X, PLAYER_HAND_Y, 'DECK', visible_main_deck_count(player_deck_count, @screen == :online_battle))
    card(SIDE_PILE_X, PLAYER_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, false, nil, nil, :side_player)
    pile(RIGHT_PILE_X, PLAYER_HAND_Y, 'DISCARD', player_discard_id ? 1 : 0, player_discard_id, player_discard_foil)
    battle_blueprint_captions(enemy_name, enemy_rubies, player_rubies)
    battle_blueprint_tokens(enemy_hp, player_hp, enemy_energy, player_energy, enemy_max_hp, player_max_hp)
  end

  def slot_hover_sound
    mouse = @args.inputs.mouse
    hovered = nil
    LANES.times do |i|
      x = board_lane_x(i)
      hovered = i if mouse.x >= x && mouse.x < x + CARD_W && mouse.y >= PLAYER_ROW_Y && mouse.y < PLAYER_ROW_Y + CARD_H
    end
    play_sound('cardslot_hover') if hovered && hovered != @hovered_lane
    @hovered_lane = hovered
  end

  CARD_DESCRIPTIONS = {
    'mouse' => 'NUTRITIOUS - Discard from hand for 2 plates.',
    'hacker' => 'HACKER - Link your email to kill this card and protect your Snake Nest account. BALLAST - This card cannot be sacrificed.',
    'glitch_hacker' => 'GLITCH - Can be played outside the field and attacks directly.',
    'snake' => 'A simple snake. No sigil.',
    'double' => 'Attacks adjacent opposing lanes.',
    'alpha' => 'Adjacent allies gain +1 attack.',
    'poison' => 'Damage to a card is lethal.',
    'siren' => 'Forces a play opposite this card.',
    'armor' => 'Reduces incoming damage by 1.',
    'cobra' => 'Opposing card has -1 attack.',
    'flyer' => 'Attacks the opponent directly.',
    'masochist' => 'Attack equals its wounds.',
    'anteater' => 'Attack equals allies, including itself.',
    'moon' => 'Attack equals own empty lanes.'
  }

  def point_in?(point, x, y, w, h)
    point && point.x >= x && point.x < x + w && point.y >= y && point.y < y + h
  end

  def begin_card_drag(kind, index, id, x, y, w, h, foil = false)
    w, h = CARD_W, CARD_H
    down = @args.inputs.mouse.down
    return if @transition || hacker_notice_mouse_in_panel?
    return unless !@drag && !@return_drag && point_in?(down, x, y, w, h)
    @drag = { kind: kind, index: index, id: id, x: x, y: y, w: w, h: h,
              dx: down.x - x, dy: down.y - y, start_x: down.x, start_y: down.y, foil: foil }
  end

  def drag_origin?(kind, index)
    d = @drag || @return_drag
    d && d[:kind] == kind && d[:index] == index && (!d[:screen] || d[:screen] == @screen)
  end

  # Keep render-target identities stable while the origin is hidden. DragonRuby
  # may display a target from the previous frame before its new contents are
  # ready; shifting every subsequent index makes neighbours flash incorrectly.
  def reserve_drag_render_slot?(kind, index)
    return false unless drag_origin?(kind, index)
    d = @drag || @return_drag
    @card_index ||= 0
    d[:render_index] = @card_index
    @card_index += 1
    true
  end

  def render_dragged_card
    d = @drag
    mouse = @args.inputs.mouse
    render_drag_card_at(d, mouse.x - d[:dx], mouse.y - d[:dy])
  end

  def render_drag_card_at(d, x, y)
    entry = if d[:kind] == :offline_hand
      @hand[d[:index]]
    elsif d[:kind] == :offline_board && @player[d[:index]]
      @player[d[:index]][:entry]
    elsif d[:kind] == :bonus_pool
      @run_deck[d[:index]]
    elsif d[:kind] == :bonus_slot
      @run_deck[(@bonus_slots || [])[d[:index]]]
    end
    if [:offline_side_deck, :online_side_deck].include?(d[:kind])
      card(x, y, 'mouse', false, false, d[:w], d[:h], nil, false, nil, nil, d[:render_index])
    elsif [:offline_main_deck, :online_main_deck].include?(d[:kind])
      card_back(x, y, d[:w], d[:h])
    elsif [:reserve, :equipped].include?(d[:kind])
      voucher(x, y, d[:id], d[:w], d[:h], false, false, d[:render_index])
    else
      online_view = @net_visual || @net_view
      unit = d[:kind] == :offline_board ? @player[d[:index]] : (d[:kind] == :online_board && online_view && online_view['me'] ? online_view['me']['board'][d[:index]] : nil)
      hp = unit && (unit[:hp] || unit['hp'])
      card(x, y, d[:id], d[:foil], false, d[:w], d[:h], hp, false, entry, unit, d[:render_index])
    end
  end

  RETURN_DRAG_TICKS = 18

  def return_drag_position(d, now = Kernel.tick_count)
    t = [[(now - d[:return_start]).to_f / RETURN_DRAG_TICKS, 0].max, 1].min
    eased = t * t * (3 - 2 * t)
    [d[:from_x] + (d[:x] - d[:from_x]) * eased, d[:from_y] + (d[:y] - d[:from_y]) * eased]
  end

  def render_returning_card
    d = @return_drag
    if d[:single_frame] || Kernel.tick_count - d[:return_start] >= RETURN_DRAG_TICKS
      @return_drag = nil
      # Draw the last frame at the destination; the source reappears next tick.
      render_drag_card_at(d, d[:x], d[:y])
    else
      x, y = return_drag_position(d)
      render_drag_card_at(d, x, y)
    end
  end

  def finish_card_drag
    return if @transition || !@drag || !@args.inputs.mouse.up
    d = @drag
    up = @args.inputs.mouse.up
    moved = up.x != d[:start_x] || up.y != d[:start_y]
    accepted = perform_card_drop
    unless accepted
      d[:from_x], d[:from_y] = up.x - d[:dx], up.y - d[:dy]
      d[:return_start] = Kernel.tick_count
      d[:screen] = @screen
      d[:single_frame] = !moved
      @return_drag = d
    end
  end

  def perform_card_drop
    return if @transition
    return unless @drag && @args.inputs.mouse.up
    d = @drag
    up = @args.inputs.mouse.up
    moved = (up.x - d[:start_x]).abs > 5 || (up.y - d[:start_y]).abs > 5
    @drag = nil
    return unless moved
    case d[:kind]
    when :offline_main_deck, :offline_side_deck, :online_main_deck, :online_side_deck
      return false unless point_in?(up, HAND_LEFT, PLAYER_HAND_Y, HAND_RIGHT - HAND_LEFT, CARD_H)
      side = d[:kind] == :offline_side_deck || d[:kind] == :online_side_deck
      if @screen == :battle && !battle_busy? && (d[:kind] == :offline_main_deck || d[:kind] == :offline_side_deck)
        result = end_turn(side ? :side : :main)
        @phase_draw_choice = false if result
        return !!result
      elsif @screen == :online_battle && @net_view && @net_view['status'] == 'playing' && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving && (d[:kind] == :online_main_deck || d[:kind] == :online_side_deck)
        return false if !side && (@net_view['me']['deck'] || []).empty?
        online_send(side ? 'end_side' : 'end_main')
        @phase_draw_choice = false
        return true
      end
      return false
    when :bonus_pool, :bonus_slot
      return !!bonus_drop_card(d, up)
    when :reserve
      if up.y >= 115 && up.y < 295 && up.x >= 185 && up.x < 1090 && @equipped.length < 8
        @equipped << d[:index]
        save_collection
        return true
      end
    when :equipped
      if up.y >= 420 && up.y < 600 && up.x >= 185 && up.x < 1090
        @equipped.delete(d[:index])
        save_collection
        return true
      end
    when :offline_hand, :offline_board, :online_hand, :online_board
      if point_in?(up, RIGHT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
        if d[:kind] == :offline_hand && @screen == :battle && !battle_busy? && card_id(@hand[d[:index]]) == d[:id]
          entry = @hand.delete_at(d[:index])
          @discard << entry
          [1, sigil_count(entry, 'NUTRITIOUS') * 2].max.times { @animation_queue << { type: :plate, duration: 30 } }
          play_card_sound
          return true
        elsif d[:kind] == :offline_board && @screen == :battle && !battle_busy? && @player[d[:index]] && @player[d[:index]][:id] == d[:id]
          u = @player[d[:index]]
          return false if sigil_count(u, 'BALLAST') > 0
          @discard << copy_run_card(u[:entry] || u)
          @player[d[:index]] = nil
          2.times { @animation_queue << { type: :plate, duration: 30 } }
          play_card_sound
          return true
        elsif @screen == :online_battle && @net_view && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
          if d[:kind] == :online_hand && @net_view['me']['hand'][d[:index]] == d[:id]
            online_send('discard_hand', nil, d[:index])
            return true
          elsif d[:kind] == :online_board && @net_view['me']['board'][d[:index]] && @net_view['me']['board'][d[:index]]['id'] == d[:id]
            return false if d[:id] == 'hacker'
            online_send('discard_board', d[:index])
            return true
          end
        end
        return
      end
      return if d[:kind] == :offline_board || d[:kind] == :online_board
      drop_lanes = (0...LANES).to_a
      drop_lanes += [4, 5] if (d[:kind] == :offline_hand && sigil_count(@hand[d[:index]], 'GLITCH') > 0) || (d[:kind] == :online_hand && d[:id] == 'glitch_hacker')
      drop_lanes.each do |i|
        next unless point_in?(up, board_lane_x(i), PLAYER_ROW_Y, CARD_W, CARD_H)
        if d[:kind] == :offline_hand && @screen == :battle && !battle_busy? && !@player[i] && card_id(@hand[d[:index]]) == d[:id]
          @selected = d[:index]
          @play_from = [up.x - d[:dx], up.y - d[:dy]]
          original_count = @hand.length
          play_card(i)
          @play_from = nil
          return true if @hand.length < original_count
        elsif d[:kind] == :online_hand && @screen == :online_battle && @net_view && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving && @net_view['me']['hand'][d[:index]] == d[:id]
          valid = !@net_view['me']['board'][online_lane(@net_view, i)] && CARDS[d[:id]][:cost] <= @net_view['me']['energy'].to_i
          required = (0...LANES).select { |n| @net_view['enemy']['board'][n] && @net_view['enemy']['board'][n]['id'] == 'siren' && !@net_view['me']['board'][n] }
          valid &&= required.empty? || required.include?(online_lane(@net_view, i))
          return false unless valid
          online_send('play', online_lane(@net_view, i), d[:index])
          return true
        end
        break
      end
    end
    false
  end

  def render_card_tooltip
    tip = @tooltip
    x = [[tip[:x] + 16, 0].max, 840].min
    entry = tip[:entry]
    if entry && entry[:sigils]
      # A merged or sacrificed card may no longer have its original sigils.
      # Never describe the unmodified card as if it still had its old effect.
      sigils = entry[:sigils]
      description = sigils.empty? ? translate('NO SIGILS') :
        "#{translate('SIGILS')}: #{sigils.map { |sigil| translate(sigil) }.join(' + ')}"
      if CARDS[tip[:id]][:atk_label]
        description = "#{translate(CARD_DESCRIPTIONS[tip[:id]])} #{description}"
      end
    else
      description = translate(CARD_DESCRIPTIONS[tip[:id]])
    end
    description = translate('IMMORTAL - Cannot be lost on defeat.') + ' ' + description if tip[:immortal]
    lines = wrap_text(description, 13 * TEXT_SCALE, 410)
    lines = lines[0, 20] + ['...'] if lines.length > 21
    height = [[78 + lines.length * 28, 170].max, 690].min
    y = [[tip[:y] + height, height + 10].max, 710].min
    rect(x, y - height, 430, height, [0, 12, 12], 245)
    border(x, y - height, 430, height, [0, 200, 200])
    label(x + 10, y - 5, CARDS[tip[:id]][:name], 17, [0, 255, 255])
    lines.each_with_index { |line, index| label(x + 10, y - 53 - index * 28, line, 13, [0, 190, 190]) }
  end

  # The server journals every committed state transition. These copies are
  # presentation-only; authoritative rules and turn validation stay server-side.
  def copy_online_value(value)
    if value.is_a?(Array)
      value.map { |item| copy_online_value(item) }
    elsif value.is_a?(Hash)
      result = {}
      value.each { |key, item| result[key] = copy_online_value(item) }
      result
    else
      value
    end
  end

  def online_animating?
    !!@net_animation || (@net_steps && !@net_steps.empty?) || (@net_events && !@net_events.empty?)
  end

  def prepare_online_event(event)
    before = event['before']
    after = event['after']
    return unless after
    @net_steps ||= []
    if !before
      @net_visual = copy_online_value(after)
      initial = @net_visual['me']['hand'].dup
      @net_visual['me']['hand'] = []
      initial.length.times { @net_visual['me']['deck'].unshift('snake') }
      enemy_count = @net_visual['enemy']['hand_count']
      @net_visual['enemy']['hand_count'] = 0
      @net_visual['enemy']['deck_count'] += enemy_count
      @net_steps << { type: :phase_begin, owner: after['turn'] == after['player'] ? :me : :enemy, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS } if after['status'] == 'playing'
      initial.each { |id| @net_steps << { type: :deal, owner: :me, id: id, duration: 30 } }
      enemy_count.times { @net_steps << { type: :deal, owner: :enemy, duration: 30 } }
    else
      @net_visual = copy_online_value(before)
      owner = nil
      lane = nil
      [:me, :enemy].each do |side|
        6.times do |i|
          if !before[side.to_s]['board'][i] && after[side.to_s]['board'][i]
            owner, lane = side, i
          end
        end
      end
      discard_owner = [:me, :enemy].find { |side| after[side.to_s]['energy'].to_i > before[side.to_s]['energy'].to_i && before['turn'] == after['turn'] }
      if owner
        unit = after[owner.to_s]['board'][lane]
        id = unit['id']
        index = owner == :me ? before['me']['hand'].index(id) : nil
        @net_steps << { type: :place, owner: owner, lane: lane, id: id, unit: copy_online_value(unit), energy: after[owner.to_s]['energy'], hand_index: index, duration: 30 }
        @net_steps << { type: :dice, owner: owner, lane: lane, value: unit['max_hp'] || unit['hp'], duration: D6_TOTAL_TICKS } unless id == 'hacker' || id == 'mouse'
      elsif discard_owner
        side = discard_owner.to_s
        removed_lane = (0...6).find { |i| before[side]['board'][i] && !after[side]['board'][i] }
        id = discard_owner == :me ? after['me']['discard'][-1] : after['enemy']['discard_top']
        index = discard_owner == :me && !removed_lane ? before['me']['hand'].index(id) : nil
        @net_steps << { type: :discard, owner: discard_owner, lane: removed_lane, hand_index: index, id: id, unit: removed_lane ? copy_online_value(before[side]['board'][removed_lane]) : nil, duration: 24 }
        (after[side]['energy'].to_i - before[side]['energy'].to_i).times { @net_steps << { type: :plate, owner: discard_owner, duration: 30 } }
      elsif before['turn'] == after['turn'] && [:me, :enemy].any? { |side| (0...LANES).any? { |i| before[side.to_s]['board'][i] && before[side.to_s]['board'][i]['id'] == 'hacker' && !after[side.to_s]['board'][i] } }
        # Linked email removes the Hacker without inventing an attack.
      elsif before['turn'] != after['turn'] || before['me']['hp'] != after['me']['hp'] || before['enemy']['hp'] != after['enemy']['hp'] || before['me']['board'] != after['me']['board'] || before['enemy']['board'] != after['enemy']['board']
        owner = before['turn'] == before['player'] ? :me : :enemy
        if after['me']['hand'].length > before['me']['hand'].length
          source = after['me']['deck'].length < before['me']['deck'].length ? :main : :side
          @net_steps << { type: :deal, owner: :me, id: after['me']['hand'][-1], source: source, duration: 30 }
        elsif after['enemy']['hand_count'] > before['enemy']['hand_count']
          source = after['enemy']['deck_count'] < before['enemy']['deck_count'] ? :main : :side
          @net_steps << { type: :deal, owner: :enemy, source: source, duration: 30 }
        end
        order = [4, 0, 1, 2, 3, 5]
        order.reverse! if owner == :enemy
        order.each do |visual_lane|
          logical_lane = online_lane(before, visual_lane)
          unit = before[owner.to_s]['board'][logical_lane]
          next unless unit && CARDS[unit['id']]
          targets = CARDS[unit['id']][:sigil] == 'DIAGONAL' ? [logical_lane - 1, logical_lane + 1].select { |n| n >= 0 && n < LANES } : [logical_lane]
          targets.reverse! if before['player'] == 1
          targets.reverse! if owner == :enemy
          targets.each { |target| @net_steps << { type: :strike, owner: owner, lane: logical_lane, target_lane: target, duration: 32 } }
        end
        @net_steps << { type: :collect, owner: owner, duration: 1 }
        @net_steps << { type: :phase_burn, owner: owner, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
      end
    end
    @net_steps << { type: :sync, view: after, duration: 1 }
    if before && before['turn'] != after['turn'] && after['status'] == 'playing'
      @net_steps << { type: :phase_begin, owner: after['turn'] == after['player'] ? :me : :enemy, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    end
  end

  def update_online_animation
    @hp_pulse -= 1 if @hp_pulse && @hp_pulse > 0
    @net_events ||= []
    @net_steps ||= []
    @net_wounds ||= []
    if !@net_animation && @net_steps.empty? && !@net_events.empty?
      prepare_online_event(@net_events.shift)
    end
    @net_animation = nil if empty_burn?(@net_animation, true)
    @net_steps.shift while !@net_animation && !@net_steps.empty? && empty_burn?(@net_steps[0], true)
    if !@net_animation && !@net_steps.empty?
      @net_animation = @net_steps.shift
      @net_animation[:elapsed] = 0
      step = @net_animation
      if step[:type] == :discard
        side = step[:owner].to_s
        if step[:lane]
          @net_visual[side]['board'][step[:lane]] = nil
        elsif step[:owner] == :me && step[:hand_index]
          @net_visual['me']['hand'].delete_at(step[:hand_index])
        elsif step[:owner] == :enemy
          @net_visual['enemy']['hand_count'] -= 1
        end
      elsif step[:type] == :place
        glossary_online_reveal(step)
        if step[:owner] == :me && step[:hand_index]
          @net_visual['me']['hand'].delete_at(step[:hand_index])
        elsif step[:owner] == :enemy && step[:id] != 'hacker'
          @net_visual['enemy']['hand_count'] -= 1
        end
      end
    end
    step = @net_animation
    return unless step
    normalize_plate_phase(step, true)
    step[:duration] = SnakeNestBattlePhases::BURN_PHASE_TICKS if step[:type] == :phase_burn
    step[:elapsed] += 1
    phase_sound(step, true)
    play_sound('on_die_rolling_animation_started') if step[:type] == :dice && step[:elapsed] == D6_FLIGHT_TICKS + D6_HOLD_TICKS + 9
    if step[:type] == :strike && step[:elapsed] == 16
      online_strike(step)
    end
    return if step[:elapsed] < step[:duration]
    @net_animation = nil
    case step[:type]
    when :sync
      @net_visual = copy_online_value(step[:view])
    when :place
      @net_visual[step[:owner].to_s]['board'][step[:lane]] = step[:unit]
      @net_visual[step[:owner].to_s]['energy'] = step[:energy]
      queue_alpha_after_placement(step[:owner], step[:lane], true)
      play_card_sound
    when :discard
      if step[:owner] == :me
        @net_visual['me']['discard'] << step[:id]
      else
        @net_visual['enemy']['discard_top'] = step[:id]
      end
      play_card_sound
    when :plate
      @net_visual[step[:owner].to_s]['energy'] += 1
    when :deal
      if step[:owner] == :me
        @net_visual['me']['hand'] << step[:id]
        @net_visual['me']['deck'].shift unless step[:source] == :side || @net_visual['me']['deck'].empty?
      else
        @net_visual['enemy']['hand_count'] += 1
        @net_visual['enemy']['deck_count'] = [@net_visual['enemy']['deck_count'] - 1, 0].max unless step[:source] == :side
      end
      play_card_sound
    when :collect
      @net_wounds.reverse.each { |w| @net_steps.unshift({ type: :wound, wound: w, duration: 18 }) }
    when :wound
      wound = @net_wounds.shift
      target = wound[:target] == :me ? 'me' : 'enemy'
      @net_visual[target]['hp'] = [@net_visual[target]['hp'] - 1, 0].max
      @hp_pulse = 12
    end
  end

  # Shared by offline rules and the online journal visualisation. Server rules
  # independently calculate the same value from the authoritative board.
  def unit_attack(unit, board)
    id = unit[:id] || unit['id']
    base = case CARDS[id][:sigil]
    when 'WOUNDS'
      current = unit[:hp] || unit['hp']
      maximum = unit[:max_hp] || unit['max_hp'] || current
      [maximum - current, 0].max
    when 'ALLIES'
      board.count { |card| !card.nil? }
    when 'EMPTY'
      board[0, LANES].count { |card| card.nil? }
    else
      CARDS[id][:atk]
    end
    base * (unit[:attack_multiplier] || 1)
  end

  # Run-only modifications are copied with the physical card into battle and
  # discard. Arrays intentionally retain duplicates: repeated sigils stack.
  def card_sigils(entry)
    return [] unless entry
    if entry.is_a?(Hash) && entry[:sigils]
      return entry[:sigils].dup
    end
    id = entry.is_a?(Hash) ? (entry[:id] || entry['id']) : entry
    return ['HACKER', 'BALLAST'] if id == 'hacker'
    sigil = CARDS[id][:sigil]
    ['NONE', 'WOUNDS', 'ALLIES', 'EMPTY'].include?(sigil) ? [] : [sigil]
  end

  def sigil_count(entry, name)
    card_sigils(entry).count { |sigil| sigil == name }
  end

  def copy_run_card(entry)
    id = card_id(entry)
    return nil unless CARDS[id]
    result = { id: id, foil: card_foil?(entry) }
    if entry.is_a?(Hash)
      result[:dice] = entry[:dice] if entry[:dice]
      result[:attack_multiplier] = entry[:attack_multiplier] if entry[:attack_multiplier]
      result[:sigils] = entry[:sigils].dup if entry[:sigils]
    end
    result
  end

  def merge_run_cards(first, second)
    return false unless @run_deck && first.is_a?(Integer) && second.is_a?(Integer) && first != second && first >= 0 && second >= 0 && first < @run_deck.length && second < @run_deck.length
    a, b = @run_deck[first], @run_deck[second]
    return false unless card_id(a) == card_id(b)
    a, b = copy_run_card(a), copy_run_card(b)
    merged = { id: a[:id], foil: false, dice: (a[:dice] || 1) + (b[:dice] || 1), attack_multiplier: (a[:attack_multiplier] || 1) + (b[:attack_multiplier] || 1), sigils: card_sigils(a) + card_sigils(b) }
    @run_deck[first] = merged
    @run_deck.delete_at(second)
    true
  end

  def sacrifice_run_card(donor, recipient)
    return false unless @run_deck && donor.is_a?(Integer) && recipient.is_a?(Integer) && donor != recipient && donor >= 0 && recipient >= 0 && donor < @run_deck.length && recipient < @run_deck.length
    source = @run_deck[donor]
    target = copy_run_card(@run_deck[recipient])
    target[:sigils] = card_sigils(target) + card_sigils(source)
    @run_deck[recipient] = target
    @run_deck.delete_at(donor)
    true
  end

  def online_strike(step)
    side = step[:owner] == :me ? 'me' : 'enemy'
    other = side == 'me' ? 'enemy' : 'me'
    lane = step[:lane]
    target_lane = step[:target_lane] || lane
    board = @net_visual[side]['board']
    unit = board[lane]
    return unless unit && CARDS[unit['id']]
    bonus = 0
    glitch_adjacent_lanes(lane).each do |i|
      bonus += 1 if i >= 0 && i < 6 && board[i] && board[i]['id'] == 'alpha'
    end
    opposite = lane < LANES ? @net_visual[other]['board'][lane] : nil
    bonus -= 1 if opposite && CARDS[opposite['id']][:sigil] == 'WEAKEN'
    data = CARDS[unit['id']]
    damage = [unit_attack(unit, board) + bonus, 0].max
    victim = data[:sigil] == 'FLYING' || lane >= LANES ? nil : @net_visual[other]['board'][target_lane]
    play_sound(victim ? 'card_attack_creature' : 'card_attack_directly')
    if victim
      damage = [damage - 1, 0].max if CARDS[victim['id']][:sigil] == 'ARMOR' && data[:sigil] != 'POISON'
      damage = victim['hp'] if data[:sigil] == 'POISON' && damage > 0
      victim['hp'] -= damage
      if victim['hp'] <= 0
        if other == 'me'
          @net_visual['me']['discard'] << victim['id']
        else
          @net_visual['enemy']['discard_top'] = victim['id']
        end
        @net_visual[other]['board'][target_lane] = nil
        play_sound('card_death')
      end
    else
      damage.times { @net_wounds << { lane: target_lane, target: other == 'me' ? :me : :enemy } }
    end
  end

  def online_attack_offset(owner, lane)
    step = @net_animation
    return 0 unless step && step[:type] == :strike && step[:owner] == owner && step[:lane] == lane
    distance = Math.sin(step[:elapsed].to_f / step[:duration] * Math::PI) * 38
    owner == :me ? distance : -distance
  end

  def render_online_animation(view)
    step = @net_animation
    if step && step[:type] == :plate
      t = step[:elapsed].to_f / step[:duration]
      t = 1.0 - (1.0 - t) ** 2
      if step[:owner] == :me
        x, y = RIGHT_PILE_X + 40 + (battle_scale_destination(false, view['me']['energy'])[0] - RIGHT_PILE_X - 40) * t, PLAYER_HAND_Y + 40 + (28 - PLAYER_HAND_Y - 40) * t
      else
        x, y = ENEMY_DISCARD_X + 40 + (battle_scale_destination(true, view['enemy']['energy'])[0] - ENEMY_DISCARD_X - 40) * t, ENEMY_HAND_Y + 40 + (662 - ENEMY_HAND_Y - 40) * t
      end
      battle_draw_token(x, y, 'scale_token.png')
    elsif step && step[:type] == :dice
      lane = online_lane(view, step[:lane])
      dest_y = step[:owner] == :me ? PLAYER_ROW_Y : ENEMY_ROW_Y
      render_rolling_dice(board_lane_x(lane), dest_y, [step[:value]], step[:elapsed], step[:owner] == :enemy)
    elsif step && step[:type] == :discard && step[:id]
      t = step[:elapsed].to_f / step[:duration]
      t = 1.0 - (1.0 - t) ** 2
      from_x = step[:lane] ? board_lane_x(online_lane(view, step[:lane])) : (step[:owner] == :me ? hand_card_x(step[:hand_index] || 0, view['me']['hand'].length + 1) : 640)
      from_y = step[:lane] ? (step[:owner] == :me ? PLAYER_ROW_Y : ENEMY_ROW_Y) : (step[:owner] == :me ? PLAYER_HAND_Y : ENEMY_HAND_Y)
      to_x, to_y = step[:owner] == :me ? [RIGHT_PILE_X, PLAYER_HAND_Y] : [ENEMY_DISCARD_X, ENEMY_HAND_Y]
      moving_x = from_x + (to_x - from_x) * t
      moving_y = from_y + (to_y - from_y) * t
      if step[:owner] == :enemy
        enemy_card(moving_x, moving_y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, step[:lane] ? step[:unit] : nil)
      else
        card(moving_x, moving_y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, step[:lane] ? step[:unit] : nil)
      end
    end
    if step && (step[:type] == :deal || step[:type] == :place)
      t = step[:elapsed].to_f / step[:duration]
      t = 1.0 - (1.0 - t) ** 3
      if step[:type] == :deal
        if step[:owner] == :me
          dest = hand_card_x(view['me']['hand'].length, view['me']['hand'].length + 1)
          source_x = step[:source] == :side ? SIDE_PILE_X : LEFT_PILE_X
          card(source_x + (dest - source_x) * t, PLAYER_HAND_Y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil, step[:source] == :side ? :side_player : :draw_preview)
        else
          source_x = step[:source] == :side ? ENEMY_SIDE_X : ENEMY_MAIN_X
          if step[:source] == :side
            enemy_card(source_x + (640 - source_x) * t, ENEMY_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, false)
          else
            card_back(source_x + (640 - source_x) * t, ENEMY_HAND_Y, CARD_W, CARD_H, true)
          end
        end
      else
        visual_lane = online_lane(view, step[:lane])
        dest = board_lane_x(visual_lane)
        start_x = step[:owner] == :me ? hand_card_x(step[:hand_index] || 0, view['me']['hand'].length + 1) : 640
        start_y = step[:owner] == :me ? PLAYER_HAND_Y : ENEMY_HAND_Y
        end_y = step[:owner] == :me ? PLAYER_ROW_Y : ENEMY_ROW_Y
        if step[:owner] == :enemy
          enemy_card(start_x + (dest - start_x) * t, start_y + (end_y - start_y) * t, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil, nil, nil, step[:glossary_new])
        else
          card(start_x + (dest - start_x) * t, start_y + (end_y - start_y) * t, step[:id], true, false, CARD_W, CARD_H, nil, false)
        end
      end
    end
    (@net_wounds || []).each_with_index do |wound, index|
      lane = online_lane(view, wound[:lane])
      x = board_lane_x(lane) + 40 + (index % 3) * 14
      y = wound[:target] == :enemy ? ENEMY_ROW_Y + 65 : PLAYER_ROW_Y + 65
      if index == 0 && step && step[:type] == :wound
        t = step[:elapsed].to_f / step[:duration]
        t = 1.0 - (1.0 - t) ** 2
        target = wound[:target] == :enemy ? view['enemy'] : view['me']
        destination = battle_wound_destination(wound[:target] == :enemy, target['hp'], 9)
        x += (destination[0] - x) * t
        y += (destination[1] - y) * t
      end
      battle_draw_token(x, y, 'wound_token.png', wound[:target] == :enemy)
    end
  end

  def online_battle_screen
    waiting_for_history = @net_history_due || (@net_request && @net_op == 'history')
    view = @net_visual || (waiting_for_history ? nil : @net_view)
    return unless view
    if view['status'] == 'finished'
      switch_screen(:online_result)
      return
    end
    me = view['me']
    enemy = view['enemy']
    return unless me && enemy
    glossary_online_board(view)
    @phase_draw_choice = false if view['turn'] != view['player']
    my_turn = view['turn'] == view['player'] && !online_animating? && !@net_history_due
    battle_table(enemy['hp'], me['hp'], phase_visible_energy(enemy['energy'], true, true), phase_visible_energy(me['energy'], false, true), enemy['hand_count'], enemy['deck_count'], enemy['discard_top'], (me['deck'] || []).length, (me['discard'] || [])[-1], true, enemy['username'], enemy['rubies'] || 0, me['rubies'] || 0)
    LANES.times do |i|
      x = board_lane_x(i)
      lane = online_lane(view, i)
      u = enemy['board'][lane]
      if u
        offset = online_attack_offset(:enemy, lane)
        enemy_card(x, ENEMY_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:enemy, lane, true) ? nil : u, nil, u, (@glossary_online_new || {})[lane] == u['id'])
      end
      u = me['board'][lane]
      if u
        begin_card_drag(:online_board, lane, u['id'], x, PLAYER_ROW_Y, CARD_W, CARD_H, true) if my_turn && !@net_request && !@net_leaving && !phase_draw_choice?
        unless reserve_drag_render_slot?(:online_board, lane)
          offset = online_attack_offset(:me, lane)
          card(x, PLAYER_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:me, lane, true) ? nil : u, nil, u)
        end
      end
    end
    [4, 5].each do |i|
      x = board_lane_x(i)
      lane = online_lane(view, i)
      u = enemy['board'][lane]
      if u
        offset = online_attack_offset(:enemy, lane)
        enemy_card(x, ENEMY_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:enemy, lane, true) ? nil : u, nil, u, (@glossary_online_new || {})[lane] == u['id'])
      end
      u = me['board'][lane]
      if u
        begin_card_drag(:online_board, lane, u['id'], x, PLAYER_ROW_Y, CARD_W, CARD_H, true) if my_turn && !@net_request && !@net_leaving && !phase_draw_choice?
        unless reserve_drag_render_slot?(:online_board, lane)
          offset = online_attack_offset(:me, lane)
          card(x, PLAYER_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:me, lane, true) ? nil : u, nil, u)
        end
      end
    end
    render_online_animation(view)
    render_alpha_buff(true, view)
    slot_hover_sound
    if my_turn && !@net_request && !@net_leaving
      begin_card_drag(:online_main_deck, 0, me['deck'][0], LEFT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H) if me['deck'] && !me['deck'].empty?
      begin_card_drag(:online_side_deck, 0, 'mouse', SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
      (phase_draw_choice? ? -1 : me['hand'].length - 1).downto(0) do |i|
        begin_card_drag(:online_hand, i, me['hand'][i], hand_card_x(i, me['hand'].length), PLAYER_HAND_Y, CARD_W, CARD_H, true)
      end
    end
    me['hand'].each_with_index do |id, i|
      x = hand_card_x(i, me['hand'].length)
      card(x, PLAYER_HAND_Y, id, true, false, CARD_W, CARD_H) unless reserve_drag_render_slot?(:online_hand, i)
    end
    render_battle_drop_targets
    finish_card_drag
    render_battle_phases(true, view)
    warm_main_deck_card((me['deck'] || [])[0], true)
  end

  def online_result_screen(view)
    won = view['winner'] == view['player']
    frame('ONLINE DUEL', 'MATCH COMPLETE')
    outcome_heading(won)
    label(640, 390, 'The duel is over.', 18, [0, 170, 170], 1)
  end

  def outcome_heading(won)
    label(640, 500, won ? 'YOU WIN' : 'DEFEAT', 52,
          won ? [0, 255, 255] : [255, 0, 0], 1)
  end

  def encounter_result_screen
    frame("ENCOUNTER #{@encounter} / 3", 'ENCOUNTER COMPLETE')
    outcome_heading(true)
    label(640, 355, "RUBIES  #{@fangs || 0}", 18, [255, 0, 0], 1)
    open_shop if button(520, 280, 240, 50, 'VISIT SHOP')
  end

  def deck_screen
    frame('YOUR DECK', '')
    label(640, 632, 'RESERVE', 17, [0, 220, 220], 1)
    label(640, 310, 'RUN DECK', 17, [0, 220, 220], 1)
    rect(185, 335, 910, 1, [0, 85, 85])
    reserve = (0...@foils.length).to_a.reject { |i| @equipped.include?(i) }
    # Page the reserve, so rare rewards remain reachable even in long-term play.
    @deck_page ||= 0
    max_page = [((reserve.length - 1) / 8).to_i, 0].max
    @deck_page = [[@deck_page, 0].max, max_page].min
    visible_reserve = reserve[@deck_page * 8, 8]
    reserve_x = 640 - (visible_reserve.length * 110 - 10) / 2
    visible_reserve.each_with_index do |idx, n|
      x = reserve_x + n * 110
      begin_card_drag(:reserve, idx, @foils[idx], x, 420, 100, 180, true)
      voucher(x, 420, @foils[idx], 100, 180, true, immortal_voucher?(idx)) unless reserve_drag_render_slot?(:reserve, idx)
    end
    label(640, 411, "#{@deck_page + 1} / #{max_page + 1}", 14, [0, 150, 150], 1)
    @deck_page -= 1 if button(270, 375, 150, 45, 'PREV', @deck_page > 0)
    @deck_page += 1 if button(860, 375, 150, 45, 'NEXT', @deck_page < max_page)
    equipped_x = 640 - (@equipped.length * 110 - 10) / 2
    @equipped.dup.each_with_index do |idx, n|
      x = equipped_x + n * 110
      begin_card_drag(:equipped, idx, @foils[idx], x, 115, 100, 180, true)
      voucher(x, 115, @foils[idx], 100, 180, true, immortal_voucher?(idx)) unless reserve_drag_render_slot?(:equipped, idx)
    end
    # A run deck is limited to eight vouchers, so it always occupies one page.
    label(640, 71, '1 / 1', 14, [0, 150, 150], 1)
    button(270, 35, 150, 45, 'PREV', false)
    button(860, 35, 150, 45, 'NEXT', false)
    finish_card_drag
    label(640, 95, 'Select at least one voucher for the run deck.', 14, [0, 150, 150], 1) if @equipped.empty?
  end

  # A location is a small directed graph. Both first choices converge on the
  # same second pair; the boss is the only third destination.
  def new_location(previous_pair = nil)
    candidates = []
    MAP_BONUSES.each do |a|
      MAP_BONUSES.each do |b|
        next if a == b
        next if previous_pair && (previous_pair.include?(a) || previous_pair.include?(b))
        # Treasure is rare rather than equally likely with ordinary bonuses.
        weight = (a == :treasure || b == :treasure) ? 1 : 20
        weight.times { candidates << [a, b] }
      end
    end
    # The standard pool has enough alternatives for every valid previous pair.
    pair = candidates.sample
    @map = { node: :camp, bonuses: pair, angles: MAP_NODES.keys.map { rand(360) }, motion: nil, arrived: nil }
  end

  def map_available
    return [] unless @map && !@map[:motion] && !@map[:arrived]
    MAP_EDGES[@map[:node]] || []
  end

  def map_choose(node)
    return false unless map_available.include?(node)
    @map[:motion] = { from: @map[:node], to: node, elapsed: 0 }
    true
  end

  def update_map_motion
    return unless @map && @map[:motion]
    motion = @map[:motion]
    motion[:elapsed] += 1
    return if motion[:elapsed] < MAP_MOVE_TICKS + MAP_HOLD_TICKS
    @map[:node] = motion[:to]
    @map[:arrived] = motion[:to]
    @map[:motion] = nil
  end

  # The event controller consumes an arrival exactly once after the hold.
  def take_map_arrival
    return nil unless @map
    node = @map[:arrived]
    @map[:arrived] = nil
    node
  end

  def map_position
    motion = @map[:motion]
    node = MAP_NODES[motion ? motion[:from] : @map[:node]]
    return [node[:x], node[:y]] unless motion
    dest = MAP_NODES[motion[:to]]
    t = [motion[:elapsed].to_f / MAP_MOVE_TICKS, 1.0].min
    [node[:x] + (dest[:x] - node[:x]) * t, node[:y] + (dest[:y] - node[:y]) * t]
  end

  def map_screen
    return unless @map
    label(640, 665, "#{translate('LOCATION')} #{@location_number || 1}#{@run_endless ? ' / ENDLESS' : ' / 4'}", 15, [0, 230, 230], 1)
    MAP_EDGES.each do |from, destinations|
      destinations.each do |to|
        a, b = MAP_NODES[from], MAP_NODES[to]
        scene_primitives << { x: a[:x], y: a[:y], x2: b[:x], y2: b[:y], r: 0, g: 100, b: 100, primitive_marker: :line }
      end
    end
    tick = @args.state.tick_count
    available = map_available
    hovered = nil
    MAP_NODES.keys.each_with_index do |key, index|
      node = MAP_NODES[key]
      x, y = node[:x], node[:y]
      hover = @args.inputs.mouse.x.between?(x - 25 * PIXEL_X, x + 25 * PIXEL_X) && @args.inputs.mouse.y.between?(y - 25 * PIXEL_Y, y + 25 * PIXEL_Y)
      hovered = key if hover
      radius = hover ? 68 : 64
      brightness = available.include?(key) ? 245 : 95
      brightness = (brightness * (0.85 + 0.15 * Math.sin(tick * 0.06))) if hover
      angle = (@map[:angles][index] + tick * (index.even? ? 0.25 : -0.25)) * Math::PI / 180
      10.times do |point|
        a = angle + point * Math::PI / 5
        b = angle + (point + 1) * Math::PI / 5
        r1 = point.even? ? radius : radius * 0.48
        r2 = point.odd? ? radius : radius * 0.48
        scene_primitives << { x: x, y: y, x2: x + Math.cos(a) * r1, y2: y + Math.sin(a) * r1, x3: x + Math.cos(b) * r2, y3: y + Math.sin(b) * r2, path: :solid, r: 0, g: brightness.to_i, b: brightness.to_i }
      end
      asset = case key
              when :camp then 'Campfire'
              when :skull1, :skull2 then 'Cardbattle'
              when :boss then 'Bossbattle'
              else
                type = @map[:bonuses][key == :bonus1 ? 0 : 1]
                BONUS_ART[type]
              end
      icon_color = available.include?(key) ? [0, 190, 190] : [0, 100, 100]
      rect(x - 24.5 * PIXEL_X, y - 24.5 * PIXEL_Y, 49 * PIXEL_X, 49 * PIXEL_Y, icon_color)
      scene_primitives << { x: x - 24.5 * PIXEL_X, y: y - 24.5 * PIXEL_Y, w: 49 * PIXEL_X, h: 49 * PIXEL_Y, path: "sprites/nest/resources_13830/nodes/#{asset}/art.png", scale_quality_enum: 0 }
      map_choose(key) if hover && @click && available.include?(key)
    end
    position = map_position
    motion = @map[:motion]
    direction = if motion
      [MAP_NODES[motion[:to]][:x] - MAP_NODES[motion[:from]][:x], MAP_NODES[motion[:to]][:y] - MAP_NODES[motion[:from]][:y]]
    else
      [@args.inputs.mouse.x - position[0], @args.inputs.mouse.y - position[1]]
    end
    angle = Math.atan2(direction[1], direction[0]) * 180 / Math::PI - 90
    scene_primitives << { x: position[0] - 14.5 * PIXEL_X, y: position[1] - 38 * PIXEL_Y, w: 29 * PIXEL_X, h: 76 * PIXEL_Y, path: "sprites/nest/map/snake_#{(tick / 12).to_i % 2 == 0 ? '00' : '01'}.png", angle: angle }
    if hovered
      text = MAP_NODES[hovered][:description]
      if hovered == :bonus1 || hovered == :bonus2
        bonus = @map[:bonuses][hovered == :bonus1 ? 0 : 1]
        text = BONUS_DESCRIPTIONS[bonus]
      end
      rect(280, 35, 720, 40, [0, 15, 15])
      label(640, 63, text, 17, [0, 230, 230], 1)
    end
  end

  def start_run
    return false if @equipped.empty?
    @resume_screen = nil
    @difficulty ||= :normal
    @difficulty = :normal if @difficulty == :master && !@master_unlocked
    @run_counted = false
    @run_difficulty = @difficulty
    @location_number = 1
    @run_endless = false
    @run_staked_indices = @equipped.dup
    @run_deck = @equipped.map { |i| { id: @foils[i], foil: true } }
    @encounter = 0
    @boss_battle = false
    @fangs = 0
    @run_earned_foils = []
    new_location
    switch_screen(:map)
  end

  def card_id(entry)
    entry.is_a?(Hash) ? entry[:id] : entry
  end

  def card_foil?(entry)
    entry.is_a?(Hash) && !!entry[:foil]
  end

  def make_unit(id, foil = false, hp = nil, entry = nil)
    hp ||= CARDS[id][:hp]
    unit = { id: id, hp: hp, max_hp: hp, foil: foil }
    if entry
      unit[:entry] = copy_run_card(entry)
      unit[:attack_multiplier] = entry[:attack_multiplier] if entry[:attack_multiplier]
      unit[:sigils] = entry[:sigils].dup if entry[:sigils]
    end
    unit
  end

  def start_battle
    @phase_draw_choice = false
    @phase_attack_enemy = false
    count_started_battle
    @player = Array.new(LANES)
    @enemy = Array.new(LANES)
    @hand = []
    @draw = @run_deck.shuffle
    @discard = []
    rules = DIFFICULTIES[@run_difficulty || :normal] || DIFFICULTIES[:normal]
    @player_hp = rules[:player_hp]
    @battle_health_version = 19
    @enemy_hp = rules[:enemy_hp]
    @enemy_energy = 2
    @enemy_fangs = 0
    @enemy_discard = []
    @enemy_draw = glossary_offline_enemy_deck
    @enemy_hand = []
    @turn = 1
    @hacker_autoplay_done = false
    @energy = 2
    @selected = nil
    @message = 'Play a card or drag a deck card into your hand.'
    @battle_message_error = false
    switch_screen(:battle)
    @animation_queue = []
    @animation = nil
    @battle_outcome = nil
    @wounds = []
    @dying = []
    @record_wounds = false
    @hp_pulse = 0
    @animation_queue << { type: :phase_begin, owner: :player, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    4.times { queue_draw }
    4.times { @animation_queue << { type: :enemy_draw, duration: 30 } }
    @message = 'Dealing cards...' if battle_busy?
  end

  def hacker_offline_begin_turn
    return if @hacker_autoplay_done || !@account_id || !(@account_confirmed_email || '').empty? || (@started_battles || 0) < 2
    lane = @enemy.index(nil)
    return if lane.nil?
    @enemy[lane] = make_unit('hacker', false, 999)
    @enemy[lane][:glossary_new] = glossary_discover('hacker')
    @hacker_autoplay_done = true
    @progress_dirty = true
    play_card_sound
  end

  def hacker_email_linked
    close_hacker_notice
    @account_focus = nil
    @editor_field = nil
    DR.stop_text_input
    if @enemy
      @enemy.map! { |unit| unit && unit[:id] == 'hacker' ? nil : unit }
      @progress_dirty = true
    end
  end

  def draw_card
    @hand << @draw.shift unless @draw.empty?
  end

  def allowed_lane?(side, lane)
    return false if side[lane]
    opponents = side.equal?(@player) ? @enemy : @player
    sirens = []
    opponents[0, LANES].each_with_index { |u, i| sirens << i if u && sigil_count(u, 'SIREN') > 0 && !side[i] }
    sirens.empty? || sirens.include?(lane)
  end

  def play_card(lane)
    return if battle_busy? || phase_draw_choice?
    return unless @selected && @hand[@selected]
    entry = @hand[@selected]
    return if lane >= LANES && (lane > 5 || sigil_count(entry, 'GLITCH') == 0)
    id = card_id(entry)
    foil = card_foil?(entry)
    if !allowed_lane?(@player, lane)
      @message = 'Lane blocked. An opposing SIREN can force a lane.'
      @battle_message_error = true
      error_notify(@message)
    elsif CARDS[id][:cost] > @energy
      @message = 'Not enough energy this turn.'
      @battle_message_error = true
      error_notify(@message)
    else
      @energy -= CARDS[id][:cost]
      from_x = @play_from ? @play_from[0] : hand_card_x(@selected, @hand.length)
      from_y = @play_from ? @play_from[1] : PLAYER_HAND_Y
      @hand.delete_at(@selected)
      @selected = nil
      @animation_queue << { type: :play, id: id, foil: foil, entry: copy_run_card(entry), lane: lane, from_x: from_x, from_y: from_y, duration: 30 }
      @message = 'Playing a card...'
      @battle_message_error = false
    end
  end

  def attack_one(side, target, enemy_side, lane, target_lane = lane)
    unit = side[lane]
    return unless unit
    data = CARDS[unit[:id]]
    bonus = 0
    glitch_adjacent_lanes(lane).each do |n|
      bonus += sigil_count(side[n], 'ALPHA') if n >= 0 && n < 6 && side[n]
    end
    bonus -= sigil_count(target[lane], 'WEAKEN') if lane < LANES && target[lane]
    damage = [unit_attack(unit, side) + bonus, 0].max
    victim = sigil_count(unit, 'FLYING') > 0 || lane >= LANES ? nil : target[target_lane]
    play_sound(victim ? 'card_attack_creature' : 'card_attack_directly')
    if victim
      damage = [damage - sigil_count(victim, 'ARMOR'), 0].max if sigil_count(unit, 'POISON') == 0
      damage = victim[:hp] if sigil_count(unit, 'POISON') > 0 && damage > 0
      victim[:hp] -= damage
      if victim[:hp] <= 0
        if @record_wounds
          @dying << { unit: victim, lane: target_lane, target: enemy_side ? :player : :enemy, elapsed: 0 }
        elsif enemy_side
          @discard << copy_run_card(victim[:entry] || victim)
        else
          @enemy_discard << victim[:id] if @enemy_discard
        end
        play_sound('card_death')
        target[target_lane] = nil
      end
    elsif @record_wounds
      damage.times { @wounds << { lane: target_lane, target: enemy_side ? :player : :enemy } }
    elsif enemy_side
      @player_hp -= damage
    else
      @enemy_hp -= damage
    end
  end

  # Kept as a synchronous rules helper; normal play uses the sequence below.
  def attack(side, target, enemy_side)
    lanes = [4, 0, 1, 2, 3, 5]
    lanes.reverse! if enemy_side
    lanes.each do |lane|
      unit = side[lane]
      next unless unit
      diagonal = sigil_count(unit, 'DIAGONAL')
      targets = diagonal > 0 ? [lane - 1, lane + 1].select { |n| n >= 0 && n < LANES } * diagonal : [lane]
      targets.reverse! if enemy_side
      targets.each { |n| attack_one(side, target, enemy_side, lane, n) }
    end
  end

  def battle_busy?
    !!@animation || (@animation_queue && !@animation_queue.empty?)
  end

  def queue_draw(front = false, source = :main)
    entry = source == :side ? { id: 'mouse', foil: false } : @draw.shift
    return false unless entry
    event = { type: :draw, id: card_id(entry), foil: card_foil?(entry), entry: copy_run_card(entry), source: source, duration: 30 }
    front ? @animation_queue.unshift(event) : @animation_queue << event
    true
  end

  def queue_attacks(side_name)
    side = side_name == :player ? @player : @enemy
    lanes = [4, 0, 1, 2, 3, 5]
    lanes.reverse! if side_name == :enemy
    lanes.each do |lane|
      unit = side[lane]
      next unless unit
      diagonal = sigil_count(unit, 'DIAGONAL')
      targets = diagonal > 0 ? [lane - 1, lane + 1].select { |n| n >= 0 && n < LANES } * diagonal : [lane]
      targets.reverse! if side_name == :enemy
      targets.each { |n| @animation_queue << { type: :attack, side: side_name, lane: lane, target_lane: n, duration: 32 } }
    end
  end

  def end_turn(source = :main)
    return false if battle_busy? || ![:main, :side].include?(source)
    return false unless queue_draw(false, source)
    @animation_queue[-1][:turn_draw] = true
    @selected = nil
    @message = 'Resolving attacks...'
    @battle_message_error = false
    queue_attacks(:player)
    @animation_queue << { type: :collect_wounds, side: :player, duration: 1 }
    @animation_queue << { type: :phase_burn, owner: :player, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
    @animation_queue << { type: :enemy_begin, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    @animation_queue << { type: :enemy_plan, duration: 1 }
    @animation_queue << { type: :enemy_play, duration: 36 }
    @animation_queue << { type: :enemy_phase, duration: 1 }
    true
  end

  def update_battle_animation
    @hp_pulse -= 1 if @hp_pulse && @hp_pulse > 0
    if @dying
      @dying.dup.each do |death|
        death[:elapsed] += 1
        next if death[:elapsed] < 16
        if death[:target] == :player
          @discard << copy_run_card(death[:unit][:entry] || death[:unit])
        else
          @enemy_discard << death[:unit][:id]
        end
        @dying.delete(death)
      end
    end
    return unless @animation_queue
    @animation = nil if empty_burn?(@animation, false)
    @animation_queue.shift while !@animation && !@animation_queue.empty? && empty_burn?(@animation_queue[0], false)
    if !@animation && !@animation_queue.empty?
      @animation = @animation_queue.shift
      @animation[:elapsed] = 0
      @phase_attack_enemy = @animation[:side] == :enemy if [:attack, :collect_wounds].include?(@animation[:type])
      if @animation[:type] == :enemy_draw
        @animation[:id] = @enemy_draw.shift
        if !@animation[:id] && @animation[:fallback_side]
          @animation[:id] = 'mouse'
          @animation[:source] = :side
        end
      elsif @animation[:type] == :enemy_play
        choices = (0...LANES).to_a.select { |i| allowed_lane?(@enemy, i) }
        @animation[:lane] = choices.sample unless choices.empty?
        if @animation[:lane] && !@enemy_hand.empty?
          affordable = @enemy_hand.index { |id| CARDS[id][:cost] <= @enemy_energy }
          if affordable
            @animation[:id] = @enemy_hand.delete_at(affordable)
            @animation[:glossary_new] = glossary_discover(@animation[:id])
            @enemy_energy -= CARDS[@animation[:id]][:cost]
          end
        end
      elsif @animation[:type] == :enemy_discard_hand
        @animation[:id] = @enemy_hand.pop
      end
    end
    return unless @animation
    event = @animation
    normalize_plate_phase(event, false)
    event[:duration] = SnakeNestBattlePhases::BURN_PHASE_TICKS if event[:type] == :phase_burn
    event[:elapsed] += 1
    phase_sound(event, false)
    play_sound('on_die_rolling_animation_started') if event[:type] == :dice && event[:elapsed] == D6_FLIGHT_TICKS + D6_HOLD_TICKS + 9
    if event[:type] == :attack && event[:elapsed] == 16
      @record_wounds = true
      if event[:side] == :player
        attack_one(@player, @enemy, false, event[:lane], event[:target_lane])
      else
        attack_one(@enemy, @player, true, event[:lane], event[:target_lane])
      end
      @record_wounds = false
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
      @hand << (event[:entry] || { id: event[:id], foil: event[:foil] })
      play_card_sound
      @message = 'Drag a card onto an empty lane.' if @animation_queue.empty?
    when :play
      play_card_sound
      entry = event[:entry] || { id: event[:id], foil: event[:foil] }
      rolls = event[:id] == 'mouse' ? [] : Array.new(entry[:dice] || 1) { rand(6) + 1 }
      total = event[:id] == 'mouse' ? 1 : rolls.inject(0) { |sum, value| sum + value }
      @player[event[:lane]] = make_unit(event[:id], event[:foil], total, entry)
      unless rolls.empty?
        @player[event[:lane]][:dice_rolls] = rolls.dup
        @animation_queue.unshift({ type: :dice, owner: :player, lane: event[:lane], value: total, rolls: rolls, duration: D6_TOTAL_TICKS })
      end
      queue_alpha_after_placement(:player, event[:lane], false)
      @message = 'Play a card or drag a deck card into your hand.'
      @battle_message_error = false
    when :enemy_draw
      if event[:id]
        @enemy_hand << event[:id]
        play_card_sound
      end
      @message = 'Drag a card onto an empty lane.' if @animation_queue.empty?
    when :player_end_draw
      queue_draw(true)
    when :enemy_begin
      @enemy_energy = 2
      hacker_offline_begin_turn
    when :enemy_plan
      planned = @enemy_hand.dup
      available = @enemy_energy
      actions = []
      can_play = (0...LANES).any? { |i| allowed_lane?(@enemy, i) }
      while can_play && planned.length > 1 && !planned.any? { |id| CARDS[id][:cost] <= available }
        discarded = planned.pop
        gained = discarded == 'mouse' ? 2 : 1
        available += gained
        actions << { type: :enemy_discard_hand, duration: 24 }
        gained.times { actions << { type: :enemy_plate, duration: 30 } }
      end
      actions.reverse.each { |action| @animation_queue.unshift(action) }
    when :enemy_discard_hand
      if event[:id]
        @enemy_discard << event[:id]
        play_card_sound
      end
    when :enemy_plate
      @enemy_energy += 1
    when :enemy_play
      if event[:id]
        play_card_sound
        hp = event[:id] == 'mouse' ? 1 : rand(6) + 1
        @enemy[event[:lane]] = make_unit(event[:id], false, hp)
        @enemy[event[:lane]][:glossary_new] = event[:glossary_new] if event[:glossary_new]
        if event[:id] != 'mouse'
          @enemy[event[:lane]][:dice_rolls] = [hp]
          @animation_queue.unshift({ type: :dice, owner: :enemy, lane: event[:lane], value: hp, duration: D6_TOTAL_TICKS })
        end
        queue_alpha_after_placement(:enemy, event[:lane], false)
      end
    when :plate
      @energy += 1
    when :enemy_phase
      @animation_queue << { type: :enemy_draw, fallback_side: true, duration: 30 }
      queue_attacks(:enemy)
      @animation_queue << { type: :collect_wounds, side: :enemy, duration: 1 }
      @animation_queue << { type: :phase_burn, owner: :enemy, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
      @animation_queue << { type: :new_turn, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    when :collect_wounds
      @animation_queue.unshift({ type: :resolve_wounds, duration: 1 })
      @wounds.reverse.each { |w| @animation_queue.unshift({ type: :wound, wound: w, duration: 18 }) }
    when :wound
      wound = event[:wound]
      @wounds.shift
      if wound[:target] == :enemy
        if @enemy_hp <= 0
          @fangs = (@fangs || 0) + 1
        else
          @enemy_hp -= 1
        end
      else
        @enemy_fangs = (@enemy_fangs || 0) + 1 if @player_hp <= 0
        @player_hp = [@player_hp - 1, 0].max
      end
      @hp_pulse = 12
    when :resolve_wounds
      if @enemy_hp <= 0
        @animation_queue.clear
        won_battle
      elsif @player_hp <= 0
        @animation_queue.clear
        lost_battle
      end
    when :phase_burn
      event[:owner] == :enemy ? @enemy_energy = 0 : @energy = 0
    when :new_turn
      @turn += 1
      @energy = 2
      @message = 'Your turn. You have 2 plates.'
      @battle_message_error = false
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

  D6_FLIGHT_TICKS = 18
  D6_HOLD_TICKS = 12
  D6_ROLL_TICKS = 54
  D6_REVEAL_TICKS = D6_FLIGHT_TICKS + D6_HOLD_TICKS + D6_ROLL_TICKS
  D6_TOTAL_TICKS = D6_REVEAL_TICKS + 12

  def draw_d6(x, y, value, elapsed, width = 16 * PIXEL_X, enemy = false)
    return unless value.is_a?(Numeric) && value.to_i.between?(1, 6)
    frame = if elapsed < D6_FLIGHT_TICKS + D6_HOLD_TICKS
              'idle_before_anim.png'
            elsif elapsed < D6_REVEAL_TICKS
              number = ((elapsed - D6_FLIGHT_TICKS - D6_HOLD_TICKS) / 6).to_i
              "roll_0#{number}.png"
            else
              "result/#{value.to_i}.png"
            end
    scene_primitives << { x: x, y: y, w: width, h: 32 * PIXEL_Y, path: "sprites/nest/resources_13830/d6/#{frame}", angle: enemy ? 180 : 0, scale_quality_enum: 0 }
  end

  def dice_values(unit)
    return [] unless unit
    return [] if (unit[:id] || unit['id']) == 'mouse'
    rolls = unit[:dice_rolls] || unit['dice_rolls']
    return rolls if rolls.is_a?(Array) && !rolls.empty? && rolls.all? { |v| v.is_a?(Integer) && v.between?(1, 6) }
    # Online authoritative units and old single-die saves include max_hp.
    entry = unit[:entry] || unit['entry']
    return [] if entry && (entry[:dice] || entry['dice'] || 1) > 1
    max_hp = unit[:max_hp] || unit['max_hp']
    max_hp.is_a?(Integer) && max_hp.between?(1, 6) ? [max_hp] : []
  end

  def dice_on_card(x, y, unit)
    rolls = dice_values(unit)
    return if rolls.empty?
    width = 16 * PIXEL_X
    step = rolls.length > 1 ? [width, (CARD_W - width) / (rolls.length - 1)].min : 0
    rolls.each_with_index { |value, index| draw_d6(x + CARD_W - width - step * (rolls.length - 1) + index * step, y, value, D6_REVEAL_TICKS, width) }
  end

  def dice_pending?(owner, lane, online = false)
    current = online ? @net_animation : @animation
    queue = online ? @net_steps : @animation_queue
    ([current] + (queue || [])).any? do |step|
      step && step[:type] == :dice && step[:owner] == owner && step[:lane] == lane
    end
  end

  def render_rolling_dice(lane_x, bottom_y, rolls, elapsed, enemy = false)
    return if rolls.empty?
    width = 16 * PIXEL_X
    step = rolls.length > 1 ? [width, (CARD_W - width) / (rolls.length - 1)].min : 0
    t = [[elapsed.to_f / D6_FLIGHT_TICKS, 0].max, 1].min
    rolls.each_with_index do |value, index|
      destination = enemy ? lane_x + 2 + (rolls.length - 1 - index) * step : lane_x + CARD_W - width - step * (rolls.length - 1) + index * step
      x = index * step + (destination - index * step) * t
      y = bottom_y + (enemy ? (CARD_H - 32 * PIXEL_Y + 6) * t : 0) + Math.sin(Math::PI * t) * 70
      draw_d6(x, y, value, elapsed, width, enemy)
    end
  end

  def render_battle_animation
    event = @animation
    if event && event[:type] == :enemy_discard_hand && event[:id]
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      card_back(640 + (ENEMY_DISCARD_X - 640) * t, ENEMY_HAND_Y, CARD_W, CARD_H, true)
      return
    elsif event && event[:type] == :enemy_plate
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      x = ENEMY_DISCARD_X + 40 + (battle_scale_destination(true, @enemy_energy)[0] - ENEMY_DISCARD_X - 40) * t
      y = ENEMY_HAND_Y + 40 + (662 - ENEMY_HAND_Y - 40) * t
      battle_draw_token(x, y, 'scale_token.png')
      return
    elsif event && event[:type] == :plate
      t = event[:elapsed].to_f / event[:duration]
      t = 1.0 - (1.0 - t) ** 2
      x = RIGHT_PILE_X + 40 + (battle_scale_destination(false, @energy)[0] - RIGHT_PILE_X - 40) * t
      y = PLAYER_HAND_Y + 40 + (28 - PLAYER_HAND_Y - 40) * t
      battle_draw_token(x, y, 'scale_token.png')
      return
    elsif event && event[:type] == :dice
      dest_y = event[:owner] == :player ? PLAYER_ROW_Y : ENEMY_ROW_Y
      render_rolling_dice(board_lane_x(event[:lane]), dest_y, event[:rolls] || [event[:value]], event[:elapsed], event[:owner] == :enemy)
      return
    end
    return unless event && (event[:type] == :draw || event[:type] == :play || (event[:type] == :enemy_play && event[:id]) || (event[:type] == :enemy_draw && event[:id]))
    progress = [event[:elapsed].to_f / event[:duration], 1.0].min
    eased = 1.0 - (1.0 - progress) ** 3
    if event[:type] == :draw
      target_x = hand_card_x(@hand.length, @hand.length + 1)
      source_x = event[:source] == :side ? SIDE_PILE_X : LEFT_PILE_X
      card(source_x + (target_x - source_x) * eased, PLAYER_HAND_Y, event[:id], event[:foil], false, CARD_W, CARD_H, nil, false, event[:entry], nil, event[:source] == :side ? :side_player : :draw_preview)
    elsif event[:type] == :play
      target_x = board_lane_x(event[:lane])
      card(event[:from_x] + (target_x - event[:from_x]) * eased, event[:from_y] + (PLAYER_ROW_Y - event[:from_y]) * eased, event[:id], event[:foil], false, CARD_W, CARD_H, nil, false, event[:entry])
    elsif event[:type] == :enemy_draw
      source_x = event[:source] == :side ? ENEMY_SIDE_X : ENEMY_MAIN_X
      if event[:source] == :side
        enemy_card(source_x + (640 - source_x) * eased, ENEMY_HAND_Y, 'mouse', false, false, CARD_W, CARD_H, nil, false)
      else
        card_back(source_x + (640 - source_x) * eased, ENEMY_HAND_Y, CARD_W, CARD_H, true)
      end
    else
      target_x = board_lane_x(event[:lane])
      enemy_card(640 + (target_x - 640) * eased, ENEMY_HAND_Y + (ENEMY_ROW_Y - ENEMY_HAND_Y) * eased, event[:id], false, false, CARD_W, CARD_H, nil, false, nil, nil, nil, nil, event[:glossary_new])
    end
  end

  def render_dying_cards
    return unless @dying
    @dying.each do |death|
      t = death[:elapsed].to_f / 16
      eased = 1.0 - (1.0 - t) ** 2
      x = board_lane_x(death[:lane])
      y = death[:target] == :enemy ? ENEMY_ROW_Y : PLAYER_ROW_Y
      target_x = death[:target] == :enemy ? ENEMY_DISCARD_X : RIGHT_PILE_X
      target_y = death[:target] == :enemy ? ENEMY_HAND_Y : PLAYER_HAND_Y
      moving_x = x + (target_x - x) * eased
      moving_y = y + (target_y - y) * eased
      if death[:target] == :enemy
        enemy_card(moving_x, moving_y, death[:unit][:id], death[:unit][:foil], false, CARD_W, CARD_H, death[:unit][:hp], false, death[:unit][:entry], death[:unit])
      else
        card(moving_x, moving_y, death[:unit][:id], death[:unit][:foil], false, CARD_W, CARD_H, death[:unit][:hp], false, death[:unit][:entry], death[:unit])
      end
    end
  end

  def render_wounds
    return unless @wounds
    @wounds.each_with_index do |wound, index|
      x = board_lane_x(wound[:lane]) + 40 + (index % 3) * 14
      y = wound[:target] == :enemy ? ENEMY_ROW_Y + 65 : PLAYER_ROW_Y + 65
      if index == 0 && @animation && @animation[:type] == :wound
        t = @animation[:elapsed].to_f / @animation[:duration]
        t = 1.0 - (1.0 - t) ** 2
        enemy = wound[:target] == :enemy
        rules = DIFFICULTIES[@run_difficulty || :normal] || DIFFICULTIES[:normal]
        hp = enemy ? @enemy_hp : @player_hp
        destination = battle_wound_destination(enemy, hp, enemy ? rules[:enemy_hp] : rules[:player_hp])
        x += (destination[0] - x) * t
        y += (destination[1] - y) * t
      end
      battle_draw_token(x, y, 'wound_token.png', wound[:target] == :enemy)
    end
  end

  def won_battle
    play_sound('found_cards')
    switch_screen(:encounter_result)
  end

  def immortal_voucher?(index)
    (@immortal_voucher_indices || []).include?(index)
  end

  # Voucher identity is its collection index at run start, not card name.
  def lose_staked_vouchers
    lost = (@run_staked_indices || @equipped || []).select { |i| i.is_a?(Integer) && i >= 0 && i < @foils.length && !immortal_voucher?(i) }.uniq.sort
    kept = []
    index_map = {}
    @foils.each_with_index do |id, index|
      next if lost.include?(index)
      index_map[index] = kept.length
      kept << id
    end
    @foils = kept
    @immortal_voucher_indices = (@immortal_voucher_indices || []).map { |i| index_map[i] }.compact
    @equipped = (@equipped || []).map { |i| index_map[i] }.compact
    @run_staked_indices = nil
    @run_earned_foils = []
    save_collection
  end

  def lost_battle
    count_completed_run
    lose_staked_vouchers
    @result_title = 'DEFEAT'
    @result_text = 'The run is over. Temporary cards are lost.'
    switch_screen(:result)
  end

  # Dinowyde's source sheet is a 6×8 Unicode grid. Restrict the WIP atlas
  # to the complete Latin and Cyrillic cells used on card faces.
  def card_glyph_position(char)
    b = char.bytes
    code = if b.length == 1
             b[0]
           elsif b.length == 2
             ((b[0] & 31) << 6) | (b[1] & 63)
           else
             -1
           end
    if code >= 32 && code <= 126
      [(code % 16) * 6, (code / 16).to_i * 8]
    elsif code >= 0x400 && code <= 0x45f
      [96 + (code % 16) * 6, 120 + ((code - 0x400) / 16).to_i * 8]
    end
  end

  def card_pixel_text(primitives, text, center_x, y, max_width, max_scale, color)
    chars = editor_chars(text)
    return false unless chars.all? { |c| card_glyph_position(c) }
    return true if chars.empty?
    scale = [max_scale, (max_width / (chars.length * 6)).to_i].min
    return false if scale < 1
    x = (center_x - chars.length * 6 * scale / 2).round
    y = y.round
    chars.each_with_index do |char, index|
      source = card_glyph_position(char)
      primitives << { x: x + index * 6 * scale, y: y, w: 6 * scale, h: 8 * scale,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0], source_y: 384 - source[1] - 8, source_w: 6, source_h: 8,
        r: color[0], g: color[1], b: color[2], scale_quality_enum: 0 }
    end
    true
  end

  def card_art_path(id)
    return 'sprites/nest/card_example_source.png' if id == 'hacker' || id == 'glitch_hacker'
    older = ['snake', 'anteater', 'armor', 'cobra', 'flyer', 'masochist', 'moon']
    older.include?(id) ? "sprites/nest/pixel_grid/cards/#{id}.png" : "sprites/nest/cards/#{id}.png"
  end

  # Foreground badges complement the new card backgrounds.
  def card_badges(primitives)
    [[0, 54, 15, 13], [0, 0, 15, 14], [28, 0, 15, 14], [0, 17, 9, 36]].each do |x, y, w, h|
      primitives << { x: x, y: y, w: w, h: h, path: 'sprites/nest/card_layout/frame_1.png',
        source_x: x, source_y: y, source_w: w, source_h: h, scale_quality_enum: 0 }
    end
  end

  # A voucher identifies the card it grants; it is not itself a foil card.
  def voucher(x, y, id, w = 100, h = 180, hoverable = true, immortal = false, render_index = nil)
    return unless CARDS[id]
    w, h = CARD_W, CARD_H
    @card_index ||= 0
    target_name = "nest_voucher_#{render_index.nil? ? @card_index : render_index}".to_sym
    @card_index += 1 if render_index.nil?
    target = @args.outputs[target_name]
    target.w = 43
    target.h = 67
    target.background_color = [0, 0, 0, 0]
    p = target.primitives
    p << { x: 0, y: 0, w: 43, h: 67, path: 'sprites/nest/resources_56ee/card/voucher_frame.png', scale_quality_enum: 0 }
    p << { x: 9, y: 17, w: 26, h: 36, path: card_art_path(id), source_x: id == 'glitch_hacker' ? 9 : 7, source_y: id == 'glitch_hacker' ? 17 : 10, source_w: 26, source_h: 36, scale_quality_enum: 0 }
    card_badges(p)
    editor_chars(translate(CARDS[id][:name]))[0, 6].each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      p << { x: 1, y: 17 + index * 6, w: 6, h: 8, angle: 90, path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0], source_y: 384 - source[1] - 8, source_w: 6, source_h: 8, r: 0, g: 0, b: 0, scale_quality_enum: 0 }
    end
    [[CARDS[id][:cost].to_s, 7, 57], [CARDS[id][:atk].to_s, 7, 3], ['D6', 35, 3]].each do |value, vx, vy|
      card_pixel_text(p, value, vx, vy, 18, 1, [0, 0, 0])
    end
    mouse = @args.inputs.mouse
    @tooltip = { id: id, x: mouse.x, y: mouse.y, immortal: immortal } if hoverable && mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h && !@drag
    scene_primitives << { x: x, y: y, w: w, h: h, path: target_name, scale_quality_enum: 0 }
  end

  # Composite each card to a texture so art, frame and live stats tilt together.
  # The small perspective deformation is driven by mouse position, then eased
  # back to flat when the pointer leaves. Hit testing stays on the original slot.
  def card(x, y, id, foil = false, selected = false, w = 120, h = 160, hp = nil, hoverable = true, entry = nil, die_unit = nil, render_index = nil, board_unit = nil, new_badge = false)
    w, h = CARD_W, CARD_H
    data = CARDS[id]
    return unless data
    @card_index ||= 0
    target_name = "nest_card_#{render_index.nil? ? @card_index : render_index}".to_sym
    @card_index += 1 if render_index.nil?
    target = @args.outputs[target_name]
    target.w = 43
    target.h = 67
    target.background_color = [0, 0, 0, 0]
    p = target.primitives
    p << { x: 0, y: 0, w: 43, h: 67, path: 'sprites/nest/resources_56ee/card/card_frame.png', scale_quality_enum: 0 }
    p << { x: 9, y: 17, w: 26, h: 36, path: card_art_path(id), source_x: (id == 'hacker' || id == 'glitch_hacker') ? 9 : 7, source_y: (id == 'hacker' || id == 'glitch_hacker') ? 17 : 10, source_w: 26, source_h: 36, scale_quality_enum: 0 }
    card_badges(p)

    editor_chars(translate(data[:name]))[0, 6].to_a.each_with_index do |char, index|
      source = card_glyph_position(char) || card_glyph_position('?')
      p << { x: 1, y: 17 + index * 6, w: 6, h: 8, angle: 90,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: source[0], source_y: 384 - source[1] - 8,
        source_w: 6, source_h: 8, r: 0, g: 0, b: 0, scale_quality_enum: 0 }
    end

    sigils = entry && entry[:sigils] ? entry[:sigils].join('+') : (id == 'hacker' ? 'HACKER+BALLAST' : data[:sigil])
    unless sigils.empty? || sigils == 'NONE'
      sigil_text = sigils.split('+').map { |sigil| translate(sigil) }.join('+')
      limit = sigils == 'GLITCH' ? 6 : 5
      safe = editor_chars(sigil_text).map { |c| card_glyph_position(c) ? c : '?' }[0, limit].join
      card_pixel_text(p, safe, 24, 14, limit * 6, 1, [255, 255, 255])
    end
    attack_text = data[:atk_label] || (data[:atk] * (entry && entry[:attack_multiplier] || 1)).to_s
    attack_text = "#{entry[:attack_multiplier]}x #{attack_text}" if data[:atk_label] && entry && entry[:attack_multiplier] && entry[:attack_multiplier] > 1
    board_attack = card_board_attack(board_unit || die_unit)
    attack_text = board_attack.to_s unless board_attack.nil?
    health_text = id == 'mouse' ? '1' : (entry && entry[:dice] && entry[:dice] > 1 ? "#{entry[:dice]}D6" : 'D6')
    [[data[:cost].to_s, 7, 57], [translate(attack_text.to_s), 7, 3], [health_text, 35, 3]].each do |value, vx, vy|
      safe = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }[0, 3].join
      card_pixel_text(p, safe, vx, vy, 18, 1, [0, 0, 0])
    end
    rolls = dice_values(die_unit)
    rolls.each_with_index do |value, index|
      step = rolls.length > 1 ? [16, (43 - 16) / (rolls.length - 1)].min : 0
      dx = (43 - 16 - step * (rolls.length - 1) + index * step).round
      p << { x: dx, y: 0, w: 16, h: 32, path: "sprites/nest/resources_13830/d6/result/#{value}.png", scale_quality_enum: 0 }
    end
    card_wound_tokens(p, die_unit)
    glossary_new_badge(p) if new_badge || ((board_unit || die_unit) && ((board_unit || die_unit)[:glossary_new] || (board_unit || die_unit)['glossary_new']))
    p << { x: 0, y: 0, w: 43, h: 67, r: 255, g: 0, b: 0, primitive_marker: :border } if selected

    @card_tilts ||= {}
    key = "#{@screen}:#{x}:#{y}" if hoverable
    tilt = hoverable ? (@card_tilts[key] ||= [0.0, 0.0, 0.0]) : [0.0, 0.0, 0.0]
    mouse = @args.inputs.mouse
    hovered = hoverable && mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h
    if hovered && !@drag && !hacker_notice_mouse_in_panel?
      @tooltip = { id: id, x: mouse.x, y: mouse.y, entry: entry }
      if id == 'hacker' && y >= ENEMY_ROW_Y && [:battle, :online_battle].include?(@screen) && @account_id && (@account_confirmed_email || '').empty?
        @hacker_notice_open = true
        @hacker_notice_card = { x: x, y: y, w: w, h: h, screen: @screen }
      end
    end
    dx = hovered ? (mouse.x - (x + w / 2.0)) / (w / 2.0) : 0.0
    dy = hovered ? (mouse.y - (y + h / 2.0)) / (h / 2.0) : 0.0
    tilt[0] += (dx - tilt[0]) * 0.20
    tilt[1] += (dy - tilt[1]) * 0.20
    tilt[2] += ((hovered ? 1.0 : 0.0) - tilt[2]) * 0.20
    # Project a planar card in three dimensions. Subdividing the texture keeps
    # perspective interpolation smooth instead of folding along one diagonal.
    # Vouchers generate ordinary cards; the legacy foil flag is retained only for save compatibility.
    tint = [255, 255, 255]
    if tilt[2] < 0.001
      scene_primitives << { x: x + (@render_enemy_card ? 2 : 0), y: y + (@render_enemy_card ? 6 : 0), w: w, h: h, path: target_name, angle: @render_enemy_card ? 180 : 0, r: tint[0], g: tint[1], b: tint[2] }
    else
      draw_card_perspective(target_name, x + (@render_enemy_card ? 2 : 0), y + (@render_enemy_card ? 6 : 0) + 6 * tilt[2], w, h, tilt[0], tilt[1], tint)
    end

  end

  def card_project(x, y, w, h, u, v, yaw, pitch)
    a = yaw * 0.22
    b = -pitch * 0.22
    px = (u - 0.5) * w
    py = (v - 0.5) * h
    xx = px * Math.cos(a)
    zz = -px * Math.sin(a)
    yy = py * Math.cos(b) - zz * Math.sin(b)
    zz = py * Math.sin(b) + zz * Math.cos(b)
    scale = 900.0 / (900.0 - zz)
    [x + w / 2.0 + xx * scale, y + h / 2.0 + yy * scale]
  end

  def draw_card_perspective(path, x, y, w, h, yaw, pitch, tint)
    divisions = 6
    divisions.times do |i|
      divisions.times do |j|
        u0, u1 = i.to_f / divisions, (i + 1).to_f / divisions
        v0, v1 = j.to_f / divisions, (j + 1).to_f / divisions
        p00 = card_project(x, y, w, h, u0, v0, yaw, pitch)
        p10 = card_project(x, y, w, h, u1, v0, yaw, pitch)
        p01 = card_project(x, y, w, h, u0, v1, yaw, pitch)
        p11 = card_project(x, y, w, h, u1, v1, yaw, pitch)
        [[p00,p10,p11,[u0,v0],[u1,v0],[u1,v1]], [p00,p11,p01,[u0,v0],[u1,v1],[u0,v1]]].each do |a,b,c,sa,sb,sc|
          if @render_enemy_card
            sa, sb, sc = [1.0-sa[0], 1.0-sa[1]], [1.0-sb[0], 1.0-sb[1]], [1.0-sc[0], 1.0-sc[1]]
          end
          scene_primitives << { x: a[0], y: a[1], x2: b[0], y2: b[1], x3: c[0], y3: c[1],
            source_x: sa[0] * 43, source_y: sa[1] * 67, source_x2: sb[0] * 43, source_y2: sb[1] * 67,
            source_x3: sc[0] * 43, source_y3: sc[1] * 67, path: path, r: tint[0], g: tint[1], b: tint[2] }
        end
      end
    end
  end

  def battle_screen
    battle_table(@enemy_hp, @player_hp, phase_visible_energy(@enemy_energy, true, false), phase_visible_energy(@energy, false, false), @enemy_hand.length, @enemy_draw.length, @enemy_discard[-1], @draw.length, card_id(@discard[-1]), card_foil?(@discard[-1]), translate('COMPUTER'), @enemy_fangs || 0, @fangs || 0, (DIFFICULTIES[@run_difficulty || :normal] || DIFFICULTIES[:normal])[:enemy_hp], (DIFFICULTIES[@run_difficulty || :normal] || DIFFICULTIES[:normal])[:player_hp])
    LANES.times do |i|
      x = board_lane_x(i)
      if @enemy[i]
        offset = attack_offset(:enemy, i)
        enemy_card(x, ENEMY_ROW_Y + offset, @enemy[i][:id], false, false, CARD_W, CARD_H, @enemy[i][:hp], offset == 0, nil, dice_pending?(:enemy, i) ? nil : @enemy[i], nil, @enemy[i])
      end
      if @player[i]
        begin_card_drag(:offline_board, i, @player[i][:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, @player[i][:foil]) unless battle_busy? || phase_draw_choice?
        unless reserve_drag_render_slot?(:offline_board, i)
          offset = attack_offset(:player, i)
          card(x, PLAYER_ROW_Y + offset, @player[i][:id], @player[i][:foil], false, CARD_W, CARD_H, @player[i][:hp], offset == 0, @player[i][:entry], dice_pending?(:player, i) ? nil : @player[i], nil, @player[i])
        end
      end
    end
    [4, 5].each do |i|
      u = @player[i]
      next unless u
      x = board_lane_x(i)
      begin_card_drag(:offline_board, i, u[:id], x, PLAYER_ROW_Y, CARD_W, CARD_H, u[:foil]) unless battle_busy? || phase_draw_choice?
      unless reserve_drag_render_slot?(:offline_board, i)
        offset = attack_offset(:player, i)
        card(x, PLAYER_ROW_Y + offset, u[:id], u[:foil], false, CARD_W, CARD_H, u[:hp], offset == 0, u[:entry], dice_pending?(:player, i) ? nil : u, nil, u)
      end
    end
    slot_hover_sound
    unless battle_busy?
      begin_card_drag(:offline_main_deck, 0, card_id(@draw[0]), LEFT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H) unless @draw.empty?
      begin_card_drag(:offline_side_deck, 0, 'mouse', SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
      (phase_draw_choice? ? -1 : @hand.length - 1).downto(0) do |i|
        entry = @hand[i]
        begin_card_drag(:offline_hand, i, card_id(entry), hand_card_x(i, @hand.length), PLAYER_HAND_Y, CARD_W, CARD_H, card_foil?(entry))
      end
    end
    @hand.each_with_index do |entry, i|
      x = hand_card_x(i, @hand.length)
      id = card_id(entry)
      foil = card_foil?(entry)
      card(x, PLAYER_HAND_Y, id, foil, false, CARD_W, CARD_H, nil, true, entry) unless reserve_drag_render_slot?(:offline_hand, i)
    end
    render_battle_drop_targets
    finish_card_drag
    render_battle_animation
    render_alpha_buff(false)
    render_dying_cards
    render_wounds
    render_battle_phases
    warm_main_deck_card(@draw[0])
  end

  BONUS_NAMES = { cards: 'CHOOSE CARDS', merge: 'MERGE', remove: 'REMOVE', sacrifice: 'SACRIFICE', river: 'RIVER', duplicate: 'DUPLICATE', treasure: 'TREASURE' }
  BONUS_DESCRIPTIONS = { cards: 'Choose one of three cards.', merge: 'Combine two matching cards.', remove: 'Remove a card for this run.', sacrifice: "Transfer one card's sigils to another.", river: 'End the run and save found vouchers.', duplicate: 'Choose a card to duplicate.', treasure: 'Choose one of two vouchers.' }
  SHOP_PRICES = { cards: 2, merge: 4, remove: 2, sacrifice: 4, river: 3, duplicate: 3, treasure: 8 }

  def enter_map_node(node)
    case node
    when :skull1, :skull2, :boss
      @encounter += 1
      @boss_battle = node == :boss
      start_battle
    when :bonus1, :bonus2
      begin_bonus(@map[:bonuses][node == :bonus1 ? 0 : 1], :map)
    end
  end

  def open_shop
    pool = MAP_BONUSES - [:treasure]
    @shop_offers = pool.shuffle.first(3)
    @shop_offers[rand(3)] = :treasure if rand(20) == 0
    @shop_after_boss = !!@boss_battle
    switch_screen(:shop)
  end

  def leave_shop
    if @shop_after_boss
      if (@location_number || 1) == 4 && !@run_endless
        @master_unlocked = true if @run_difficulty == :hard
        switch_screen(:run_victory)
        return
      end
      @location_number = (@location_number || 1) + 1
      previous = @map[:bonuses].dup
      new_location(previous)
    end
    switch_screen(:map)
  end

  def continue_endless
    @run_endless = true
    @location_number = 5
    new_location(@map[:bonuses].dup)
    switch_screen(:map)
  end

  def run_victory_screen
    frame('RUN COMPLETE', 'FOUR LOCATIONS CLEARED')
    label(640, 550, 'YOU WIN', 28, [0, 255, 255], 1)
    label(640, 460, 'Finish the run to save vouchers.', 16, [0, 220, 220], 1)
    label(640, 400, 'MASTER UNLOCKED', 15, [0, 220, 220], 1) if @run_difficulty == :hard
    with_button_group(['CONTINUE ENDLESS', 'FINISH RUN'], [], 500) do
      continue_endless if button(390, 270, 500, 55, 'CONTINUE ENDLESS')
      if button(440, 175, 400, 50, 'FINISH RUN')
        count_completed_run
        @foils.concat(@run_earned_foils || [])
        @run_earned_foils = []
        @run_staked_indices = nil
        save_collection
        @result_title = 'YOU WIN'
        @result_text = 'Four locations cleared.'
        switch_screen(:result)
      end
    end
  end

  def buy_shop_offer(index)
    type = @shop_offers && @shop_offers[index]
    return false unless type && @fangs >= SHOP_PRICES[type]
    @fangs -= SHOP_PRICES[type]
    @shop_offers.delete_at(index)
    begin_bonus(type, :shop)
    true
  end

  def begin_bonus(type, return_to)
    @bonus_type = type
    @bonus_return = return_to
    @bonus_selected = nil
    @bonus_slots = [nil, nil]
    @bonus_page = 0
    @bonus_message = BONUS_DESCRIPTIONS[type]
    @bonus_message_error = false
    @bonus_new_ids = nil
    if type == :cards
      @bonus_choices = glossary_choice_cards
    elsif type == :treasure
      @bonus_choices = glossary_regular_cards.select { |id| glossary_seen.include?(id) }.shuffle.first(2)
    end
    switch_screen(:bonus)
  end

  def complete_bonus
    @bonus_slots = nil
    @bonus_new_ids = nil
    switch_screen(@bonus_return)
  end

  def choose_bonus_card(index)
    id = @bonus_choices && @bonus_choices[index]
    return false unless id && (@bonus_type == :cards || @bonus_type == :treasure)
    foil = @bonus_type == :treasure
    if foil && @account_id && !voucher_record(id)
      @bonus_message = 'Voucher report could not be saved.'
      @bonus_message_error = true
      error_notify(@bonus_message)
      return false
    end
    @run_deck << { id: id, foil: foil }
    @run_earned_foils << id if foil
    @bonus_choices = nil
    complete_bonus
    true
  end

  BONUS_SLOT_X = [465, 695]
  BONUS_SLOT_Y = 400
  BONUS_SLOT_W = CARD_W
  BONUS_SLOT_H = CARD_H

  def bonus_drop_card(drag, point)
    return unless [:merge, :sacrifice].include?(@bonus_type)
    @bonus_slots ||= [nil, nil]
    source = drag[:kind] == :bonus_slot ? drag[:index] : nil
    index = source.nil? ? drag[:index] : @bonus_slots[source]
    return unless index.is_a?(Integer) && @run_deck[index] && card_id(@run_deck[index]) == drag[:id]
    target = BONUS_SLOT_X.each_index.find { |i| point_in?(point, BONUS_SLOT_X[i], BONUS_SLOT_Y, BONUS_SLOT_W, BONUS_SLOT_H) }
    if target
      if source.nil?
        @bonus_slots[target] = index
        return true
      elsif source != target
        @bonus_slots[source], @bonus_slots[target] = @bonus_slots[target], @bonus_slots[source]
        return true
      end
    elsif !source.nil? && point_in?(point, 185, 175, 910, 165)
      @bonus_slots[source] = nil
      return true
    end
  end

  def bonus_slots_ready?
    left, right = @bonus_slots || []
    return false unless left.is_a?(Integer) && right.is_a?(Integer) && left != right && @run_deck[left] && @run_deck[right]
    @bonus_type != :merge || card_id(@run_deck[left]) == card_id(@run_deck[right])
  end

  def bonus_confirm_slots
    return false unless bonus_slots_ready?
    left, right = @bonus_slots
    success = @bonus_type == :merge ? merge_run_cards(left, right) : sacrifice_run_card(left, right)
    complete_bonus if success
    success
  end

  def bonus_two_slots_screen
    @bonus_slots ||= [nil, nil]
    BONUS_SLOT_X.each_with_index do |x, i|
      scene_primitives << { x: x, y: BONUS_SLOT_Y, w: BONUS_SLOT_W, h: BONUS_SLOT_H, path: 'sprites/nest/resources_b3e8b69/card_slots/card_slot.png', scale_quality_enum: 0 }
      index = @bonus_slots[i]
      entry = index && @run_deck[index]
      next unless entry
      begin_card_drag(:bonus_slot, i, card_id(entry), x, BONUS_SLOT_Y, BONUS_SLOT_W, BONUS_SLOT_H, false)
      card(x, BONUS_SLOT_Y, card_id(entry), false, false, BONUS_SLOT_W, BONUS_SLOT_H, nil, true, entry) unless reserve_drag_render_slot?(:bonus_slot, i)
    end
    pages = [((@run_deck.length - 1) / 8).to_i, 0].max
    @bonus_page = [[@bonus_page || 0, 0].max, pages].min
    @run_deck[@bonus_page * 8, 8].to_a.each_with_index do |entry, n|
      index = @bonus_page * 8 + n
      next if @bonus_slots.include?(index)
      x = 190 + n * 110
      begin_card_drag(:bonus_pool, index, card_id(entry), x, 180, 100, 155, false)
      card(x, 180, card_id(entry), false, false, 100, 155, nil, true, entry) unless reserve_drag_render_slot?(:bonus_pool, index)
    end
    finish_card_drag
    @bonus_page -= 1 if button(310, 125, 120, 40, 'PREV', @bonus_page > 0)
    @bonus_page += 1 if button(850, 125, 120, 40, 'NEXT', @bonus_page < pages)
    label(640, 153, "PAGE #{@bonus_page + 1} / #{pages + 1}", 11, [0, 180, 180], 1)
    action = @bonus_type == :merge ? 'STITCH' : 'SACRIFICE'
    bonus_confirm_slots if button(480, 75, 320, 45, action, bonus_slots_ready?)
    complete_bonus if button(1010, 75, 175, 45, 'SKIP')
  end

  def bonus_select_run_card(index)
    return false unless index.is_a?(Integer) && index >= 0 && index < @run_deck.length
    if @bonus_type == :duplicate
      copy = copy_run_card(@run_deck[index])
      copy[:foil] = false
      @run_deck << copy
      complete_bonus
      return true
    end
    if @bonus_type == :remove
      @run_deck.delete_at(index)
      complete_bonus
      return true
    end
    if @bonus_selected.nil?
      @bonus_selected = index
      @bonus_message = @bonus_type == :merge ? 'Choose another copy of the same card.' : 'Choose the card to receive its sigils.'
      @bonus_message_error = false
      return true
    end
    if @bonus_selected == index
      @bonus_selected = nil
      @bonus_message = BONUS_DESCRIPTIONS[@bonus_type]
      @bonus_message_error = false
      return true
    end
    success = if @bonus_type == :merge
      merge_run_cards(@bonus_selected, index)
    elsif @bonus_type == :sacrifice
      sacrifice_run_card(@bonus_selected, index)
    else
      false
    end
    if success
      complete_bonus
    else
      @bonus_message = 'Those cards cannot be combined.'
      @bonus_message_error = true
      error_notify(@bonus_message)
    end
    success
  end

  def finish_run_at_river
    count_completed_run
    saved = @run_earned_foils.length
    @foils.concat(@run_earned_foils)
    @run_earned_foils = []
    @run_staked_indices = nil
    save_collection
    @result_title = 'RUN ENDED'
    @result_text = "Reached the river. #{saved} found voucher(s) saved."
    switch_screen(:result)
  end

  def shop_screen
    frame('THE SHOP', 'SPEND RUBIES ON BONUS ENCOUNTERS')
    label(640, 610, "RUBIES #{@fangs}", 24, [255, 40, 40], 1)
    @shop_offers.each_with_index do |type, index|
      x = 215 + index * 295
      rect(x, 210, 265, 375, [0, 25, 25])
      border(x, 210, 265, 375, [0, 160, 160])
      rect(x + 69, 403, 49 * PIXEL_X + 4, 49 * PIXEL_Y + 4, [0, 180, 180])
      scene_primitives << { x: x + 71, y: 405, w: 49 * PIXEL_X, h: 49 * PIXEL_Y, path: "sprites/nest/resources_13830/nodes/#{BONUS_ART[type]}/art.png", scale_quality_enum: 0 }
      label(x + 132, 572, BONUS_NAMES[type], 21, [0, 230, 230], 1)
      paragraph(x + 12, 385, BONUS_DESCRIPTIONS[type], 14, 241, [0, 180, 180])
      label(x + 132, 300, "#{SHOP_PRICES[type]} RUBIES", 19, [255, 50, 50], 1)
      buy_shop_offer(index) if button(x + 42, 225, 180, 45, 'BUY', @fangs >= SHOP_PRICES[type])
    end
    leave_shop if button(445, 130, 390, 50, 'LEAVE SHOP')
  end

  def bonus_screen
    glossary_reveal_choices
    frame(BONUS_NAMES[@bonus_type], 'RUN ENCOUNTER')
    rect(1100, 535, 49 * PIXEL_X + 4, 49 * PIXEL_Y + 4, [0, 180, 180])
    scene_primitives << { x: 1102, y: 537, w: 49 * PIXEL_X, h: 49 * PIXEL_Y, path: "sprites/nest/resources_13830/nodes/#{BONUS_ART[@bonus_type]}/art.png", scale_quality_enum: 0 }
    label(640, 620, @bonus_message, 18, [0, 220, 220], 1) unless @bonus_message_error
    if @bonus_type == :cards || @bonus_type == :treasure
      @bonus_choices.each_with_index do |id, index|
        x = 395 + index * 170
        if @bonus_type == :treasure
          voucher(x, 330, id, 120, 190)
        else
          card(x, 330, id, false, false, 120, 190, nil, true, nil, nil, nil, nil, (@bonus_new_ids || []).include?(id))
        end
        choose_bonus_card(index) if button(x, 265, 120, 40, 'CHOOSE')
      end if @bonus_choices
      complete_bonus if @bonus_type == :cards && button(1010, 75, 175, 45, 'SKIP')
    elsif @bonus_type == :merge || @bonus_type == :sacrifice
      bonus_two_slots_screen
    elsif @bonus_type == :river
      label(640, 470, "Found vouchers to save: #{@run_earned_foils.length}", 20, [0, 220, 220], 1)
      with_button_group(['END RUN AND SAVE VOUCHERS', 'CONTINUE RUN'], [], 380) do
        finish_run_at_river if button(450, 320, 380, 50, 'END RUN AND SAVE VOUCHERS')
        complete_bonus if button(520, 240, 240, 45, 'CONTINUE RUN')
      end
    else
      pages = [((@run_deck.length - 1) / 8).to_i, 0].max
      @bonus_page = [[@bonus_page, 0].max, pages].min
      @run_deck[@bonus_page * 8, 8].each_with_index do |entry, n|
        index = @bonus_page * 8 + n
        x = 190 + n * 110
        card(x, 350, card_id(entry), card_foil?(entry), @bonus_selected == index, 100, 180, nil, true, entry)
        label(x + 50, 340, "#{entry[:attack_multiplier] || 1}x / #{entry[:dice] || 1}D6", 13, [0, 200, 200], 1) unless @bonus_type == :duplicate
        bonus_select_run_card(index) if button(x, 285, 100, 36, 'SELECT')
      end
      @bonus_page -= 1 if button(390, 220, 100, 35, 'PREV', @bonus_page > 0)
      label(640, 247, "PAGE #{@bonus_page + 1} / #{pages + 1}", 14, [0, 180, 180], 1)
      @bonus_page += 1 if button(790, 220, 100, 35, 'NEXT', @bonus_page < pages)
      complete_bonus if button(520, 140, 240, 45, 'SKIP')
    end
  end

  def result_screen
    frame('THE RUN IS OVER', 'EVERY END IS A BEGINNING')
    if @result_title == 'RUN ENDED'
      label(640, 500, 'RUN ENDED', 40, [0, 220, 220], 1)
    else
      outcome_heading(@result_title == 'YOU WIN')
    end
    label(640, 430, @result_text, 18, [0, 170, 170], 1)
    switch_screen(:menu) if button(520, 280, 240, 50, 'MAIN MENU')
  end
end

Main::CARDS['glitch_hacker'] = { name: 'HACKER', atk: 1, hp: 999, cost: 0, sigil: 'GLITCH' }
