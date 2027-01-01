# Snake Nest: part 1 of module Main.
# DragonRuby compiles every class/module body with a hard ceiling of 256
# distinct symbols (method names, constants, symbol literals, ivars); mruby
# raises "too big operand" past that. Main used to be one body of 256+ symbols,
# so it is reopened here and in the other main_part files. Everything below
# still belongs to Main.
module Main
  CARDS = {
    'mouse' => { name: 'MOUSE', atk: 0, hp: 1, cost: 0, sigil: 'NUTRITIOUS' },
    'hacker' => { name: 'HACKER', atk: 1, hp: 999, cost: 3, sigil: 'HACKER' },
    'snake' => { name: 'CREEP', atk: 1, hp: 2, cost: 2, sigil: 'NONE' },
    'rock' => { name: 'ROCK', atk: 1, hp: 2, cost: 2, sigil: 'BALLAST' },
    'double' => { name: 'DOUBLET', atk: 1, hp: 2, cost: 4, sigil: 'DIAGONAL' },
    'alpha' => { name: 'ALPHA', atk: 1, hp: 3, cost: 4, sigil: 'ALPHA' },
    'poison' => { name: 'VENOM', atk: 1, hp: 1, cost: 5, sigil: 'POISON' },
    'siren' => { name: 'SIREN', atk: 1, hp: 2, cost: 2, sigil: 'SIREN' },
    'armor' => { name: 'THICK SKIN', atk: 1, hp: 2, cost: 6, sigil: 'ARMOR' },
    'cobra' => { name: 'COBRA', atk: 1, hp: 2, cost: 6, sigil: 'WEAKEN' },
    'flyer' => { name: 'DRAGON', atk: 1, hp: 2, cost: 2, sigil: 'FLYING' },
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
  # The offline duelist has no rank and no nickname: it is Snake Nest, a
  # match participant's name, never localized.
  ENEMY_NAME = 'Snake Nest'
  LEFT_PILE_X = 360
  RIGHT_PILE_X = 942
  ENEMY_DISCARD_X = 252
  ENEMY_MAIN_X = 834
  ENEMY_SIDE_X = 942
  HAND_LEFT = 468
  HAND_RIGHT = 916
  ENEMY_HAND_LEFT = 360
  ENEMY_HAND_RIGHT = 806
  # The mixer opens on these levels: master half, music a quarter, effects a
  # tenth and the ambience barely there.
  DEFAULT_VOLUMES = { master: 50, music: 25, effects: 10, ambient: 1 }.freeze
  SAVE = 'snake_nest_save.txt'
  ONLINE_URL = 'https://ieypkiicvvnmvnvkxlea.supabase.co/rest/v1/rpc/snake_nest_duel_v2'
  # Supabase anon key is intentionally public; it cannot access match rows.
  ONLINE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImlleXBraWljdnZubXZudmt4bGVhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUzNTYxOTAsImV4cCI6MjExMDkzMjE5MH0.iyECQR4H2Al_oPG0xgdiGGzulRgcT5L0c9Xh8ZIQaAs'

  # The map of the drop is one lens between two doors: the left door is where
  # the location starts, the right door ends it. The upper route holds the two
  # battle skulls and the lower one the two changing bonus encounters; both meet
  # again on the boss, whose shop is the last thing before the right door.
  # The drop draws the map on the same author grid as the rest of its art, a
  # 640x360 canvas, and the game doubles every pixel of it: a plate of the drop
  # is 128x96 author pixels, so it is drawn 256x192 here, an art pixel of the map
  # being two screen pixels exactly like a card's or a glyph's. The lens keeps its
  # shape: doors at the ends of the middle row, the two skulls on the upper
  # route, the two bonuses on the lower one, and the boss on the right before the
  # exit door.
  MAP_BOX_W = 256
  MAP_BOX_H = 192
  MAP_NODES = {
    door_in: { x: 144, y: 360, art: 'Door', description: 'Door: the way into this location.' },
    skull1: { x: 416, y: 552, art: 'Cardbattle', description: 'Skull: battle, then a shop.' },
    skull2: { x: 688, y: 552, art: 'Cardbattle', description: 'Skull: battle, then a shop.' },
    boss: { x: 864, y: 360, art: 'Bossbattle', description: 'Boss: battle, then a shop.' },
    door_out: { x: 1136, y: 360, art: 'Door', description: 'Door: leaves the location.' },
    bonus1: { x: 416, y: 168, art: nil, description: 'A bonus encounter.' },
    bonus2: { x: 688, y: 168, art: nil, description: 'A bonus encounter.' }
  }
  # A lens with two crossroads: the two routes leave the left door together and
  # meet on the boss, and every inner node also reaches across to the far one, so
  # the first battle forks to the second bonus and the first bonus forks to the
  # second battle.
  MAP_EDGES = { door_in: [:skull1, :bonus1], skull1: [:door_in, :skull2, :bonus2],
                skull2: [:skull1, :boss, :bonus1], boss: [:skull2, :bonus2, :door_out],
                bonus1: [:door_in, :bonus2, :skull2], bonus2: [:bonus1, :boss, :skull1],
                door_out: [:boss] }
  # Every symbol of the drop is drawn at twice its own size, the same 2x as the
  # plates: 98x98 for the single glyphs. The skull and the boss masks are
  # 100x49 files, so twice their size is 200x98 - drawn at any narrower
  # width the sprite is squeezed sideways and deformed.
  MAP_ART_SIZE = { 'Cardbattle' => [200, 98], 'Bossbattle' => [200, 98] }
  MAP_ART_SIZE_DEFAULT = [98, 98]
  MAP_BONUSES = [:cards, :merge, :remove, :sacrifice, :duplicate, :treasure]
  # The drop removed the Removecard symbol: the node that takes a card out of
  # the hunt is the Campfire, the fire the card is burned on.
  BONUS_ART = { cards: 'Cardchoice', merge: 'Twins', remove: 'Campfire', sacrifice: 'Cardmerge', duplicate: 'Duplicatecard', treasure: 'Backpack' }
  # The backpacks of the road: one may wait in each of the three places the
  # blueprint circles - on the road from the first skull to the first bonus,
  # from the second skull to the second bonus, and above the boss. Each waits
  # with its own chance of a quarter when the location is built, and each
  # opens only from a node the blueprint joins to it with a red line: the
  # pawn stands on such a node and presses the backpack where it waits.
  MAP_BACKPACK_SPOTS = {
    backpack_first: { x: 416, y: 360, ends: [:skull1, :bonus1] },
    backpack_second: { x: 688, y: 360, ends: [:skull2, :bonus2] },
    backpack_boss: { x: 864, y: 500, ends: [:boss] }
  }
  MAP_MOVE_TICKS = 42
  MAP_HOLD_TICKS = 18

  TRANSITION_PHASE_TICKS = 15 # 250 ms at DragonRuby's fixed 60 Hz

  # A raised frame is reported on screen instead of ending the process; the
  # same text also goes to the console. See app/crash_panel.rb.
  def tick args
    if @crash
      crash_present
      return
    end
    tick_frame args
  rescue Exception => error
    crash_capture(error)
    crash_present
  end

  def tick_frame args
    @args = args
    setup unless @ready
    args.outputs.background_color = [0, 0, 0]
    display_update(args)
    update_audio_background
    @in_tick = true
    @card_index = 0
    @tooltip = nil
    account_update if @account_request
    device_update
    progress_cloud_poll if @progress_request
    progress_apply_loaded if @progress_needs_apply
    release_update
    players_online_update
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
      if @hunt_pause
        # The pause holds the whole hunt still: nothing under it moves, and the
        # pointer belongs to the pause alone.
        @hunt_pause_click = @click
        @click = nil
      else
        @hunt_pause_click = nil
        if @screen == :map
          update_map_motion
          arrival = take_map_arrival if @map && @map[:arrived]
          enter_map_node(arrival) if arrival
        end
        update_battle_animation if @screen == :battle
        update_tutorial if @tutorial && @screen == :battle
        if @screen == :bonus
          update_card_flights
          update_campfire_burn
          update_bonus_mors
          twins_update_stitch if @bonus_type == :merge
        end
      end
      render_scene(true) unless @transition
      escape_pressed if @args.inputs.keyboard.key_down.escape
    end
    progress_autosave if @progress_loaded
    present_scene
    @in_tick = false
  end

  # The breadcrumb overlay redirects these calls into its own list so it can be
  # composited after the transition fade instead of fading with the scene.
  def scene_primitives
    @scene_primitive_target || @args.outputs[:nest_scene].primitives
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
    # The pause never draws what it froze: the map, the board or the shop under
    # the panel is skipped entirely, so the field behind it is black.
    unless @hunt_pause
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
      when :credits then credits_screen
      when :sn_menu then sn_menu_screen
      when :glossary then glossary_screen
      when :play then play_menu
      when :voucher_top then voucher_top_screen
      when :difficulty then difficulty_screen
      when :run_victory then run_victory_screen
      when :settings then settings_menu
      when :sound_settings then sound_settings_screen
      when :video_settings then video_settings_screen
      when :deck then deck_screen
      when :battle then battle_screen
      when :map then map_screen
      when :shop then shop_screen
      when :bonus then bonus_screen
      when :run_deck_view then run_deck_view_screen
      when :encounter_result then encounter_result_screen
      when :result then result_screen
      when :online then online_screen
      when :online_battle then online_battle_screen
      when :online_result then online_result_screen(@net_visual || @net_view)
      end
      render_dragged_card if interactive && @drag
      render_returning_card if @return_drag && @return_drag[:screen] == @screen
    end
    back_button
    if @hunt_pause
      @click = @hunt_pause_click
      hunt_pause_overlay
      @click = nil
      @hunt_pause_click = nil
    end
    # The box of the next battle hangs over every screen of a hunt, under the
    # tooltips and over the scenery the screen drew.
    render_next_box unless @hunt_pause
    render_card_tooltip if @tooltip && !@drag && !@hacker_notice_open && !@hunt_pause
    tooltip_appearance_sound
    @click = panel_click if hacker_notice_mouse_in_panel? && panel_click
    render_hacker_notice if @hacker_notice_open && [:battle, :online_battle].include?(@screen)
    online_search_panel if @net_searching && interactive
    @breadcrumb_primitives = breadcrumb_overlay(interactive)
    # The pause covers the screen it froze, node tooltip included.
    @tooltip_overlay_primitives = @hunt_pause ? nil : tooltip_overlay
    snap_scene_primitives(target.primitives)
    # A transition waiting behind its cover counts the frames its destination
    # has really rendered; the reveal begins once the owed frames are drawn.
    if @transition && @transition[:switched] && @screen == @transition[:to]
      @transition[:rendered] = (@transition[:rendered] || 0) + 1
    end
  end

  # Positions are rounded in DragonRuby logical pixels, not to a shared
  # two-pixel lattice. Sprite source pixels are scaled independently by 2.
  def snap_scene_primitives(primitives)
    primitives.each do |p|
      next unless p.is_a?(Hash)
      # One pass recolours the whole scene for the active hue shift.
      hue_shift_primitive!(p)
      [:x, :y, :x2, :y2, :x3, :y3, :w, :h].each do |key|
        p[key] = p[key].round if p[key].is_a?(Numeric)
      end
      p[:w] = 1 if p[:w].is_a?(Numeric) && p[:w] < 1
      p[:h] = 1 if p[:h].is_a?(Numeric) && p[:h] < 1
    end
  end

  # A tooltip that has to sit above the breadcrumb strip is collected into its
  # own list, the way the strip itself is, and composited right after it.
  def tooltip_overlay
    return nil unless @screen == :map && @map_tooltip_key && !@transition
    @scene_primitive_target = []
    map_node_tooltip(@map_tooltip_key)
    primitives = @scene_primitive_target
    @scene_primitive_target = nil
    snap_scene_primitives(primitives)
    primitives
  end

  # The crumb that opens the menu is named after the menu it opens: during a hunt
  # that is the pause of the hunt, everywhere else the main menu.
  PAUSE_CRUMB = 'PAUSE MENU'.freeze

  def menu_crumb
    [@hunt_resume_screen ? PAUSE_CRUMB : 'MENU', :menu]
  end

  def breadcrumb_path
    # The pause of a hunt is a level of its own in the strip.
    return [['SN', :auth_choice], [PAUSE_CRUMB, :menu]] if @hunt_pause
    root = [['SN', :auth_choice]]
    case @screen
    # The hub of a signed-in player is the root itself: the crumb reads SN and
    # nothing hangs under it.
    when :auth_choice, :sn_menu then root
    when :account_register then root + [['SIGN UP', :account_register]]
    when :account_login then root + [['SIGN IN', :account_login]]
    when :account_password then root + [['SIGN IN', :account_login], ['PASSWORD', :account_password]]
    when :accounts, :account_loading then root + [['ACCOUNTS', :accounts]]
    when :account_devices then root + [['MENU', :menu], ['ACCOUNT', :account_settings], ['TRUSTED DEVICES', :account_devices]]
    # The whole hunt reads SN > PAUSE MENU > HUNT, its result screens included.
    when :map, :battle, :shop, :bonus, :run_deck_view, :encounter_result, :run_victory, :result
      root + [[PAUSE_CRUMB, :menu], ['HUNT', @screen]]
    else
      root += [menu_crumb]
      case @screen
      when :menu then root
      when :credits then root + [['CREDITS', :credits]]
      when :account_settings
        root += [['SETTINGS', :settings]] if @profile_return == :settings
        root + [['ACCOUNT', :account_settings]]
      # Settings opened from the pause of a hunt hang off that pause, and the
      # crumb above them leads straight back into it.
      when :settings then root + [['SETTINGS', :settings]]
      when :sound_settings then root + [['SETTINGS', :settings], ['AUDIO', :sound_settings]]
      when :video_settings then root + [['SETTINGS', :settings], ['VIDEO', :video_settings]]
      when :deck then root + [['DECK', :deck]]
      when :glossary then root + [['GLOSSARY', :glossary]]
      when :play then root + [['PLAY', :play]]
      when :difficulty then root + [['PLAY', :play], ['DIFFICULTY', :difficulty]]
      when :voucher_top then root + [['LEADERBOARD', :voucher_top]]
      when :online, :online_battle, :online_result then root + [['PLAY', :play], ['ONLINE', :online]]
      else root
      end
    end
  end

  def breadcrumb_navigate(destination)
    return if @account_request || @progress_request || @device_request
    # Inside a hunt the strip never leaves it: SN and MENU open the pause of the
    # hunt, where leaving, surrendering and the settings all live.
    if hunt_screen? && [:auth_choice, :menu].include?(destination)
      hunt_pause_open
      return
    end
    # From the settings, the pause menu crumb leads back into the paused hunt.
    if destination == :menu && @hunt_resume_screen
      hunt_resume_pause
      return
    end
    @hunt_resume_screen = nil if destination == @hunt_resume_screen
    if @screen == :online_battle
      @net_leaving = true
      return
    end
    if destination == :auth_choice && @account_id && @progress_loaded
      # The SN crumb is the account hub for a signed-in player, so the session
      # stays open and nothing has to be flushed first.
      switch_screen(:sn_menu)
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

  # ready_frames stretches the fully covered middle of the transition: the
  # destination screen is switched in while the cover is opaque, then the
  # cover stays opaque until the destination has actually rendered that many
  # frames, and only then does the reveal begin. A screen whose first frames
  # still load textures or open render targets therefore never flashes the
  # missing-texture checkerboard - the waiting happens behind the cover.
  def switch_screen(destination, ready_frames: 0)
    if destination == :quit && @progress_loaded && @account_id
      @progress_pending_action = :quit
      @progress_dirty = true
      return
    end
    return if destination == @screen || @transition
    # The player's own path, kept for the back button in the top-left corner:
    # walking back undoes the move instead of remembering it again.
    screen_history_remember unless @screen_back_navigating
    # A change of screen always drops the pause of a hunt; it only survives while
    # the player stays inside the settings it opened.
    @hunt_pause = nil
    @hunt_pause_click = nil
    @hunt_resume_screen = nil if @hunt_resume_screen && ![:settings, :sound_settings].include?(destination)
    # Coming back to the map closes the encounter the pawn was sent into.
    map_resolve_blood if destination == :map && @screen != :map
    if @screen == :menu && @account_focus == :email
      DR.stop_text_input
      @account_focus = nil
      @editor_field = nil
    end
    volume_edit_stop if @volume_edit
    unless @in_tick
      @drag = nil
      @return_drag = nil
      @screen = destination
      hunt_pause_arrive
      return
    end
    @drag = nil
    @return_drag = nil
    @transition = { to: destination, elapsed: 0, need: ready_frames, rendered: 0, switched: false, revealing: false, reveal_elapsed: 0 }
  end

  def advance_transition
    t = @transition
    return unless t
    t[:elapsed] += 1
    # Transitions written by hand (tests, leftovers) carry only to/elapsed:
    # they reveal on the old three-phase timing, with no readiness wait.
    t[:need] = 0 if t[:need].nil?
    t[:rendered] = 0 if t[:rendered].nil?
    if !t[:switched] && t[:elapsed] >= TRANSITION_PHASE_TICKS * 2
      if t[:to] == :quit
        DR.request_quit
      else
        @screen = t[:to]
        if @pending_location
          new_location(@pending_location)
          @pending_location = nil
        end
        hunt_pause_arrive
      end
      t[:switched] = true
      t[:rendered] = 0
    elsif t[:switched] && !t[:revealing]
      # The cover stays opaque until the destination has rendered enough
      # frames to be on screen for real; with no wait owed that is simply
      # the next tick, the old timing.
      if t[:rendered].to_i >= t[:need].to_i
        t[:revealing] = true
        t[:reveal_elapsed] = 1
        @transition = nil if t[:reveal_elapsed] >= TRANSITION_PHASE_TICKS
      end
    elsif t[:revealing]
      t[:reveal_elapsed] = (t[:reveal_elapsed] || 0) + 1
      @transition = nil if t[:reveal_elapsed] >= TRANSITION_PHASE_TICKS
    end
  end

  def transition_alpha
    return 0 unless @transition
    phase = TRANSITION_PHASE_TICKS
    if @transition[:revealing]
      reveal = @transition[:reveal_elapsed] || 0
      return [(255.0 * (phase - reveal) / phase).to_i, 0].max
    end
    elapsed = @transition[:elapsed]
    if elapsed < phase
      (255.0 * elapsed / phase).to_i
    else
      255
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

  # A card settling into a fixed slot - a lane of the table, a slot of an
  # encounter, a discard pile - nudges the whole camera for a few ticks. A
  # bite dealing its wound tokens to the hearts, a wound token settling into
  # a heart and a scale token settling into its slot nudge it the same way.
  # The hand has no fixed slot a card could settle into, so landing there
  # never shakes. The nudge is a couple of logical pixels at most, easing out with
  # a short attack, so it reads as weight rather than as an earthquake.
  CAMERA_SHAKE_TICKS = 10
  CAMERA_SHAKE_MAX_X = 1.6
  CAMERA_SHAKE_MAX_Y = 1.2

  def camera_shake
    @camera_shake_frames = CAMERA_SHAKE_TICKS
  end

  # One frame of the nudge, consumed as it is read: present_scene asks once
  # per tick, so a shake armed during the update moves that very frame.
  def camera_shake_offset
    frames = @camera_shake_frames || 0
    return [0.0, 0.0] if frames <= 0
    @camera_shake_frames = frames - 1
    elapsed = CAMERA_SHAKE_TICKS - frames
    decay = frames.to_f / CAMERA_SHAKE_TICKS
    attack = [(elapsed + 1) / 3.0, 1.0].min
    envelope = decay * attack
    [Math.sin(elapsed * 2.3) * CAMERA_SHAKE_MAX_X * envelope,
     Math.cos(elapsed * 1.9) * CAMERA_SHAKE_MAX_Y * envelope]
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
    animation_tick = background_animation_tick(Kernel.tick_count)
    background = background_frame(animation_tick)
    # Snow is painted into the moving scenery, so it needs the index of the
    # frame that is on screen and, with it, the position of the camera.
    @background_frame_index = (animation_tick / 6).to_i % SnakeNestBackgroundCamera::FRAMES
    if @background_previous_path && @background_previous_path != background
      $gtk.reset_sprite(@background_previous_path)
    end
    @background_previous_path = background
    # The scenery frames are drawn in the two documented hues only, so the tint
    # below is exactly their hue rotation.
    background_tint = hue_shift_tint
    # The camera shake moves the world - scenery, weather and scene together;
    # the stamp, the breadcrumbs and the tooltips below stay put as a HUD.
    shake_x, shake_y = camera_shake_offset
    sky = { x: shake_x, y: shake_y, w: 1280, h: 720, path: background, scale_quality_enum: 0 }
    if background_tint
      sky[:r] = background_tint[0]
      sky[:g] = background_tint[1]
      sky[:b] = background_tint[2]
    end
    @args.outputs.primitives << sky
    # Weather falls onto the scenery: above the background frames, below the
    # scene. Palette #1 snows, every other palette is veiled in fog.
    weather_from = @args.outputs.primitives.length
    render_weather(animation_tick) unless @transition
    @args.outputs.primitives[weather_from, @args.outputs.primitives.length - weather_from].each do |weather|
      next unless weather.is_a?(Hash) && weather[:x].is_a?(Numeric) && weather[:y].is_a?(Numeric)
      weather[:x] += shake_x
      weather[:y] += shake_y
    end
    @args.outputs.primitives << { x: shake_x, y: shake_y, w: 1280, h: 720, path: :nest_scene, scale_quality_enum: 0 }
    alpha = transition_alpha
    @args.outputs.primitives << sky.merge(a: alpha) if alpha > 0
    # A screen change fades the scenery, but the weather is continuous, so it is
    # composited over the fade and keeps moving through it.
    if @transition
      weather_from = @args.outputs.primitives.length
      render_weather(animation_tick)
      @args.outputs.primitives[weather_from, @args.outputs.primitives.length - weather_from].each do |weather|
        next unless weather.is_a?(Hash) && weather[:x].is_a?(Numeric) && weather[:y].is_a?(Numeric)
        weather[:x] += shake_x
        weather[:y] += shake_y
      end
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
    # Breadcrumbs are a HUD: they stay readable while the rest of the screen fades.
    if @breadcrumb_primitives
      @breadcrumb_primitives.each { |primitive| @args.outputs.primitives << primitive }
    end
    # The node tooltip of the map names what is under the cursor, so it is
    # composited after the strip instead of disappearing under it.
    if @tooltip_overlay_primitives
      @tooltip_overlay_primitives.each { |primitive| @args.outputs.primitives << primitive }
    end
    error_present
  end

  def setup
    @ready = true
    disable_engine_auto_test
    warm_card_targets
    warm_editor_targets
    @language = 'en'
    @glossary_seen = SnakeNestGlossary::GLOSSARY_STARTER.dup
    account_setup
    progress_cloud_reset
    release_setup
    # A launch always opens the SN section - the choice of SIGN UP or
    # SIGN IN under the wordmark - and the settings of the game are
    # already reachable there, before any account exists. A trusted
    # device still replaces the choice screen when its answer comes back.
    @screen = :auth_choice
    @screen_history = []
    @screen_back_navigating = false
    @difficulty = :novice
    @rank = :novice
    @master_unlocked = false
    @selected = nil
    @drag = nil
    @foils = STARTER.dup
    @immortal_voucher_indices = [0, 1, 2, 3]
    @equipped = [0, 1, 2, 3]
    @suspended_foils = []
    @master_volume = DEFAULT_VOLUMES[:master]
    @music_volume = DEFAULT_VOLUMES[:music]
    @sfx_volume = DEFAULT_VOLUMES[:effects]
    @ambient_volume = DEFAULT_VOLUMES[:ambient]
    display_setup
    @sfx_seq = 0
    # Legacy shared files are deliberately not imported into an arbitrary account.
    DR.set_window_size 1280, 720
    # Saved refresh tokens alone are not proof that this installation and
    # current network have been trusted, but the launch still opens the SN
    # choice screen at once; a trusted device replaces it when its answer
    # comes back.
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

  def save_collection
    @progress_dirty = true
  end

  LEGACY_AUDIO_DEFAULTS = [DEFAULT_VOLUMES[:music], DEFAULT_VOLUMES[:effects]].freeze

  def decode_audio_settings(raw)
    return LEGACY_AUDIO_DEFAULTS.dup unless raw && raw.start_with?('SNAKEAUDIO1|')
    fields = raw.split('|')
    return LEGACY_AUDIO_DEFAULTS.dup unless fields.length == 3 && [fields[1], fields[2]].all? { |value| value.length.between?(1, 3) && value.chars.all? { |c| c >= '0' && c <= '9' } }
    music, effects = fields[1].to_i, fields[2].to_i
    return LEGACY_AUDIO_DEFAULTS.dup unless music <= 100 && effects <= 100
    [music, effects]
  end

  def persist_audio_settings
    @progress_dirty = true
    # Volumes chosen before signing in belong to the player, not to any
    # account yet: the first sign-in lands them on the account instead of
    # being overwritten by its save (see progress_apply_loaded).
    @local_settings_pending = true unless @account_id
  end

  def change_volume(channel, amount)
    return false unless [:master, :music, :effects, :ambient].include?(channel) && amount.is_a?(Integer)
    if channel == :master
      @master_volume = [[(@master_volume || 100) + amount, 0].max, 100].min
    elsif channel == :music
      @music_volume = [[(@music_volume || 0) + amount, 0].max, 100].min
    elsif channel == :ambient
      @ambient_volume = [[(@ambient_volume || 25) + amount, 0].max, 100].min
    else
      @sfx_volume = [[(@sfx_volume || 100) + amount, 0].max, 100].min
    end
    apply_volume_gains
    persist_audio_settings
    true
  end

  # Each channel gain is its own level times the master level, pushed onto
  # whatever that channel is already playing.
  def apply_volume_gains
    return false unless @args
    audio = @args.audio
    audio[:music][:gain] = volume_gain(:music) if audio[:music] && !@music_fade
    audio[:theme][:gain] = volume_gain(:ambient) if audio[:theme]
    32.times do |index|
      track = audio["snake_sfx_#{index}".to_sym]
      track[:gain] = volume_gain(:effects) if track
    end
    true
  end

  def rect(x, y, w, h, color, alpha = 255)
    scene_primitives << { x: x, y: y, w: w, h: h, path: :solid, r: color[0], g: color[1], b: color[2], a: alpha }
  end

  def border(x, y, w, h, color, alpha = 255)
    scene_primitives << { x: x, y: y, w: w, h: h, r: color[0], g: color[1], b: color[2], a: alpha, primitive_marker: :border }
  end

  # Captions inside a dashed slot frame sit on one black plate behind the whole
  # line, never one box per glyph: separate boxes leave the outline colour
  # showing between the letters and read as gaps in the background.
  GLYPH_CELL_W = 12
  GLYPH_CELL_H = 16

  def glyph_cell_text(center_x, baseline_y, text, color = [0, 220, 220])
    value = translate(text.to_s)
    chars = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }
    return if chars.empty?
    left = (center_x - chars.length * GLYPH_CELL_W / 2.0).round
    top = (baseline_y - 21).round
    ink = chars.each_index.reject { |i| chars[i] == ' ' }
    unless ink.empty?
      plate_x = left + ink.first * GLYPH_CELL_W
      plate_w = (ink.last - ink.first + 1) * GLYPH_CELL_W
      rect(plate_x, top, plate_w, GLYPH_CELL_H, [0, 0, 0])
    end
    chars.each_with_index do |char, i|
      next if char == ' '
      src = card_glyph_position(char)
      x0 = left + i * GLYPH_CELL_W
      scene_primitives << { x: x0, y: top, w: GLYPH_CELL_W, h: GLYPH_CELL_H,
        path: 'sprites/nest/fonts/dinowyde_wip.png', source_x: src[0], source_y: 384 - src[1] - 8,
        source_w: 6, source_h: 8, r: color[0], g: color[1], b: color[2], scale_quality_enum: 0,
        semantic_text: i == 0 ? value : nil }
    end
  end

  # Each glyph uses 2×2 logical pixels, with independently positioned origins.
  # `ink_centered:` centres the visible ink (5 of the 6 game pixels of each
  # cell) instead of the cells, for the text that sits inside a button frame.
  def label(x, y, text, size = 18, color = [0, 220, 220], align = 0, ink_centered: false)
    value = translate(text.to_s).gsub('—', '-').gsub('–', '-')
    chars = editor_chars(value).map { |c| card_glyph_position(c) ? c : '?' }
    gx = x.round
    if ink_centered && align != 0 && !chars.empty?
      first = 0
      first += 1 while first < chars.length && chars[first] == ' '
      last = chars.length - 1
      last -= 1 while last > first && chars[last] == ' '
      ink_w = (last - first) * 12 + 10
      gx -= first * 12 + ink_w / 2 if align == 1
      gx -= first * 12 + ink_w if align == 2
    else
      gx -= chars.length * 6 if align == 1
      gx -= chars.length * 12 if align == 2
    end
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
end
