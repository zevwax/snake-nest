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
    @account_confirmed_email = row['email']
    @account_fields[:email] = row['email']
    @account_fields[:username] = row['username']
    @account_refresh_token = row['refresh']
    account_send(:resume)
  end

  def profile_menu
    return unless @account_id
    # A small head-and-shoulders icon and the username are one hit target.
    rect(1152, 655, 56, 56, [0, 25, 25])
    border(1152, 655, 56, 56, [0, 190, 190])
    rect(1171, 683, 18, 18, [0, 190, 190])
    rect(1163, 662, 34, 16, [0, 190, 190])
    username = (@account_fields[:username] || '').to_s
    unless pixel_grid_text(:nest_profile_text, username, 1180, 625, 230, [0, 190, 190])
      # User-generated names can contain glyphs outside the supplied WIP atlas.
      size = 24
      size -= 1 while size > 9 && DR.calcstringbox(username, size_px: size, font: SnakeNestLocalization::FONT)[0] > 230
      scene_primitives << { x: 1180, y: 649, text: username, font: SnakeNestLocalization::FONT,
        size_px: size, r: 0, g: 190, b: 190, alignment_enum: 1, primitive_marker: :label }
    end
    @profile_menu_open = !@profile_menu_open if hit?(1060, 610, 220, 103)
    if @profile_menu_open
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
      rows = sessions_read
      last_page = [((rows.length - 1) / 5).to_i, 0].max
      @profile_page = [[@profile_page || 0, 0].max, last_page].min
      visible_rows = rows[@profile_page * 5, 5].to_a
      visible_rows.each_with_index do |row, index|
        if profile_pixel_button(880, 425 - index * 42, 360, 38, row['username'], true)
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
        @profile_page -= 1 if profile_pixel_button(880, next_y, 170, 38, 'PREV') && @profile_page > 0
        @profile_page += 1 if profile_pixel_button(1070, next_y, 170, 38, 'NEXT') && @profile_page < last_page
        next_y -= 42
      end
      if profile_pixel_button(880, next_y, 360, 38, '+ ADD PROFILE')
        @profile_menu_open = false
        @progress_pending_action = :add_profile
        @progress_dirty = true
      end
    end
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_profile_text, scale_quality_enum: 0 }
  end

  def profile_pixel_button(x, y, w, h, text, raw = false)
    hover = @args.inputs.mouse.x >= x && @args.inputs.mouse.x < x + w && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = hover ? [0, 255, 255] : [0, 145, 145]
    rect(x, y, w, h, [0, 25, 25])
    border(x, y, w, h, color)
    display = raw ? text : translate(text)
    unless pixel_grid_text(:nest_profile_text, display, x + w / 2, y + 14, w - 4, color)
      if raw
        size = 33
        size -= 1 while size > 9 && DR.calcstringbox(display, size_px: size, font: SnakeNestLocalization::FONT)[0] > w - 12
        scene_primitives << { x: x + w / 2, y: y + h / 2 + 16, text: display, font: SnakeNestLocalization::FONT, size_px: size, r: color[0], g: color[1], b: color[2], alignment_enum: 1, primitive_marker: :label }
      else
        label(x + w / 2, y + h / 2 + 26, text, 21, color, 1)
      end
    end
    hit?(x, y, w, h)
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
      size = 54
      size -= 1 while size > 12 && DR.calcstringbox(name, size_px: size, font: SnakeNestLocalization::FONT)[0] > 660
      scene_primitives << { x: 640, y: y + 50, text: name, font: SnakeNestLocalization::FONT,
        size_px: size, r: 0, g: 190, b: 190, alignment_enum: 1, primitive_marker: :label }
      session_resume(row) if !@account_request && hit?(290, y, 700, 55)
    end
    @sessions_page -= 1 if button(230, 130, 140, 45, 'PREV', @sessions_page > 0 && !@account_request)
    @sessions_page += 1 if button(910, 130, 140, 45, 'NEXT', @sessions_page < max_page && !@account_request)
    account_open(:account_login) if button(400, 220, 480, 50, '+ ADD PROFILE', !@account_request)
    if button(520, 60, 240, 45, 'BACK', !@account_request)
      previous = rows.find { |row| row['id'] == @previous_account_id }
      if previous
        session_resume(previous)
      else
        account_open(:account_login)
      end
    end
    paragraph(110, 55, @account_message, 9, 1060) unless @account_message.to_s.empty?
  end
end
