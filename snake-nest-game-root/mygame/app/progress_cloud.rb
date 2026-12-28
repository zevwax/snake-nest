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
    @progress_dirty = false
    @progress_next_save = 0
    @progress_loaded_state = nil
    @progress_needs_apply = false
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
          error_notify(@progress_error)
        end
      else
        @progress_error = 'Progress could not be saved or loaded.'
        error_notify(@progress_error)
        @progress_conflict = true if op == :save
      end
    elsif Kernel.tick_count - @progress_started > 1200
      @progress_request = nil
      # A timed-out save may still have succeeded; reload before another save.
      @progress_error = 'Progress request timed out. Reload before saving.'
      error_notify(@progress_error)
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
      @progress_needs_apply = true
    elsif op == :save
      if data['ok'] == true
        @progress_revision = data['revision'].to_i
        @progress_saved_json = @progress_pending_json
        @progress_pending_json = nil
        @progress_cache_last = nil
      elsif data['ok'] == false
        @progress_conflict = true
        @progress_error = 'Progress changed on another device. Reload before saving.'
        error_notify(@progress_error)
      else
        raise 'Invalid save response'
      end
    else
      raise 'Unknown progress operation'
    end
  end
end

module SnakeNestProgressCloud
  PROGRESS_SCREENS = [:menu, :play, :voucher_top, :difficulty, :run_victory, :deck, :battle,
    :map, :shop, :bonus, :encounter_result, :result, :online, :online_battle, :online_result]

  def progress_cache_path
    id = @account_id.to_s
    return nil unless id.length == 36 && id.chars.all? { |c| ('0'..'9').include?(c) || ('a'..'f').include?(c) || c == '-' }
    "snake_nest_progress_#{id}.json"
  end

  def progress_cache_write(snapshot, dirty)
    path = progress_cache_path
    return unless path
    DR.write_file(path, '{"revision":' + @progress_revision.to_s + ',"dirty":' + (dirty ? 'true' : 'false') + ',"state":' + snapshot + '}')
  end

  def progress_cache_read
    path = progress_cache_path
    return nil unless path
    raw = DR.read_file(path)
    return nil unless raw && !raw.empty?
    data = DR.parse_json(raw)
    raise 'Invalid local progress' unless data.is_a?(Hash) && data['revision'].is_a?(Numeric) && data['state'].is_a?(Hash)
    data
  end

  def progress_defaults
    SnakeNestProgressCodec::PROGRESS_FIELDS.each { |field| instance_variable_set("@#{field}", nil) }
    @glossary_seen = SnakeNestGlossary::GLOSSARY_STARTER.dup
    @glitch_reward_granted = false
    @foils = Main::STARTER.dup
    @immortal_voucher_indices = [0, 1, 2, 3]
    @equipped = [0, 1, 2, 3]
    @suspended_foils = []
    @completed_runs = 0
    @started_battles = 0
    @counted_started_match_token = nil
    @run_counted = false
    @counted_match_token = nil
    @difficulty = :novice
    @master_unlocked = false
    @rank = :novice
    @run_promotion = nil
    @master_volume = Main::DEFAULT_VOLUMES[:master]
    @music_volume = Main::DEFAULT_VOLUMES[:music]
    @sfx_volume = Main::DEFAULT_VOLUMES[:effects]
    @ambient_volume = Main::DEFAULT_VOLUMES[:ambient]
    @language = 'en'
    @screen = :menu
    @drag = nil
    @transition = nil
  end

  def progress_validate_snapshot(data)
    snapshot = progress_parse_snapshot(data)
    foils = snapshot[:foils]
    indices = snapshot[:equipped]
    seen = snapshot[:glossary_seen]
    raise 'Invalid glossary' unless seen.nil? || (seen.is_a?(Array) && seen.length <= Main::CARDS.length && seen.uniq.length == seen.length && seen.all? { |id| Main::CARDS[id] })
    bonus_new = snapshot[:bonus_new_ids]
    raise 'Invalid new cards' unless bonus_new.nil? || (bonus_new.is_a?(Array) && bonus_new.length <= 3 && bonus_new.all? { |id| Main::CARDS[id] })
    online_new = snapshot[:glossary_online_new]
    raise 'Invalid online discoveries' unless online_new.nil? || (online_new.is_a?(Hash) && online_new.length <= 6 && online_new.all? { |lane, id| lane.is_a?(Integer) && lane.between?(0, 5) && Main::CARDS[id] })
    reward = snapshot[:glitch_reward_granted]
    raise 'Invalid Hacker reward' unless reward.nil? || reward == true || reward == false
    count = snapshot[:started_battles]
    raise 'Invalid battle count' unless count.nil? || (count.is_a?(Integer) && count >= 0)
    match_token = snapshot[:counted_started_match_token]
    raise 'Invalid battle token' unless match_token.nil? || (match_token.is_a?(String) && match_token.length <= 256)
    raise 'Invalid collection' unless foils.is_a?(Array) && foils.length <= 10000 && foils.all? { |id| Main::CARDS[id] }
    raise 'Invalid deck' unless indices.is_a?(Array) && indices.length <= 8 && indices.uniq.length == indices.length && indices.all? { |i| i.is_a?(Integer) && i >= 0 && i < foils.length }
    immortal = snapshot[:immortal_voucher_indices]
    raise 'Invalid immortal vouchers' unless immortal.nil? || (immortal.is_a?(Array) && immortal.length == 4 && immortal.uniq.length == 4 && immortal.all? { |i| i.is_a?(Integer) && i >= 0 && i < foils.length } && immortal.map { |i| foils[i] }.sort == Main::STARTER.sort)
    staked = snapshot[:run_staked_indices]
    raise 'Invalid staked vouchers' unless staked.nil? || (staked.is_a?(Array) && staked.uniq.length == staked.length && staked.all? { |i| i.is_a?(Integer) && i >= 0 && i < foils.length })
    raise 'Invalid audio' unless [:music_volume, :sfx_volume].all? { |key| snapshot[key].is_a?(Integer) && snapshot[key].between?(0, 100) }
    raise 'Invalid ambient' if snapshot.key?(:ambient_volume) && !(snapshot[:ambient_volume].is_a?(Integer) && snapshot[:ambient_volume].between?(0, 100))
    # Master arrived later than music/sfx, so old saves simply omit it.
    raise 'Invalid master' if snapshot.key?(:master_volume) && !(snapshot[:master_volume].is_a?(Integer) && snapshot[:master_volume].between?(0, 100))
    # The four levels were renamed in version 29; the old keys still load.
    raise 'Invalid difficulty' unless (Main::DIFFICULTY_ORDER + Main::DIFFICULTY_ALIASES.keys).include?(snapshot[:difficulty]) && [true, false].include?(snapshot[:master_unlocked])
    raise 'Invalid rank' unless snapshot[:rank].nil? || SnakeNestRanks::RANKS.include?(snapshot[:rank])
    # Rewrite the names and carry a save from before ranks into the ladder.
    snapshot[:difficulty] = difficulty_key(snapshot[:difficulty])
    snapshot[:run_difficulty] = difficulty_key(snapshot[:run_difficulty]) unless snapshot[:run_difficulty].nil?
    snapshot[:rank] ||= (snapshot[:master_unlocked] ? :senior : :novice)
    raise 'Invalid language' if snapshot.key?(:language) && !['en', 'ru'].include?(snapshot[:language])
    raise 'Invalid screen' unless PROGRESS_SCREENS.include?(snapshot[:screen])
    raise 'Invalid resume screen' unless snapshot[:resume_screen].nil? || PROGRESS_SCREENS.include?(snapshot[:resume_screen])
    snapshot
  end

  # Old saves have only card IDs, not instance IDs. Match the earliest remaining
  # copy of each starter; restore missing starter copies without deleting rewards.
  def migrate_starter_vouchers
    return false unless @immortal_voucher_indices.nil?
    available = @foils.dup
    missing = Main::STARTER.count do |id|
      index = available.index(id)
      index.nil? ? true : (available.delete_at(index); false)
    end
    raise 'Collection is too large to restore starter vouchers' if @foils.length + missing > 10000
    was_empty = @foils.empty?
    claimed = []
    Main::STARTER.each do |id|
      index = (0...@foils.length).find { |i| @foils[i] == id && !claimed.include?(i) }
      if index.nil?
        index = @foils.length
        @foils << id
      end
      claimed << index
    end
    @immortal_voucher_indices = claimed
    @equipped = claimed.dup if was_empty && @equipped.empty?
    true
  end

  # In-flight dice from older snapshots used a shorter animation. Preserve the
  # already-rolled values and finish the new flight/reveal sequence on resume.
  def restore_dice_animations
    offline = [@animation] + (@animation_queue || [])
    offline.each do |event|
      next unless event && event[:type] == :dice
      event[:duration] = Main::D6_TOTAL_TICKS
      side = event[:owner] == :player ? @player : @enemy
      unit = side && side[event[:lane]]
      unit[:dice_rolls] = event[:rolls].dup if unit && !unit[:dice_rolls] && event[:rolls].is_a?(Array)
    end
    ([@net_animation] + (@net_steps || [])).each do |event|
      event[:duration] = Main::D6_TOTAL_TICKS if event && event[:type] == :dice
    end
  end

  # Every player fights with nine hearts on every difficulty (157). Saves from
  # before version 20 kept the smaller difficulty pools, so translate the
  # damage already taken instead of the raw number: version 19 saves still
  # need the enemy side converted, older saves need both sides. The stamp
  # keeps a save from being converted twice.
  OLD_PLAYER_HEALTH = { easy: 12, normal: 9, hard: 8, master: 7,
                        tutorial: 12, novice: 9, senior: 8, expert: 7 }
  OLD_ENEMY_HEALTH = { easy: 7, normal: 9, hard: 11, master: 13,
                       tutorial: 7, novice: 9, senior: 11, expert: 13 }

  def migrate_battle_player_health
    version = @battle_health_version
    return false unless version.nil? || version == 19
    return false unless @screen == :battle || @resume_screen == :battle
    return false unless @player_hp.is_a?(Numeric)
    difficulty = difficulty_key(@run_difficulty)
    if version.nil?
      wounds = [(OLD_PLAYER_HEALTH[difficulty] || 9) - @player_hp.to_i, 0].max
      @player_hp = [9 - wounds, 0].max
    end
    if @enemy_hp.is_a?(Numeric)
      enemy_wounds = [(OLD_ENEMY_HEALTH[difficulty] || 9) - @enemy_hp.to_i, 0].max
      @enemy_hp = [9 - enemy_wounds, 0].max
    end
    @battle_health_version = 20
    if @player_hp == 0
      @battle_outcome = nil
      @animation = nil
      @animation_queue = [{ type: :resolve_wounds, duration: 1 }]
      @wounds = []
      @dying = []
    end
    true
  end

  # Language and volumes chosen before signing in are the player's own:
  # the first sign-in lands them on the account instead of letting the
  # account's save overwrite them.
  def progress_local_settings_snapshot
    return nil unless @local_settings_pending
    { language: @language, master_volume: @master_volume, music_volume: @music_volume,
      sfx_volume: @sfx_volume, ambient_volume: @ambient_volume }
  end

  def progress_apply_loaded
    @progress_needs_apply = false
    cache = progress_cache_read
    remote = @progress_loaded_state
    same_copy = cache && remote && progress_parse_snapshot(cache['state']) == progress_parse_snapshot(remote)
    if cache && cache['dirty'] == true && cache['revision'].to_i != @progress_revision && !same_copy
      @progress_loaded = false
      @progress_conflict = true
      @progress_error = 'Progress changed on another device. Local changes are not overwritten.'
      error_notify(@progress_error)
      return false
    end
    use_cache = cache && cache['dirty'] == true && cache['revision'].to_i == @progress_revision && !same_copy
    source = use_cache ? cache['state'] : remote
    decoded = source ? progress_validate_snapshot(source) : nil
    previous_screen = @screen
    local_settings = progress_local_settings_snapshot
    progress_defaults
    decoded.each { |field, value| instance_variable_set("@#{field}", value) } if decoded
    @ambient_volume = @music_volume if decoded && !decoded.key?(:ambient_volume)
    if local_settings
      @language = local_settings[:language]
      @master_volume = local_settings[:master_volume]
      @music_volume = local_settings[:music_volume]
      @sfx_volume = local_settings[:sfx_volume]
      @ambient_volume = local_settings[:ambient_volume]
      @local_settings_pending = false
      apply_volume_gains
    end
    # Missing field in an old snapshot is distinct from fresh account defaults.
    @immortal_voucher_indices = nil if decoded && !decoded.key?(:immortal_voucher_indices)
    migrated = migrate_starter_vouchers
    migrated_health = migrate_battle_player_health
    migrated = migrated || migrated_health
    restore_dice_animations
    if @equipped && @foils
      before = @equipped.length
      @equipped = @equipped.select { |i| active_card?(@foils[i]) }
      migrated = true if before != @equipped.length
    end
    if decoded && !decoded.key?(:glossary_seen)
      glossary_migrate_legacy
      migrated = true
    end
    if @progress_enter_menu
      resumable = [:battle, :map, :shop, :bonus, :encounter_result, :run_victory, :result, :online, :online_battle, :online_result]
      @resume_screen = @screen if resumable.include?(@screen)
      @screen = :menu
      @progress_enter_menu = false
    end
    if @net_searching && !@net_token
      @net_searching = false
      @net_search_error = true
      @net_message = 'Search interrupted. Please retry.'
      @net_message_error = true
      error_notify(@net_message)
    end
    if @net_searching || [:online, :online_battle].include?(@screen) || [:online, :online_battle].include?(@resume_screen)
      @net_next_poll = Kernel.tick_count
      @net_history_retry = Kernel.tick_count
      @net_request = nil
    end
    # Settings the guest chose before signing in were just restored over
    # the account's values: the save is dirty until they reach the cloud.
    @progress_saved_json = use_cache || migrated || local_settings ? nil : progress_snapshot_json
    @progress_dirty = !!use_cache || migrated || !!local_settings
    @progress_next_save = Kernel.tick_count
    @progress_loaded = true
    @progress_error = nil
    @progress_cache_last = nil
    grant_hacker_email_voucher
    progress_cache_write(progress_snapshot_json, @progress_dirty)
    DR.stop_text_input
    # Applying a login result is asynchronous and used to jump straight to
    # the menu, bypassing the same fade used by user-initiated navigation.
    if @in_tick && previous_screen == :account_loading && @screen != previous_screen
      destination = @screen
      @screen = previous_screen
      switch_screen(destination)
    end
    true
  rescue
    @progress_loaded = false
    @progress_error = 'Invalid saved progress. No data was overwritten.'
    error_notify(@progress_error)
    false
  end

  def progress_autosave
    return unless @progress_loaded && @account_id && @account_token
    progress_cloud_poll if @progress_request
    if @progress_needs_apply
      progress_apply_loaded
      return
    end
    return if @progress_conflict || @progress_error
    snapshot = progress_snapshot_json
    if snapshot != @progress_cache_last && (Kernel.tick_count >= (@progress_cache_next || 0) || @progress_dirty || @progress_pending_action)
      progress_cache_write(snapshot, snapshot != @progress_saved_json)
      @progress_cache_last = snapshot
      @progress_cache_next = Kernel.tick_count + 30
    end
    return if @progress_request || snapshot == @progress_saved_json
    return if !@progress_dirty && Kernel.tick_count < @progress_next_save
    progress_cache_write(snapshot, true)
    @progress_cache_last = snapshot
    if progress_cloud_request(:save, snapshot)
      @progress_dirty = false
      @progress_next_save = Kernel.tick_count + 120
    end
  rescue
    @progress_error = 'Progress could not be encoded. No data was overwritten.'
    error_notify(@progress_error)
  end
