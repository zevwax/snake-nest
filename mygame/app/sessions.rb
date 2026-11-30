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

  def sessions_screen
    frame('ACCOUNTS', 'CHOOSE AN ACCOUNT')
    rows = sessions_read
    page = @sessions_page || 0
    max_page = [((rows.length - 1) / 3).to_i, 0].max
    @sessions_page = [[page, 0].max, max_page].min
    rows[@sessions_page * 3, 3].to_a.each_with_index do |row, i|
      y = 490 - i * 90
      if button(290, y, 700, 55, row['username'], !@account_request)
        session_resume(row)
      end
    end
    @sessions_page -= 1 if button(230, 130, 140, 45, 'PREV', @sessions_page > 0 && !@account_request)
    @sessions_page += 1 if button(910, 130, 140, 45, 'NEXT', @sessions_page < max_page && !@account_request)
    account_open(:account_login) if button(400, 220, 480, 50, 'ADD ACCOUNT', !@account_request)
    account_open(:auth_choice) if button(520, 60, 240, 45, 'BACK', !@account_request)
    paragraph(110, 55, @account_message, 9, 1060) unless @account_message.to_s.empty?
  end
end
