# Snake Nest: part 2 of module Main.
# DragonRuby compiles every class/module body with a hard ceiling of 256
# distinct symbols (method names, constants, symbol literals, ivars); mruby
# raises "too big operand" past that. Main used to be one body of 256+ symbols,
# so it is reopened here and in the other main_part files. Everything below
# still belongs to Main.
module Main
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
      path = "sprites/nest/resources_68567c3/ui/buttons/border_color/#{state}.png"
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
        path: "sprites/nest/resources_68567c3/ui/buttons/derived/button_from_#{names[group]}_chars_#{state}.png", scale_quality_enum: 0 }
    end
    sw
  end

  def button(x, y, w, h, text, enabled = true)
    hit_width = [w, ui_button_width(text, false, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    ui_button_background(x, y, w, h, text, color)
    label(x + w / 2, y + h / 2 + 13, text, 21, color, 1, ink_centered: true)
    button_hover_sfx(x, y, w, h, text, hover, enabled)
    clicked = enabled && hit?(hit_x, y, hit_width, h)
    button_click_sfx if clicked
    clicked
  end

  # Every screen used to open with a 60 px bar across the top, but it never held
  # any text: the title and subtitle arguments went unused, so the bar only ate
  # the scenery. The call sites stay, the strip is gone.
  def frame(title, subtitle)
  end

  # Text glyphs use their source pixels at 2×2; positions are logical integers.
  # Every menu carries the same way out in the same corner: the left arrow of
  # the button walks back through the screens the player actually visited, so it
  # needs no map of the menu tree and never dead-ends.
  BACK_BUTTON = { x: 24, y: 648, w: 132, h: 46 }.freeze
  # Screens a player navigates into as a menu. Battle, map, shop and bonus are
  # the hunt itself, the auth screens are the way in, and the main menu and the
  # hub of a signed-in player are the roots of the tree: none of them shows the
  # button, because there is nothing above them to walk back to.
  BACK_SCREENS = [:play, :difficulty, :settings, :sound_settings, :video_settings,
                  :account_settings, :account_devices, :accounts, :deck, :glossary,
                  :voucher_top, :run_deck_view, :credits].freeze

  def screen_back_available?
    BACK_SCREENS.include?(@screen) && @screen_history.is_a?(Array) && !@screen_history.empty?
  end

  def back_button
    return unless screen_back_available?
    screen_back if button(BACK_BUTTON[:x], BACK_BUTTON[:y], BACK_BUTTON[:w], BACK_BUTTON[:h], '< BACK')
  end

  def screen_history_remember
    @screen_history ||= []
    return if @screen_history.last == @screen
    @screen_history << @screen
    @screen_history.shift while @screen_history.length > 24
  end

  # The crumb strip follows the menu tree; this button follows the player. A
  # hunt left for its settings comes back as the pause it was left in.
  def screen_back
    return false unless screen_back_available?
    return false if @transition || @account_request || @progress_request || @device_request
    target = @screen_history.pop
    @screen_back_navigating = true
    if HUNT_SCREENS.include?(target) && @hunt_resume_screen
      hunt_resume_pause
    elsif [:account_login, :account_password, :account_register, :auth_choice].include?(target)
      account_open(target)
    else
      @hunt_resume_screen = nil if HUNT_SCREENS.include?(target)
      @hunt_pause = nil if HUNT_SCREENS.include?(target)
      switch_screen(target)
    end
    @screen_back_navigating = false
    true
  end

  # ESC is the keyboard twin of the visible ways out. Where the screen shows
  # its BACK button, ESC walks back exactly as the button does; anywhere in
  # a hunt it opens the pause the PAUSE MENU crumb opens, by way of the same
  # navigation the crumb uses. While the pause itself stands, ESC is its way
  # back out: CONTINUE HUNT from the menu, NO from the surrender question.
  # A volume edit in progress keeps ESC for itself, and a card in hand or in
  # flight is never dropped by a keypress.
  def escape_pressed
    return if @transition || @volume_edit || @drag || @return_drag
    if @hunt_pause
      if @hunt_pause == :surrender
        hunt_pause_open(:menu)
      else
        hunt_pause_close
      end
      return
    end
    if screen_back_available? && screen_back
      button_click_sfx
      return
    end
    breadcrumb_navigate(:menu) if hunt_screen? || @hunt_resume_screen
  end

  def menu_pixel_text(text, center_x, bottom_y, max_width, color = [0, 220, 220])
    ok = pixel_grid_text(:nest_menu_text, translate(text), center_x, bottom_y, max_width, color, ink_centered: true)
    label(center_x, bottom_y + 34, text, 12, color, 1, ink_centered: true) unless ok
  end

  def pixel_grid_text(target_name, text, center_x, bottom_y, max_width, color, locked: false, ink_centered: false)
    target = @args.outputs[target_name]
    target.w = LOGICAL_W
    target.h = LOGICAL_H
    target.background_color = [0, 0, 0, 0]
    return false if editor_chars(text).length * 12 > max_width
    card_pixel_text(target.primitives, text, center_x.round,
      bottom_y.round, max_width.round, 2, color, locked: locked, ink_centered: ink_centered)
  end

  def menu_nav_button(x, y, w, h, text, enabled = true)
    hit_width = [w, ui_button_width(text, false, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    ui_button_background(x, y, w, h, text, color)
    menu_pixel_text(text, x + w / 2, y + (h - 16) / 2, hit_width - 4, color)
    button_hover_sfx(x, y, w, h, text, hover, enabled)
    clicked = enabled && hit?(hit_x, y, hit_width, h)
    button_click_sfx if clicked
    clicked
  end

  # The wordmark is the animated logo of the resources drop, drawn as it comes:
  # 167x88 with its own black plate, two frames of 250 ms each. It keeps its
  # black so the mark reads over the moving scenery, and it turns with the
  # palette because both hues of the drop are in it.
  LOGO_W = 167
  LOGO_H = 88
  LOGO_FRAME_TICKS = 15 # 250 ms per frame at DragonRuby's 60 Hz
  LOGO_FRAME_FILES = ['snake_nest_logo_00', 'snake_nest_logo_01']

  # The mark is centered between the top edge of the screen and its middle:
  # (720 + 360) / 2 = 540 is the middle of the logo, so its bottom is 452.
  def menu_logo(bottom_y = 452)
    warm_logo_sprites
    frame = (Kernel.tick_count / LOGO_FRAME_TICKS).to_i % LOGO_FRAME_FILES.length
    path, tint = logo_frame_path(frame)
    return unless path
    mark = { x: 640 - LOGO_W, y: bottom_y, w: LOGO_W * 2, h: LOGO_H * 2,
             path: path, scale_quality_enum: 0 }
    if tint
      # The tint is the final colour, so the palette pass must not swap the path.
      mark[:r], mark[:g], mark[:b] = tint
      mark[:hue_locked] = true
    end
    scene_primitives << mark
  end

  # DragonRuby caches sprite lookups, a failed one too: a game that was already
  # running when the frames of the drop arrived keeps drawing the checkerboard
  # of a missing sprite. The record is dropped once, so the mark is read from
  # the disk again even without restarting the game.
  def warm_logo_sprites
    return if @logo_sprites_warm
    @logo_sprites_warm = true
    return if $gtk.nil?
    LOGO_FRAME_FILES.each do |file|
      plain = "sprites/nest/logo/#{file}.png"
      $gtk.reset_sprite(plain, log: false)
      shifted = hue_shift_asset_path(plain)
      $gtk.reset_sprite(shifted, log: false) if shifted != plain
    end
  rescue StandardError
    nil
  end

  # The pre-rotated frames are generated from the plain ones, so a frame that is
  # missing from the build falls back to the plain art with the palette tint
  # instead of leaving the missing-sprite checkerboard on the screen.
  def logo_frame_path(frame)
    @logo_frame_paths ||= {}
    file = LOGO_FRAME_FILES[frame % LOGO_FRAME_FILES.length]
    return @logo_frame_paths[file] if @logo_frame_paths.key?(file)
    plain = "sprites/nest/logo/#{file}.png"
    shifted = hue_shift_asset_path(plain)
    result = if shifted != plain && sprite_file?(shifted)
               [shifted, nil]
             elsif sprite_file?(plain)
               [plain, hue_shift_tint]
             end
    puts "[logo] #{plain} is missing from this build" if result.nil? && !$gtk.nil?
    @logo_frame_paths[file] = result
  end

  def sprite_file?(path)
    return true if $gtk.nil?
    !$gtk.stat_file(path).nil?
  rescue StandardError
    true
  end

  MENU_BUTTON_X = 520
  MENU_BUTTON_W = 240
  MENU_BUTTON_H = 46

  def menu
    # The reminder sits in the lower-left corner, so the wordmark keeps the top.
    menu_logo
    items = ['PLAY', 'GLOSSARY', 'DECK', 'SETTINGS', 'LEADERBOARD', 'CREDITS', 'EXIT']
    # A saved run puts CONTINUE on top of PLAY; nothing else moves down, and
    # without a save the list is just PLAY and the rest.
    items.unshift('CONTINUE') if @resume_screen
    with_button_group(items) do
      if @resume_screen && menu_nav_button(520, 393, 240, 46, 'CONTINUE')
        destination = @resume_screen
        @resume_screen = nil
        switch_screen(destination)
      end
      switch_screen(:play) if menu_nav_button(520, 338, 240, 46, 'PLAY')
      switch_screen(:glossary) if menu_nav_button(520, 283, 240, 46, 'GLOSSARY')
      switch_screen(:deck) if menu_nav_button(520, 228, 240, 46, 'DECK')
      switch_screen(:settings) if menu_nav_button(520, 173, 240, 46, 'SETTINGS')
      voucher_top_open if menu_nav_button(520, 118, 240, 46, 'LEADERBOARD', !!@account_token)
      switch_screen(:credits) if menu_nav_button(520, 63, 240, 46, 'CREDITS')
      switch_screen(:quit) if menu_nav_button(520, 8, 240, 46, 'EXIT')
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_menu_text, scale_quality_enum: 0 }
    profile_menu
    password_reminder
    release_banner
    players_online_label
  end

  # A signed-in player who clicks the SN crumb lands here instead of the sign-in
  # screen: play, settings, then the three profile actions, in that order. The
  # five buttons stand on one pitch and the block of them is centred on the
  # lower half of the screen, so the wordmark above never covers a button.
  SN_MENU_X = 520
  SN_MENU_W = 240
  SN_MENU_H = 46
  SN_MENU_PITCH = 55
  # The block stays centred in the lower half of the screen whatever the
  # count: adding SETTINGS grows it upward instead of pushing it down.
  def sn_menu_button_y(index, count = 5)
    bottom = 180 - (((count - 1) * SN_MENU_PITCH + SN_MENU_H) / 2)
    bottom + (count - 1 - index) * SN_MENU_PITCH
  end

  def sn_menu_screen
    menu_logo
    with_button_group(['PLAY', 'SETTINGS', 'MY PROFILE', 'SWITCH PROFILE', 'SIGN OUT']) do
      # PLAY of the hub opens the menu of the game, not a hunt.
      switch_screen(:menu) if menu_nav_button(SN_MENU_X, sn_menu_button_y(0), SN_MENU_W, SN_MENU_H, 'PLAY')
      switch_screen(:settings) if menu_nav_button(SN_MENU_X, sn_menu_button_y(1), SN_MENU_W, SN_MENU_H, 'SETTINGS')
      if menu_nav_button(SN_MENU_X, sn_menu_button_y(2), SN_MENU_W, SN_MENU_H, 'MY PROFILE')
        @profile_return = :menu
        account_open(:account_settings)
      end
      if menu_nav_button(SN_MENU_X, sn_menu_button_y(3), SN_MENU_W, SN_MENU_H, 'SWITCH PROFILE')
        @progress_pending_action = :switch_account
        @progress_dirty = true
      end
      # Signing out ends the session, so it sits beside the profile actions.
      if menu_nav_button(SN_MENU_X, sn_menu_button_y(4), SN_MENU_W, SN_MENU_H, 'SIGN OUT')
        @progress_pending_action = :sign_out
        @progress_dirty = true
      end
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_menu_text, scale_quality_enum: 0 }
  end

  # The credits screen of the resources drop (credits/lines.txt): the jam line
  # on top, an empty row under it, then the drop's four static lines in a
  # centred column. The sign in the drop only marks where a line is centred
  # on — the role ends at the middle of the screen and the name, which carries
  # the link, begins there. The last line has no link: the player. The whole
  # list — headline, gap and four lines — is centred on the screen.
  CREDITS_CENTER_X = 640
  CREDITS_GAP = 12
  CREDITS_PITCH = 56
  CREDITS_TOP_Y = 492
  CREDITS_HEADLINE = 'Made for Pixel Game Jam 2026'
  CREDITS_LINES = [
    ['Sound Designer', 'Amon-she', 'https://amon-she.itch.io/'],
    ['Game Designer', 'spudiiman', 'https://spudiiman.itch.io/'],
    ['Artist, Programmer', 'Zev Wax', 'https://zevwax.itch.io/'],
    ['Player', 'You', nil]
  ].freeze

  def credits_screen
    headline = translate(CREDITS_HEADLINE)
    headline_w = editor_chars(headline).length * 12
    credits_part(headline, CREDITS_CENTER_X, CREDITS_TOP_Y, headline_w, [0, 145, 145])
    # One empty pitch under the headline, then the four lines of the drop.
    CREDITS_LINES.each_with_index do |(role, name, url), index|
      bottom_y = CREDITS_TOP_Y - (index + 2) * CREDITS_PITCH
      credit_line(role, name, url, bottom_y)
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_menu_text, scale_quality_enum: 0 }
  end

  # One credits line: the role right-aligned to the centre, the linked name
  # left-aligned from it. Glyph cells are 12x16, so a part of n cells is 12n
  # wide and its centre is half a width from the anchor.
  def credit_line(role, name, url, bottom_y)
    role_text = translate(role)
    name_text = translate(name)
    role_w = editor_chars(role_text).length * 12
    name_w = editor_chars(name_text).length * 12
    credits_part(role_text, CREDITS_CENTER_X - CREDITS_GAP - role_w / 2, bottom_y, role_w, [0, 145, 145])
    color = [0, 145, 145]
    if url
      link_x = CREDITS_CENTER_X + CREDITS_GAP
      hover = @args.inputs.mouse.x >= link_x && @args.inputs.mouse.x < link_x + name_w &&
              @args.inputs.mouse.y >= bottom_y && @args.inputs.mouse.y < bottom_y + 16
      color = [0, 255, 255] if hover
      button_hover_sfx(link_x, bottom_y, name_w, 16, name, hover, true)
      if hit?(link_x, bottom_y, name_w, 16)
        button_click_sfx
        $gtk.openurl(url) if $gtk
      end
    end
    credits_part(name_text, CREDITS_CENTER_X + CREDITS_GAP + name_w / 2, bottom_y, name_w, color)
  end

  def credits_part(text, center_x, bottom_y, width, color)
    ok = pixel_grid_text(:nest_menu_text, text, center_x, bottom_y, width, color)
    label(center_x, bottom_y + 34, text, 12, color, 1, ink_centered: true) unless ok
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

  # The screens of a hunt. Anywhere in one of them the strip reads
  # SN > MENU > HUNT, and SN or MENU opens the pause of the hunt itself instead
  # of leaving it. The result screens belong to the hunt as well, so they keep
  # the same path, but there is nothing left to pause on them.
  HUNT_SCREENS = [:map, :battle, :shop, :bonus, :run_deck_view, :encounter_result].freeze

  def hunt_screen?
    HUNT_SCREENS.include?(@screen)
  end

  def hunt_pause_open(state = :menu)
    return unless hunt_screen?
    @hunt_pause = state
  end

  def hunt_pause_close
    @hunt_pause = nil
    @hunt_pause_click = nil
  end

  # The pause is a screen of its own: a black field with the panel on it. The
  # hunt's frame is not drawn under it at all - a dimmed map or board behind the
  # buttons only made the text harder to read.
  HUNT_PAUSE_X = 440
  HUNT_PAUSE_W = 400
  HUNT_PAUSE_H = 55
  # The frame of a menu button is ten art pixels tall and sits centred in the
  # taller hit box, and the letters of a label hang 21 pixels under its y. The
  # list is laid out on what a player sees, so the same gap of 25 pixels stands
  # between the three buttons and between the last of them and the level.
  HUNT_PAUSE_FRAME_H = (10 * PIXEL_Y).to_i
  HUNT_PAUSE_GAP = 25
  HUNT_PAUSE_LABEL_H = 16
  # The list is one block - three buttons and the level of the hunt - and its
  # centre is the middle of the segment from the centre of the screen to the
  # centre of its bottom edge: LOGICAL_H / 4 from the bottom.
  HUNT_PAUSE_BLOCK = 3 * HUNT_PAUSE_FRAME_H + 3 * HUNT_PAUSE_GAP + HUNT_PAUSE_LABEL_H
  HUNT_PAUSE_TOP = LOGICAL_H / 4 + (HUNT_PAUSE_BLOCK / 2.0).round
  HUNT_PAUSE_Y = [0, 1, 2].map do |i|
    HUNT_PAUSE_TOP - (i + 1) * HUNT_PAUSE_FRAME_H - i * HUNT_PAUSE_GAP - (HUNT_PAUSE_H - HUNT_PAUSE_FRAME_H) / 2
  end
  HUNT_PAUSE_DIFFICULTY_Y = HUNT_PAUSE_TOP - 3 * HUNT_PAUSE_FRAME_H - 3 * HUNT_PAUSE_GAP - HUNT_PAUSE_LABEL_H + 21

  def hunt_pause_overlay
    rect(0, 0, LOGICAL_W, LOGICAL_H, [0, 0, 0], 255)
    @hunt_pause == :surrender ? hunt_surrender_panel : hunt_pause_panel
    # The captions of the panel live in the shared menu-text target, exactly as
    # they do in the main menu, and come in over the dim.
    scene_primitives << { x: 0, y: 0, w: LOGICAL_W, h: LOGICAL_H, path: :nest_menu_text, scale_quality_enum: 0 }
  end

  def hunt_pause_panel
    # The fire stands in the middle of the screen. It has no title over it: the
    # flames say the hunt is only suspended, and the buttons say what to do.
    campfire(LOGICAL_W / 2 - SnakeNestCampfire::CAMPFIRE_ART_W * PIXEL_X / 2,
             LOGICAL_H / 2 - SnakeNestCampfire::CAMPFIRE_VISUAL_MIDDLE)
    with_button_group(['CONTINUE HUNT', 'SETTINGS', 'SURRENDER']) do
      # The hit boxes are taller than the pitch now, so the click is read for
      # all three buttons first and only the first one it belongs to acts.
      continue_hunt = menu_nav_button(HUNT_PAUSE_X, HUNT_PAUSE_Y[0], HUNT_PAUSE_W, HUNT_PAUSE_H, 'CONTINUE HUNT')
      settings = menu_nav_button(HUNT_PAUSE_X, HUNT_PAUSE_Y[1], HUNT_PAUSE_W, HUNT_PAUSE_H, 'SETTINGS')
      surrender = menu_nav_button(HUNT_PAUSE_X, HUNT_PAUSE_Y[2], HUNT_PAUSE_W, HUNT_PAUSE_H, 'SURRENDER')
      if continue_hunt
        hunt_pause_close
      elsif settings
        destination = @screen
        hunt_pause_close
        # The settings are the settings of the main menu; a crumb and a BACK
        # button lead from them straight back into the suspended hunt.
        @hunt_resume_screen = destination
        @resume_screen = destination
        switch_screen(:settings)
      elsif surrender
        hunt_pause_open(:surrender)
      end
    end
    # The level of the hunt is a footnote, not a title: it sits on the bottom
    # edge of the screen, clear of the buttons and the fire.
    label(640, HUNT_PAUSE_DIFFICULTY_Y, "#{translate('DIFFICULTY')}: #{difficulty_title(@run_difficulty || @difficulty)}", 13, [0, 190, 190], 1)
  end

  def hunt_surrender_panel
    menu_pixel_text('SURRENDER THE HUNT?', 640, 560, 700, [0, 255, 255])
    if tutorial_difficulty?
      label(640, 500, 'The tutorial ends here.', 13, [0, 190, 190], 1)
      label(640, 475, 'No vouchers are lost.', 13, [0, 190, 190], 1)
    else
      label(640, 500, 'The hunt ends here, exactly as if you had lost', 13, [0, 190, 190], 1)
      label(640, 475, 'the fight: the vouchers you staked are lost.', 13, [0, 190, 190], 1)
    end
    with_button_group(['YES', 'NO']) do
      if menu_nav_button(500, 340, 280, HUNT_PAUSE_H, 'YES')
        hunt_pause_close
        lost_battle
      end
      hunt_pause_open(:menu) if menu_nav_button(500, 270, 280, HUNT_PAUSE_H, 'NO')
    end
  end

  SETTINGS_BUTTONS = ['AUDIO', 'VIDEO', 'ACCOUNT'].freeze
  SETTINGS_BUTTON_Y = [430, 345, 260].freeze

  def settings_menu
    frame('SETTINGS', 'AUDIO, VIDEO AND ACCOUNT')
    with_button_group(SETTINGS_BUTTONS) do
      switch_screen(:sound_settings) if button(440, SETTINGS_BUTTON_Y[0], 400, 55, 'AUDIO')
      switch_screen(:video_settings) if button(440, SETTINGS_BUTTON_Y[1], 400, 55, 'VIDEO')
      if button(440, SETTINGS_BUTTON_Y[2], 400, 55, 'ACCOUNT')
        @profile_return = :settings
        account_open(:account_settings)
      end
    end
    set_language(@language == 'ru' ? 'en' : 'ru') if button(1080, 600, 160, 45, @language == 'ru' ? 'ENGLISH' : 'РУССКИЙ')
  end

  # VIDEO is two segmented controls and nothing else: four equal segments
  # that share their edges, the chosen one lit, a caption over each. The
  # window mode stands uppermost; under it, the speed of the animations.
  VIDEO_CONTROL_LABEL = 'Video'
  ANIMATION_CONTROL_LABEL = 'Animation speed'
  VIDEO_SEGMENT_PADDING = 12

  # One glyph cell is 12x16, so a segment is as wide as its longest option plus
  # a margin on each side: the text never touches the frame it belongs to.
  def video_segment_width
    widest = SnakeNestDisplay::VIDEO_MODES.map do |mode|
      editor_chars(translate(SnakeNestDisplay::VIDEO_MODE_LABELS[mode])).length
    end.max
    (widest * 12) + (2 * VIDEO_SEGMENT_PADDING)
  end

  def video_segment_height
    10 * PIXEL_Y
  end

  def video_control_x
    (Main::LOGICAL_W - video_segment_width) / 2
  end

  # The two controls stack as one block in the middle of the screen, so
  # neither moves when the other is picked: the animation speed under the
  # video mode, a caption over each and a gap between the blocks.
  def video_control_bottom
    (Main::LOGICAL_H - (2 * 4 * video_segment_height + 48 + 26)) / 2 + 4 * video_segment_height + 48
  end

  def animation_control_bottom
    video_control_bottom - 48 - (4 * video_segment_height)
  end

  def video_segment_y(index)
    video_control_bottom + (SnakeNestDisplay::VIDEO_MODES.length - 1 - index) * video_segment_height
  end

  def animation_segment_y(index)
    animation_control_bottom + (SnakeNestDisplay::ANIMATION_SPEEDS.length - 1 - index) * video_segment_height
  end

  def animation_speed_label(speed)
    speed == 1.0 ? '1' : speed.to_s
  end

  def video_settings_screen
    frame('VIDEO', '')
    labels = SnakeNestDisplay::VIDEO_MODES.map { |mode| SnakeNestDisplay::VIDEO_MODE_LABELS[mode] }
    with_button_group(labels, [], video_segment_width) do
      SnakeNestDisplay::VIDEO_MODES.each_with_index do |mode, index|
        clicked = video_segment(video_control_x, video_segment_y(index),
                                SnakeNestDisplay::VIDEO_MODE_LABELS[mode], video_mode == mode)
        apply_video_mode(mode) if clicked && video_mode != mode
      end
    end
    label(video_control_x + (video_segment_width / 2.0),
          video_control_bottom + (SnakeNestDisplay::VIDEO_MODES.length * video_segment_height) + 26,
          VIDEO_CONTROL_LABEL, 13, [0, 190, 190], 1)
    speed_labels = SnakeNestDisplay::ANIMATION_SPEEDS.map { |speed| animation_speed_label(speed) }
    with_button_group(speed_labels, [], video_segment_width) do
      SnakeNestDisplay::ANIMATION_SPEEDS.each_with_index do |speed, index|
        clicked = video_segment(video_control_x, animation_segment_y(index), speed_labels[index], animation_speed == speed)
        set_animation_speed(speed) if clicked && animation_speed != speed
      end
    end
    label(video_control_x + (video_segment_width / 2.0),
          animation_control_bottom + (SnakeNestDisplay::ANIMATION_SPEEDS.length * video_segment_height) + 26,
          ANIMATION_CONTROL_LABEL, 13, [0, 190, 190], 1)
  end

  # One segment: the chosen one carries the lit frame and the bright text, a
  # segment under the cursor answers with bright text alone.
  def video_segment(x, y, text, chosen)
    w = video_segment_width
    h = video_segment_height
    hover = @args.inputs.mouse.x >= x && @args.inputs.mouse.x < x + w &&
            @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    frame_colour = chosen || hover ? [0, 255, 255] : [0, 145, 145]
    text_colour = chosen || hover ? [0, 255, 255] : [0, 145, 145]
    ui_button_background(x, y, w, h, text, frame_colour)
    label(x + (w / 2.0), y + ((h - 16) / 2.0) + 21, text, 12, text_colour, 1)
    hover && @click && !chosen
  end

  # A hunt that opened the settings comes back with its pause standing: the
  # settings are always one crumb away from the hunt they belong to.
  def hunt_resume_pause
    destination = @hunt_resume_screen
    return unless destination
    @hunt_resume_screen = nil
    @resume_screen = nil
    @hunt_pause_on_arrival = true
    switch_screen(destination)
  end

  def hunt_pause_arrive
    return unless @hunt_pause_on_arrival
    @hunt_pause_on_arrival = nil
    @hunt_pause = :menu if hunt_screen?
  end

  def sound_settings_screen
    frame('AUDIO', 'MASTER, MUSIC, SOUND EFFECTS AND AMBIENT')
    volume_edit_update
    volume_mixer_columns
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
    label(640, 180, 'Select at least one voucher for the hunt deck.', 12, [0, 150, 150], 1) if @equipped.empty?
    if release_outdated?
      label(640, 292, 'UPDATE REQUIRED FOR ONLINE', 10, [0, 180, 180], 1)
    elsif !@release_latest
      label(640, 292, 'CHECKING FOR UPDATES...', 10, [0, 180, 180], 1) unless @release_error
    end
  end

  # Every player, human or computer, fights with the same nine hearts on every
  # difficulty; the level only changes the opponent behind the table. TUTORIAL
  # is not a duel at all but the one scripted lesson, and EXPERT stays locked
  # until the player is a Senior.
  DIFFICULTY_ORDER = [:tutorial, :novice, :senior, :expert].freeze
  DIFFICULTIES = {
    tutorial: { player_hp: 9, enemy_hp: 3 }, novice: { player_hp: 9, enemy_hp: 9 },
    senior: { player_hp: 9, enemy_hp: 9 }, expert: { player_hp: 9, enemy_hp: 9 }
  }
  # Saves written before the four levels were renamed keep their old keys.
  DIFFICULTY_ALIASES = { easy: :tutorial, basics: :tutorial, normal: :novice, hard: :senior, master: :expert }.freeze

  def difficulty_key(level)
    level = DIFFICULTY_ALIASES[level] || level
    DIFFICULTIES.key?(level) ? level : :novice
  end

  def difficulty_rules(level = @run_difficulty)
    DIFFICULTIES[difficulty_key(level)]
  end

  def difficulty_title(level)
    translate(difficulty_key(level).to_s.upcase)
  end

  def difficulty_locked?(level)
    difficulty_key(level) == :expert && !expert_difficulty_unlocked?
  end

  # The four levels stand in the same vertical list as every other menu, on the
  # 60 px buttons of the PLAY screen this one is opened from, the lowest level at
  # the bottom of the list.
  DIFFICULTY_BUTTON_X = 470
  DIFFICULTY_BUTTON_W = 340
  DIFFICULTY_BUTTON_H = 60
  DIFFICULTY_BUTTON_Y = [520, 440, 360, 280]

  # A press on a level starts the hunt with it at once: nothing is selected and
  # nothing is confirmed afterwards. The lowest level stands at the bottom.
  def difficulty_screen
    frame('DIFFICULTY', 'CHOOSE YOUR CHALLENGE')
    levels = DIFFICULTY_ORDER.reverse
    labels = levels.map { |level| difficulty_title(level) }
    ready = !@equipped.empty?
    with_button_group(labels) do
      levels.each_with_index do |level, index|
        open = button(DIFFICULTY_BUTTON_X, DIFFICULTY_BUTTON_Y[index], DIFFICULTY_BUTTON_W, DIFFICULTY_BUTTON_H,
                      labels[index], ready && !difficulty_locked?(level))
        next unless open
        @difficulty = level
        start_run
        break
      end
    end
    # The locked level explains itself only to a player who rests on it.
    if difficulty_locked?(:expert) &&
       point_in?(@args.inputs.mouse, DIFFICULTY_BUTTON_X, DIFFICULTY_BUTTON_Y[0], DIFFICULTY_BUTTON_W, DIFFICULTY_BUTTON_H)
      difficulty_expert_tooltip
    end
  end

  # The plate over the locked EXPERT button: what the level asks before it
  # opens, in the words of the difficulty screen itself.
  def difficulty_expert_tooltip
    text = translate('Expert difficulty becomes available after completing the game on Senior difficulty.')
    lines = wrap_text(text, Main::GLYPH_CELL_H, 500)
    height = lines.length * 20 + 12
    x = 640 - 260
    y = DIFFICULTY_BUTTON_Y[0] + DIFFICULTY_BUTTON_H + 12
    rect(x, y, 520, height, [0, 8, 8])
    border(x, y, 520, height, [0, 160, 160])
    lines.each_with_index do |line, i|
      glyph_cell_text(640, y + 11 + (lines.length - 1 - i) * 20, line, [0, 220, 220])
    end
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
    @net_opponent_rank = nil
    @net_rank_award = nil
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

  # The banner of the search hangs off the top border of the screen and is
  # centred across it, so it reads as a bar of the window and not as a plate of
  # whichever screen happens to be under it. Its own width is what centres it.
  def online_search_panel
    width = 440
    height = 45
    x = (LOGICAL_W - width) / 2
    y = LOGICAL_H - height
    rect(x, y, width, height, [0, 15, 15])
    border(x, y, width, height, [0, 180, 180])
    text = @net_leaving ? 'CANCELLING...' : 'SEARCHING FOR A DUEL'
    label(x + 10, y + 29, text, 8, [0, 220, 220])
    if !@net_leaving && hit?(x + 360, y, 80, height)
      @net_leaving = true
    end
    label(x + 400, y + 29, 'CANCEL', 9, [0, 220, 220], 1) unless @net_leaving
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

  def play_sound(name, gain_factor = 1.0, pitch = nil)
    return unless @args
    @sfx_seq = ((@sfx_seq || 0) + 1) % 32
    sound = { input: "sounds/sfx/#{name}.#{sound_file_extension(name)}", gain: volume_gain(:effects) * gain_factor }
    sound[:pitch] = pitch if pitch
    @args.audio["snake_sfx_#{@sfx_seq}".to_sym] = sound
  end

  def sound_file_extension(name)
    %w[sfx_scale_token_is_burning button_hover_variation_1 button_hover_variation_2 button_on_click letter_sound].include?(name) ? 'mp3' : 'wav'
  end

  # The buttons of the drop speak: stepping onto a fresh button plays one of
  # its two hover voices, pressing one clicks. The voice is tracked by the
  # button's own place and words, so sliding along a row sounds each stop
  # once and resting on a button stays quiet.
  def button_hover_sfx(x, y, w, h, text, hovered, enabled)
    return unless enabled && hovered
    key = [x, y, w, h, text]
    return if @button_hover_key == key
    @button_hover_key = key
    play_sound(rand(2) == 0 ? 'button_hover_variation_1' : 'button_hover_variation_2')
  end

  def button_click_sfx
    play_sound('button_on_click')
  end

  # A tooltip announces itself once, wherever it comes from: the plate of a
  # card, a voucher, a glossary entry or a map node. Only a new tooltip plays,
  # so travelling along one tooltip stays quiet.
  def tooltip_appearance_key
    return nil if @transition
    if @screen == :map && @map_tooltip_key
      "map:#{@map_tooltip_key}"
    elsif @tooltip && !@drag && !@hacker_notice_open
      "tip:#{@tooltip[:key] || @tooltip[:id]}"
    end
  end

  def tooltip_appearance_sound
    key = tooltip_appearance_key
    play_sound('tooltip_appeared') if key && key != @tooltip_sound_key
    @tooltip_sound_key = key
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

  # Every face-down card wears its deck's back: the main deck's own design
  # everywhere a main-deck card lies hidden, and the side deck's special
  # snake-head back for the side piles, their drags and their flights.
  CARD_BACK_PATH = 'sprites/nest/resources_1824755/card/main_deck_back.png'
  SIDE_DECK_BACK_PATH = 'sprites/nest/resources_1824755/card/side_deck_back.png'

  # The top card of a pile reacts to the pointer exactly like a card in the hand:
  # it lifts out of the stack and leans towards the cursor, then settles back.
  def pile_hover(key, x, y, w, h)
    @pile_hovers ||= {}
    mouse = @args.inputs.mouse
    hovered = !@drag && !@transition && point_in?(mouse, x, y, w, h)
    value = @pile_hovers[key] || 0.0
    value += ((hovered ? 1.0 : 0.0) - value) * 0.22
    value = 0.0 if value < 0.01 && !hovered
    @pile_hovers[key] = value
    [value, mouse]
  end

  def pile_key(x, y, enemy = false)
    "pile:#{@screen}:#{enemy ? 'enemy' : 'player'}:#{x}:#{y}"
  end

  def card_back(x, y, w, h, enemy = false, hover_key = nil, alpha = 1.0, path: nil)
    back_path = path || CARD_BACK_PATH
    value, mouse = hover_key ? pile_hover(hover_key, x, y, w, h) : [0.0, nil]
    if value < 0.01
      back = { x: x + (enemy ? 2 : 0), y: y + (enemy ? 6 : 0), w: CARD_W, h: CARD_H, angle: enemy ? 180 : 0, path: back_path, scale_quality_enum: 0 }
      back[:a] = (alpha * 255).round if alpha < 1.0
      scene_primitives << back
      return
    end
    dx = mouse.x >= x && mouse.x < x + w ? (mouse.x - (x + w / 2.0)) / (w / 2.0) : 0.0
    dy = mouse.y >= y && mouse.y < y + h ? (mouse.y - (y + h / 2.0)) / (h / 2.0) : 0.0
    previous = @render_enemy_card
    @render_enemy_card = enemy
    draw_card_perspective(back_path, x + (enemy ? 2 : 0), y + (enemy ? 6 : 0) + (6 * value).round,
                          w, h, dx * value, dy * value, [255, 255, 255])
    @render_enemy_card = previous
  end

  def pile(x, y, title, count, top_id = nil, top_foil = false, enemy = false, top_entry = nil, alpha = 1.0)
    # Pile positions and card dimensions follow the battle layout spreadsheet.
    if top_id && CARDS[top_id]
      if enemy
        enemy_card(x, y, top_id, top_foil, false, CARD_W, CARD_H, nil, false, top_entry)
      else
        card(x, y, top_id, top_foil, false, CARD_W, CARD_H, nil, true, top_entry)
      end
    elsif count && count > 0
      # Only the top card of the pile answers the pointer, and the opponent's
      # deck answers it too, so both decks read the same way.
      card_back(x, y, CARD_W, CARD_H, enemy, pile_key(x, y, enemy), alpha)
    end
  end

  def hand_card_x(index, count)
    # Cards that are still flying in already own their final slot: the hand is
    # laid out once for the whole deal instead of re-flowing after each landing.
    if @screen == :battle && @hand && count == @hand.length
      pending = @animation && @animation[:type] == :draw ? 1 : 0
      (@animation_queue || []).each { |step| pending += 1 if step[:type] == :draw }
      count += pending
    end
    available = HAND_RIGHT - HAND_LEFT - CARD_W
    spacing = count > 1 ? [available.to_f / (count - 1), CARD_W].min : 0
    (HAND_LEFT + index * spacing).round
  end

  def battle_table(enemy_hp, player_hp, enemy_energy, player_energy, enemy_hand_count, enemy_deck_count, enemy_discard_id, player_deck_count, player_discard_id, player_discard_foil = false, enemy_name = nil, enemy_rubies = nil, player_rubies = nil, enemy_max_hp = 9, player_max_hp = 9, player_discard_entry = nil)
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: SnakeNestBlood::SPRITE, scale_quality_enum: 0 }
    # The blood is part of the table surface: it stains the art itself, so it is
    # drawn straight after it and under the boxes, the tokens and every card.
    update_blood
    render_blood
    # The drop boxes belong to the table surface: on top of the table art, and
    # under every slot marker, pile and card this screen draws afterwards, so
    # nothing of the table or a card is ever crossed by a dash.
    render_battle_drop_boxes
    pile(ENEMY_DISCARD_X, ENEMY_HAND_Y, 'DISCARD', enemy_discard_id ? 1 : 0, enemy_discard_id, false, true)
    pile(ENEMY_MAIN_X, ENEMY_HAND_Y, 'DECK', visible_main_deck_count(enemy_deck_count, @screen == :online_battle, true), nil, false, true)
    card_back(ENEMY_SIDE_X, ENEMY_HAND_Y, CARD_W, CARD_H, true, pile_key(ENEMY_SIDE_X, ENEMY_HAND_Y, true), 1.0, path: SIDE_DECK_BACK_PATH)
    n = enemy_hand_count || 0
    n.times { |i| card_back(enemy_hand_card_x(i, n), ENEMY_HAND_Y, CARD_W, CARD_H, true) }
    pile(LEFT_PILE_X, PLAYER_HAND_Y, 'DECK', visible_main_deck_count(player_deck_count, @screen == :online_battle))
    # The side deck wears its special back like every pile its own, and the
    # top card is gone from the pile while it is dragged or flying back.
    card_back(SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H, false, pile_key(SIDE_PILE_X, PLAYER_HAND_Y, false), 1.0, path: SIDE_DECK_BACK_PATH) unless drag_origin?(:offline_side_deck, 0) || drag_origin?(:online_side_deck, 0)
    pile(RIGHT_PILE_X, PLAYER_HAND_Y, 'DISCARD', player_discard_id ? 1 : 0, player_discard_id, player_discard_foil, false, player_discard_entry)
    battle_blueprint_captions(enemy_name, enemy_rubies, player_rubies)
    battle_blueprint_tokens(enemy_hp, player_hp, enemy_energy, player_energy, enemy_max_hp, player_max_hp)
    # The plate of every tooltip of the table: it is part of the table, so it is
    # drawn here, under the content a hover fills it with.
    battle_tooltip_box
  end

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
  def reserve_drag_render_slot?(kind, index, fixed_target = nil)
    return false unless drag_origin?(kind, index)
    d = @drag || @return_drag
    # A board lane draws into its own named target (player_lane_N), never into
    # the shared counter sequence the hand, decks and vouchers draw into.
    # Reserving a counter slot for a dragged board card shifted every card
    # after it by one target for the whole drag and return, so the hand
    # flashed its neighbours' faces for a frame when the card landed back
    # in its lane. A lane keeps its own name instead, and the counter never
    # moves. Online passes the symbol itself: its index is the logical lane,
    # the name is the visual one.
    if fixed_target || kind == :offline_board || kind == :online_board
      d[:render_index] = fixed_target || :"player_lane_#{index}"
      return true
    end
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
    elsif d[:kind] == :twins_result
      @twins_result
    end
    if [:offline_side_deck, :online_side_deck].include?(d[:kind])
      card_back(x, y, d[:w], d[:h], false, nil, 1.0, path: SIDE_DECK_BACK_PATH)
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
    unless moved
      # A plain press on the deck pile opens the whole main deck - except in
      # the draw of the turn, where the press belongs to taking the card.
      if d[:kind] == :offline_main_deck && @screen == :battle && !phase_draw_choice? && @draw && !@draw.empty?
        @deck_view_source = :main
        switch_screen(:run_deck_view)
        return true
      end
      return
    end
    case d[:kind]
    when :offline_main_deck, :offline_side_deck, :online_main_deck, :online_side_deck
      return false unless point_in?(up, HAND_LEFT, PLAYER_HAND_Y, HAND_RIGHT - HAND_LEFT, CARD_H)
      side = d[:kind] == :offline_side_deck || d[:kind] == :online_side_deck
      if @screen == :battle && !battle_busy? && (d[:kind] == :offline_main_deck || d[:kind] == :offline_side_deck)
        # The card the turn draws is the card that was let go: it keeps flying
        # from under the cursor into the slot the hand has already made for it,
        # and the turn itself starts when it lands.
        result = begin_hand_drop(side ? :side : :main, [up.x - d[:dx].to_i, up.y - d[:dy].to_i])
        @phase_draw_choice = false if result
        tutorial_after_draw if @tutorial && result && @tutorial_step == :play
        return !!result
      elsif @screen == :online_battle && @net_view && @net_view['status'] == 'playing' && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving && (d[:kind] == :online_main_deck || d[:kind] == :online_side_deck)
        return false if !side && (@net_view['me']['deck'] || []).empty?
        online_send(side ? 'end_side' : 'end_main')
        @phase_draw_choice = false
        return true
      end
      return false
    when :bonus_pool, :bonus_slot, :twins_result
      return !!bonus_drop_card(d, up)
    when :bonus_choice
      # A card of the choice is taken by letting go over the main deck at
      # the foot of the screen - the deck zone the choice stands over.
      return false unless point_in?(up, HAND_LEFT, PLAYER_HAND_Y, HAND_RIGHT - HAND_LEFT, CARD_H)
      return !!choose_bonus_card(d[:index])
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
        if d[:kind] == :offline_hand && @screen == :battle && !battle_busy? && card_id(@hand[d[:index]]) == d[:id] &&
           (!@tutorial || @tutorial_step == :discard || @tutorial_step == :free)
          return false if sigil_count(@hand[d[:index]], 'BALLAST') > 0
          entry = @hand.delete_at(d[:index])
          # The pile takes the card when it lands, not on the tick it was let go.
          start_card_flight(entry, [up.x - d[:dx].to_i, up.y - d[:dy].to_i],
                            [RIGHT_PILE_X, PLAYER_HAND_Y], CARD_W, CARD_H, [:discard, :player, entry])
          discard_hand_plates(entry).times { @animation_queue << { type: :plate, duration: 30 } }
          play_card_sound
          tutorial_after_discard(entry) if @tutorial && @tutorial_step == :discard
          return true
        elsif d[:kind] == :offline_board && @screen == :battle && !battle_busy? && @player[d[:index]] && @player[d[:index]][:id] == d[:id]
          u = @player[d[:index]]
          return false if sigil_count(u, 'BALLAST') > 0
          @player[d[:index]] = nil
          # The card carries on from under the cursor into the pile, and the die
          # that showed its health is thrown off the screen: neither of them
          # jumps back to the slot the card came from.
          start_card_exit(u, d[:index], false, false, [up.x - d[:dx].to_i, up.y - d[:dy].to_i])
          DISCARD_BOARD_PLATES.times { @animation_queue << { type: :plate, duration: 30 } }
          play_card_sound
          return true
        elsif @screen == :online_battle && @net_view && @net_view['turn'] == @net_view['player'] && !online_animating? && !@net_history_due && !@net_request && !@net_leaving
          if d[:kind] == :online_hand && @net_view['me']['hand'][d[:index]] == d[:id]
            # The journal paints the card leaving the hand; it leaves from the
            # point the player let go of, not from the slot of the hand.
            @net_drop_from = [up.x - d[:dx].to_i, up.y - d[:dy].to_i]
            online_send('discard_hand', nil, d[:index])
            return true
          elsif d[:kind] == :online_board && @net_view['me']['board'][d[:index]] && @net_view['me']['board'][d[:index]]['id'] == d[:id]
            return false if d[:id] == 'hacker'
            @net_drop_from = [up.x - d[:dx].to_i, up.y - d[:dy].to_i]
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
        if d[:kind] == :offline_hand && @screen == :battle && !battle_busy? && !@player[i] && card_id(@hand[d[:index]]) == d[:id] &&
           (!@tutorial || @tutorial_step == :table || @tutorial_step == :free)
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
    resource_render_tooltip(@tooltip)
  end

  # The server view says nothing about wounds, so a duel keeps the blots of a
  # lane on the side of its own client and hands them back to the card by name.
  def net_remember_wounds(side, lane, victim, damage)
    key = "#{side}:#{lane}:#{victim['id']}"
    @net_wound_marks ||= {}
    @net_wound_marks[key] = ((@net_wound_marks[key] || []) + card_new_wounds(damage)).last(CARD_WOUND_LIMIT)
    @net_wound_marks[key]
  end

  def net_attach_wounds(side, board)
    return unless @net_wound_marks
    (board || []).each_with_index do |unit, lane|
      next unless unit.is_a?(Hash)
      marks = @net_wound_marks["#{side}:#{lane}:#{unit['id']}"]
      unit[:wounds] = marks if marks.is_a?(Array) && !marks.empty?
    end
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
        from = discard_owner == :me ? @net_drop_from : nil
        @net_drop_from = nil
        @net_steps << { type: :discard, owner: discard_owner, lane: removed_lane, hand_index: index, id: id, unit: removed_lane ? copy_online_value(before[side]['board'][removed_lane]) : nil, duration: 24, from: from }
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
    update_board_exits
    @hp_pulse -= 1 if @hp_pulse && @hp_pulse > 0
    @net_events ||= []
    @net_steps ||= []
    @net_wounds ||= []
    if !@net_animation && @net_steps.empty? && !@net_events.empty?
      prepare_online_event(@net_events.shift)
    end
    # Online the list of phases owns the queue too: a step never reveals or
    # moves a card before the highlight has landed on the phase it belongs to.
    return if phase_beat_running?
    if !@net_animation && !@net_steps.empty?
      @net_animation = @net_steps.shift
      @net_animation[:elapsed] = 0
      mark_skipped_burn!(@net_animation, true)
      step = @net_animation
      if step[:type] == :discard
        side = step[:owner].to_s
        if step[:lane]
          leaving = @net_visual[side]['board'][step[:lane]]
          start_die_exit(leaving, online_lane(@net_visual, step[:lane]), step[:owner] == :enemy, step[:from]) if leaving
          @net_visual[side]['board'][step[:lane]] = nil
        elsif step[:owner] == :me && step[:hand_index]
          @net_visual['me']['hand'].delete_at(step[:hand_index])
        elsif step[:owner] == :enemy
          @net_visual['enemy']['hand_count'] -= 1
        end
      elsif step[:type] == :place
        glossary_online_reveal(step)
        plate_energy = @net_visual[step[:owner].to_s]['energy'].to_i
        spent = plate_energy - step[:energy].to_i
        if spent > 0
          start_scale_flight({ cost: spent, energy: plate_energy, lane: online_lane(@net_visual, step[:lane]) },
                             step[:owner] == :enemy)
        end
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
    step[:duration] = SnakeNestBattlePhases::BURN_PHASE_TICKS if step[:type] == :phase_burn && !step[:skipped]
    step[:elapsed] += animation_ticks(step)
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
      camera_shake
    when :dice
      @net_dice_handoff = { owner: step[:owner], lane: step[:lane], rolls: [step[:value]], frames: 3 }
    when :discard
      if step[:owner] == :me
        @net_visual['me']['discard'] << step[:id]
      else
        @net_visual['enemy']['discard_top'] = step[:id]
      end
      play_card_sound
      camera_shake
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
      camera_shake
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
    return ['GLITCH', 'HACKER', 'BALLAST'] if id == 'hacker'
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
      result[:wounds] = entry[:wounds].map { |mark| mark.dup } if entry[:wounds].is_a?(Array)
      result[:scars] = entry[:scars].map { |mark| mark.dup } if entry[:scars].is_a?(Array)
    end
    result
  end

  # The child of two same-named parents: their sigils together, their
  # damage and their health summed, one more scar for the stitch.
  def merged_run_entry(first, second)
    return nil unless @run_deck && first.is_a?(Integer) && second.is_a?(Integer) && first != second && first >= 0 && second >= 0 && first < @run_deck.length && second < @run_deck.length
    a, b = @run_deck[first], @run_deck[second]
    return nil unless card_id(a) == card_id(b)
    a, b = copy_run_card(a), copy_run_card(b)
    merged = { id: a[:id], foil: false, dice: (a[:dice] || 1) + (b[:dice] || 1), attack_multiplier: (a[:attack_multiplier] || 1) + (b[:attack_multiplier] || 1), sigils: card_sigils(a) + card_sigils(b) }
    merged[:scars] = card_scars(a) + card_scars(b)
    card_add_scar(merged)
    merged
  end

  def merge_run_cards(first, second)
    merged = merged_run_entry(first, second)
    return false unless merged
    @run_deck[first] = merged
    @run_deck.delete_at(second)
    true
  end

  def sacrifice_run_card(donor, recipient)
    return false unless @run_deck && donor.is_a?(Integer) && recipient.is_a?(Integer) && donor != recipient && donor >= 0 && recipient >= 0 && donor < @run_deck.length && recipient < @run_deck.length
    source = @run_deck[donor]
    target = copy_run_card(@run_deck[recipient])
    target[:sigils] = card_sigils(target) + card_sigils(source)
    card_add_scar(target)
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
      net_remember_wounds(other, target_lane, victim, damage)
      if victim['hp'] <= 0
        if other == 'me'
          @net_visual['me']['discard'] << victim['id']
        else
          @net_visual['enemy']['discard_top'] = victim['id']
        end
        @net_visual[other]['board'][target_lane] = nil
        # The other side lost the card, so its own pile takes the flight.
        start_card_exit(victim, target_lane, other == 'enemy', true)
        play_sound('card_death')
      end
    else
      damage.times { @net_wounds << { lane: target_lane, target: other == 'me' ? :me : :enemy } }
    end
    # A bite online shakes the camera like a bite offline: once per blow.
    camera_shake if damage > 0
    # Blood belongs to a wound: a blow into an empty slot draws nothing at all.
    if victim && damage > 0
      seat = @net_view && @net_view['player']
      blood_from_slots(online_visual_lane(seat, lane), side == 'me' ? PLAYER_ROW_Y : ENEMY_ROW_Y,
                       online_visual_lane(seat, target_lane), side == 'me' ? ENEMY_ROW_Y : PLAYER_ROW_Y)
    end
  end

  # A logical lane in the slot the local client actually draws it in.
  def online_visual_lane(seat, lane)
    return lane if lane.nil?
    flipped = seat == 1
    return flipped ? (lane == 4 ? 5 : (lane == 5 ? 4 : lane)) : lane if lane >= LANES
    flipped ? LANES - 1 - lane : lane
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
      # A card the player dragged leaves from under the cursor: the step carries
      # the point it was let go at, so the journal never snaps it back first.
      from_x = step[:from] ? step[:from][0] : (step[:lane] ? board_lane_x(online_lane(view, step[:lane])) : (step[:owner] == :me ? hand_card_x(step[:hand_index] || 0, view['me']['hand'].length + 1) : 640))
      from_y = step[:from] ? step[:from][1] : (step[:lane] ? (step[:owner] == :me ? PLAYER_ROW_Y : ENEMY_ROW_Y) : (step[:owner] == :me ? PLAYER_HAND_Y : ENEMY_HAND_Y))
      to_x, to_y = step[:owner] == :me ? [RIGHT_PILE_X, PLAYER_HAND_Y] : [ENEMY_DISCARD_X, ENEMY_HAND_Y]
      moving_x = from_x + (to_x - from_x) * t
      moving_y = from_y + (to_y - from_y) * t
      if step[:owner] == :enemy
        enemy_card(moving_x, moving_y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil)
      else
        card(moving_x, moving_y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil)
      end
    end
    if step && (step[:type] == :deal || step[:type] == :place)
      t = step[:elapsed].to_f / step[:duration]
      t = 1.0 - (1.0 - t) ** 3
      if step[:type] == :deal
        if step[:owner] == :me
          dest = hand_card_x(view['me']['hand'].length, view['me']['hand'].length + 1)
          source_x = step[:source] == :side ? SIDE_PILE_X : LEFT_PILE_X
          if step[:source] == :side
            card_back(source_x + (dest - source_x) * t, PLAYER_HAND_Y, CARD_W, CARD_H, false, nil, 1.0, path: SIDE_DECK_BACK_PATH)
          else
            card(source_x + (dest - source_x) * t, PLAYER_HAND_Y, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil, :draw_preview)
          end
        else
          source_x = step[:source] == :side ? ENEMY_SIDE_X : ENEMY_MAIN_X
          if step[:source] == :side
            card_back(source_x + (640 - source_x) * t, ENEMY_HAND_Y, CARD_W, CARD_H, true, nil, 1.0, path: SIDE_DECK_BACK_PATH)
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
          enemy_card(start_x + (dest - start_x) * t, start_y + (end_y - start_y) * t, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil, :"enemy_lane_#{visual_lane}", nil, step[:glossary_new])
        else
          card(start_x + (dest - start_x) * t, start_y + (end_y - start_y) * t, step[:id], true, false, CARD_W, CARD_H, nil, false, nil, nil, :"player_lane_#{visual_lane}")
        end
      end
    end
    # As offline: the finished roll keeps drawing its result face over the
    # board die for a few frames, so the handoff cannot blink.
    if @net_dice_handoff
      if @net_dice_handoff[:frames] <= 0
        @net_dice_handoff = nil
      else
        @net_dice_handoff[:frames] -= 1
        side = @net_dice_handoff[:owner].to_s
        unit = view[side] && view[side]['board'] && view[side]['board'][@net_dice_handoff[:lane]]
        if unit
          lane = online_lane(view, @net_dice_handoff[:lane])
          dest_y = side == 'me' ? PLAYER_ROW_Y : ENEMY_ROW_Y
          render_rolling_dice(board_lane_x(lane), dest_y, @net_dice_handoff[:rolls], D6_REVEAL_TICKS, side == 'enemy')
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
        destination = battle_wound_destination(wound[:target] == :enemy, target['hp'], target['max_hp'] || 9)
        x += (destination[0] - x) * t
        y += (destination[1] - y) * t
      end
      battle_draw_token(x, y, 'wound_token.png', wound[:target] == :enemy)
    end
  end

  def online_battle_screen
    # A new duel starts on a clean table, like an offline fight.
    if @net_token != @blood_match_token
      clear_blood
      @net_wound_marks = {}
      @blood_match_token = @net_token
    end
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
    @net_opponent_rank = rank_from_value(enemy['rank']) if enemy['rank']
    glossary_online_board(view)
    net_attach_wounds('me', me['board'])
    net_attach_wounds('enemy', enemy['board'])
    @phase_draw_choice = false if view['turn'] != view['player']
    my_turn = view['turn'] == view['player'] && !online_animating? && !@net_history_due
    # Both duelists fight with their submitted main deck as their hearts and
    # no permanent hearts on either side: the server's max_hp is that deck
    # count, and it is also the base the over-nine display reads from.
    if me['max_hp'] || enemy['max_hp']
      @battle_player_base_hp = me['max_hp'].to_i if me['max_hp']
      @battle_player_perm_hp = 0 if me['max_hp']
      @battle_enemy_base_hp = enemy['max_hp'].to_i if enemy['max_hp']
      @battle_enemy_perm_hp = 0 if enemy['max_hp']
    end
    battle_table(enemy['hp'], me['hp'], phase_visible_energy(enemy['energy'], true, true), phase_visible_energy(me['energy'], false, true), enemy['hand_count'], enemy['deck_count'], enemy['discard_top'], (me['deck'] || []).length, (me['discard'] || [])[-1], true, enemy['username'], enemy['rubies'] || 0, me['rubies'] || 0, enemy['max_hp'] || 9, me['max_hp'] || 9)
    LANES.times do |i|
      x = board_lane_x(i)
      lane = online_lane(view, i)
      u = enemy['board'][lane]
      if u
        offset = online_attack_offset(:enemy, lane)
        enemy_card(x, ENEMY_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:enemy, lane, true) ? nil : u, :"enemy_lane_#{i}", u, (@glossary_online_new || {})[lane] == u['id'])
      end
      u = me['board'][lane]
      if u
        begin_card_drag(:online_board, lane, u['id'], x, PLAYER_ROW_Y, CARD_W, CARD_H, true) if my_turn && !@net_request && !@net_leaving && !phase_draw_choice?
        unless reserve_drag_render_slot?(:online_board, lane, :"player_lane_#{i}")
          offset = online_attack_offset(:me, lane)
          card(x, PLAYER_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:me, lane, true) ? nil : u, :"player_lane_#{i}", u)
        end
      end
    end
    [4, 5].each do |i|
      x = board_lane_x(i)
      lane = online_lane(view, i)
      u = enemy['board'][lane]
      if u
        offset = online_attack_offset(:enemy, lane)
        enemy_card(x, ENEMY_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:enemy, lane, true) ? nil : u, :"enemy_lane_#{i}", u, (@glossary_online_new || {})[lane] == u['id'])
      end
      u = me['board'][lane]
      if u
        begin_card_drag(:online_board, lane, u['id'], x, PLAYER_ROW_Y, CARD_W, CARD_H, true) if my_turn && !@net_request && !@net_leaving && !phase_draw_choice?
        unless reserve_drag_render_slot?(:online_board, lane, :"player_lane_#{i}")
          offset = online_attack_offset(:me, lane)
          card(x, PLAYER_ROW_Y + offset, u['id'], true, false, CARD_W, CARD_H, u['hp'], offset == 0, nil, dice_pending?(:me, lane, true) ? nil : u, :"player_lane_#{i}", u)
        end
      end
    end
    render_online_animation(view)
    render_board_exits
    render_alpha_buff(true, view)
    if my_turn && !@net_request && !@net_leaving
      begin_card_drag(:online_main_deck, 0, me['deck'][0], LEFT_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H) if me['deck'] && !me['deck'].empty?
      begin_card_drag(:online_side_deck, 0, 'mouse', SIDE_PILE_X, PLAYER_HAND_Y, CARD_W, CARD_H)
      (phase_draw_choice? ? -1 : me['hand'].length - 1).downto(0) do |i|
        begin_card_drag(:online_hand, i, me['hand'][i], hand_card_x(i, me['hand'].length), PLAYER_HAND_Y, CARD_W, CARD_H, true)
      end
      # Drawing comes first online too; a hand drag only flashes the deck slot.
      draw_deny_check(me['hand']) if phase_draw_choice?
    end
    me['hand'].each_with_index do |id, i|
      x = hand_card_x(i, me['hand'].length)
      card(x, PLAYER_HAND_Y, id, true, false, CARD_W, CARD_H) unless reserve_drag_render_slot?(:online_hand, i)
    end
    render_battle_drop_captions
    render_battle_hand_targets
    finish_card_drag
    render_battle_phases(true, view)
    warm_main_deck_card((me['deck'] || [])[0], true)
  end

  def online_result_screen(view)
    won = view['winner'] == view['player']
    # A duel only lifts the rank when the opponent already stood on Expert or
    # Master: the server hands the foe's rank along with the duel.
    @net_rank_award ||= rank_after_duel(won, @net_opponent_rank)
    frame('ONLINE DUEL', 'MATCH COMPLETE')
    outcome_heading(won)
    label(640, 390, 'The duel is over.', 18, [0, 170, 170], 1)
    label(640, 350, "#{translate('RANK')}: #{rank_name(@net_rank_award)}", 18, [0, 255, 255], 1) if @net_rank_award
  end

  def outcome_heading(won)
    label(640, 500, won ? 'YOU WIN' : 'DEFEAT', 52,
          won ? [0, 255, 255] : [255, 0, 0], 1)
  end

  def encounter_result_screen
    frame("ENCOUNTER #{@encounter} / 3", 'ENCOUNTER COMPLETE')
    outcome_heading(true)
    label(640, 355, "RUBIES  #{@fangs || 0}", 18, [255, 0, 0], 1)
    # A won round opens the shop of the node right away; only the button of the
    # shop closes the encounter.
    open_shop if button(520, 280, 240, 50, 'CONTINUE')
  end

  def deck_screen
    label(640, 632, 'RESERVE', 17, [0, 220, 220], 1)
    label(640, 310, 'HUNT DECK', 17, [0, 220, 220], 1)
    rect(185, 335, 910, 1, [0, 85, 85])
    reserve = (0...@foils.length).to_a.select { |i| active_card?(@foils[i]) && !@equipped.include?(i) }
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
    label(640, 95, 'Select at least one voucher for the hunt deck.', 14, [0, 150, 150], 1) if @equipped.empty?
  end

  # The deck laid out full-screen in one row: the cards that remain in the
  # main deck when its pile is pressed on the table - at any moment but the
  # draw of the turn, when the press belongs to the draw - or every card of
  # the hunt deck when its pile is pressed on the map or at the foot of the
  # choice. The row is centred on the screen, pressed together when the deck
  # is long, and every card answers the pointer with its tooltip like a card
  # anywhere else. The standard back button above returns to the screen it
  # was opened from.
  def run_deck_view_screen
    entries = @deck_view_source == :hunt ? (@run_deck || []) : (@draw || [])
    label(640, 690, @deck_view_source == :hunt ? 'HUNT DECK' : 'MAIN DECK', 20, [0, 220, 220], 1)
    count = entries.length
    spacing = count > 1 ? [1140.0 / (count - 1), CARD_W + 40].min : 0
    start_x = (640 - ((count - 1) * spacing + CARD_W) / 2.0).round
    entries.each_with_index do |entry, index|
      card(start_x + (index * spacing).round, 360 - CARD_H / 2, card_id(entry), card_foil?(entry), false, CARD_W, CARD_H, nil, true, entry)
    end
  end

  # The vouchers of the hunt that a defeat would take: the ones staked from
  # the collection and the ones found since, IMMORTAL marks excluded.
  def run_lossable_vouchers
    staked = (@run_staked_indices || []).count do |index|
      index.is_a?(Integer) && index >= 0 && index < @foils.length && !immortal_voucher?(index)
    end
    staked + (@run_earned_foils || []).length
  end

  # The bonuses a location may hold. The exit is gone from the game: a hunt
  # is finished only at a backpack on the road, and no node or shop shelf
  # offers the egress any more.
  def bonus_pool
    MAP_BONUSES.dup
  end

  # A location is a small directed graph. Both first choices converge on the
  # same second pair; the boss is the only third destination.
  def new_location(previous_pair = nil)
    candidates = []
    pool = bonus_pool
    pool.each do |a|
      pool.each do |b|
        next if a == b
        next if previous_pair && (previous_pair.include?(a) || previous_pair.include?(b))
        # Treasure is rare rather than equally likely with ordinary bonuses.
        weight = (a == :treasure || b == :treasure) ? 1 : 20
        weight.times { candidates << [a, b] }
      end
    end
    # The standard pool has enough alternatives for every valid previous pair.
    pair = candidates.sample
    @encounter = 0
    # Every location starts on its left door. `visited` only closes the routes
    # the pawn has used; the blood trail of a plate is the mark of a node whose
    # encounter is over, so it is collected in `blood` once the map is back.
    # Each backpack place of the blueprint is rolled on its own: a quarter
    # chance apiece, so a location may hold none, one, or all three.
    backpacks = {}
    MAP_BACKPACK_SPOTS.each_key { |spot| backpacks[spot] = rand(100) < 25 }
    @map = { node: :door_in, bonuses: pair, motion: nil, arrived: nil,
             visited: [:door_in], blood: [], blood_pending: nil, backpacks: backpacks }
    @map_blink_at = nil
  end

  def map_available
    return [] unless @map && !@map[:motion] && !@map[:arrived]
    visited = @map[:visited] || []
    (MAP_EDGES[@map[:node]] || []).reject { |node| visited.include?(node) }
  end

  # What the map shows as open. Picking a node freezes the colours of the screen
  # as they were under the cursor, and they stay that way until the player enters
  # the map again: neither the walk nor the arrival repaints a route or a node.
  def map_open_nodes
    shown = map_shown_state
    return shown[:open] if shown
    map_available
  end

  def map_shown_state
    @map && @map[:shown]
  end

  # The node the screen paints as the one the pawn stands on: the map keeps the
  # node of the click, so the route the pawn walked stays bright behind it.
  def map_shown_node
    shown = map_shown_state
    shown ? shown[:node] : @map[:node]
  end

  def map_choose(node)
    return false unless map_available.include?(node)
    @map[:shown] = { node: @map[:node], open: map_available }
    @map[:motion] = { from: @map[:node], to: node, elapsed: 0 }
    true
  end

  def update_map_motion
    return unless @map && @map[:motion]
    motion = @map[:motion]
    motion[:elapsed] += animation_ticks(motion)
    return if motion[:elapsed] < MAP_MOVE_TICKS + MAP_HOLD_TICKS
    @map[:node] = motion[:to]
    @map[:arrived] = motion[:to]
    @map[:motion] = nil
    visited = (@map[:visited] ||= [])
    visited << motion[:to] unless visited.include?(motion[:to])
    # The plate stays clean while the pawn stands on it: the blood of the trail
    # appears only after the encounter of this node and the return to the map.
    @map[:blood_pending] = motion[:to]
  end

  # Called when a screen hands the map back: the node the pawn just finished is
  # the trail on its plate from now on, and the routes and the nodes take the
  # colours of the state the map is in now. This is the only place they change.
  def map_resolve_blood
    return unless @map
    @map[:shown] = nil
    # The backpack that was pressed is gone once the player is back on the
    # map: its encounter is over and the road keeps no second voucher.
    if @map[:backpack_open]
      @map[:backpacks][@map[:backpack_open]] = false if @map[:backpacks]
      @map[:backpack_open] = nil
    end
    return unless @map[:blood_pending]
    blood = (@map[:blood] ||= [])
    blood << @map[:blood_pending] unless blood.include?(@map[:blood_pending])
    @map[:blood_pending] = nil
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

  def start_run
    @difficulty = difficulty_key(@difficulty)
    @difficulty = :novice if difficulty_locked?(@difficulty)
    # The tutorial is not a hunt across a map: it is the one scripted lesson,
    # and it needs no vouched deck - its cards are laid out by the script.
    if @difficulty == :tutorial
      start_tutorial_run
      return true
    end
    return false if @equipped.empty?
    @resume_screen = nil
    @run_counted = false
    @run_difficulty = @difficulty
    @run_promotion = nil
    @location_number = 1
    @run_endless = false
    @run_staked_indices = @equipped.dup
    # Every location of this run gets its own shift out of the documented list.
    run_hue_shifts
    @run_deck = @equipped.map { |i| { id: @foils[i], foil: true } }
    @encounter = 0
    @run_battles_fought = 0
    @boss_battle = false
    @fangs = 0
    @run_earned_foils = []
    # Hearts the campfires of this hunt have permanently added on top of the
    # deck count: burning a card shrinks the deck but never below its fires.
    @run_permanent_hearts = 0
    next_box_start_run
    new_location
    switch_screen(:map)
  end

  # A tutorial run: no map, no collection at stake, one scripted battle.
  # Winning it finishes the hunt; the deck of the lesson is the single Alpha
  # that waits in the main deck for the draw of the first turn.
  def start_tutorial_run
    @resume_screen = nil
    @run_counted = false
    @run_difficulty = :tutorial
    @run_promotion = nil
    @location_number = 1
    @run_endless = false
    @run_staked_indices = []
    run_hue_shifts
    @run_deck = [{ id: 'alpha', foil: false }]
    @encounter = 0
    @run_battles_fought = 0
    @boss_battle = false
    @fangs = 0
    @run_earned_foils = []
    @run_permanent_hearts = 0
    start_battle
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
    return start_tutorial_battle if difficulty_key(@run_difficulty) == :tutorial
    @tutorial = false
    @tutorial_step = nil
    clear_blood
    @phase_draw_choice = false
    @phase_attack_enemy = false
    @phase_hold = nil
    # A beat the battle that just ended had not finished must not hold the queue
    # of this one: the opening draws no phase row, so nothing would advance the
    # beat and the cards would never be dealt.
    @phase_anim = nil
    @draw_deny_at = nil
    @draw_deny_held = nil
    next_box_start_battle
    count_started_battle
    @player = Array.new(LANES)
    @enemy = Array.new(LANES)
    @hand = []
    # A blot belongs to the match that drew it: every card starts this one clean.
    @run_deck.each { |entry| entry.delete(:wounds) if entry.is_a?(Hash) }
    @draw = @run_deck.shuffle
    @discard = []
    battle_player_health_open
    @battle_health_version = 20
    # The computer's hearts are its own main deck, for every side without
    # exception: four cards at the first battle of the hunt, one more from
    # battle to battle, two bonus cards for a location boss - and the boss
    # alone carries two permanent hearts on top of its deck.
    @enemy_draw = glossary_offline_enemy_deck(@run_difficulty, enemy_main_deck_size)
    @battle_enemy_base_hp = @enemy_draw.length
    @battle_enemy_perm_hp = @boss_battle ? 2 : 0
    @enemy_hp = @battle_enemy_base_hp + @battle_enemy_perm_hp
    @run_battles_fought = (@run_battles_fought || 0) + 1
    @enemy_energy = 0
    @enemy_fangs = 0
    @enemy_discard = []
    @enemy_hand = []
    @turn = 1
    # The very first move of the battle has no attack phase: the board is
    # still being built, and the blow comes only from the second turn on.
    @battle_first_turn = true
    @hacker_autoplay_done = false
    @energy = 0
    @selected = nil
    @message = 'Play a card or drag a deck card into your hand.'
    @battle_message_error = false
    switch_screen(:battle)
    @animation_queue = []
    @animation = nil
    @scale_flights = nil
    @battle_outcome = nil
    @battle_rubies_paid = false
    @wounds = []
    @dying = []
    @record_wounds = false
    @hp_pulse = 0
    # Nothing is on the table yet: no plate, no phase and no card in a hand. Both
    # hands are dealt at once and the dice decide who starts, which phase the
    # list lights first and who has the two scales of the first turn.
    @animation_queue << { type: :deal_all, duration: SnakeNestBattleOpening::OPENING_DEAL_TICKS }
    @animation_queue << { type: :toss, duration: SnakeNestBattleOpening::TOSS_TICKS }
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
    # In the lesson a card is played only when the table has been shown.
    return if @tutorial && ![:table, :free].include?(@tutorial_step)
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
      @message = 'Not enough scales this turn.'
      @battle_message_error = true
      error_notify(@message)
    else
      @energy -= CARDS[id][:cost]
      from_x = @play_from ? @play_from[0] : hand_card_x(@selected, @hand.length)
      from_y = @play_from ? @play_from[1] : PLAYER_HAND_Y
      @hand.delete_at(@selected)
      @selected = nil
      @animation_queue << { type: :play, id: id, foil: foil, entry: copy_run_card(entry), lane: lane, from_x: from_x, from_y: from_y,
        cost: CARDS[id][:cost], energy: @energy + CARDS[id][:cost], duration: 30 }
      @message = 'Playing a card...'
      @battle_message_error = false
      tutorial_after_play if @tutorial && @tutorial_step == :table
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
      card_add_wounds(victim, damage)
      if victim[:hp] <= 0
        if @record_wounds
          start_card_exit(victim, target_lane, !enemy_side)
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
    # A bite shakes the camera like a card settling into its slot: once per
    # blow that deals damage, however many wound tokens it deals. A DOUBLET
    # bites twice, once per lane. Only a presented bite shakes, so the
    # synchronous rules path stays quiet.
    camera_shake if damage > 0 && @record_wounds
    # Blood belongs to a wound: a blow into an empty slot draws nothing at all.
    if victim && damage > 0
      blood_from_slots(lane, enemy_side ? ENEMY_ROW_Y : PLAYER_ROW_Y,
                       target_lane, enemy_side ? PLAYER_ROW_Y : ENEMY_ROW_Y)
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
    !!@animation || !!@hand_drop_flight || (@animation_queue && !@animation_queue.empty?)
  end

  # A card of a deck let go over the hand is the card the turn draws. The hand
  # takes it on the tick of the release, so it makes room for it at once, while
  # the card itself travels from the cursor to its own new slot; the turn - the
  # attacks, the phases, the enemy - starts only once it has landed.
  HAND_DROP_TICKS = 22
  # A render target of its own for the flight, taken from the boarded ones: a
  # target that is new to the engine shows its missing-texture grid for a frame,
  # and the identity has to stay the same for all the ticks of the flight.
  HAND_DROP_TARGET = 120

  def begin_hand_drop(source, from)
    return false unless [:main, :side].include?(source)
    return false if battle_busy? || @transition
    entry = source == :side ? { id: 'mouse', foil: false } : @draw.first
    return false unless entry
    @draw.shift unless source == :side
    card = copy_run_card(entry) || { id: card_id(entry), foil: card_foil?(entry) }
    @hand << card
    @hand_drop_flight = { source: source, entry: card, x: from[0].to_i, y: from[1].to_i, elapsed: 0 }
    @selected = nil
    @message = 'Drag a card onto an empty lane.'
    @battle_message_error = false
    true
  end

  def update_hand_drop
    flight = @hand_drop_flight
    return unless flight
    flight[:elapsed] += animation_ticks(flight)
    return if flight[:elapsed] < HAND_DROP_TICKS
    @hand_drop_flight = nil
    play_card_sound
    end_turn_after_draw
  end

  # Everything a turn does once its card is in the hand: the queue of attacks and
  # phases, exactly as it always ran, just not on the tick of the release.
  def end_turn_after_draw
    @selected = nil
    @message = 'Resolving attacks...'
    @battle_message_error = false
    unless @battle_first_turn
      queue_attacks(:player)
      @animation_queue << { type: :collect_wounds, side: :player, duration: 1 }
    end
    @battle_first_turn = false
    @animation_queue << { type: :phase_burn, owner: :player, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
    @animation_queue << { type: :enemy_begin, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    @animation_queue << { type: :enemy_plan, duration: 1 }
    @animation_queue << { type: :enemy_play, duration: 36 }
    @animation_queue << { type: :enemy_phase, duration: 1 }
  end

  # The hand already holds the drawn card, so the slot it owns is reserved: the
  # flight must not ask for another one.
  def hand_drop_flight_index
    @hand_drop_flight ? @hand.length - 1 : nil
  end

  def render_hand_drop
    flight = @hand_drop_flight
    return unless flight
    t = [[flight[:elapsed].to_f / HAND_DROP_TICKS, 0].max, 1].min
    eased = 1.0 - (1.0 - t) ** 3
    to_x = hand_card_x(@hand.length - 1, @hand.length)
    x = flight[:x] + (to_x - flight[:x]) * eased
    y = flight[:y] + (PLAYER_HAND_Y - flight[:y]) * eased
    card(x, y, card_id(flight[:entry]), card_foil?(flight[:entry]), false, CARD_W, CARD_H,
         nil, false, flight[:entry], nil, HAND_DROP_TARGET)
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
    unless @battle_first_turn
      queue_attacks(:player)
      @animation_queue << { type: :collect_wounds, side: :player, duration: 1 }
    end
    @battle_first_turn = false
    @animation_queue << { type: :phase_burn, owner: :player, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
    @animation_queue << { type: :enemy_begin, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    @animation_queue << { type: :enemy_plan, duration: 1 }
    @animation_queue << { type: :enemy_play, duration: 36 }
    @animation_queue << { type: :enemy_phase, duration: 1 }
    true
  end

  def update_battle_animation
    update_hand_drop
    update_scale_flights
    update_board_exits
    @hp_pulse -= 1 if @hp_pulse && @hp_pulse > 0
    return unless @animation_queue
    # The beat of the phase list owns the board: while the highlight travels and
    # the dim is up, no phase may run under the animation. The queue waits for
    # the beat to end completely, so the cards of "Cards attack" only start to
    # move once the list has finished pointing at them.
    return if phase_beat_running?
    # In the lesson the first payout is held in the queue until the scale
    # row has faded in and hung for its beat: the plates fly only into a
    # zone that is already there.
    return if tutorial_payout_waiting?(@animation_queue.first)
    if !@animation && !@animation_queue.empty?
      @animation = @animation_queue.shift
      @animation[:elapsed] = 0
      # A burn with no plates still takes its row in the list; it just runs on
      # the short skip timing instead of burning nothing for a full phase.
      mark_skipped_burn!(@animation, false)
      start_scale_flight(@animation, false) if @animation[:type] == :play
      # Whose attack row is on: a wound names the side it hurt, which is the side
      # that did not attack, so the row belongs to the other one.
      if [:attack, :collect_wounds].include?(@animation[:type])
        @phase_attack_enemy = @animation[:side] == :enemy
      elsif @animation[:type] == :wound
        @phase_attack_enemy = !!(@animation[:wound] && @animation[:wound][:target] == :player)
      end
      if @animation[:type] == :deal_all
        opening_deal(@animation)
      elsif @animation[:type] == :toss
        opening_toss(@animation)
      elsif @animation[:type] == :enemy_draw
        @animation[:id] = @enemy_draw.shift
        if !@animation[:id] && @animation[:fallback_side]
          @animation[:id] = 'mouse'
          @animation[:source] = :side
        end
      elsif @animation[:type] == :enemy_play
        choice = next_box_move || enemy_pick_play(@run_difficulty)
        if choice
          if choice[0] == :box
            # The stranger of the box is brought to the table on this turn: it
            # is not part of the hand, so nothing leaves it, and the flight that
            # draws it starts in the corner of the box.
            @animation[:id] = @next_card
            @animation[:from_box] = true
            @animation[:duration] = SnakeNestNextBox::BONUS_FLY_TICKS
            # The box refills the moment its card leaves: the played card
            # becomes the reward the hunt owes, and another stranger — never
            # the card just played — is already sitting in the box, under the
            # words of the reward, while the first shadow crosses the table.
            next_box_reveal
          else
            @animation[:id] = @enemy_hand.delete_at(choice[0])
          end
          @animation[:lane] = choice[1]
          @animation[:glossary_new] = glossary_discover(@animation[:id])
          @animation[:cost] = CARDS[@animation[:id]][:cost]
          @animation[:energy] = @enemy_energy
          @enemy_energy -= CARDS[@animation[:id]][:cost]
          # The opponent's scales leave the plate exactly like the player's:
          # the step has to know its cost before its flight can start.
          start_scale_flight(@animation, true)
        end
      elsif @animation[:type] == :enemy_discard_hand
        # The plan names the card it pitches, so the Mouse goes before anything
        # the hand could better use; an old plan without a name pops the last.
        named = @animation[:discard_id]
        index = named ? (@enemy_hand.index(named) || (@enemy_hand.length - 1)) : (@enemy_hand.length - 1)
        @animation[:id] = @enemy_hand.delete_at(index) if @enemy_hand && !@enemy_hand.empty?
      end
    end
    return unless @animation
    event = @animation
    normalize_plate_phase(event, false)
    event[:duration] = SnakeNestBattlePhases::BURN_PHASE_TICKS if event[:type] == :phase_burn && !event[:skipped]
    event[:elapsed] += animation_ticks(event)
    update_opening_toss(event)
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
    when :deal_all
      opening_deal_land(event)
    when :toss
      opening_toss_land(event)
    when :draw
      @hand << (event[:entry] || { id: event[:id], foil: event[:foil] })
      play_card_sound
      @message = 'Drag a card onto an empty lane.' if @animation_queue.empty?
    when :play
      play_card_sound
      camera_shake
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
    when :dice
      dice_handoff_arm(event[:owner], event[:lane], event[:rolls] || [event[:value]])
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
      # The stranger of the box is brought on this turn, so the hand is pitched
      # for it before anything else is planned - the Mouse first, then the rest
      # of the hand, one plate at a time, until its cost is paid.
      if can_play && next_box_playable?
        cost = CARDS[@next_card][:cost].to_i
        while available < cost && !planned.empty?
          index = planned.index('mouse') || (planned.length - 1)
          discarded = planned.delete_at(index)
          gained = discarded == 'mouse' ? 2 : 1
          available += gained
          actions << { type: :enemy_discard_hand, discard_id: discarded, duration: 24 }
          gained.times { actions << { type: :enemy_plate, duration: 30 } }
        end
      end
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
        camera_shake
      end
    when :enemy_plate
      @enemy_energy += 1
    when :enemy_play
      if event[:id]
        play_card_sound
        camera_shake
        # A card of the box was spent at departure, when its flight began:
        # the box refilled itself then, and nothing is owed at landing.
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
      unless @battle_first_turn
        queue_attacks(:enemy)
        @animation_queue << { type: :collect_wounds, side: :enemy, duration: 1 }
      end
      @battle_first_turn = false
      @animation_queue << { type: :phase_burn, owner: :enemy, duration: SnakeNestBattlePhases::BURN_PHASE_TICKS }
      @animation_queue << { type: :new_turn, duration: SnakeNestBattlePhases::PLATE_PHASE_TICKS }
    when :collect_wounds
      @animation_queue.unshift({ type: :resolve_wounds, side: event[:side], duration: 1 })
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
      # The token has settled into its heart: the same nudge as a card
      # settling into its slot.
      camera_shake
    when :resolve_wounds
      # A battle is won only by bringing the opponent to zero hearts: a
      # defender left standing on one heart fights on.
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
      # The turn of the player opens on the player's rows, whatever the opponent
      # attacked with a moment ago.
      @phase_attack_enemy = false
      @energy = 2
      @message = 'Your turn. You have 2 scales.'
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
end