end

module SnakeNestProgressCloud
  def progress_loading_screen
    frame('ACCOUNT', 'LOADING PROGRESS')
    if @progress_conflict
      paragraph(160, 545, 'Progress differs on this device and the server. Choose which copy to keep.', 14, 960)
      if button(180, 310, 430, 55, 'USE SERVER')
        begin
          progress_validate_snapshot(@progress_loaded_state) if @progress_loaded_state
          path = progress_cache_path
          DR.write_file(path, '') if path
          @progress_conflict = false
          @progress_loaded = true
          @progress_needs_apply = true
        rescue
          @progress_error = 'Invalid server progress. Local data was kept.'
          error_notify(@progress_error)
        end
      end
      if button(670, 310, 430, 55, 'USE DEVICE')
        cache = progress_cache_read
        if cache && cache['state']
          decoded = progress_validate_snapshot(cache['state'])
          raw = '{"format":1,"snapshot":' + progress_encode_value(decoded) + '}'
          progress_cache_write(raw, true)
          @progress_conflict = false
          @progress_loaded = true
          @progress_needs_apply = true
        end
      end
    elsif @progress_error
      progress_cloud_request(:load) if button(430, 310, 420, 55, 'RETRY', !@progress_request)
    else
      label(640, 470, 'Loading account progress...', 18, [0, 220, 220], 1)
    end

  end

  def progress_begin_recovery
    # A save may fail between cache intervals while gameplay continues. Preserve
    # the latest state before changing screens or fetching the server copy.
    progress_cache_write(progress_snapshot_json, true) if @progress_loaded && @account_id
    @progress_loaded = false
    @progress_conflict = false
    @progress_error = nil
    # The loading screen is itself the cover for the reload that follows.
    @transition = nil
    @screen = :account_loading
    progress_cloud_request(:load)
  end
