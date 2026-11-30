# Optimistic account-scoped storage. Callers must not switch accounts or quit
# until pending changes are acknowledged. A conflict is never overwritten.
module SnakeNestProgressCloud
  def progress_cloud_reset
    @progress_request = nil
    @progress_loaded = false
    @progress_revision = 0
    @progress_saved_json = nil
    @progress_pending_json = nil
    @progress_error = nil
    @progress_conflict = false
  end

  def progress_cloud_request(op, snapshot = nil)
    return false if @progress_request || !@account_token || (@progress_conflict && op != :load)
    if op == :load
      body = '{}'
      endpoint = 'snake_nest_progress_load'
    elsif op == :save && @progress_loaded && snapshot
      body = '{"expected_revision":' + @progress_revision.to_s + ',"new_state":' + snapshot + '}'
      endpoint = 'snake_nest_progress_save'
      @progress_pending_json = snapshot
    else
      return false
    end
    @progress_request = DR.http_post_body("#{SnakeNestAccount::AUTH_ROOT}/rest/v1/rpc/#{endpoint}", body,
      account_headers(@account_token) + ["Content-Length: #{body.bytesize}"])
    @progress_op = op
    @progress_started = Kernel.tick_count
    @progress_error = nil
    true
  end

  def progress_cloud_poll
    return unless @progress_request
    if @progress_request[:complete]
      request = @progress_request
      op = @progress_op
      @progress_request = nil
      if request[:http_response_code] == 200
        begin
          progress_cloud_response(op, DR.parse_json(request[:response_data].to_s))
        rescue
          @progress_error = 'Invalid progress response.'
        end
      else
        @progress_error = 'Progress could not be saved or loaded.'
      end
    elsif Kernel.tick_count - @progress_started > 1200
      @progress_request = nil
      # A timed-out save may still have succeeded; reload before another save.
      @progress_error = 'Progress request timed out. Reload before saving.'
      @progress_conflict = true if @progress_op == :save
    end
  end

  def progress_cloud_response(op, data)
    raise 'Invalid progress response' unless data.is_a?(Hash) && data['revision'].is_a?(Numeric)
    if op == :load
      @progress_revision = data['revision'].to_i
      @progress_loaded = true
      @progress_conflict = false
      @progress_loaded_state = data['state']
    elsif op == :save
      if data['ok'] == true
        @progress_revision = data['revision'].to_i
        @progress_saved_json = @progress_pending_json
        @progress_pending_json = nil
      elsif data['ok'] == false
        @progress_conflict = true
        @progress_error = 'Progress changed on another device. Reload before saving.'
      else
        raise 'Invalid save response'
      end
    else
      raise 'Unknown progress operation'
    end
  end
end
