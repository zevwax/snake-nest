# Per-account journal makes offline acquisition reports retryable and idempotent.
module SnakeNestVoucherTop
  def voucher_journal_path
    id = @account_id.to_s
    return nil unless id.length == 36 && id.chars.all? { |c| ('0'..'9').include?(c) || ('a'..'f').include?(c) || c == '-' }
    "snake_nest_vouchers_#{id}.json"
  end

  def voucher_journal_read
    path = voucher_journal_path
    return [] unless path
    raw = DR.read_file(path)
    return [] unless raw && !raw.empty?
    rows = DR.parse_json(raw)
    raise 'Invalid voucher journal' unless rows.is_a?(Array) && rows.length <= 10000
    rows.each do |row|
      raise 'Invalid voucher event' unless row.is_a?(Hash) && playtime_path(row['id']) && Main::CARDS[row['card']] && row['time'].is_a?(Integer) && row['time'] > 0
    end
    rows
  end

  def voucher_journal_write(rows)
    path = voucher_journal_path
    raise 'Missing voucher account' unless path
    data = rows.map { |r| '{"id":' + account_json_string(r['id']) + ',"card":' + account_json_string(r['card']) + ',"time":' + r['time'].to_s + '}' }
    DR.write_file(path, '[' + data.join(',') + ']')
  end

  def voucher_record(card, now = Time.now.to_i)
    return false unless @account_id && Main::CARDS[card]
    rows = voucher_journal_read
    rows << { 'id' => playtime_uuid, 'card' => card, 'time' => now }
    voucher_journal_write(rows)
    @voucher_next_report = 0
    true
  rescue
    @voucher_error = 'Voucher report could not be saved.'
    error_notify(@voucher_error)
    false
  end

  # Stable per-account event id prevents a recovered email reward from being
  # counted twice if the game closed before its progress snapshot was saved.
  def voucher_record_hacker_reward
    return false unless playtime_path(@account_id)
    rows = voucher_journal_read
    unless rows.any? { |r| r['id'] == @account_id }
      rows << { 'id' => @account_id, 'card' => 'glitch_hacker', 'time' => Time.now.to_i }
      voucher_journal_write(rows)
    end
    @voucher_next_report = 0
    true
  rescue
    error_notify('Voucher report could not be saved.')
    false
  end

  def voucher_tick
    return unless @account_id && @account_token
    if @voucher_request
      if @voucher_request[:complete]
        req = @voucher_request
        @voucher_request = nil
        begin
          result = DR.parse_json(req[:response_data].to_s)
          raise 'Failed report' unless req[:http_response_code] == 200 && result['ok'] == true && @voucher_account == @account_id
          rows = voucher_journal_read.reject { |r| @voucher_sent.include?(r['id']) }
          voucher_journal_write(rows)
        rescue
          @voucher_error = 'Voucher report failed; will retry.'
          error_notify(@voucher_error)
        end
        @voucher_next_report = Kernel.tick_count + 120
      elsif Kernel.tick_count - @voucher_started > 1200
        @voucher_request = nil
        error_notify('Voucher report timed out; will retry.')
        @voucher_next_report = Kernel.tick_count + 120
      end
      return
    end
    return if Kernel.tick_count < (@voucher_next_report || 0)
    rows = voucher_journal_read[0, 100]
    return if rows.empty?
    encoded = rows.map { |r| '{"id":' + account_json_string(r['id']) + ',"card":' + account_json_string(r['card']) + ',"time":' + r['time'].to_s + '}' }
    body = '{"events":[' + encoded.join(',') + ']}'
    @voucher_sent = rows.map { |r| r['id'] }
    @voucher_account = @account_id
    @voucher_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/snake_nest_report_vouchers", body, account_headers(@account_token) + ["Content-Length: #{body.bytesize}"])
    @voucher_started = Kernel.tick_count
  rescue
    @voucher_error = 'Voucher report could not be read.'
    error_notify(@voucher_error)
    @voucher_next_report = Kernel.tick_count + 120
  end
end

module SnakeNestVoucherTop
  def voucher_top_open
    return unless @account_token
    @voucher_top_rows = nil
    @voucher_top_error = false
    @voucher_top_account = @account_id
    body = '{}'
    @voucher_top_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/snake_nest_voucher_top", body, account_headers(@account_token) + ['Content-Length: 2'])
    @voucher_top_started = Kernel.tick_count
    switch_screen(:voucher_top)
  end

  def voucher_top_tick
    return unless @voucher_top_request
    if @voucher_top_request[:complete]
      request = @voucher_top_request
      @voucher_top_request = nil
      begin
        rows = DR.parse_json(request[:response_data].to_s)
        raise 'Invalid ranking' unless @voucher_top_account == @account_id && request[:http_response_code] == 200 && rows.is_a?(Array) && rows.length <= 100
        raise 'Invalid ranking row' unless rows.all? { |r| r.is_a?(Hash) && r['username'].is_a?(String) && r['count'].is_a?(Numeric) && r['count'] > 0 }
        @voucher_top_rows = rows
      rescue
        @voucher_top_error = true
        error_notify('Ranking unavailable.')
      end
    elsif Kernel.tick_count - @voucher_top_started > 1200
      @voucher_top_request = nil
      @voucher_top_error = true
      error_notify('Ranking unavailable.')
    end
  end

  def voucher_top_screen
    frame('LEADERBOARD', 'LAST 14 DAYS')
    label(640, 655, 'LEADERBOARD', 18, [0, 220, 220], 1)
    if @voucher_top_error
      voucher_top_open if button(520, 300, 240, 45, 'RETRY')
    elsif !@voucher_top_rows
      label(640, 530, 'LOADING RANKING...', 18, [0, 200, 200], 1)
    elsif @voucher_top_rows.empty?
      label(640, 530, 'NO VOUCHERS YET', 18, [0, 200, 200], 1)
    else
      @voucher_top_page ||= 0
      last_page = ((@voucher_top_rows.length - 1) / 8).to_i
      @voucher_top_page = [[@voucher_top_page, 0].max, last_page].min
      # A dim header row names the columns; the divider sits under it.
      label(240, 632, '#', 9, [0, 145, 145])
      label(320, 632, 'PLAYER NAME', 9, [0, 145, 145])
      label(1020, 632, 'EARNED VOUCHERS', 9, [0, 145, 145], 2)
      rect(240, 606, 780, 2, [0, 90, 90])
      @voucher_top_rows[@voucher_top_page * 8, 8].each_with_index do |row, i|
        y = 605 - i * 54
        label(240, y, "#{@voucher_top_page * 8 + i + 1}.", 13)
        label(320, y, row['username'], 13)
        label(1020, y, row['count'].to_i.to_s, 13, [0, 220, 220], 2)
      end
      @voucher_top_page -= 1 if button(360, 105, 150, 40, 'PREV', @voucher_top_page > 0)
      @voucher_top_page += 1 if button(770, 105, 150, 40, 'NEXT', @voucher_top_page < last_page)
    end
  end
end