end

module SnakeNestProgressCloud
  def progress_finish_pending_action
    return unless @progress_pending_action && @progress_loaded && !@progress_request && !@account_request && !@progress_error && !@progress_conflict
    return unless progress_snapshot_json == @progress_saved_json
    action = @progress_pending_action
    @progress_pending_action = nil
    playtime_stop
    if action == :quit
      device_release
      DR.request_quit
    elsif action == :sign_out || action == :switch_account || action == :switch_to_profile || action == :add_profile || action == :go_root
      if action == :sign_out
        session_forget(@account_id)
      end
      device_release(action == :sign_out)
      @previous_account_id = @account_id unless action == :sign_out
      profile_id = @pending_profile_id
      @pending_profile_id = nil
      account_setup
      progress_cloud_reset
      @transition = nil
      profile_row = action == :switch_to_profile ? sessions_read.find { |item| item['id'] == profile_id } : nil
      if profile_row
        # The loading screen is the cover while the other profile's progress
        # loads; it is entered at once, as after a sign-in.
        @screen = :account_loading
        session_resume(profile_row)
      else
        destination = action == :go_root ? :auth_choice : (action == :sign_out || action == :add_profile ? :account_login : :accounts)
        # A pending action arrives through the same fade as a tap, but it
        # must not leave the signed-out account's screens in the back
        # history on the other side of the switch.
        @screen_back_navigating = true
        switch_screen(destination)
        @screen_back_navigating = false
      end
      if action == :sign_out || action == :add_profile
        @account_focus = :username
        DR.start_text_input
      else
        DR.stop_text_input
      end
    end
  end
end
