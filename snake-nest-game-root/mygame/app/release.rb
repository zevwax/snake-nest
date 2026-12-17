module SnakeNestRelease
  # The operator alone picks this number by saying "V NNNN"; never change it on
  # your own. It only feeds the stamp at the bottom of the screen and the online
  # gate, so it may go up, down or skip (V 0005, V 0100, ...). Keep it equal to
  # public.snake_nest_release.latest_version: a build may start an online match
  # only when its number is not below that row.
  CLIENT_VERSION = 30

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

  def release_banner
    return unless release_outdated?
    rect(135, 365, 1010, 68, [0, 0, 0])
    border(135, 365, 1010, 68, [0, 190, 190])
    label(640, 418, 'NEW VERSION AVAILABLE — DOWNLOAD THE LATEST', 13, [0, 220, 220], 1)
    label(640, 389, 'ONLINE IS DISABLED UNTIL YOU UPDATE', 10, [0, 180, 180], 1)
    $gtk.openurl(@release_url) if @release_url && hit?(135, 365, 1010, 68)
  end
end
