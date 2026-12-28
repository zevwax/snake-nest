# Account requests use the public API key and a player session; no service secrets live here.
module SnakeNestAccount
  # Reward and marker share the same account snapshot; a retry or reload never
  # creates a second voucher after it was earned (even if later lost in play).
  def grant_hacker_email_voucher
    return false unless @progress_loaded && @account_id && !(@account_confirmed_email || '').empty?
    return false if @glitch_reward_granted
    return false unless @foils.is_a?(Array) && @foils.length < 10000
    @foils << 'glitch_hacker'
    glossary_discover('glitch_hacker')
    @glitch_reward_granted = true
    @progress_dirty = true
    voucher_record_hacker_reward
    true
  end

  # Match the server's basic address shape without a regex (mruby has none).
  def hacker_voucher_email_valid?(value)
    return false unless value.is_a?(String)
    email = value.strip
    return false if email.empty? || email.bytesize > 254 || email.downcase.end_with?('@snake-nest.invalid')
    return false if email.chars.any? { |c| c == ' ' || c == "\t" || c == "\n" || c == "\r" || c == "\v" || c == "\f" }
    parts = email.split('@')
    return false unless parts.length == 2 && !parts[0].empty? && !parts[1].empty? && email.chars.count { |c| c == '@' } == 1
    domain = parts[1]
    dot = domain.index('.')
    !dot.nil? && dot > 0 && dot < domain.bytesize - 1
  end

  # The reminder covers the top of the menu, where the wordmark sits.
  def password_reminder_active?
    !@account_id.nil? && (@account_confirmed_email || '').empty? && (playtime_total || 0) >= 420
  end

  # The reminder sits in the lower-left corner the drop leaves free for it,
  # under the menu buttons and over the scenery: the voucher it grants on the
  # left, the field and the button that sends the address on the right.
  REMINDER_X = 104
  REMINDER_Y = 96
  REMINDER_W = 408
  REMINDER_H = 210

  # Email reminder artwork is interactive, but is not a card tooltip target.
  def password_reminder
    return unless password_reminder_active?
    rect(REMINDER_X, REMINDER_Y, REMINDER_W, REMINDER_H, [0, 15, 15])
    border(REMINDER_X, REMINDER_Y, REMINDER_W, REMINDER_H, [0, 190, 190])
    menu_pixel_text('LINK YOUR EMAIL TO YOUR ACCOUNT', REMINDER_X + REMINDER_W / 2,
                    REMINDER_Y + REMINDER_H - 34, REMINDER_W - 12, [0, 220, 220])
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: :nest_menu_text, scale_quality_enum: 0 }
    # The reward is a voucher, not a foil of the collection: the art shows the
    # voucher the linked address grants. It still answers the cursor like any
    # card - only its tooltip would cover the very form it is advertising.
    voucher(REMINDER_X + 12, REMINDER_Y + 4, 'glitch_hacker', Main::CARD_W, Main::CARD_H,
            true, false, :email_hacker_preview, false)
    account_text_input if @account_focus == :email
    label(REMINDER_X + 122, REMINDER_Y + 110, 'Email:', 13, [0, 220, 220])
    editor_draw(:email, REMINDER_X + 122, REMINDER_Y + 62, 272, 34, 26)
    DR.start_text_input if @account_focus == :email
    enabled = !@account_request && hacker_voucher_email_valid?(@account_fields[:email])
    account_send(:link_email, @account_fields[:email].strip) if account_field_submit?(:email, auth_submit_button(REMINDER_X + 122, REMINDER_Y + 16, 272, 34, 'GET HACKER VOUCHER', enabled), enabled)
    auth_present_text
    paragraph(REMINDER_X, REMINDER_Y - 46, @account_message, 9, REMINDER_W) unless @account_message.to_s.empty? || @account_message_error
  end

  AUTH_ROOT = 'https://ieypkiicvvnmvnvkxlea.supabase.co'

  # A browser throws away any answer that comes from another host without CORS
  # headers, and the Supabase functions send none of them, so the web build asks
  # the door function instead: it answers with the headers and forwards the body
  # to the same function. A desktop build has its own socket and asks the
  # function directly.
  CORS_DOOR = 'snake-nest-cors'

  def account_function_url(name)
    path = account_direct_build? ? "snake-nest-#{name}" : "#{CORS_DOOR}?to=#{name}"
    "#{AUTH_ROOT}/functions/v1/#{path}"
  end

  def account_direct_build?
    return false if DR.platform?(:web)
    DR.platform?(:desktop) ? true : false
  rescue StandardError
    false
  end

  def account_public_email(value)
    email = value.is_a?(String) ? value : ''
    email.downcase.end_with?('@snake-nest.invalid') ? '' : email
  end

  def account_setup
    @device_trust_checked = false
    @account_fields = { email: '', password: '', username: '' }
    @editor_field = nil
    @editor_drag = false
    @account_focus = :username
    @account_message = ''
    @account_message_error = false
    @account_token = nil
    @account_refresh_token = nil
    @account_refresh_at = nil
    @account_id = nil
    @account_passwordless = false
    @password_sent_email = nil
    @account_confirmed_email = ''
    @account_request = nil
    @account_action = nil
  end

  # JSON encoder for text fields, including quotes and backslashes.
  def account_json_string(value)
    result = '"'
    value.to_s.chars.each do |char|
      code = char.ord
      if char == '"' || char == '\\'
        result += '\\' + char
      elsif code < 32
        hex = code.to_s(16)
        hex = '0' + hex if hex.length == 1
        result += '\\u00' + hex
      else
        result += char
      end
    end
    result + '"'
  end

  # Guards every request that ships the password field to the server.
  def account_password_carries_space?(action)
    return false unless [:name_login, :login, :password].include?(action)
    value = @account_fields.is_a?(Hash) ? (@account_fields[:password] || '') : ''
    bytes = value.bytes
    return true if bytes.include?(32)
    # A no-break space (UTF-8 0xC2 0xA0) is a space too.
    bytes.each_with_index.any? { |byte, i| byte == 194 && bytes[i + 1] == 160 }
  end

  def account_headers(token = nil)
    headers = ["Content-Type: application/json", "apikey: #{Main::ONLINE_KEY}", "Authorization: Bearer #{token || Main::ONLINE_KEY}"]
    headers << "x-snake-lease: #{@device_lease}" if @device_lease && token
    headers
  end

  def account_send(action, value = nil)
    return if @account_request
    return if action == :password && (@account_confirmed_email || '').empty?
    if account_password_carries_space?(action)
      # The field turns a typed space into an underscore, so only a stale value can land here.
      @account_message = 'Spaces are not allowed in the password. Use _ instead.'
      @account_message_error = true
      error_notify(@account_message)
      return
    end
    if [:name_register, :name_check, :name_login].include?(action)
      url = account_function_url('name-auth')
      kind = action == :name_register ? 'register' : (action == :name_check ? 'check' : 'login')
      # Names are lowercase words: a stray space or a capital the server would
      # reject anyway is trimmed here instead of turning into "HTTP 400".
      name = (@account_fields[:username] || '').to_s.strip.downcase
      body = '{"action":' + account_json_string(kind) + ',"username":' + account_json_string(name)
      body += ',"password":' + account_json_string(@account_fields[:password]) if action == :name_login
      body += '}'
      token = nil
    elsif action == :register
      url = account_function_url('register')
      body = '{"email":' + account_json_string(@account_fields[:email].strip) + '}'
      token = nil
    elsif action == :login
      url = account_function_url('login')
      body = '{"username":' + account_json_string(@account_fields[:username].strip) + ',"password":' + account_json_string(@account_fields[:password]) + '}'
      token = nil
    elsif action == :refresh || action == :resume
      return unless @account_refresh_token
      url = "#{AUTH_ROOT}/auth/v1/token?grant_type=refresh_token"
      body = '{"refresh_token":' + account_json_string(@account_refresh_token) + '}'
      token = nil
    else
      return unless @account_token
      url = account_function_url('account')
      body = '{"action":' + account_json_string(action == :profile ? 'get' : action.to_s)
      body += ',"value":' + account_json_string(value) unless value.nil?
      body += '}'
      token = @account_token
    end
    @account_request = DR.http_post_body(url, body, account_headers(token) + ["Content-Length: #{body.bytesize}"])
    @account_action = action
    @account_pending_value = value
    @account_started = Kernel.tick_count
    @account_message = 'Connecting...'
    @account_message_error = false
  end

  def account_update
    return unless @account_request
    if @account_request[:complete]
      request = @account_request
      action = @account_action
      @account_request = nil
      if request[:http_response_code] == 200
        begin
          data = DR.parse_json(request[:response_data].to_s)
          account_response(action, data)
        rescue
          if action == :resume || action == :get
            @transition = nil
            switch_screen(:account_login)
            @account_focus = :username
            DR.start_text_input
          end
          @account_message = 'Invalid server response. Please retry.'
          @account_message_error = true
          error_notify(@account_message)
        end
      else
        if action == :resume || action == :get
          @transition = nil
          switch_screen(:account_login)
          @account_focus = :username
          DR.start_text_input
        elsif action == :refresh
          # Preserve the latest in-memory state before dropping expired credentials.
          progress_cache_write(progress_snapshot_json, true) if @progress_loaded && @account_id
          account_setup
          progress_cloud_reset
          @progress_pending_action = nil
          @transition = nil
          switch_screen(:auth_choice)
          DR.stop_text_input
        end
        code = request[:http_response_code].to_i
        @account_message = code > 0 ? translate('Account request failed (HTTP %{code}). Please retry.').gsub('%{code}', code.to_s) : 'Account request failed. Check your connection and retry.'
        note = account_server_note(request[:response_data])
        @account_message = "#{@account_message} #{note}" unless note.empty?
        @account_message_error = true
        error_notify(@account_message)
      end
    elsif Kernel.tick_count - @account_started > 1200
      @account_request = nil
      # Do not spin in a retry loop when a refresh request times out.
      @account_refresh_at = Kernel.tick_count + 3600 if @account_action == :refresh
      if @account_action == :resume || @account_action == :get
        @transition = nil
        switch_screen(:account_login)
        @account_focus = :username
        DR.start_text_input
      end
      @account_message = 'Connection timed out. Check your internet and retry.'
      @account_message_error = true
      error_notify(@account_message)
    end
  end

  # A refusal comes with one short sentence from the server; repeating it on
  # screen turns "HTTP 400" into something the player can act on.
  def account_server_note(data)
    # The engine's mruby has no Regexp constant, so a regex literal would stop
    # the frame here; the whitespace is folded by hand instead.
    collapsed = ''
    pending_space = false
    data.to_s.chars.each do |char|
      code = char.ord
      if code == 32 || (code >= 9 && code <= 13)
        pending_space = true unless collapsed.empty?
      else
        collapsed << ' ' if pending_space
        pending_space = false
        collapsed << char
      end
    end
    text = collapsed.strip
    return '' if text.empty?
    parsed = begin
      DR.parse_json(text)
    rescue StandardError
      nil
    end
    if parsed.is_a?(Hash) && parsed['error'].is_a?(String) && !parsed['error'].empty?
      text = parsed['error']
    end
    text = text[0, 110].strip
    return '' if text.empty?
    text = text[0, 107] + '...' if text.length > 107
    "(#{text})"
  end

  def account_response(action, data)
    case action
    when :register
      if data['sent'] == true
        account_open(:account_login)
        @account_message = 'Check your email for your account details.'
        @account_message_error = false
      else
        @account_message = 'Registration could not be completed. If you have an account, sign in.'
        @account_message_error = true
        error_notify(@account_message)
      end
    when :name_register, :name_check, :name_login
      if action == :name_check && data['password_required'] == true
        @account_fields[:password] = ''
        @password_sent_email = data['password_sent_email'].is_a?(String) ? data['password_sent_email'] : nil
        # The password screen arrives through the transition, never as an
        # instant jump: its first frames open the password field's own
        # texture, and the covered middle of the transition stretches until
        # the destination has rendered long enough for that to be done, so
        # the checkerboard of a fresh texture is never what meets the eye.
        @transition = nil
        account_open(:account_password, ready_frames: Main::TRANSITION_PHASE_TICKS)
      else
        @account_fields[:username] = data['username'] if data['username'].is_a?(String)
        account_response(:login, data)
      end
    when :login, :refresh, :resume
      token = data['access_token']
      refresh = data['refresh_token']
      if token && !token.empty? && refresh && !refresh.empty?
        @account_token = token
        @account_refresh_token = refresh
        duration = (data['expires_in'] || 3600).to_i
        @account_refresh_at = Kernel.tick_count + [duration - 120, 60].max * 60
        session_remember if action == :refresh || action == :resume
        if action == :login || action == :resume
          action == :resume && @device_lease ? account_send(:get) : device_claim_login
        else
          @account_message = ''
          @account_message_error = false
        end
      else
        if action == :resume
          @transition = nil
          switch_screen(:account_login)
          @account_focus = :username
          DR.start_text_input
        end
        @account_message = 'Account request failed. Please retry.'
        @account_message_error = true
        error_notify(@account_message)
      end
    when :get, :profile
      if data['id'] && data['email'] && data['username']
        @account_id = data['id']
        @account_passwordless = data['passwordless'] == true
        @account_confirmed_email = account_public_email(data['email'])
        @account_fields[:email] = @account_confirmed_email
        @account_fields[:username] = data['username']
        @account_message = ''
        @account_message_error = false
        session_remember
        if action == :get
          DR.stop_text_input
          progress_cloud_reset
          @progress_enter_menu = true
          # The loading screen is itself the cover while the progress copy
          # loads, and a fast answer cancels straight into the menu fade
          # from it (progress_apply_loaded), so it is entered at once.
          @transition = nil
          @screen = :account_loading
          progress_cloud_request(:load)
        end
      else
        @account_token = nil
        if action == :get
          @transition = nil
          switch_screen(:account_login)
          @account_focus = :username
          DR.start_text_input
        end
        @account_message = 'Account request failed. Please retry.'
        @account_message_error = true
        error_notify(@account_message)
      end
    when :username
      @account_fields[:username] = data['username']
      session_remember
      @account_message = 'Username changed.'
      @account_message_error = false
    when :password
      @account_passwordless = false
      @account_fields[:password] = @account_pending_value
      @account_message = 'Password changed.'
      @account_message_error = false
    when :link_email
      if data['linked'] == true && data['email'].is_a?(String) && !data['email'].empty?
        @account_confirmed_email = data['email']
        @account_fields[:email] = data['email']
        @account_passwordless = false
        hacker_email_linked
        grant_hacker_email_voucher
        @account_message = 'Your login details were sent to your email.'
        @account_message_error = false
        session_remember
      else
        @account_message = 'Account request failed. Please retry.'
        @account_message_error = true
        error_notify(@account_message)
      end
    when :email
      @account_fields[:email] = @account_confirmed_email
      @account_message = 'Confirm your email change by email.'
      @account_message_error = false
    end
  end

  def account_open(screen, ready_frames: 0)
    @account_message = ''
    @account_message_error = false
    @account_focus = screen == :account_password ? :password : :username
    # Every visit starts with the password hidden behind the crossed eye, on the
    # sign-in screen and in the profile alike.
    @password_visible = nil if screen == :account_password || screen == :account_settings
    @editor_field = nil
    DR.start_text_input if screen == :account_login || screen == :account_password || screen == :account_register || screen == :account_settings
    DR.stop_text_input if screen == :auth_choice
    switch_screen(screen, ready_frames: ready_frames)
    account_send(:profile) if screen == :account_settings && @account_token
  end

  # The engine only delivers args.inputs.text while text input is armed, and it
  # stops arming on its own when focus moves. Arm it on every frame that shows
  # an account field, so a screen reached through a breadcrumb still types.
  def account_text_input
    DR.start_text_input
    editor_update
  end

  def account_field(x, y, name, field, width = 580, masked = false)
    # Keep the caption to the left of the field, vertically centered.
    account_grid_label(translate(name) + ':', x - 20, y + 18, 2, x - 30)
    editor_draw(field, x, y - 8, width, 73, 33, masked)
  end

  # Authentication forms intentionally contain only the requested fields and actions.
  def auth_inline_field(y, name, field, box_width = 500)
    caption = translate(name)
    width = editor_chars(caption).length * 6 * 2.0
    unless pixel_grid_text(:nest_auth_text, caption, 380 - width / 2, y + 18, 360, [0, 190, 190])
      label(380, y + 50, name, 13, [0, 190, 190], 2)
    end
    editor_draw(field, 410, y, box_width, 56, 36, field == :password && !@password_visible)
  end

  # A crossed eye hides the password, an open eye shows it. The box sits between
  # the password field and CHECK, and clicking it leaves the field focused.
  EYE_BOX = SnakeNestUiCheckbox::CHECKBOX_PX * 2
  AUTH_FIELD_H = 56

  # The eye is centered on the field it belongs to, so it stands in the same row
  # as the caption, the text and the CHECK button.
  def password_eye_toggle(x, field_y, field_h = AUTH_FIELD_H)
    y = field_y + (field_h - EYE_BOX) / 2
    if hit?(x - 2, y, EYE_BOX + 4, EYE_BOX)
      @password_visible = !@password_visible
      play_card_sound
    end
    hover = checkbox_hovered?(x - 2, y)
    folder = 'sprites/nest/ui/checkboxes/eye/'
    art = @password_visible ? (hover ? 'checked_hover' : 'checked') : (hover ? 'unchecked_hover' : 'unchecked')
    scene_primitives << { x: x - 2, y: y, w: EYE_BOX, h: EYE_BOX, path: "#{folder}#{art}.png",
                          scale_quality_enum: 0 }
  end

  def auth_submit_button(x, y, w, h, text, enabled, target = :nest_auth_text)
    hit_width = [w, ui_button_width(text, false, w)].max
    hit_x = x + (w - hit_width) / 2
    hover = @args.inputs.mouse.x >= hit_x && @args.inputs.mouse.x < hit_x + hit_width && @args.inputs.mouse.y >= y && @args.inputs.mouse.y < y + h
    color = enabled ? (hover ? [0, 255, 255] : [0, 145, 145]) : [0, 65, 65]
    ui_button_background(x, y, w, h, text, color)
    unless pixel_grid_text(target, translate(text), x + w / 2, y + (h - 8 * 2.0) / 2.0, hit_width - 4, color, ink_centered: true)
      label(x + w / 2, y + h / 2 + 13, text, 21, color, 1, ink_centered: true)
    end
    button_hover_sfx(x, y, w, h, text, hover, enabled)
    clicked = enabled && hit?(hit_x, y, hit_width, h)
    button_click_sfx if clicked
    clicked
  end

  # Enter submits only the focused field's adjacent action, with the same
  # enabled state as a click. key_down prevents repeated submissions while held.
  def account_field_submit?(field, clicked, enabled)
    return false unless enabled && !@transition && !@progress_pending_action
    keys = @args.inputs.keyboard.key_down
    clicked || (@account_focus == field && (keys.enter || keys.kp_enter))
  end

  def auth_present_text(target = :nest_auth_text)
    scene_primitives << { x: 0, y: 0, w: 1280, h: 720, path: target, scale_quality_enum: 0 }
  end

  def auth_link(x, y, text)
    # The documented hover colour goes through the palette like every other
    # colour the operator names; it is never locked to the raw value.
    hover = @args.inputs.mouse.x >= x - 250 && @args.inputs.mouse.x < x + 250 &&
            @args.inputs.mouse.y >= y - 22 && @args.inputs.mouse.y < y + 10
    label(x, y + 20, text, 9, hover ? [0, 255, 255] : [0, 145, 145], 1)
    hit?(x - 250, y - 22, 500, 32)
  end

  def auth_choice_screen
    menu_logo
    # The list of the start menu sits in the middle of the lower half: its own
    # centre is halfway between the bottom edge of the screen and its centre.
    with_button_group(['SIGN UP', 'SIGN IN', 'SETTINGS']) do
      account_open(:account_register) if auth_submit_button(400, 195, 480, 56, 'SIGN UP', !@account_request && !@device_request)
      account_open(:account_login) if auth_submit_button(400, 110, 480, 56, 'SIGN IN', !@account_request && !@device_request)
      # The settings of the game stand in the SN section itself: language
      # and volumes can be chosen before any account exists, and the
      # first sign-in then lands them on the account.
      switch_screen(:settings) if auth_submit_button(400, 25, 480, 56, 'SETTINGS', true)
    end
    auth_present_text
  end

  def account_login_screen
    account_text_input
    auth_inline_field(420, 'Name:', :username)
    auth_placeholder(:username, 420)
    account_send(:name_check) if account_field_submit?(:username, auth_submit_button(925, 420, 180, 56, 'CHECK', !@account_request), !@account_request)
    account_open(:account_register) if !@account_request && auth_link(640, 365, "Don't have an account? Sign up")
    # The switch of the resources drop, the same 12x12 box at 2x that the
    # settings row and the password eye use: its own frame and hover art instead
    # of a hand-drawn square, and the same hit area as what is on screen.
    if checkbox(420, 277, @device_trust_checked, !@account_request)
      @device_trust_checked = !@device_trust_checked
    end
    label(420 + checkbox_size + 12, 302, 'Trust this device', 9, [0, 190, 190])
    paragraph(180, 240, @account_message, 9, 920) unless @account_message.to_s.empty? || @account_message_error
    auth_present_text
  end

  def account_password_screen
    account_text_input
    unless (@password_sent_email || '').empty?
      paragraph(180, 510, translate('We sent your password to: %{email}').gsub('%{email}', @password_sent_email), 9, 920)
    end
    auth_inline_field(420, 'Password:', :password, 460)
    password_eye_toggle(878, 420)
    account_send(:name_login) if account_field_submit?(:password, auth_submit_button(925, 420, 180, 56, 'CHECK', !@account_request), !@account_request)
    account_open(:account_register) if !@account_request && auth_link(640, 365, "Don't have an account? Sign up")
    paragraph(180, 300, @account_message, 9, 920) unless @account_message.to_s.empty? || @account_message_error
    auth_present_text
  end

  def auth_placeholder(field, y)
    return unless (@account_fields[field] || '').empty?
    text = 'user_1234'
    pixel_grid_text(:nest_auth_text, text, 414 + editor_chars(text).length * 6, y + 20, 494, [0, 80, 80])
  end

  def account_register_screen
    account_text_input
    auth_inline_field(420, 'Name:', :username)
    auth_placeholder(:username, 420)
    account_send(:name_register) if account_field_submit?(:username, auth_submit_button(925, 420, 180, 56, 'PLAY', !@account_request), !@account_request)
    account_open(:account_login) if !@account_request && auth_link(640, 365, 'Have an account? Sign in')
    paragraph(180, 300, @account_message, 9, 920) unless @account_message.to_s.empty? || @account_message_error
    auth_present_text
  end

  def account_grid_label(text, x, bottom, align = 0, max_width = 800, color = [0, 220, 220])
    value = translate(text)
    width = editor_chars(value).length * 6 * 2.0
    center = align == 2 ? x - width / 2 : (align == 1 ? x : x + width / 2)
    unless pixel_grid_text(:nest_settings_text, value, center, bottom, max_width, color)
      label(x, bottom + 26, text, 10, color, align)
    end
  end

  def account_settings_screen
    if (@account_confirmed_email || '').empty? && @account_focus == :password
      @account_focus = nil
      @editor_field = nil
    end
    account_text_input
    account_grid_label("ID: #{@account_id}", 115, 600, 0, 700)
    account_grid_label(playtime_label, 1160, 600, 2, 320, [0, 190, 190])
    with_button_group(['SAVE', 'ADD']) do
      account_field(335, 500, 'USERNAME', :username, 580)
      account_send(:username, @account_fields[:username]) if account_field_submit?(:username, auth_submit_button(935, 492, 220, 73, 'SAVE', !@account_request, :nest_settings_text), !@account_request)
      account_field(335, 380, 'EMAIL', :email, 580)
      account_send(:link_email, @account_fields[:email].strip) if account_field_submit?(:email, auth_submit_button(935, 372, 220, 73, (@account_confirmed_email || '').empty? ? 'ADD' : 'SAVE', !@account_request, :nest_settings_text), !@account_request)
      if (@account_confirmed_email || '').empty?
        account_grid_label(translate('PASSWORD') + ':', 315, 278, 2, 305)
        account_grid_label('LINK YOUR EMAIL TO SET A PASSWORD', 335, 278, 0, 580)
      else
        account_field(335, 260, 'PASSWORD', :password, 550, !@password_visible)
        password_eye_toggle(897, 252, 73)
        account_send(:password, @account_fields[:password]) if account_field_submit?(:password, auth_submit_button(935, 252, 220, 73, @account_passwordless ? 'ADD' : 'SAVE', !@account_request, :nest_settings_text), !@account_request)
      end
    end
    paragraph(120, 220, @account_message, 9, 1000) unless @account_message_error
    if auth_submit_button(440, 155, 400, 45, 'TRUSTED DEVICES', !@account_request && !@device_request, :nest_settings_text)
      @device_rows = []
      @device_page = 0
      device_send(:list)
      DR.stop_text_input
      switch_screen(:account_devices)
    end
    if auth_submit_button(440, 95, 400, 45, 'SWITCH ACCOUNT', !@account_request, :nest_settings_text)
      @progress_pending_action = :switch_account
      @progress_dirty = true
    end
    if auth_submit_button(890, 95, 230, 45, 'SIGN OUT', !@account_request, :nest_settings_text)
      @progress_pending_action = :sign_out
      @progress_dirty = true
    end
    auth_present_text(:nest_settings_text)
  end
end
