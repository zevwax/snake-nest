# Trusted installation and per-process account lease. Installation keys are
# issued by the server's cryptographic RNG, never by DragonRuby's srand UUID.
module SnakeNestDevice
  DEVICE_FILE = 'snake_nest_installation.json'
  # Two frames further apart than this mean the loop itself was stopped.
  DEVICE_STALL_SECONDS = 5

  def device_url
    account_function_url('device')
  end

  def device_setup
    @device_request = nil
    @device_frame_at = nil
    @device_frame_suspended = false
    @device_sent_suspended = false
    @device_reclaim = false
    @device_lease = nil
    @device_trust_checked = false
    @device_installation = nil
    @device_auth_seen = nil
    @device_auth_asked = false
    @device_auth_settled = false
    @device_auth_requested_tick = nil
    begin
      raw = DR.read_file(DEVICE_FILE)
      data = DR.parse_json(raw) if raw && !raw.empty?
      if data.is_a?(Hash) && device_valid_uuid?(data['installation_id']) && device_valid_key?(data['installation_key'])
        @device_installation = data
      end
    rescue
      @device_installation = nil
    end
    device_send(:auto_login) if @device_installation
    device_auth_start
  end

  # A launch rests on the SN choice screen whatever the address probe
  # answers: a network that has started the game before and one that has
  # not meet the same choice of SIGN UP and SIGN IN. The probe is still
  # asked once per launch, after any trusted-device login has had its
  # say, but its answer only moves a still-untouched SIGN UP form the
  # player already opened over to SIGN IN.
  #
  # No answer counts as "not seen" and leaves SIGN UP in place, where the line
  # "Have an account? Sign in" is one click away. A probe that never comes back
  # is dropped after AUTH_PROBE_TICKS, and a transport that hands back no
  # request at all settles at once.
  AUTH_PROBE_TICKS = 120 # 2 s at the fixed 60 Hz

  def device_auth_start
    return if @device_auth_settled || @account_request || @account_token
    return unless [:auth_choice, :account_register, :account_login].include?(@screen)
    if @device_auth_asked
      return unless @device_auth_requested_tick && Kernel.tick_count - @device_auth_requested_tick > AUTH_PROBE_TICKS
      @device_request = nil if @device_action == :seen
      device_auth_conclude(nil)
      return
    end
    return if @device_request
    @device_auth_asked = true
    @device_auth_requested_tick = Kernel.tick_count
    device_send(:seen)
    device_auth_conclude(nil) if @device_request.nil?
  end

  def device_auth_conclude(seen)
    @device_auth_seen = seen == true
    @device_auth_settled = true
    return if @account_request || @account_token || @transition
    # The SN choice screen is where a launch rests: the probe answer no
    # longer claims it for a form. It only moves a pristine SIGN UP form
    # the player already opened over to SIGN IN.
    if @device_auth_seen && @screen == :account_register &&
          (@account_fields && @account_fields[:username].to_s.empty?)
      # The launch form is still pristine, so the seen address can claim it
      # for SIGN IN; a name already typed stays on SIGN UP.
      account_open(:account_login)
    end
  end

  def device_valid_uuid?(value)
    return false unless value.is_a?(String) && value.length == 36
    value.chars.each_with_index.all? { |c,i| [8,13,18,23].include?(i) ? c == '-' : ('0'..'9').include?(c) || ('a'..'f').include?(c) }
  end

  def device_valid_key?(value)
    value.is_a?(String) && value.length == 64 && value.chars.all? { |c| ('0'..'9').include?(c) || ('a'..'f').include?(c) }
  end

  def device_send(action, extra = {})
    return false if @device_request
    body = '{"action":' + account_json_string(action.to_s)
    if [:trust, :auto_login].include?(action)
      return false unless @device_installation
      body += ',"installation_id":' + account_json_string(@device_installation['installation_id'])
      body += ',"installation_key":' + account_json_string(@device_installation['installation_key'])
    end
    body += ',"lease_token":' + account_json_string(@device_lease) if @device_lease && [:trust,:heartbeat,:release,:list,:delete].include?(action)
    extra.each { |key,value| body += ',' + account_json_string(key) + ':' + account_json_string(value) }
    body += '}'
    @device_action = action
    @device_sent_suspended = @device_frame_suspended ? true : false
    @device_sent_at = Time.now.to_i
    @device_sent_tick = Kernel.tick_count
    @device_request = DR.http_post_body(device_url, body, account_headers(@account_token) + ["Content-Length: #{body.bytesize}"])
    true
  end

  def device_claim_login
    @device_lease = nil
    # The loading screen is itself the cover while the lease is claimed and
    # the progress copy loads; the menu is faded in from it afterwards.
    @screen = :account_loading
    @transition = nil
    device_send(:claim)
  end

  # The lease lapsed while the loop was asleep. Ask the server for it again
  # instead of throwing the player out: if another device took the account in
  # the meantime the refusal says so, and only then does the session end.
  def device_lease_renew(now)
    @device_deadline = nil
    @device_deadline_tick = nil
    @device_heartbeat_at = now + 25
    return if @device_request || !@account_token
    @device_reclaim = true
    device_send(:claim)
  end

  def device_login_failed(message)
    device_release if @device_lease && @account_token
    @account_token = nil
    @account_refresh_token = nil
    @device_lease = nil
    @transition = nil
    switch_screen(:account_login)
    @account_focus = :username
    DR.start_text_input
    @account_message = message
    @account_message_error = true
    error_notify(message)
  end

  def device_continue_login
    if @device_trust_checked
      if @device_installation
        device_send(:trust)
      else
        device_send(:new_installation)
      end
    else
      account_send(:get)
    end
  end

  def device_update
    now = Time.now.to_i
    # A hidden browser tab, a sleeping laptop and a switched phone stop the loop,
    # not the session: the gap between two frames is what tells a suspended loop
    # from a connection that went away while the game kept running.
    suspended = @device_frame_at.is_a?(Integer) && now - @device_frame_at > DEVICE_STALL_SECONDS
    @device_frame_at = now
    @device_frame_suspended = suspended
    if @device_logout_request && (@device_logout_request[:complete] || now - @device_logout_started > 15)
      DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/auth/v1/logout?scope=local", '{}', @device_logout_headers + ['Content-Length: 2'])
      @device_logout_request = nil
      @device_logout_headers = nil
    end
    if @device_lease && ((@device_deadline && now >= @device_deadline) || (@device_deadline_tick && Kernel.tick_count >= @device_deadline_tick))
      if suspended && @account_token
        device_lease_renew(now)
      else
        progress_cache_write(progress_snapshot_json, true) if @progress_loaded && @account_id
        progress_cloud_reset
        device_login_failed('Session expired. Please sign in again.')
        return
      end
    end
    if @device_request
      request = @device_request
      action = @device_action
      if request[:complete]
        @device_request = nil
        begin
          data = DR.parse_json(request[:response_data].to_s)
          if request[:http_response_code] != 200
            raise(data.is_a?(Hash) && data['error'].is_a?(String) ? data['error'] : 'Device service unavailable')
          end
          raise 'Invalid server response' unless data.is_a?(Hash)
          if action == :auto_login
            return unless [:auth_choice, :account_register, :account_login].include?(@screen) &&
                          !@account_request && !@account_token
            if data['trusted'] == true && device_valid_key?(data['lease_token']) && data['access_token'].is_a?(String) && data['refresh_token'].is_a?(String)
              @device_lease = data['lease_token']
              @device_deadline = @device_sent_at + 75
              @device_deadline_tick = (@device_sent_tick || Kernel.tick_count) + 75 * 60
              @device_heartbeat_at = now + 25
              account_response(:resume, data)
            end
          elsif action == :claim
            raise 'Someone is already playing on this account' unless data['claimed'] == true && device_valid_key?(data['lease_token'])
            @device_lease = data['lease_token']
            @device_deadline = @device_sent_at + 75
            @device_deadline_tick = (@device_sent_tick || Kernel.tick_count) + 75 * 60
            @device_heartbeat_at = now + 25
            if @device_reclaim
              # The account was already loaded: the pause only cost us the lease.
              @device_reclaim = false
            else
              device_continue_login
            end
          elsif action == :new_installation
            raise 'Invalid server response' unless device_valid_uuid?(data['installation_id']) && device_valid_key?(data['installation_key'])
            @device_installation = { 'installation_id' => data['installation_id'], 'installation_key' => data['installation_key'] }
            DR.write_file(DEVICE_FILE, '{"installation_id":' + account_json_string(data['installation_id']) + ',"installation_key":' + account_json_string(data['installation_key']) + '}')
            device_send(:trust)
          elsif action == :trust
            raise 'Device service unavailable' unless data['trusted'] == true
            account_send(:get)
          elsif action == :heartbeat
            raise 'Session expired. Please sign in again.' unless data['active'] == true
            @device_deadline = @device_sent_at + 75
            @device_deadline_tick = (@device_sent_tick || Kernel.tick_count) + 75 * 60
            @device_heartbeat_at = now + 25
          elsif action == :seen
            device_auth_conclude(data['seen'] == true)
          elsif action == :list
            @device_rows = data['devices'].is_a?(Array) ? data['devices'] : []
          elsif action == :delete
            device_send(:list)
          end
        rescue => e
          if action == :auto_login
            @account_message = e.message
            @account_message_error = true
            error_notify(@account_message) unless @account_message.empty?
          elsif action == :heartbeat
            if request[:http_response_code].to_i == 401 && @device_sent_suspended && @account_token
              # The lease ran out while the loop was asleep: ask for it again
              # before calling the session over.
              device_lease_renew(now)
            elsif request[:http_response_code].to_i == 401
              progress_cache_write(progress_snapshot_json, true) if @progress_loaded && @account_id
              progress_cloud_reset
              device_login_failed('Session expired. Please sign in again.')
            else
              @device_heartbeat_at = now + 5
            end
          elsif action == :seen
            # No toast for a background probe the player never asked for: the
            # launch simply opens SIGN UP as it does when the answer is missing.
            device_auth_conclude(nil)
          elsif [:claim,:new_installation,:trust].include?(action)
            @device_reclaim = false
            device_login_failed(e.message)
          else
            error_notify('Device service unavailable')
          end
        end
      elsif now - @device_sent_at > 15
        @device_request = nil
        if action == :heartbeat
          @device_heartbeat_at = now + 5
        elsif action == :seen
          device_auth_conclude(nil)
        elsif [:claim,:new_installation,:trust].include?(action)
          device_login_failed('Device service unavailable')
        end
      end
    elsif @device_lease && now >= (@device_heartbeat_at || 0)
      device_send(:heartbeat)
    end
    device_auth_start
  end

  def device_screen
    label(60, 625, 'TRUSTED DEVICES', 10, [0, 210, 210])
    rows = @device_rows || []
    last_page = [[((rows.length - 1) / 3).to_i, 0].max, 0].max
    @device_page = [[@device_page || 0, 0].max, last_page].min
    rows[(@device_page * 3), 3].to_a.each_with_index do |row, index|
      y = 555 - index * 145
      label(65, y, "IP: #{row['address']}", 6, [0, 190, 190])
      label(65, y - 27, "ID: #{row['installation_id']}", 6, [0, 190, 190])
      label(65, y - 54, "KEY: #{row['installation_key']}", 5, [0, 190, 190])
      if device_valid_uuid?(row['id']) && auth_submit_button(1030, y - 65, 180, 45, 'DELETE', !@device_request, :nest_settings_text)
        device_send(:delete, { 'device_id' => row['id'] })
      end
    end
    @device_page -= 1 if @device_page > 0 && auth_submit_button(300, 65, 180, 45, 'PREV', !@device_request, :nest_settings_text)
    @device_page += 1 if @device_page < last_page && auth_submit_button(800, 65, 180, 45, 'NEXT', !@device_request, :nest_settings_text)
    account_open(:account_settings) if auth_submit_button(530, 65, 220, 45, 'BACK', !@device_request, :nest_settings_text)
    auth_present_text(:nest_settings_text)
  end

  def device_release(revoke_auth = false)
    return unless @device_lease && @account_token
    body = '{"action":"release","lease_token":' + account_json_string(@device_lease) + '}'
    release = DR.http_post_body(device_url, body, account_headers(@account_token) + ["Content-Length: #{body.bytesize}"])
    if revoke_auth
      @device_logout_request = release
      @device_logout_headers = account_headers(@account_token)
      @device_logout_started = Time.now.to_i
    end
    @device_lease = nil
    @device_request = nil
  end
end
