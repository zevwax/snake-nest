module SnakeNestRelease
  # The working version (wv) marks the build that ships: it feeds the stamp at
  # the bottom of the screen, the archive name and the online gate. Only the
  # operator moves it, by /v+, /vv, /wv+, /vXXXX or /wvXXXX; never on your own.
  # It may go up, down or skip (0005, 0100, ...).
  #
  # It is not the published version: public.snake_nest_release.latest_version is
  # the operator's lv, a separate number moved only by /lv+ and /lvXXXX. A build
  # may start an online match when its number is not below that row (wv >= lv).
  CLIENT_VERSION = 41

  def release_setup
    @release_latest = nil
    @release_url = nil
    @release_next_check = 0
    raw = DR.read_file('snake_nest_release.json')
    release_apply(DR.parse_json(raw), false) if raw && !raw.empty?
  rescue
    @release_latest = nil
  end

  def release_outdated?
    @release_latest && @release_latest > CLIENT_VERSION
  end

  def release_available?
    @release_latest && !release_outdated?
  end

  def release_refresh
    return if @release_request
    @release_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/snake_nest_version", '{}',
      account_headers + ['Content-Length: 2'])
    @release_started = Kernel.tick_count
  end

  def release_update
    if @release_request
      if @release_request[:complete]
        request = @release_request
        @release_request = nil
        @release_error = true
        if request[:http_response_code] == 200
          begin
            data = DR.parse_json(request[:response_data].to_s)
            release_apply(data)
            @release_error = false
          rescue
            # Keep the last known release on temporary network failures.
          end
        end
        error_notify('Version check failed. Check connection.') if @release_error
        @release_next_check = Kernel.tick_count + 3600
      elsif Kernel.tick_count - @release_started > 1200
        @release_request = nil
        @release_error = true
        error_notify('Version check failed. Check connection.')
        @release_next_check = Kernel.tick_count + 3600
      end
    elsif Kernel.tick_count >= (@release_next_check || 0)
      release_refresh
    end
  end

  def release_apply(data, persist = true)
    raise 'Invalid release' unless data.is_a?(Hash) && data['latest_version'].is_a?(Numeric) && data['latest_version'].to_i.between?(1, 9999)
    url = data['download_url']
    @release_latest = data['latest_version'].to_i
    @release_url = url.is_a?(String) && url.start_with?('https://') && url.length <= 2048 ? url : nil
    if persist
      body = '{"latest_version":' + @release_latest.to_s + ',"download_url":' + (@release_url ? account_json_string(@release_url) : 'null') + '}'
      DR.write_file('snake_nest_release.json', body)
    end
  end

  # The banner takes the lower-right corner the drop leaves free for it, mirror
  # to the email reminder on the other side of the menu buttons.
  BANNER_X = 806
  BANNER_Y = 112
  BANNER_W = 380
  BANNER_H = 152

  def release_banner
    return unless release_outdated?
    rect(BANNER_X, BANNER_Y, BANNER_W, BANNER_H, [0, 0, 0])
    border(BANNER_X, BANNER_Y, BANNER_W, BANNER_H, [0, 190, 190])
    centre = BANNER_X + BANNER_W / 2
    label(centre, BANNER_Y + 138, 'NEW VERSION AVAILABLE', 11, [0, 220, 220], 1)
    label(centre, BANNER_Y + 112, 'DOWNLOAD THE LATEST', 11, [0, 220, 220], 1)
    label(centre, BANNER_Y + 86, 'ONLINE IS DISABLED', 9, [0, 180, 180], 1)
    label(centre, BANNER_Y + 64, 'UNTIL YOU UPDATE', 9, [0, 180, 180], 1)
    label(centre, BANNER_Y + 34, 'CLICK TO DOWNLOAD', 9, [0, 150, 150], 1)
    $gtk.openurl(@release_url) if @release_url && hit?(BANNER_X, BANNER_Y, BANNER_W, BANNER_H)
  end

  # How many players hold a live account lease right now: the left end of the
  # same row the profile badge hangs on the right end of. The menu polls it
  # while it is up; a failed check keeps the last known number and stays
  # silent, because the counter is decoration, not a gate.
  PLAYERS_ONLINE_X = 40
  PLAYERS_ONLINE_Y = 601

  def players_online_refresh
    return if @players_online_request
    @players_online_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/snake_nest_players_online", '{}',
      account_headers + ['Content-Length: 2'])
    @players_online_started = Kernel.tick_count
  end

  def players_online_update
    if @players_online_request
      if @players_online_request[:complete]
        request = @players_online_request
        @players_online_request = nil
        if request[:http_response_code] == 200
          begin
            data = DR.parse_json(request[:response_data].to_s)
            @players_online = data['online'].to_i if data.is_a?(Hash) && data['online'].is_a?(Numeric)
          rescue StandardError
            # Keep the last known count on a malformed answer.
          end
        end
        @players_online_next = Kernel.tick_count + 600
      elsif Kernel.tick_count - @players_online_started.to_i > 1200
        @players_online_request = nil
        @players_online_next = Kernel.tick_count + 600
      end
    elsif [:menu, :sn_menu].include?(@screen) && Kernel.tick_count >= (@players_online_next || 0)
      players_online_refresh
    end
  end

  def players_online_label
    return if @players_online.nil?
    text = translate('Players online: %{count}').gsub('%{count}', @players_online.to_s)
    label(PLAYERS_ONLINE_X, PLAYERS_ONLINE_Y, text, 12, [0, 170, 170], 0)
  end
end
