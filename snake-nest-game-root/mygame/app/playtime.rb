# Device-session counters are cumulative and idempotent on the server.
# Unacknowledged data stays in a per-account journal until a later sign-in.
module SnakeNestPlaytime
  def playtime_path(id)
    return nil unless id.is_a?(String) && id.length == 36
    valid = id.chars.each_with_index.all? do |c, index|
      [8, 13, 18, 23].include?(index) ? c == '-' : (('0'..'9').include?(c) || ('a'..'f').include?(c))
    end
    return nil unless valid
    "snake_nest_playtime_#{id}.json"
  end

  def playtime_uuid
    h = ''
    32.times { h += rand(16).to_s(16) }
    h[0, 8] + '-' + h[8, 4] + '-' + h[12, 4] + '-' + h[16, 4] + '-' + h[20, 12]
  end

  def playtime_read(id)
    path = playtime_path(id)
    raise 'Invalid account ID' unless path
    raw = DR.read_file(path)
    return [] unless raw && !raw.empty?
    rows = DR.parse_json(raw)
    raise 'Invalid playtime journal' unless rows.is_a?(Array) && rows.length <= 10000
    rows.each do |row|
      raise 'Invalid playtime entry' unless row.is_a?(Hash) && playtime_path(row['id']) &&
        row['elapsed'].is_a?(Integer) && row['ack'].is_a?(Integer) && row['elapsed'].between?(0, 315360000) && row['ack'].between?(0, row['elapsed'])
    end
    raise 'Duplicate playtime entry' unless rows.map { |row| row['id'] }.uniq.length == rows.length
    rows
  end

  def playtime_checkpoint
    return unless @playtime_account && @playtime_rows
    path = playtime_path(@playtime_account)
    data = @playtime_rows.map do |row|
      '{"id":' + account_json_string(row['id']) + ',"elapsed":' + row['elapsed'].to_s + ',"ack":' + row['ack'].to_s + '}'
    end
    DR.write_file(path, '[' + data.join(',') + ']')
    @playtime_checkpoint_at = Kernel.tick_count + 300
  end

  def playtime_begin(id, now)
    playtime_checkpoint if @playtime_account
    @playtime_account = nil
    @playtime_rows = nil
    @playtime_request = nil
    rows = playtime_read(id)
    current = { 'id' => playtime_uuid, 'elapsed' => 0, 'ack' => 0 }
    rows << current
    @playtime_error = false
    @playtime_account = id
    @playtime_rows = rows
    @playtime_current = current
    @playtime_server_total = nil
    @playtime_initial_report = true
    @playtime_last_wall = now
    @playtime_next_report = 0
    playtime_checkpoint
  rescue
    error_notify('Playtime could not be saved.') unless @playtime_error
    @playtime_error = true
    @playtime_account = nil
  end

  def playtime_stop
    playtime_checkpoint
    @playtime_account = nil
    @playtime_rows = nil
    @playtime_request = nil
    @playtime_current = nil
  end

  def playtime_total
    return nil unless @playtime_server_total && @playtime_rows
    @playtime_server_total + @playtime_rows.inject(0) { |sum, row| sum + [row['elapsed'] - row['ack'], 0].max }
  end

  def playtime_tick(now = Time.now.to_i)
    if !@account_id || !@account_token
      playtime_stop if @playtime_account
      return
    end
    playtime_begin(@account_id, now) if @playtime_account != @account_id
    return unless @playtime_account
    delta = now - @playtime_last_wall
    # A paused/suspended app or a clock jump does not count as active play.
    @playtime_current['elapsed'] += delta if delta > 0 && delta <= 5 && @playtime_current['elapsed'] + delta <= 315360000
    @playtime_last_wall = now
    playtime_checkpoint if Kernel.tick_count >= (@playtime_checkpoint_at || 0)
    if @playtime_request
      if @playtime_request[:complete]
        request = @playtime_request
        @playtime_request = nil
        begin
          raise 'Request failed' unless request[:http_response_code] == 200
          result = DR.parse_json(request[:response_data].to_s)
          raise 'Invalid playtime response' unless result.is_a?(Hash) && result['total_seconds'].is_a?(Numeric) && result['session_seconds'].is_a?(Numeric)
          acknowledged = result['session_seconds'].to_i
          raise 'Invalid acknowledged time' unless acknowledged >= 0 && acknowledged <= 315360000
          row = @playtime_rows.find { |item| item['id'] == @playtime_sent_id }
          if row
            row['elapsed'] = [row['elapsed'], acknowledged].max
            row['ack'] = [row['ack'], acknowledged].max
          end
          @playtime_server_total = result['total_seconds'].to_i
          @playtime_rows = @playtime_rows.reject { |item| item != @playtime_current && item['elapsed'] == item['ack'] }
          @playtime_initial_report = false
          playtime_checkpoint
          @playtime_next_report = Kernel.tick_count + 1800
        rescue
          @playtime_next_report = Kernel.tick_count + 1800
        end
      elsif Kernel.tick_count - @playtime_started > 1200
        @playtime_request = nil
        @playtime_next_report = Kernel.tick_count + 1800
      end
    end
    return if @playtime_request || Kernel.tick_count < (@playtime_next_report || 0)
    row = @playtime_rows.find { |item| item['elapsed'] > item['ack'] }
    row ||= @playtime_current if @playtime_initial_report
    return unless row
    body = '{"session_id":' + account_json_string(row['id']) + ',"elapsed_seconds":' + row['elapsed'].to_s + '}'
    @playtime_sent_id = row['id']
    @playtime_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/snake_nest_playtime_report", body,
      account_headers(@account_token) + ["Content-Length: #{body.bytesize}"])
    @playtime_started = Kernel.tick_count
  rescue
    error_notify('Playtime could not be saved.') unless @playtime_error
    @playtime_error = true
  end

  def playtime_label
    seconds = playtime_total
    return @language == 'ru' ? 'ВРЕМЯ В ИГРЕ: ...' : 'PLAYTIME: ...' unless seconds
    hours = (seconds / 3600).to_i
    minutes = ((seconds % 3600) / 60).to_i
    @language == 'ru' ? "ВРЕМЯ: #{hours}Ч #{minutes}М" : "PLAYTIME: #{hours}H #{minutes}M"
  end
end
