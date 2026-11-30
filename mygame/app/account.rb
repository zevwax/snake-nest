# Account requests use the public API key and a player session; no service secrets live here.
module SnakeNestAccount
  AUTH_ROOT = 'https://ieypkiicvvnmvnvkxlea.supabase.co'

  def account_setup
    @account_fields = { email: '', password: '', username: '' }
    @account_focus = :email
    @account_message = ''
    @account_token = nil
    @account_refresh_token = nil
    @account_refresh_at = nil
    @account_id = nil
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

  def account_headers(token = nil)
    ["Content-Type: application/json", "apikey: #{Main::ONLINE_KEY}", "Authorization: Bearer #{token || Main::ONLINE_KEY}"]
  end

  def account_send(action, value = nil)
    return if @account_request
    if action == :register
      url = "#{AUTH_ROOT}/functions/v1/snake-nest-register"
      body = '{"email":' + account_json_string(@account_fields[:email].strip) + '}'
      token = nil
    elsif action == :login
      url = "#{AUTH_ROOT}/auth/v1/token?grant_type=password"
      body = '{"email":' + account_json_string(@account_fields[:email].strip) + ',"password":' + account_json_string(@account_fields[:password]) + '}'
      token = nil
    elsif action == :refresh || action == :resume
      return unless @account_refresh_token
      url = "#{AUTH_ROOT}/auth/v1/token?grant_type=refresh_token"
      body = '{"refresh_token":' + account_json_string(@account_refresh_token) + '}'
      token = nil
    else
      return unless @account_token
      url = "#{AUTH_ROOT}/functions/v1/snake-nest-account"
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
          @account_message = 'Invalid server response. Please retry.'
        end
      else
        if action == :refresh
          # Preserve the latest in-memory state before dropping expired credentials.
          progress_cache_write(progress_snapshot_json, true) if @progress_loaded && @account_id
          account_setup
          progress_cloud_reset
          @progress_pending_action = nil
          @transition = nil
          @screen = :auth_choice
          DR.stop_text_input
        end
        @account_message = 'Account request failed. Please retry.'
      end
    elsif Kernel.tick_count - @account_started > 1200
      @account_request = nil
      # Do not spin in a retry loop when a refresh request times out.
      @account_refresh_at = Kernel.tick_count + 3600 if @account_action == :refresh
      @account_message = 'Connection timed out. Check your internet and retry.'
    end
  end

  def account_response(action, data)
    case action
    when :register
      @account_message = 'If registration is available, check your email.'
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
          account_send(:get)
        else
          @account_message = ''
        end
      else
        @account_message = 'Account request failed. Please retry.'
      end
    when :get, :profile
      if data['id'] && data['email'] && data['username']
        @account_id = data['id']
        @account_confirmed_email = data['email']
        @account_fields[:email] = data['email']
        @account_fields[:username] = data['username']
        @account_message = ''
        session_remember
        if action == :get
          DR.stop_text_input
          progress_cloud_reset
          @transition = nil
          @screen = :account_loading
          progress_cloud_request(:load)
        end
      else
        @account_token = nil
        @account_message = 'Account request failed. Please retry.'
      end
    when :username
      @account_fields[:username] = data['username']
      session_remember
      @account_message = 'Username changed.'
    when :password
      @account_fields[:password] = @account_pending_value
      @account_message = 'Password changed.'
    when :email
      @account_fields[:email] = @account_confirmed_email
      @account_message = 'Confirm your email change by email.'
    end
  end

  def account_open(screen)
    @account_message = ''
    @account_focus = :email
    DR.start_text_input if screen == :account_login || screen == :account_register || screen == :account_settings
    DR.stop_text_input if screen == :auth_choice
    switch_screen(screen)
    account_send(:profile) if screen == :account_settings && @account_token
  end

  def account_text_input
    return if @account_request || !@account_focus
    value = @account_fields[@account_focus] || ''
    if @args.inputs.keyboard.key_down.backspace && !value.empty?
      value = value[0...-1]
    end
    @args.inputs.text.each do |input|
      input.chars.each do |char|
        # Account identifiers and generated passwords are ASCII.
        value += char if char.ord >= 33 && char.ord <= 126 && value.length < 128
      end
    end
    @account_fields[@account_focus] = value
  end

  def account_field(x, y, name, field, width = 820)
    rect(x, y - 8, width, 73, [0, 25, 25])
    border(x, y - 8, width, 73, @account_focus == field ? [0, 255, 255] : [0, 110, 110])
    label(x, y + 99, name, 12)
    # Display the complete value over up to three lines.
    shown = @account_fields[field] || ''
    3.times do |line|
      part = shown[line * 43, 43]
      label(x + 10, y + 58 - line * 22, part, 11) if part && !part.empty?
    end
    @account_focus = field if hit?(x, y - 8, width, 73)
  end

  def auth_choice_screen
    frame('ACCOUNT', 'SIGN IN OR CREATE ACCOUNT')
    account_open(:accounts) if button(420, 470, 440, 58, 'CHOOSE ACCOUNT', !sessions_read.empty?)
    account_open(:account_login) if button(420, 385, 440, 58, 'SIGN IN')
    account_open(:account_register) if button(420, 300, 440, 58, 'CREATE ACCOUNT')
    switch_screen(:quit) if button(500, 190, 280, 50, 'EXIT')
    set_language(@language == 'ru' ? 'en' : 'ru') if button(1080, 590, 160, 45, @language == 'ru' ? 'ENGLISH' : 'РУССКИЙ')
  end

  def account_login_screen
    frame('SIGN IN', 'EMAIL AND PASSWORD')
    account_text_input
    account_field(200, 510, 'EMAIL', :email, 880)
    account_field(200, 385, 'PASSWORD', :password, 880)
    account_send(:login) if button(400, 230, 480, 50, 'SIGN IN', !@account_request)
    account_open(:auth_choice) if button(480, 140, 320, 45, 'BACK', !@account_request)
    paragraph(180, 105, @account_message, 10, 930)
  end

  def account_register_screen
    frame('CREATE ACCOUNT', 'EMAIL ONLY')
    account_text_input
    account_field(200, 490, 'EMAIL', :email, 880)
    account_send(:register) if button(400, 340, 480, 50, 'CREATE ACCOUNT', !@account_request)
    account_open(:auth_choice) if button(480, 240, 320, 45, 'BACK', !@account_request)
    paragraph(180, 180, @account_message, 10, 930)
  end

  def account_settings_screen
    frame('ACCOUNT', 'ACCOUNT DETAILS')
    account_text_input
    label(115, 625, "ID: #{@account_id}", 11)
    account_field(115, 500, 'USERNAME', :username, 800)
    account_send(:username, @account_fields[:username]) if button(935, 492, 220, 44, 'SAVE', !@account_request)
    account_field(115, 380, 'EMAIL', :email, 800)
    account_send(:email, @account_fields[:email].strip) if button(935, 372, 220, 44, 'SAVE', !@account_request)
    account_field(115, 260, 'PASSWORD', :password, 800)
    account_send(:password, @account_fields[:password]) if button(935, 252, 220, 44, 'SAVE', !@account_request)
    paragraph(120, 220, @account_message, 9, 1000)
    if button(160, 95, 230, 45, 'BACK', !@account_request)
      DR.stop_text_input
      switch_screen(:settings)
    end
    if button(440, 95, 400, 45, 'SWITCH ACCOUNT', !@account_request)
      @progress_pending_action = :switch_account
      @progress_dirty = true
    end
    if button(890, 95, 230, 45, 'SIGN OUT', !@account_request)
      @progress_pending_action = :sign_out
      @progress_dirty = true
    end
  end
end
