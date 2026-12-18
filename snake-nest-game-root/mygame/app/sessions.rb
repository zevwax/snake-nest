# Device-local refresh tokens allow choosing previously signed-in accounts.
# These are bearer credentials; this file must never be committed or shared.
module SnakeNestSessions
  SESSION_FILE = 'snake_nest_sessions.json'

  def sessions_read
    raw = DR.read_file(SESSION_FILE)
    return [] unless raw && !raw.empty?
    data = DR.parse_json(raw)
    return [] unless data.is_a?(Array)
    data.select do |row|
      row.is_a?(Hash) && row['id'].is_a?(String) && row['email'].is_a?(String) &&
        row['username'].is_a?(String) && row['refresh'].is_a?(String) && !row['refresh'].empty?
    end
  rescue
    []
  end

  def sessions_write(rows)
    encoded = rows.map do |row|
      '{"id":' + account_json_string(row['id']) + ',"email":' + account_json_string(row['email']) +
        ',"username":' + account_json_string(row['username']) + ',"refresh":' + account_json_string(row['refresh']) + '}'
    end
    DR.write_file(SESSION_FILE, '[' + encoded.join(',') + ']')
  end

  def session_remember
    return unless @account_id && @account_refresh_token && @account_confirmed_email
    rows = sessions_read.reject { |row| row['id'] == @account_id }
    rows.unshift({ 'id' => @account_id, 'email' => @account_confirmed_email,
      'username' => @account_fields[:username] || '', 'refresh' => @account_refresh_token })
    sessions_write(rows)
  end

  def session_forget(id)
    sessions_write(sessions_read.reject { |row| row['id'] == id })
  end

  def session_resume(row)
    return if @account_request || !row
    account_setup
    @account_id = row['id']
    @account_confirmed_email = account_public_email(row['email'])
    @account_fields[:email] = @account_confirmed_email
    @account_fields[:username] = row['username']
    @account_refresh_token = row['refresh']
    account_send(:resume)
  end

  # A player name is never printed without its rank: the brackets ride along in
  # the badge of the menu, the battle table and the duel alike.
  # The tag of the corner hangs on a fixed gap from the right edge and grows to
  # the left; the icon is centred on whatever length the tag came out, so a long
  # name pulls both of them inward together.
  PROFILE_MARGIN = 24
  # The picture of the drop is 48x48 author pixels, drawn at twice its size like
  # every other symbol of the game.
  PROFILE_ART = 'sprites/nest/resources_e43c7cf/screens/main_menu/profile_picture.png'
  # profile_picture_mask.png is that picture's alpha in white, made by
  # tools/profile_mask.py: the silhouette the badge paints.
  PROFILE_ART_W = 48
  PROFILE_ICON = PROFILE_ART_W * 2
  # The picture of the drop is one flat colour, RGB(0, 85, 85), and a sprite is
  # only ever tinted by multiplication, so it can never come out brighter than
  # the colour it was drawn in. The badge paints the silhouette instead - the
  # white mask of the picture's own alpha - with one colour for both the picture
  # and the tag: RGB(0, 170, 170), and RGB(0, 255, 255) under the cursor.
  PROFILE_MASK = 'sprites/nest/profile/profile_picture_mask.png'
  PROFILE_COLOR = [0, 170, 170]
  PROFILE_HOVER_COLOR = [0, 255, 255]
  PROFILE_TOP = 20
  # Literals: this module is loaded before Main is assembled.
  PROFILE_ICON_Y = 720 - PROFILE_TOP - (PROFILE_ART_W * 2)
  PROFILE_LABEL_Y = PROFILE_ICON_Y - 24
  PROFILE_LABEL_MAX = 22

  def profile_label
    username = (@account_fields[:username] || '').to_s
    return '' if username.empty?
    sanitize = lambda do |text|
      editor_chars(text).map { |c| card_glyph_position(c) ? c : '?' }
    end
    tag = sanitize.call(" [#{rank_name}]")
    # The rank always survives: the name is cut to fit beside it.
    name = sanitize.call(username)[0, [PROFILE_LABEL_MAX - tag.length, 3].max]
    name.join + tag.join
  end

  # One glyph of the badge is 12 px wide, so the width of the tag is its length.
  def profile_label_width
    editor_chars(profile_label).length * 12
  end

  # The right edge of the tag is a fixed margin from the screen edge.
  def profile_label_right
    Main::LOGICAL_W - PROFILE_MARGIN
  end

  # The picture is centred over the tag, and the whole block stays on the screen
  # even when the tag is short.
  def profile_icon_rect
    centre = profile_label_right - (profile_label_width / 2)
    x = [[centre - (PROFILE_ICON / 2), 0].max, Main::LOGICAL_W - PROFILE_ICON].min
    [x, PROFILE_ICON_Y, PROFILE_ICON, PROFILE_ICON]
  end

  # The picture and the tag are one target: the rectangle that holds both of them
  # and eight pixels of air around them.
  def profile_badge_rect(icon = profile_icon_rect, width = profile_label_width)
    left = [icon[0], profile_label_right - width].min
    top = icon[1] + PROFILE_ICON + 8
    [left - 8, PROFILE_LABEL_Y - 7, (profile_label_right + 8 - left) + 8,
     top - (PROFILE_LABEL_Y - 7)]
  end

  # The cursor over the picture or over the tag lights both of them.
  def profile_badge_hovered?(badge = profile_badge_rect)
    x, y, w, h = badge
    mouse = @args.inputs.mouse
    mouse.x >= x && mouse.x < x + w && mouse.y >= y && mouse.y < y + h
  end

  def profile_menu
    return unless @account_id
    # The drop draws the picture of the profile: a round head and shoulders. It
    # and the username are one hit target, and the picture is centred over the
    # tag instead of sitting at a fixed corner.
    icon = profile_icon_rect
    shown_username = profile_label
    width = shown_username.empty? ? 0 : profile_label_width
    badge = profile_badge_rect(icon, width)
    colour = profile_badge_hovered?(badge) ? PROFILE_HOVER_COLOR : PROFILE_COLOR
    scene_primitives << { x: icon[0], y: icon[1], w: PROFILE_ICON, h: PROFILE_ICON,
                          path: PROFILE_MASK, r: colour[0], g: colour[1], b: colour[2],
                          hue_locked: true, scale_quality_enum: 0 }
    unless shown_username.empty?
      # The label hangs on the right margin under the icon, so a long name grows
      # to the left instead of running off the screen. It wears the colour of the
      # picture: the two are one badge, not two drawings.
      pixel_grid_text(:nest_profile_text, shown_username, profile_label_right - (width / 2),
                      PROFILE_LABEL_Y, width + 8, colour, locked: true)
    end
    @profile_menu_open = !@profile_menu_open if hit?(*badge)
    if @profile_menu_open
      rows = sessions_read
      last_page = [((rows.length - 1) / 5).to_i, 0].max
      @profile_page = [[@profile_page || 0, 0].max, last_page].min
      visible_rows = rows[@profile_page * 5, 5].to_a
      display_names = visible_rows.map do |row|
        chars = editor_chars(row['username']).map { |c| card_glyph_position(c) ? c : '?' }
        chars.length > 24 ? chars[0, 21].join + '...' : chars.join
      end
      with_button_group(['MY PROFILE', 'SWITCH PROFILE', '+ ADD PROFILE'], display_names, 360) do
        if profile_pixel_button(880, 530, 360, 48, 'MY PROFILE')
          @profile_menu_open = false
          @profile_return = :menu
          account_open(:account_settings)
        end
        if profile_pixel_button(880, 470, 360, 48, 'SWITCH PROFILE')
          @profile_menu_open = false
          @progress_pending_action = :switch_account
          @progress_dirty = true
        end
        visible_rows.each_with_index do |row, index|
          if profile_pixel_button(880, 425 - index * 42, 360, 38, display_names[index], true)
            @profile_menu_open = false
            if row['id'] != @account_id
              @pending_profile_id = row['id']
              @progress_pending_action = :switch_to_profile
              @progress_dirty = true
            end
          end
        end
        next_y = 421 - visible_rows.length * 42
        if last_page > 0
          with_button_group(['PREV', 'NEXT']) do
            @profile_page -= 1 if profile_pixel_button(880, next_y, 170, 38, 'PREV') && @profile_page > 0
            @profile_page += 1 if profile_pixel_button(1070, next_y, 170, 38, 'NEXT') && @profile_page < last_page
          end
          next_y -= 42
        end
        if profile_pixel_button(880, next_y, 360, 38, '+ ADD PROFILE')
          @profile_menu_open = false
          @progress_pending_action = :add_profile
          @progress_dirty = true
        end
      end
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_profile_text, scale_quality_enum: 0 }
  end

  def profile_pixel_button(x, y, w, h, text, raw = false)
    hit_width = [w, ui_button_width(text, raw, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = hover ? [0, 255, 255] : [0, 145, 145]
    ui_button_background(x, y, w, h, text, color, raw)
    display = raw ? text : translate(text)
    unless pixel_grid_text(:nest_profile_text, display, x + w / 2, y + (h - 16) / 2, hit_width - 4, color)
      label(x + w / 2, y + h / 2 + 13, display, 9, color, 1)
    end
    hit?(hit_x, y, hit_width, h)
  end

  def sessions_screen
    frame('ACCOUNTS', 'CHOOSE AN ACCOUNT')
    rows = sessions_read
    page = @sessions_page || 0
    max_page = [((rows.length - 1) / 3).to_i, 0].max
    @sessions_page = [[page, 0].max, max_page].min
    rows[@sessions_page * 3, 3].to_a.each_with_index do |row, i|
      y = 490 - i * 90
      rect(290, y, 700, 55, [0, 25, 25])
      border(290, y, 700, 55, [0, 145, 145])
      name = row['username']
      label(640, y + 38, name, 9, [0, 190, 190], 1)
      session_resume(row) if !@account_request && hit?(290, y, 700, 55)
    end
    @sessions_page -= 1 if button(230, 130, 140, 45, 'PREV', @sessions_page > 0 && !@account_request)
    @sessions_page += 1 if button(910, 130, 140, 45, 'NEXT', @sessions_page < max_page && !@account_request)
    account_open(:account_login) if button(400, 220, 480, 50, '+ ADD PROFILE', !@account_request)
    paragraph(110, 55, @account_message, 9, 1060) unless @account_message.to_s.empty? || @account_message_error
  end
end
